<?php
require_once '../config/cors.php';
require_once '../config/database.php';
require_once __DIR__ . '/libs/ApiAuth.php';
require_once __DIR__ . '/libs/PostVisibility.php';

$database = new Database();
$db = $database->getConnection();

$postId = filter_var($_GET['post_id'] ?? null, FILTER_VALIDATE_INT);
$photoId = filter_var($_GET['photo_id'] ?? null, FILTER_VALIDATE_INT);
$viewerId = filter_var($_GET['viewer_id'] ?? null, FILTER_VALIDATE_INT);
$expires = filter_var($_GET['expires'] ?? null, FILTER_VALIDATE_INT);
$signature = $_GET['signature'] ?? '';

if (
    !$postId || $photoId === false || $photoId === null || $photoId < 0
    || $viewerId === false || $viewerId === null || $viewerId < 0
    || !$expires || !is_string($signature) || !preg_match('/^[a-f0-9]{64}$/', $signature)
    || $expires < time() || $expires > time() + 3600
) {
    http_response_code(404);
    exit;
}

try {
    $expectedSignature = postImageSignature($db, $postId, $photoId, $viewerId, $expires);
    if (!hash_equals($expectedSignature, $signature)) {
        http_response_code(404);
        exit;
    }

    $authenticatedViewerId = null;
    if ($viewerId > 0) {
        $authenticatedViewerId = authenticateApiUser($db);
        if ($authenticatedViewerId !== $viewerId) {
            http_response_code(404);
            exit;
        }
    }

    if (!userCanViewPost($db, $postId, $authenticatedViewerId)) {
        http_response_code(404);
        exit;
    }

    $photo = $photoId === 0
        ? $db->prepare('SELECT image_url FROM posts WHERE id = :post_id LIMIT 1')
        : $db->prepare(
            'SELECT photo_url FROM post_photos WHERE id = :photo_id AND post_id = :post_id LIMIT 1'
        );
    $photo->execute(
        $photoId === 0
            ? [':post_id' => $postId]
            : [':photo_id' => $photoId, ':post_id' => $postId]
    );
    $relativePath = $photo->fetchColumn();
    $storageRoot = realpath(dirname(__DIR__) . '/uploads/posts');
    $imagePath = is_string($relativePath)
        ? realpath(dirname(__DIR__) . '/' . $relativePath)
        : false;
    if (
        $storageRoot === false || $imagePath === false
        || !str_starts_with($imagePath, $storageRoot . DIRECTORY_SEPARATOR)
        || !is_file($imagePath) || !is_readable($imagePath)
    ) {
        http_response_code(404);
        exit;
    }

    $fileInfo = new finfo(FILEINFO_MIME_TYPE);
    $mimeType = $fileInfo->file($imagePath);
    if (!is_string($mimeType) || !str_starts_with($mimeType, 'image/')) {
        http_response_code(404);
        exit;
    }

    header_remove('Content-Type');
    header('Content-Type: ' . $mimeType);
    header('Cache-Control: private, max-age=60');
    header('X-Content-Type-Options: nosniff');
    readfile($imagePath);
} catch (PDOException | RuntimeException $error) {
    error_log('Unable to serve protected post image: ' . $error->getMessage());
    http_response_code(500);
    header('Content-Type: application/json; charset=UTF-8');
    echo json_encode(['success' => false, 'message' => 'Unable to serve image.']);
}
