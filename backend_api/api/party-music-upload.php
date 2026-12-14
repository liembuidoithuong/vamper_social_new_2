<?php
require_once '../config/cors.php';
require_once '../config/database.php';
require_once __DIR__ . '/libs/ApiAuth.php';
require_once __DIR__ . '/libs/PartyMusic.php';

const PARTY_MUSIC_MAX_UPLOAD_SIZE = 10737418240;
const PARTY_MUSIC_UPLOAD_CHUNK_SIZE = 8388608;
const PARTY_MUSIC_UPLOAD_TTL_HOURS = 24;

function partyMusicUploadRespond(int $status, array $body): void
{
    http_response_code($status);
    echo json_encode($body, JSON_UNESCAPED_UNICODE);
    exit();
}

function partyMusicUploadRequestData(): array
{
    if ($_POST !== []) {
        return $_POST;
    }

    $decoded = json_decode((string)file_get_contents('php://input'), true);

    return is_array($decoded) ? $decoded : [];
}

function partyMusicUploadParty(PDO $db, int $partyId, int $userId): bool
{
    $membership = $db->prepare(
        'SELECT p.host_id, p.is_live
         FROM parties p
         INNER JOIN party_members pm ON pm.party_id = p.id AND pm.user_id = :user_id
         WHERE p.id = :party_id
           AND pm.last_seen >= UTC_TIMESTAMP() - INTERVAL 30 SECOND
         LIMIT 1'
    );
    $membership->execute([':user_id' => $userId, ':party_id' => $partyId]);
    $party = $membership->fetch(PDO::FETCH_ASSOC);

    return is_array($party)
        && (int)$party['host_id'] === $userId
        && (int)$party['is_live'] === 1;
}

function partyMusicUploadFind(PDO $db, string $uploadId, int $partyId, int $userId): ?array
{
    $statement = $db->prepare(
        'SELECT upload_id, client_key, party_id, uploaded_by, original_name,
                extension, file_size, chunk_size, chunk_count, completed_asset_id
         FROM party_music_uploads
         WHERE upload_id = :upload_id AND party_id = :party_id
           AND uploaded_by = :uploaded_by AND expires_at > UTC_TIMESTAMP()
         LIMIT 1'
    );
    $statement->execute([
        ':upload_id' => $uploadId,
        ':party_id' => $partyId,
        ':uploaded_by' => $userId,
    ]);
    $upload = $statement->fetch(PDO::FETCH_ASSOC);

    return is_array($upload) ? $upload : null;
}

function partyMusicUploadChunkHashes(PDO $db, string $uploadId): object
{
    $statement = $db->prepare(
        'SELECT chunk_index, chunk_sha256
         FROM party_music_upload_chunks WHERE upload_id = :upload_id'
    );
    $statement->execute([':upload_id' => $uploadId]);
    $hashes = new stdClass();
    foreach ($statement->fetchAll(PDO::FETCH_ASSOC) as $chunk) {
        $hashes->{(string)$chunk['chunk_index']} = (string)$chunk['chunk_sha256'];
    }

    return $hashes;
}

function partyMusicUploadResponse(PDO $db, array $upload): array
{
    if (is_string($upload['completed_asset_id'] ?? null)) {
        return [
            'completed' => true,
            'asset_id' => $upload['completed_asset_id'],
            'track_name' => (string)$upload['original_name'],
            'stream_url' => partyMusicStreamUrl(
                $db,
                $upload['completed_asset_id'],
                (int)$upload['party_id'],
                (int)$upload['uploaded_by']
            ),
        ];
    }

    return [
        'upload_id' => (string)$upload['upload_id'],
        'chunk_size' => (int)$upload['chunk_size'],
        'chunk_count' => (int)$upload['chunk_count'],
        'received_chunks' => partyMusicUploadChunkHashes($db, (string)$upload['upload_id']),
    ];
}

