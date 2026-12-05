<?php
require_once '../config/cors.php';
require_once '../config/database.php';
require_once __DIR__ . '/../libs/ApiAuth.php';
require_once __DIR__ . '/../libs/AiModeration.php';
require_once __DIR__ . '/../libs/PostVisibility.php';

$database = new Database();
$db = $database->getConnection();

$post_id = filter_var($_GET['post_id'] ?? null, FILTER_VALIDATE_INT);
$viewerId = readBearerToken() !== null ? authenticateApiUser($db) : null;
$user_id = $viewerId;

if (!$post_id || $post_id < 1) {
    http_response_code(400);
    echo json_encode(["success" => false, "message" => "Post ID is required."]);
    exit;
}

try {
    ensureAiModerationSchema($db);
    ensurePostVisibilitySchema($db);
    if (!userCanViewPost($db, (int)$post_id, $viewerId)) {
        http_response_code(404);
        echo json_encode(["success" => false, "message" => "Post is unavailable."]);
        exit;
    }
    // Fetch comments with author info, like/dislike counts, and current user interaction
    $query = "SELECT c.*, u.full_name as author_name, u.profile_photo as author_photo,
              (SELECT COUNT(*) FROM comment_interactions WHERE comment_id = c.id AND interaction_type = 'like') as likes_count,
              (SELECT COUNT(*) FROM comment_interactions WHERE comment_id = c.id AND interaction_type = 'dislike') as dislikes_count,
              (SELECT interaction_type FROM comment_interactions WHERE comment_id = c.id AND user_id = :current_user) as user_interaction,
              p_u.full_name as reply_to_name,
              parent.user_id as reply_to_user_id
              FROM post_comments c
              JOIN users u ON c.user_id = u.id
              LEFT JOIN post_comments parent ON c.parent_id = parent.id
              LEFT JOIN users p_u ON parent.user_id = p_u.id
              LEFT JOIN ai_moderation_jobs comment_moderation
                ON comment_moderation.target_type = 'comment' AND comment_moderation.target_id = c.id
              WHERE c.post_id = :post_id
                AND (
                    comment_moderation.id IS NULL
                    OR comment_moderation.status IN ('approved', 'approved_by_admin')
                )
                AND (
                    c.parent_id IS NULL
                    OR EXISTS (
                        SELECT 1 FROM post_comments visible_parent
                        LEFT JOIN ai_moderation_jobs parent_moderation
                          ON parent_moderation.target_type = 'comment' AND parent_moderation.target_id = visible_parent.id
                        WHERE visible_parent.id = c.parent_id
                          AND visible_parent.post_id = c.post_id
                          AND (
                              parent_moderation.id IS NULL
                              OR parent_moderation.status IN ('approved', 'approved_by_admin')
                          )
                    )
                )
              ORDER BY c.created_at ASC";

    $stmt = $db->prepare($query);
    $stmt->bindValue(':post_id', $post_id, PDO::PARAM_INT);
    $stmt->bindValue(
        ':current_user',
        $user_id,
        $user_id === null ? PDO::PARAM_NULL : PDO::PARAM_INT
    );
    $stmt->execute();

    $comments = $stmt->fetchAll(PDO::FETCH_ASSOC);

    // Ensure numeric types for Flutter
    foreach ($comments as &$c) {
        $c['likes_count'] = (int)$c['likes_count'];
        $c['dislikes_count'] = (int)$c['dislikes_count'];
    }

    echo json_encode([
        "success" => true,
        "data" => $comments
    ]);

} catch (PDOException $e) {
    http_response_code(500);
    echo json_encode(["success" => false, "message" => "Database error: " . $e->getMessage()]);
}
?>
