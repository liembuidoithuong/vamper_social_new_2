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
    echo json_encode(["success" => false, "message" => "Incomplete data."]);
    exit;
}

try {
    $authenticatedUserId = authenticateApiUser($db);
    $requestedUserId = filter_var($data->user_id ?? null, FILTER_VALIDATE_INT);
    $c = filter_var($data->comment_id ?? null, FILTER_VALIDATE_INT);
    $type = $data->type ?? null;
    if (
        !$requestedUserId || $requestedUserId !== $authenticatedUserId
        || !$c || !is_string($type) || !in_array($type, ['like', 'dislike'], true)
    ) {
        http_response_code(400);
        echo json_encode(["success" => false, "message" => "Comment interaction is invalid."]);
        exit;
    }

    ensurePostVisibilitySchema($db);
    $comment = $db->prepare('SELECT post_id FROM post_comments WHERE id = :comment_id LIMIT 1');
    $comment->execute([':comment_id' => $c]);
    $postId = $comment->fetchColumn();
    if ($postId === false || !userCanViewPost($db, (int)$postId, $authenticatedUserId)) {
        http_response_code(404);
        echo json_encode(["success" => false, "message" => "Comment is unavailable."]);
        exit;
    }

    // 1. Check current interaction
    $stmt_check = $db->prepare("SELECT interaction_type FROM comment_interactions WHERE comment_id = :c AND user_id = :u");
    $stmt_check->bindParam(':c', $c);
    $stmt_check->bindValue(':u', $authenticatedUserId, PDO::PARAM_INT);
    $stmt_check->execute();
    $existing = $stmt_check->fetch(PDO::FETCH_ASSOC);

    if ($existing) {
        if ($existing['interaction_type'] == $type) {
            // Remove if same type
            $stmt_del = $db->prepare("DELETE FROM comment_interactions WHERE comment_id = :c AND user_id = :u");
            $stmt_del->execute([':c' => $c, ':u' => $authenticatedUserId]);
            $current_type = null;
        } else {
            // Switch type
            $stmt_upd = $db->prepare("UPDATE comment_interactions SET interaction_type = :t WHERE comment_id = :c AND user_id = :u");
            $stmt_upd->execute([':t' => $type, ':c' => $c, ':u' => $authenticatedUserId]);
            $current_type = $type;
        }
    } else {
        // New interaction
        $stmt_ins = $db->prepare("INSERT INTO comment_interactions (comment_id, user_id, interaction_type) VALUES (:c, :u, :t)");
        $stmt_ins->execute([':c' => $c, ':u' => $authenticatedUserId, ':t' => $type]);
        $current_type = $type;
    }

    // 2. Fetch new counts
    $stmt_counts = $db->prepare("SELECT
        SUM(CASE WHEN interaction_type = 'like' THEN 1 ELSE 0 END) as likes,
        SUM(CASE WHEN interaction_type = 'dislike' THEN 1 ELSE 0 END) as dislikes
        FROM comment_interactions WHERE comment_id = :c");
    $stmt_counts->execute([':c' => $c]);
    $counts = $stmt_counts->fetch(PDO::FETCH_ASSOC);

    echo json_encode([
        "success" => true,
        "data" => [
            "user_interaction" => $current_type,
            "likes_count" => (int)($counts['likes'] ?? 0),
            "dislikes_count" => (int)($counts['dislikes'] ?? 0)
        ]
    ]);

} catch (PDOException $e) {
    http_response_code(500);
    echo json_encode(["success" => false, "message" => "Database error: " . $e->getMessage()]);
}
?>