function partyMusicUploadMimeType(string $path, string $extension): ?string
{
    $mimeType = (new finfo(FILEINFO_MIME_TYPE))->file($path);
    $allowedMimeTypes = [
        'audio/mpeg',
        'audio/mp4',
        'audio/aac',
        'audio/wav',
        'audio/x-wav',
        'audio/vnd.wave',
        'audio/x-m4a',
        'video/mp4',
        'application/octet-stream',
    ];
    if (
        !is_string($mimeType)
        || !in_array($mimeType, $allowedMimeTypes, true)
        || !partyMusicFileMatchesExtension($path, $extension)
    ) {
        return null;
    }

    if ($extension === 'mp4' || $mimeType === 'application/octet-stream') {
        return match ($extension) {
            'mp3' => 'audio/mpeg',
            'mp4', 'm4a' => 'audio/mp4',
            'aac' => 'audio/aac',
            'wav' => 'audio/wav',
            default => null,
        };
    }

    return $mimeType;
}

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    partyMusicUploadRespond(405, ['success' => false, 'message' => 'POST is required.']);
}
if (PHP_INT_SIZE < 8) {
    partyMusicUploadRespond(503, [
        'success' => false,
        'message' => 'Large music uploads require a 64-bit PHP server.',
    ]);
}

$database = new Database();
$db = $database->getConnection();
$userId = authenticateApiUser($db);
$data = partyMusicUploadRequestData();
$contentType = (string)($_SERVER['CONTENT_TYPE'] ?? '');
if (
    $data === []
    && str_starts_with(strtolower($contentType), 'multipart/form-data')
    && (int)($_SERVER['CONTENT_LENGTH'] ?? 0) > 0
) {
    partyMusicUploadRespond(413, [
        'success' => false,
        'message' => 'The server rejected this request body. Configure PHP and the web server for at least 12 MB per upload request.',
    ]);
}
$action = $data['action'] ?? null;
$partyId = filter_var($data['party_id'] ?? null, FILTER_VALIDATE_INT);
if (!is_string($action) || !$partyId || $partyId < 1) {
    partyMusicUploadRespond(400, ['success' => false, 'message' => 'Upload request is invalid.']);
}
if (!partyMusicUploadParty($db, $partyId, $userId)) {
    partyMusicUploadRespond(403, [
        'success' => false,
        'message' => 'Only the live Party host can upload music.',
    ]);
}

ensurePartyMusicSchema($db);
partyMusicPruneExpiredUploads($db);
partyMusicPruneExpiredAssets($db);
$storageDirectory = partyMusicStorageDirectory();
if (
    !is_dir($storageDirectory)
    && !mkdir($storageDirectory, 0750, true)
    && !is_dir($storageDirectory)
) {
    error_log('Unable to create Party music storage directory.');
    partyMusicUploadRespond(500, ['success' => false, 'message' => 'Music storage is unavailable.']);
}

