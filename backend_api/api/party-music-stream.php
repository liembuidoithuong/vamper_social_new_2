<?php
require_once '../config/cors.php';
require_once '../config/database.php';
require_once __DIR__ . '/libs/PartyMusic.php';

$database = new Database();
$db = $database->getConnection();
$assetId = $_GET['asset_id'] ?? '';
$partyId = filter_var($_GET['party_id'] ?? null, FILTER_VALIDATE_INT);
$viewerId = filter_var($_GET['viewer_id'] ?? null, FILTER_VALIDATE_INT);
$expires = filter_var($_GET['expires'] ?? null, FILTER_VALIDATE_INT);
$signature = $_GET['signature'] ?? '';
if (
    !is_string($assetId) || !preg_match('/^[a-f0-9]{32}$/', $assetId)
    || !$partyId || !$viewerId || !$expires
    || $expires < time() || $expires > time() + 604800
    || !is_string($signature) || !preg_match('/^[a-f0-9]{64}$/', $signature)
) {
    http_response_code(404);
    exit;
}

try {
    $expectedSignature = partyMusicSignature(
        $db,
        $assetId,
        $partyId,
        $viewerId,
        $expires
    );
    if (!hash_equals($expectedSignature, $signature)) {
        http_response_code(404);
        exit;
    }

    $membership = $db->prepare(
        'SELECT 1 FROM party_members pm
         INNER JOIN parties p ON p.id = pm.party_id
         WHERE pm.party_id = :party_id AND pm.user_id = :viewer_id
           AND pm.last_seen >= UTC_TIMESTAMP() - INTERVAL 30 SECOND
           AND p.is_live = 1 LIMIT 1'
    );
    $membership->execute([':party_id' => $partyId, ':viewer_id' => $viewerId]);
    if (!$membership->fetchColumn()) {
        http_response_code(404);
        exit;
    }

    $asset = partyMusicAsset($db, $assetId, $partyId);
    if (!$asset) {
        http_response_code(404);
        exit;
    }

    $storedName = (string)$asset['stored_name'];
    if (!preg_match('/^[a-f0-9]{32}\.(mp3|mp4|m4a|aac|wav)$/', $storedName)) {
        http_response_code(404);
        exit;
    }
    $storageRoot = realpath(partyMusicStorageDirectory());
    $filePath = $storageRoot === false
        ? false
        : realpath($storageRoot . DIRECTORY_SEPARATOR . $storedName);
    if (
        $storageRoot === false || $filePath === false
        || !str_starts_with($filePath, $storageRoot . DIRECTORY_SEPARATOR)
        || !is_file($filePath) || !is_readable($filePath)
    ) {
        http_response_code(404);
        exit;
    }

    $fileSize = filesize($filePath);
    if ($fileSize === false || $fileSize < 1) {
        http_response_code(404);
        exit;
    }
    $start = 0;
    $end = $fileSize - 1;
    $range = $_SERVER['HTTP_RANGE'] ?? null;
    if (is_string($range)) {
        if (!preg_match('/^bytes=(\d*)-(\d*)$/', $range, $matches)) {
            http_response_code(416);
            header('Content-Range: bytes */' . $fileSize);
            exit;
        }
        if ($matches[1] === '' && $matches[2] === '') {
            http_response_code(416);
            header('Content-Range: bytes */' . $fileSize);
            exit;
        }
        if ($matches[1] === '') {
            $suffixLength = (int)$matches[2];
            $start = max(0, $fileSize - $suffixLength);
        } else {
            $start = (int)$matches[1];
            $end = $matches[2] === '' ? $end : min($end, (int)$matches[2]);
        }
        if ($start >= $fileSize || $start > $end) {
            http_response_code(416);
            header('Content-Range: bytes */' . $fileSize);
            exit;
        }
    }

    $length = $end - $start + 1;
    while (ob_get_level() > 0) {
        ob_end_clean();
    }
    ini_set('zlib.output_compression', '0');
    header_remove('Content-Type');
    header('Content-Type: ' . $asset['mime_type']);
    header('Accept-Ranges: bytes');
    header('Content-Length: ' . $length);
    header('Content-Disposition: inline; filename="party-music.' . pathinfo($storedName, PATHINFO_EXTENSION) . '"');
    header('Cache-Control: private, max-age=60, no-transform');
    header('X-Accel-Buffering: no');
    header('X-Content-Type-Options: nosniff');
    header('Access-Control-Expose-Headers: Content-Length, Content-Range, Accept-Ranges');
    if (is_string($range)) {
        http_response_code(206);
        header("Content-Range: bytes $start-$end/$fileSize");
    }
    if ($_SERVER['REQUEST_METHOD'] === 'HEAD') {
        exit;
    }

    $handle = fopen($filePath, 'rb');
    if ($handle === false || fseek($handle, $start) !== 0) {
        if (is_resource($handle)) {
            fclose($handle);
        }
        http_response_code(500);
        exit;
    }
    $remaining = $length;
    while ($remaining > 0 && !feof($handle)) {
        $chunk = fread($handle, min(65536, $remaining));
        if ($chunk === false || $chunk === '') {
            break;
        }
        echo $chunk;
        $remaining -= strlen($chunk);
    }
    fclose($handle);
} catch (PDOException | RuntimeException $error) {
    error_log('Unable to stream Party music: ' . $error->getMessage());
    http_response_code(500);
}
