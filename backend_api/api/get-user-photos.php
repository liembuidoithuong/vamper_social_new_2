<?php
require_once '../config/cors.php';
require_once '../config/database.php';
require_once __DIR__ . '/libs/ApiAuth.php';
require_once __DIR__ . '/libs/ProfilePrivacy.php';

$database = new Database();
$db = $database->getConnection();

// Get user_id from GET or POST
$user_id = isset($_GET['user_id']) ? $_GET['user_id'] : (isset($_POST['user_id']) ? $_POST['user_id'] : null);

if (empty($user_id)) {
    http_response_code(400);
    echo json_encode(["success" => false, "message" => "User ID is required."]);
    exit();
}

$profileUserId = filter_var($user_id, FILTER_VALIDATE_INT);
if ($profileUserId === false) {
    http_response_code(400);
    echo json_encode(["success" => false, "message" => "Invalid user ID."]);
    exit();
}

try {
    $viewerId = readBearerToken() === null ? null : authenticateApiUser($db);
    if (!canViewProfileDetails($db, $profileUserId, $viewerId)) {
        http_response_code(403);
        echo json_encode([
            "success" => false,
            "private_profile" => true,
            "message" => "This profile is private."
        ]);
        exit();
    }

    $query = "SELECT id, photo_url, is_profile, sort_order
              FROM user_photos
              WHERE user_id = :user_id
              ORDER BY sort_order ASC";

    $stmt = $db->prepare($query);
    $stmt->bindParam(":user_id", $user_id);
    $stmt->execute();

    $photos = $stmt->fetchAll(PDO::FETCH_ASSOC);

    http_response_code(200);
    echo json_encode([
        "success" => true,
        "data" => $photos
    ]);

} catch (PDOException $e) {
    http_response_code(500);
    echo json_encode(["success" => false, "message" => "Database error: " . $e->getMessage()]);
}
?>