if ($action === 'start') {
    $originalName = trim((string)($data['file_name'] ?? ''));
    $originalName = preg_replace('/[\r\n\x00-\x1F\x7F]/u', '', $originalName) ?? '';
    $originalName = mb_substr($originalName, 0, 160);
    $size = filter_var($data['file_size'] ?? null, FILTER_VALIDATE_INT);
    $clientKey = $data['client_key'] ?? null;
    $extension = strtolower(pathinfo($originalName, PATHINFO_EXTENSION));
    if (
        $originalName === ''
        || $size === false || $size < 1 || $size > PARTY_MUSIC_MAX_UPLOAD_SIZE
        || !is_string($clientKey) || !preg_match('/^[a-f0-9]{64}$/', $clientKey)
        || !in_array($extension, ['mp3', 'mp4', 'm4a', 'aac', 'wav'], true)
    ) {
        partyMusicUploadRespond(400, [
            'success' => false,
            'message' => 'Choose an MP3, MP4, M4A, AAC, or WAV file up to 10 GB.',
        ]);
    }

    $find = $db->prepare(
        'SELECT upload_id, client_key, party_id, uploaded_by, original_name,
                extension, file_size, chunk_size, chunk_count, completed_asset_id
         FROM party_music_uploads
         WHERE party_id = :party_id AND uploaded_by = :uploaded_by
           AND client_key = :client_key AND expires_at > UTC_TIMESTAMP()
         LIMIT 1'
    );
    $find->execute([
        ':party_id' => $partyId,
        ':uploaded_by' => $userId,
        ':client_key' => $clientKey,
    ]);
    $upload = $find->fetch(PDO::FETCH_ASSOC);
    if (is_array($upload)) {
        if (
            (int)$upload['file_size'] !== $size
            || (string)$upload['original_name'] !== $originalName
        ) {
            partyMusicUploadRespond(409, [
                'success' => false,
                'message' => 'An upload with this filename is already in progress.',
            ]);
        }
        if (is_string($upload['completed_asset_id'] ?? null)) {
            $asset = partyMusicAsset(
                $db,
                $upload['completed_asset_id'],
                $partyId
            );
            if (!$asset) {
                partyMusicUploadRespond(404, [
                    'success' => false,
                    'message' => 'The uploaded music has expired.',
                ]);
            }
        }
        partyMusicUploadRespond(200, [
            'success' => true,
            'data' => partyMusicUploadResponse($db, $upload),
        ]);
    }

    $chunkCount = (int)ceil($size / PARTY_MUSIC_UPLOAD_CHUNK_SIZE);
    $uploadId = bin2hex(random_bytes(16));
    $create = $db->prepare(
        'INSERT INTO party_music_uploads
            (upload_id, client_key, party_id, uploaded_by, original_name,
             extension, file_size, chunk_size, chunk_count, expires_at, created_at)
         VALUES
            (:upload_id, :client_key, :party_id, :uploaded_by, :original_name,
             :extension, :file_size, :chunk_size, :chunk_count,
             DATE_ADD(UTC_TIMESTAMP(), INTERVAL ' . PARTY_MUSIC_UPLOAD_TTL_HOURS . ' HOUR),
             UTC_TIMESTAMP())'
    );
    try {
        $create->execute([
            ':upload_id' => $uploadId,
            ':client_key' => $clientKey,
            ':party_id' => $partyId,
            ':uploaded_by' => $userId,
            ':original_name' => $originalName,
            ':extension' => $extension,
            ':file_size' => $size,
            ':chunk_size' => PARTY_MUSIC_UPLOAD_CHUNK_SIZE,
            ':chunk_count' => $chunkCount,
        ]);
    } catch (PDOException $error) {
        $find->execute([
            ':party_id' => $partyId,
            ':uploaded_by' => $userId,
            ':client_key' => $clientKey,
        ]);
        $upload = $find->fetch(PDO::FETCH_ASSOC);
        if (!is_array($upload)) {
            throw $error;
        }
        if (
            (int)$upload['file_size'] !== $size
            || (string)$upload['original_name'] !== $originalName
        ) {
            partyMusicUploadRespond(409, [
                'success' => false,
                'message' => 'An upload with this filename is already in progress.',
            ]);
        }
        if (is_string($upload['completed_asset_id'] ?? null)) {
            $asset = partyMusicAsset(
                $db,
                $upload['completed_asset_id'],
                $partyId
            );
            if (!$asset) {
                partyMusicUploadRespond(404, [
                    'success' => false,
                    'message' => 'The uploaded music has expired.',
                ]);
            }
        }
        partyMusicUploadRespond(200, [
            'success' => true,
            'data' => partyMusicUploadResponse($db, $upload),
        ]);
    }

    $upload = partyMusicUploadFind($db, $uploadId, $partyId, $userId);
    if (!$upload) {
        throw new RuntimeException('Unable to load the new Party music upload.');
    }
    partyMusicUploadRespond(200, [
        'success' => true,
        'data' => partyMusicUploadResponse($db, $upload),
    ]);
}

$uploadId = $data['upload_id'] ?? null;
if (!is_string($uploadId) || !preg_match('/^[a-f0-9]{32}$/', $uploadId)) {
    partyMusicUploadRespond(400, ['success' => false, 'message' => 'Upload session is invalid.']);
}
$upload = partyMusicUploadFind($db, $uploadId, $partyId, $userId);
if (!$upload) {
    partyMusicUploadRespond(404, ['success' => false, 'message' => 'Upload session expired.']);
}

if ($action === 'status') {
    partyMusicUploadRespond(200, [
        'success' => true,
        'data' => partyMusicUploadResponse($db, $upload),
    ]);
}

