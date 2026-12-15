<?php
require_once '../config/cors.php';
require_once '../config/database.php';
require_once __DIR__ . '/libs/ApiAuth.php';
require_once __DIR__ . '/libs/AiModeration.php';
require_once __DIR__ . '/libs/PostVisibility.php';
require_once __DIR__ . '/libs/ProfileExtras.php';

$database = new Database();
$db = $database->getConnection();

$query_str = isset($_GET['q']) ? trim($_GET['q']) : '';
$type = isset($_GET['type']) ? trim($_GET['type']) : 'all'; // 'all', 'users', 'posts'
$current_user_id = readBearerToken() !== null ? authenticateApiUser($db) : null;

if (empty($query_str)) {
    http_response_code(200);
    echo json_encode([
        "success" => true,
        "data" => [
            "users" => [],
            "posts" => []
        ]
    ]);
    exit();
}

try {
    ensurePublicUserIdentitySchema($db);
    ensureAiModerationSchema($db);
    ensurePostVisibilitySchema($db);
    $like_term = "%$query_str%";
    $matching_users = [];
    $matching_posts = [];

    // 1. Search Users (by full_name or email)
    if ($type === 'all' || $type === 'users') {
        $accountIdSearch = preg_match('/^\d{7}$/', $query_str) === 1;
        $userCondition = $accountIdSearch
            ? 'u.public_user_id = :account_id'
            : '(u.full_name LIKE :term OR u.email LIKE :term)';
        $user_sql = "SELECT u.id, u.public_user_id, u.full_name, u.email, u.profile_photo, u.gender, u.location,
                            u.is_verified, frame.image_url AS active_profile_frame_code
                    FROM users u
                    LEFT JOIN shop_items frame
                      ON frame.id = u.active_profile_frame_id AND frame.type = 'profile_frame'
                    LEFT JOIN user_settings us
                      ON us.user_id = u.id AND us.setting_key = 'settings_show_in_search'
                    WHERE {$userCondition}
                    AND u.is_active = 1
                    AND (
                        :current_user_id IS NOT NULL AND u.id = :current_user_id
                        OR COALESCE(JSON_UNQUOTE(JSON_EXTRACT(us.setting_value, '$')), 1) = 1
                    )
                    LIMIT 20";
        $stmt_u = $db->prepare($user_sql);
        if ($accountIdSearch) {
            $stmt_u->bindValue(':account_id', $query_str);
        } else {
            $stmt_u->bindValue(':term', $like_term);
        }
        $stmt_u->bindValue(':current_user_id', $current_user_id, PDO::PARAM_INT);
        $stmt_u->execute();
        $matching_users = $stmt_u->fetchAll(PDO::FETCH_ASSOC);
    }

    // 2. Search Posts (by content or hashtag)
    if ($type === 'all' || $type === 'posts') {
        [$visibilityCondition, $visibilityParams] =
            postVisibilityCondition('p', $current_user_id, 'search_visibility');
        $post_sql = "SELECT p.*, u.full_name, u.profile_photo,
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
                     (SELECT COUNT(*) FROM post_likes WHERE post_id = p.id AND user_id = :curr_user) as is_liked
                     FROM posts p
                     JOIN users u ON p.user_id = u.id
                     LEFT JOIN shop_items frame
                       ON frame.id = u.active_profile_frame_id AND frame.type = 'profile_frame'
                     WHERE {$visibilityCondition}
                     AND p.content LIKE :term
                     ORDER BY p.created_at DESC
                     LIMIT 20";
        $stmt_p = $db->prepare($post_sql);
        $stmt_p->bindValue(':term', $like_term);
        $stmt_p->bindValue(
            ':curr_user',
            $current_user_id,
            $current_user_id === null ? PDO::PARAM_NULL : PDO::PARAM_INT
        );
        foreach ($visibilityParams as $name => $value) {
            $stmt_p->bindValue($name, $value, PDO::PARAM_INT);
        }
        $stmt_p->execute();
        $matching_posts = $stmt_p->fetchAll(PDO::FETCH_ASSOC);

        foreach ($matching_posts as &$post) {
            $post_id = $post['id'];
            $stmt_photos = $db->prepare("SELECT id, photo_url FROM post_photos WHERE post_id = :p ORDER BY id ASC");
            $stmt_photos->execute([':p' => $post_id]);
            $post['images'] = $stmt_photos->fetchAll(PDO::FETCH_ASSOC);
            if ($post['images'] === [] && !empty($post['image_url'])) {
                $post['images'][] = [
                    'id' => 0,
                    'photo_url' => $post['image_url'],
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
            $post['is_liked'] = (int)$post['is_liked'] > 0;
        }
    }

    http_response_code(200);
    echo json_encode([
        "success" => true,
        "data" => [
            "users" => $matching_users,
            "posts" => $matching_posts
        ]
    ]);

} catch (PDOException $e) {
    http_response_code(500);
    echo json_encode(["success" => false, "message" => "Database error: " . $e->getMessage()]);
} catch (Throwable $error) {
    error_log('Global search failed: ' . $error->getMessage());
    http_response_code(500);
    echo json_encode(["success" => false, "message" => "Unable to complete search."]);
}
?>
