<?php
require_once '../config/cors.php';
require_once '../config/database.php';
require_once __DIR__ . '/../libs/ApiAuth.php';
require_once __DIR__ . '/../libs/AiModeration.php';
require_once __DIR__ . '/../libs/ContentFilters.php';
require_once __DIR__ . '/../libs/PostVisibility.php';

$database = new Database();
$db = $database->getConnection();
$data = json_decode(file_get_contents('php://input'));

if (!is_object($data)) {
    http_response_code(400);
    echo json_encode(['success' => false, 'message' => 'Invalid comment data.']);
    exit;
}

try {
    $userId = authenticateApiUser($db);
    ensurePostVisibilitySchema($db);
    $moderationEnabled = aiModerationSettings($db)['enabled'];
    $requestedUserId = filter_var($data->user_id ?? null, FILTER_VALIDATE_INT);
    $postId = filter_var($data->post_id ?? null, FILTER_VALIDATE_INT);
    $comment = is_string($data->comment ?? null) ? trim($data->comment) : '';
    $parentId = null;
    if (isset($data->parent_id)) {
        $parentId = filter_var($data->parent_id, FILTER_VALIDATE_INT);
    }

    if (
        !$requestedUserId
        || $requestedUserId !== $userId
        || !$postId
        || $comment === ''
        || mb_strlen($comment) > 2000
        || (isset($data->parent_id) && !$parentId)
    ) {
        http_response_code(400);
        echo json_encode(['success' => false, 'message' => 'Comment data is invalid.']);
        exit;
    }
    assertContentAllowed($db, $userId, $comment);
    if (!userCanViewPost($db, $postId, $userId)) {
        http_response_code(404);
        echo json_encode(['success' => false, 'message' => 'Post is unavailable for comments.']);
        exit;
    }

    $post = $db->prepare('SELECT id FROM posts WHERE id = :id AND status = 1 LIMIT 1');
    $post->execute([':id' => $postId]);
    if (!$post->fetchColumn()) {
        http_response_code(404);
        echo json_encode(['success' => false, 'message' => 'Post is unavailable for comments.']);
        exit;
    }

    if ($parentId !== null) {
        $parent = $db->prepare(
            "SELECT c.id
             FROM post_comments c
             LEFT JOIN ai_moderation_jobs moderation
               ON moderation.target_type = 'comment' AND moderation.target_id = c.id
             WHERE c.id = :parent_id AND c.post_id = :post_id
               AND (moderation.id IS NULL OR moderation.status IN ('approved', 'approved_by_admin'))
             LIMIT 1"
        );
        $parent->execute([':parent_id' => $parentId, ':post_id' => $postId]);
        if (!$parent->fetchColumn()) {
            http_response_code(400);
            echo json_encode(['success' => false, 'message' => 'Reply target is unavailable.']);
            exit;
        }
    }

    $db->beginTransaction();
    $insert = $db->prepare(
        'INSERT INTO post_comments (post_id, user_id, parent_id, comment)
         VALUES (:post_id, :user_id, :parent_id, :comment)'
    );
    $insert->execute([
        ':post_id' => $postId,
        ':user_id' => $userId,
        ':parent_id' => $parentId,
        ':comment' => $comment,
    ]);
    $commentId = (int)$db->lastInsertId();

    $moderationPending = false;
    if ($moderationEnabled) {
        enqueueAiModeration($db, 'comment', $commentId);
        $job = $db->prepare(
            "SELECT 1 FROM ai_moderation_jobs
             WHERE target_type = 'comment' AND target_id = :target_id
             LIMIT 1"
        );
        $job->execute([':target_id' => $commentId]);
        $moderationPending = (bool)$job->fetchColumn();
    }
    $db->commit();

    if ($moderationPending) {
        http_response_code(202);
        echo json_encode([
            'success' => true,
            'message' => 'Comment submitted for moderation.',
            'data' => ['id' => $commentId, 'moderation_pending' => true],
        ]);
        exit;
    }

    $newComment = $db->prepare(
        'SELECT c.*, u.full_name AS author_name, u.profile_photo AS author_photo
         FROM post_comments c
         JOIN users u ON u.id = c.user_id
         WHERE c.id = :id'
    );
    $newComment->execute([':id' => $commentId]);
    http_response_code(201);
    echo json_encode([
        'success' => true,
        'message' => 'Comment added.',
        'data' => $newComment->fetch(PDO::FETCH_ASSOC),
    ]);
} catch (ContentPolicyViolationException $error) {
    if ($db->inTransaction()) {
        $db->rollBack();
    }
    http_response_code(422);
    echo json_encode(['success' => false, 'message' => $error->getMessage()]);
} catch (DomainException $error) {
    if ($db->inTransaction()) {
        $db->rollBack();
    }
    http_response_code(403);
    echo json_encode(['success' => false, 'message' => $error->getMessage()]);
} catch (Throwable $error) {
    if ($db->inTransaction()) {
        $db->rollBack();
    }
    error_log('Comment creation failed: ' . $error->getMessage());
    http_response_code(500);
    echo json_encode(['success' => false, 'message' => 'Unable to add comment.']);
}
?>
