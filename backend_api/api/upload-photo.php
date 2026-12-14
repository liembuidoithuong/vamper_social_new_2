<?php
require_once '../config/cors.php';
require_once '../config/database.php';
require_once __DIR__ . '/libs/ApiAuth.php';
require_once __DIR__ . '/libs/UserProfileMedia.php';

$database = new Database();
$db = $database->getConnection();

// Validate user_id from POST
if (empty($_POST['user_id'])) {
    http_response_code(400);
    echo json_encode(["success" => false, "message" => "User ID is required."]);
    exit();
}

$user_id = filter_var($_POST['user_id'], FILTER_VALIDATE_INT);
if ($user_id === false) {
    http_response_code(400);
    echo json_encode(["success" => false, "message" => "Invalid user ID."]);
    exit();
}
$authenticatedUserId = authenticateApiUser($db);
if ($authenticatedUserId !== $user_id) {
    http_response_code(403);
    echo json_encode(["success" => false, "message" => "You can only update your own photos."]);
    exit();
}
ensureUserProfileMediaSchema($db);

$photoType = $_POST['photo_type'] ?? 'profile';
if (!in_array($photoType, ['profile', 'cover'], true)) {
    http_response_code(400);
    echo json_encode(["success" => false, "message" => "Invalid photo type."]);
    exit();
}

// Check if file was uploaded
if (!isset($_FILES['photo']) || $_FILES['photo']['error'] !== UPLOAD_ERR_OK) {
    http_response_code(400);
    echo json_encode(["success" => false, "message" => "No file uploaded or upload error."]);
    exit();
}

$file = $_FILES['photo'];
$allowed_types = [
    'image/jpeg' => 'jpg',
    'image/png' => 'png',
    'image/webp' => 'webp',
];
$max_size = 5 * 1024 * 1024; // 5MB

if (!is_uploaded_file($file['tmp_name'])) {
    http_response_code(400);
    echo json_encode(["success" => false, "message" => "Invalid uploaded file."]);
    exit();
}

$mimeType = (new finfo(FILEINFO_MIME_TYPE))->file($file['tmp_name']);
if (!isset($allowed_types[$mimeType])) {
    http_response_code(400);
    echo json_encode(["success" => false, "message" => "Invalid file type. Only JPG, PNG, and WebP are allowed."]);
    exit();
}

if ($file['size'] > $max_size) {
    http_response_code(400);
    echo json_encode(["success" => false, "message" => "File too large. Max size is 5MB."]);
    exit();
}

$folder = $photoType === 'cover' ? 'profile_covers' : 'profile_photos';
$upload_dir = '../uploads/' . $folder . '/';
if (!is_dir($upload_dir)) {
    if (!mkdir($upload_dir, 0755, true) && !is_dir($upload_dir)) {
        http_response_code(500);
        echo json_encode(["success" => false, "message" => "Unable to prepare image storage."]);
        exit();
    }
}

$column = $photoType === 'cover' ? 'cover_photo' : 'profile_photo';
$extension = $allowed_types[$mimeType];
$filename = $photoType . '_' . $user_id . '_' . bin2hex(random_bytes(8)) . '.' . $extension;
$target_path = $upload_dir . $filename;

if (move_uploaded_file($file['tmp_name'], $target_path)) {
    try {
        $db_path = 'uploads/' . $folder . '/' . $filename;

        $query = "UPDATE users SET `$column` = :photo, updated_at = NOW() WHERE id = :id";
        $stmt = $db->prepare($query);
        $stmt->bindParam(":photo", $db_path);
        $stmt->bindParam(":id", $user_id);

        $stmt->execute();
        $stmt_user = $db->prepare(
            'SELECT id, full_name, email, profile_photo, cover_photo, is_verified
             FROM users WHERE id = :id LIMIT 1'
        );
        $stmt_user->bindParam(":id", $user_id);
        $stmt_user->execute();
        $user = $stmt_user->fetch(PDO::FETCH_ASSOC);
        if (!$user) {
            throw new RuntimeException("Unable to load the updated user.");
        }

        http_response_code(200);
        echo json_encode([
            "success" => true,
            "message" => $photoType === 'cover' ? "Cover photo uploaded successfully." : "Photo uploaded successfully!",
            "data" => [
                "user" => $user,
                "photo_url" => $db_path,
                "photo_type" => $photoType,
            ]
        ]);
    } catch (Exception $e) {
        if (is_file($target_path)) {
            unlink($target_path);
        }
        http_response_code(500);
        echo json_encode(["success" => false, "message" => "Server error: " . $e->getMessage()]);
    }
} else {
    http_response_code(500);
    echo json_encode(["success" => false, "message" => "Failed to move uploaded file."]);
}
?>