if (is_string($upload['completed_asset_id'] ?? null)) {
    if ($action === 'complete') {
        partyMusicUploadRespond(200, [
            'success' => true,
            'data' => partyMusicUploadResponse($db, $upload),
        ]);
    }
    partyMusicUploadRespond(409, [
        'success' => false,
        'message' => 'This upload session has already been completed.',
    ]);
}

if ($action === 'chunk') {
    $index = filter_var($data['chunk_index'] ?? null, FILTER_VALIDATE_INT);
    $chunkFile = $_FILES['chunk_file'] ?? null;
    $chunkHash = $data['chunk_sha256'] ?? null;
    if (
        is_array($chunkFile)
        && in_array(
            $chunkFile['error'] ?? null,
            [UPLOAD_ERR_INI_SIZE, UPLOAD_ERR_FORM_SIZE],
            true
        )
    ) {
        partyMusicUploadRespond(413, [
            'success' => false,
            'message' => 'The server upload limit is too small. Configure upload_max_filesize and post_max_size for 8 MB chunks.',
        ]);
    }
    $chunkCount = (int)$upload['chunk_count'];
    $chunkSize = (int)$upload['chunk_size'];
    $fileSize = (int)$upload['file_size'];
    if (
        $index === false || $index < 0 || $index >= $chunkCount
        || !is_array($chunkFile) || ($chunkFile['error'] ?? UPLOAD_ERR_NO_FILE) !== UPLOAD_ERR_OK
        || !is_string($chunkHash) || !preg_match('/^[a-f0-9]{64}$/', $chunkHash)
    ) {
        partyMusicUploadRespond(400, ['success' => false, 'message' => 'Upload chunk is invalid.']);
    }
    $expectedSize = min($chunkSize, $fileSize - ($index * $chunkSize));
    $temporaryPath = (string)($chunkFile['tmp_name'] ?? '');
    $actualSize = (int)($chunkFile['size'] ?? 0);
    if (
        $actualSize !== $expectedSize
        || !is_uploaded_file($temporaryPath)
        || !hash_equals($chunkHash, hash_file('sha256', $temporaryPath) ?: '')
    ) {
        partyMusicUploadRespond(400, ['success' => false, 'message' => 'Upload chunk failed integrity validation.']);
    }

    $stagingPath = $storageDirectory . '/' . $uploadId . '.uploading';
    $destination = fopen($stagingPath, 'c+b');
    $source = fopen($temporaryPath, 'rb');
    if ($destination === false || $source === false || !flock($destination, LOCK_EX)) {
        if (is_resource($destination)) {
            fclose($destination);
        }
        if (is_resource($source)) {
            fclose($source);
        }
        error_log('Unable to open Party music upload chunk streams.');
        partyMusicUploadRespond(500, ['success' => false, 'message' => 'Unable to save the music upload chunk.']);
    }
    $offset = $index * $chunkSize;
    $written = fseek($destination, $offset) === 0
        ? stream_copy_to_stream($source, $destination, $expectedSize)
        : false;
    $flushed = $written === $expectedSize && fflush($destination);
    flock($destination, LOCK_UN);
    fclose($source);
    fclose($destination);
    if (!$flushed) {
        error_log('Unable to write Party music upload chunk.');
        partyMusicUploadRespond(500, ['success' => false, 'message' => 'Unable to save the music upload chunk.']);
    }
    chmod($stagingPath, 0640);

    $saveChunk = $db->prepare(
        'INSERT INTO party_music_upload_chunks
            (upload_id, chunk_index, chunk_size, chunk_sha256)
         VALUES (:upload_id, :chunk_index, :chunk_size, :chunk_sha256)
         ON DUPLICATE KEY UPDATE
            chunk_size = VALUES(chunk_size),
            chunk_sha256 = VALUES(chunk_sha256)'
    );
    $saveChunk->execute([
        ':upload_id' => $uploadId,
        ':chunk_index' => $index,
        ':chunk_size' => $expectedSize,
        ':chunk_sha256' => $chunkHash,
    ]);
    $refreshExpiry = $db->prepare(
        'UPDATE party_music_uploads
         SET expires_at = DATE_ADD(UTC_TIMESTAMP(), INTERVAL '
            . PARTY_MUSIC_UPLOAD_TTL_HOURS . ' HOUR)
         WHERE upload_id = :upload_id'
    );
    $refreshExpiry->execute([':upload_id' => $uploadId]);
    partyMusicUploadRespond(200, ['success' => true, 'data' => ['received' => true]]);
}

if ($action === 'complete') {
    $chunkQuery = $db->prepare(
        'SELECT COUNT(*) FROM party_music_upload_chunks WHERE upload_id = :upload_id'
    );
    $chunkQuery->execute([':upload_id' => $uploadId]);
    if ((int)$chunkQuery->fetchColumn() !== (int)$upload['chunk_count']) {
        partyMusicUploadRespond(409, ['success' => false, 'message' => 'Some upload chunks are still missing.']);
    }

    $stagingPath = $storageDirectory . '/' . $uploadId . '.uploading';
    $actualSize = is_file($stagingPath) ? filesize($stagingPath) : false;
    if ($actualSize === false || $actualSize !== (int)$upload['file_size']) {
        partyMusicUploadRespond(409, ['success' => false, 'message' => 'Uploaded file size does not match.']);
    }
    $mimeType = partyMusicUploadMimeType($stagingPath, (string)$upload['extension']);
    if ($mimeType === null) {
        partyMusicUploadRespond(400, [
            'success' => false,
            'message' => 'The uploaded file is not a supported audio format.',
        ]);
    }

    $assetId = bin2hex(random_bytes(16));
    $storedName = $assetId . '.' . $upload['extension'];
    $destination = $storageDirectory . '/' . $storedName;
    $streamUrl = partyMusicStreamUrl($db, $assetId, $partyId, $userId);
    if (!rename($stagingPath, $destination)) {
        error_log('Unable to finalize Party music upload.');
        partyMusicUploadRespond(500, ['success' => false, 'message' => 'Unable to save the uploaded music.']);
    }
    chmod($destination, 0640);

    try {
        $db->beginTransaction();
        $insert = $db->prepare(
            "INSERT INTO party_music_assets
                (asset_id, party_id, uploaded_by, original_name, stored_name,
                 mime_type, file_size, created_at, expires_at)
             VALUES
                (:asset_id, :party_id, :uploaded_by, :original_name, :stored_name,
                 :mime_type, :file_size, UTC_TIMESTAMP(),
                 DATE_ADD(UTC_TIMESTAMP(), INTERVAL 7 DAY))"
        );
        $insert->execute([
            ':asset_id' => $assetId,
            ':party_id' => $partyId,
            ':uploaded_by' => $userId,
            ':original_name' => $upload['original_name'],
            ':stored_name' => $storedName,
            ':mime_type' => $mimeType,
            ':file_size' => $upload['file_size'],
        ]);
        $deleteChunks = $db->prepare(
            'DELETE FROM party_music_upload_chunks WHERE upload_id = :upload_id'
        );
        $deleteChunks->execute([':upload_id' => $uploadId]);
        $completeUpload = $db->prepare(
            'UPDATE party_music_uploads
             SET completed_asset_id = :asset_id,
                 expires_at = DATE_ADD(UTC_TIMESTAMP(), INTERVAL 7 DAY)
             WHERE upload_id = :upload_id'
        );
        $completeUpload->execute([
            ':asset_id' => $assetId,
            ':upload_id' => $uploadId,
        ]);
        $db->commit();
    } catch (Throwable $error) {
        if ($db->inTransaction()) {
            $db->rollBack();
        }
        if (is_file($destination) && !rename($destination, $stagingPath)) {
            error_log('Unable to restore the incomplete Party music upload.');
        }
        error_log('Unable to register uploaded Party music: ' . $error->getMessage());
        partyMusicUploadRespond(500, ['success' => false, 'message' => 'Unable to register the uploaded music.']);
    }

    partyMusicUploadRespond(200, [
        'success' => true,
        'data' => [
            'asset_id' => $assetId,
            'track_name' => $upload['original_name'],
            'stream_url' => $streamUrl,
        ],
    ]);
}

partyMusicUploadRespond(400, ['success' => false, 'message' => 'Upload action is unsupported.']);
