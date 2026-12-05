<?php
require_once '../config/cors.php';
require_once '../config/database.php';
require_once __DIR__ . '/libs/ApiAuth.php';
require_once __DIR__ . '/libs/AiModeration.php';
require_once __DIR__ . '/libs/PostVisibility.php';

$database = new Database();
$db = $database->getConnection();

$current_user_id = readBearerToken() !== null ? authenticateApiUser($db) : null;
$target_user_id = isset($_GET['target_user_id']) ? $_GET['target_user_id'] : null;
$page = isset($_GET['page']) ? max(1, intval($_GET['page'])) : 1;
$limit = isset($_GET['limit']) ? max(1, intval($_GET['limit'])) : 10;
$offset = ($page - 1) * $limit;

try {
    ensureAiModerationSchema($db);
    ensurePostVisibilitySchema($db);
    [$visibilityCondition, $visibilityParams] =
        postVisibilityCondition('p', $current_user_id, 'feed_visibility');
    $where_clauses = [$visibilityCondition];
    $params = array_merge([':current_user' => $current_user_id], $visibilityParams);

    if ($target_user_id) {
        $where_clauses[] = "p.user_id = :target_user";
        $params[':target_user'] = $target_user_id;
    }

    $where_sql = implode(" AND ", $where_clauses);

    $query = "SELECT p.*, u.full_name, u.profile_photo,
              frame.image_url AS active_profile_frame_code,
              (SELECT COUNT(*) FROM post_likes WHERE post_id = p.id) as likes_count,
              (SELECT COUNT(*)
               FROM post_comments visible_comment
               LEFT JOIN ai_moderation_jobs comment_moderation
                 ON comment_moderation.target_type = 'comment'
                AND comment_moderation.target_id = visible_comment.id
               WHERE visible_comment.post_id = p.id
                 AND (
                     comment_moderation.id IS NULL
                     OR comment_moderation.status IN ('approved', 'approved_by_admin')
                 )
                 AND (
                     visible_comment.parent_id IS NULL
                     OR EXISTS (
                         SELECT 1 FROM post_comments visible_parent
                         LEFT JOIN ai_moderation_jobs parent_moderation
                           ON parent_moderation.target_type = 'comment'
                          AND parent_moderation.target_id = visible_parent.id
                         WHERE visible_parent.id = visible_comment.parent_id
                           AND visible_parent.post_id = visible_comment.post_id
                           AND (
                               parent_moderation.id IS NULL
                               OR parent_moderation.status IN ('approved', 'approved_by_admin')
                           )
                     )
                 )) as comments_count,
              (SELECT COUNT(*) FROM post_likes WHERE post_id = p.id AND user_id = :current_user) as is_liked
              FROM posts p
              JOIN users u ON p.user_id = u.id
              LEFT JOIN shop_items frame
                ON frame.id = u.active_profile_frame_id AND frame.type = 'profile_frame'
              WHERE $where_sql
              ORDER BY p.created_at DESC
              LIMIT :limit OFFSET :offset";

    $stmt = $db->prepare($query);
    foreach ($params as $key => $val) {
        $type = $val === null
            ? PDO::PARAM_NULL
            : (is_int($val) ? PDO::PARAM_INT : PDO::PARAM_STR);
        $stmt->bindValue($key, $val, $type);
    }
    $stmt->bindValue(':limit', $limit, PDO::PARAM_INT);
    $stmt->bindValue(':offset', $offset, PDO::PARAM_INT);
    $stmt->execute();
    $posts = $stmt->fetchAll(PDO::FETCH_ASSOC);

    foreach ($posts as &$post) {
        $post_id = $post['id'];

        // 1. Fetch All Photos for this post with alignments and scale
        $stmt_photos = $db->prepare("SELECT id, photo_url, alignment_x, alignment_y, scale FROM post_photos WHERE post_id = :post_id ORDER BY id ASC");
        $stmt_photos->bindParam(':post_id', $post_id);
        $stmt_photos->execute();
        $post['images'] = $stmt_photos->fetchAll(PDO::FETCH_ASSOC);
        if ($post['images'] === [] && !empty($post['image_url'])) {
            $post['images'][] = [
                'id' => 0,
                'photo_url' => $post['image_url'],
                'alignment_x' => 0,
                'alignment_y' => 0,
                'scale' => 1,
            ];
        }
        foreach ($post['images'] as &$photo) {
            $photo['protected_url'] = protectedPostImageUrl(
                $db,
                (int)$post_id,
                (int)$photo['id'],
                $current_user_id
            );
        }
        unset($photo);

        // 2. Fetch Hashtags
        $stmt_tags = $db->prepare("SELECT h.name FROM hashtags h
                                  JOIN post_hashtags ph ON h.id = ph.hashtag_id
                                  WHERE ph.post_id = :post_id");
        $stmt_tags->bindParam(':post_id', $post_id);
        $stmt_tags->execute();
        $post['hashtags'] = $stmt_tags->fetchAll(PDO::FETCH_COLUMN);

        $post['is_liked'] = (int)$post['is_liked'] > 0;
    }

    http_response_code(200);
    echo json_encode([
        "success" => true,
        "data" => $posts
    ]);

} catch (PDOException $e) {
    http_response_code(500);
    echo json_encode(["success" => false, "message" => "Database error: " . $e->getMessage()]);
}
?>
