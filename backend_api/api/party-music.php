<?php
require_once '../config/cors.php';
require_once '../config/database.php';
require_once __DIR__ . '/libs/ApiAuth.php';
require_once __DIR__ . '/libs/PartyMusic.php';

function partyMusicRespond(int $status, array $body): void
{
    http_response_code($status);
    echo json_encode($body, JSON_UNESCAPED_UNICODE);
    exit();
}

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    partyMusicRespond(405, ['success' => false, 'message' => 'POST is required.']);
}

$database = new Database();
$db = $database->getConnection();
$userId = authenticateApiUser($db);
$partyId = filter_var($_POST['party_id'] ?? null, FILTER_VALIDATE_INT);
if (!$partyId || $partyId < 1) {
    partyMusicRespond(400, ['success' => false, 'message' => 'A valid party ID is required.']);
}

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
if (
    !$party
    || (int)$party['host_id'] !== $userId
    || (int)$party['is_live'] !== 1
) {
    partyMusicRespond(403, ['success' => false, 'message' => 'Only the live Party host can upload music.']);
}

$file = $_FILES['audio_file'] ?? null;
if (!is_array($file) || ($file['error'] ?? UPLOAD_ERR_NO_FILE) !== UPLOAD_ERR_OK) {
    partyMusicRespond(400, ['success' => false, 'message' => 'Choose an audio file to upload.']);
}

$maxSize = 25 * 1024 * 1024;
$size = (int)($file['size'] ?? 0);
$extension = strtolower(pathinfo((string)($file['name'] ?? ''), PATHINFO_EXTENSION));
$allowedExtensions = ['mp3', 'mp4', 'm4a', 'aac', 'wav'];
if ($size < 1 || $size > $maxSize || !in_array($extension, $allowedExtensions, true)) {
    partyMusicRespond(400, ['success' => false, 'message' => 'Use an MP3, MP4, M4A, AAC, or WAV file up to 25 MB.']);
}

$temporaryPath = (string)($file['tmp_name'] ?? '');
if (!is_uploaded_file($temporaryPath)) {
    partyMusicRespond(400, ['success' => false, 'message' => 'The uploaded audio file is invalid.']);
}

$mimeType = (new finfo(FILEINFO_MIME_TYPE))->file($temporaryPath);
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
    || !partyMusicFileMatchesExtension($temporaryPath, $extension)
) {
    partyMusicRespond(400, ['success' => false, 'message' => 'The uploaded file is not a supported audio format.']);
}

ensurePartyMusicSchema($db);
partyMusicPruneExpiredAssets($db);

$directory = partyMusicStorageDirectory();
if (!is_dir($directory) && !mkdir($directory, 0750, true) && !is_dir($directory)) {
    error_log('Unable to create Party music storage directory.');
    partyMusicRespond(500, ['success' => false, 'message' => 'Music storage is unavailable.']);
}

$assetId = bin2hex(random_bytes(16));
$storedName = $assetId . '.' . $extension;
$destination = $directory . '/' . $storedName;
if (!move_uploaded_file($temporaryPath, $destination)) {
    error_log('Unable to move uploaded Party music file.');
    partyMusicRespond(500, ['success' => false, 'message' => 'Unable to save the uploaded music.']);
}
chmod($destination, 0640);

$originalName = trim((string)($file['name'] ?? ''));
$originalName = preg_replace('/[\r\n\x00-\x1F\x7F]/u', '', $originalName) ?? '';
$originalName = mb_substr($originalName, 0, 160);
if ($originalName === '') {
    $originalName = 'Party music.' . $extension;
}

try {
    $insert = $db->prepare(
        "INSERT INTO party_music_assets
            (asset_id, party_id, uploaded_by, original_name, stored_name, mime_type, file_size, created_at, expires_at)
         VALUES
            (:asset_id, :party_id, :uploaded_by, :original_name, :stored_name, :mime_type, :file_size,
             UTC_TIMESTAMP(), DATE_ADD(UTC_TIMESTAMP(), INTERVAL 7 DAY))"
    );
    $insert->execute([
        ':asset_id' => $assetId,
        ':party_id' => $partyId,
        ':uploaded_by' => $userId,
        ':original_name' => $originalName,
        ':stored_name' => $storedName,
        ':mime_type' => $extension === 'mp4'
            ? 'audio/mp4'
            : ($mimeType === 'application/octet-stream'
            ? match ($extension) {
                'mp3' => 'audio/mpeg',
                'm4a' => 'audio/mp4',
                'aac' => 'audio/aac',
                'wav' => 'audio/wav',
            }
            : $mimeType),
        ':file_size' => $size,
    ]);
} catch (Throwable $error) {
    unlink($destination);
    error_log('Unable to register uploaded Party music: ' . $error->getMessage());
    partyMusicRespond(500, ['success' => false, 'message' => 'Unable to register the uploaded music.']);
}

partyMusicRespond(200, [
    'success' => true,
    'data' => [
        'asset_id' => $assetId,
        'track_name' => $originalName,
        'stream_url' => partyMusicStreamUrl($db, $assetId, $partyId, $userId),
    ],
]);
