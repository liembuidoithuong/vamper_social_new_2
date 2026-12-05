<?php
require_once '../config/cors.php';
require_once '../config/database.php';
require_once __DIR__ . '/../libs/ApiAuth.php';
require_once __DIR__ . '/../libs/PostVisibility.php';

$database = new Database();
$db = $database->getConnection();

$data = json_decode(file_get_contents("php://input"));

if (!is_object($data)) {
    http_response_code(400);
    echo json_encode(["success" => false, "message" => "Invalid like request."]);
    exit;
}

try {
    $userId = authenticateApiUser($db);
    $postId = filter_var($data->post_id ?? null, FILTER_VALIDATE_INT);
    $requestedUserId = filter_var($data->user_id ?? null, FILTER_VALIDATE_INT);
    if (!$postId || !$requestedUserId || $requestedUserId !== $userId) {
        http_response_code(400);
        echo json_encode(["success" => false, "message" => "Like request is invalid."]);
        exit;
    }

    ensurePostVisibilitySchema($db);
    if (!userCanViewPost($db, $postId, $userId)) {
        http_response_code(404);
        echo json_encode(["success" => false, "message" => "Post is unavailable."]);
        exit;
    }

    // Check if already liked
    $stmt_check = $db->prepare("SELECT id FROM post_likes WHERE post_id = :p AND user_id = :u");
    $stmt_check->bindValue(':p', $postId, PDO::PARAM_INT);
    $stmt_check->bindValue(':u', $userId, PDO::PARAM_INT);
    $stmt_check->execute();

    if ($stmt_check->rowCount() > 0) {
        // Unlike
        $stmt_del = $db->prepare("DELETE FROM post_likes WHERE post_id = :p AND user_id = :u");
        $stmt_del->bindValue(':p', $postId, PDO::PARAM_INT);
        $stmt_del->bindValue(':u', $userId, PDO::PARAM_INT);
        $stmt_del->execute();
        $is_liked = false;
        $message = "Unliked";
    } else {
        // Like
        $stmt_ins = $db->prepare("INSERT INTO post_likes (post_id, user_id) VALUES (:p, :u)");
        $stmt_ins->bindValue(':p', $postId, PDO::PARAM_INT);
        $stmt_ins->bindValue(':u', $userId, PDO::PARAM_INT);
        $stmt_ins->execute();
        $is_liked = true;
        $message = "Liked";
    }

    // Get new like count
    $stmt_count = $db->prepare("SELECT COUNT(*) FROM post_likes WHERE post_id = :p");
    $stmt_count->bindValue(':p', $postId, PDO::PARAM_INT);
    $stmt_count->execute();
    $likes_count = $stmt_count->fetchColumn();

    http_response_code(200);
    echo json_encode([
        "success" => true,
        "message" => $message,
        "data" => [
            "is_liked" => $is_liked,
            "likes_count" => (int)$likes_count
        ]
    ]);

} catch (PDOException $e) {
    http_response_code(500);
    echo json_encode(["success" => false, "message" => "Database error: " . $e->getMessage()]);
}
?>
