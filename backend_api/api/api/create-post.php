<?php
require_once '../config/cors.php';
require_once '../config/database.php';
require_once __DIR__ . '/../libs/ApiAuth.php';
require_once __DIR__ . '/../libs/AiModeration.php';
require_once __DIR__ . '/../libs/ContentFilters.php';
require_once __DIR__ . '/../libs/PostVisibility.php';

$database = new Database();
$db = $database->getConnection();

// 1. Validate Input
$user_id = $_POST['user_id'] ?? null;
$contentInput = $_POST['content'] ?? '';

if (
    !is_string($user_id)
    || filter_var($user_id, FILTER_VALIDATE_INT) === false
    || !is_string($contentInput)
) {
    http_response_code(400);
    echo json_encode(["success" => false, "message" => "Post data is invalid."]);
    exit;
}
$content = trim($contentInput);
$visibilityInput = $_POST['visibility'] ?? 'public';

try {
    $visibility = validatePostVisibility($visibilityInput);
    $authenticatedUserId = authenticateApiUser($db);
    ensurePostVisibilitySchema($db);
    if ($authenticatedUserId !== (int)$user_id) {
        http_response_code(403);
        echo json_encode(["success" => false, "message" => "You can only create posts for your own account."]);
        exit;
    }
    assertContentAllowed($db, $authenticatedUserId, $content, true);
    $validatedImages = isset($_FILES['images']) ? validateUploadedPostImages($_FILES['images']) : [];
    assertPostImagesPassLocalVision(
        $db,
        array_column($validatedImages, 'tmp_name')
    );
    $moderationEnabled = aiModerationSettings($db)['enabled'];
    $db->beginTransaction();
    $storedImagePaths = [];

    // 2. Create Post
    $query = "INSERT INTO posts (user_id, content, status, visibility)
              VALUES (:user_id, :content, :status, :visibility)";
    $stmt = $db->prepare($query);
    $stmt->execute([
        ':user_id' => (int)$user_id,
        ':content' => $content,
        ':status' => $moderationEnabled ? 0 : 1,
        ':visibility' => $visibility,
    ]);

    $post_id = $db->lastInsertId();

    // 3. Handle Multiple Image Uploads
    $uploaded_images = [];
    if ($validatedImages !== []) {
        $alignments = isset($_POST['alignments']) ? json_decode($_POST['alignments'], true) : [];
        $upload_dir = dirname(__DIR__, 2) . '/uploads/posts/';
        if (!is_dir($upload_dir) && !mkdir($upload_dir, 0755, true) && !is_dir($upload_dir)) {
            throw new RuntimeException('Post image storage is unavailable.');
        }

        foreach ($validatedImages as $i => $image) {
            $filename = 'post_' . $user_id . '_' . bin2hex(random_bytes(16)) . '_' . $i . '.' . $image['extension'];
            $target_path = $upload_dir . $filename;

            if (move_uploaded_file($image['tmp_name'], $target_path)) {
                $storedImagePaths[] = $target_path;
                $relative_url = 'uploads/posts/' . $filename;

                // Get alignment and scale for this specific index
                $ax = isset($alignments[$i]['x']) ? $alignments[$i]['x'] : 0.0;
                $ay = isset($alignments[$i]['y']) ? $alignments[$i]['y'] : 0.0;
                $sc = isset($alignments[$i]['scale']) ? $alignments[$i]['scale'] : 1.0;

                // Insert into post_photos table
                $stmt_photo = $db->prepare("INSERT INTO post_photos (post_id, photo_url, alignment_x, alignment_y, scale) VALUES (:p, :u, :ax, :ay, :sc)");
                $stmt_photo->execute([
                    ':p' => $post_id,
                    ':u' => $relative_url,
                    ':ax' => $ax,
                    ':ay' => $ay,
                    ':sc' => $sc
                ]);

                $uploaded_images[] = [
                    "url" => $relative_url,
                    "alignment_x" => $ax,
                    "alignment_y" => $ay,
                    "scale" => $sc
                ];
            } else {
                throw new RuntimeException('Unable to store an uploaded post image.');
            }
        }
    }

    // 4. Extract and Save Hashtags
    preg_match_all('/#(\w+)/u', $content, $matches);
    $hashtags = array_unique($matches[1]);

    foreach ($hashtags as $tag_name) {
        $tag_name = mb_strtolower($tag_name);
        $stmt_tag = $db->prepare("INSERT INTO hashtags (name, usage_count)
                                 VALUES (:name, 1)
                                 ON DUPLICATE KEY UPDATE usage_count = usage_count + 1");
        $stmt_tag->bindParam(':name', $tag_name);
        $stmt_tag->execute();

        $stmt_get_tag = $db->prepare("SELECT id FROM hashtags WHERE name = :name");
        $stmt_get_tag->bindParam(':name', $tag_name);
        $stmt_get_tag->execute();
        $hashtag_id = $stmt_get_tag->fetchColumn();

        $stmt_link = $db->prepare("INSERT IGNORE INTO post_hashtags (post_id, hashtag_id) VALUES (:p, :h)");
        $stmt_link->bindParam(':p', $post_id);
        $stmt_link->bindParam(':h', $hashtag_id);
        $stmt_link->execute();
    }

    if ($moderationEnabled) {
        enqueueAiModeration($db, 'post', (int)$post_id, 1);
    }
    $db->commit();

    http_response_code(201);
    echo json_encode([
        "success" => true,
        "message" => $moderationEnabled
            ? "Post submitted and is waiting for automated moderation."
            : "Moment shared successfully!",
        "data" => [
            "post_id" => $post_id,
            "images" => $uploaded_images,
            "hashtags" => $hashtags,
            "visibility" => $visibility
        ]
    ]);

} catch (Throwable $e) {
    if ($db->inTransaction()) $db->rollBack();
    foreach ($storedImagePaths ?? [] as $storedImagePath) {
        if (is_file($storedImagePath)) {
            unlink($storedImagePath);
        }
    }
    if ($e instanceof ContentPolicyViolationException) {
        http_response_code(422);
        echo json_encode(["success" => false, "message" => $e->getMessage()]);
    } elseif ($e instanceof ContentFilterServiceUnavailableException) {
        http_response_code(503);
        echo json_encode(["success" => false, "message" => $e->getMessage()]);
    } elseif ($e instanceof InvalidArgumentException) {
        http_response_code(400);
        echo json_encode(["success" => false, "message" => $e->getMessage()]);
    } else {
        error_log('Post creation failed: ' . $e->getMessage());
        http_response_code(500);
        echo json_encode(["success" => false, "message" => "Unable to create post."]);
    }
}
?>
