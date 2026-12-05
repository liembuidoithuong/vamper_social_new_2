<?php

function updateUserPost(PDO $db, int $authenticatedUserId, string $storageRoot): array
{
    $requestedUserId = filter_var($_POST['user_id'] ?? null, FILTER_VALIDATE_INT);
    $postId = filter_var($_POST['post_id'] ?? null, FILTER_VALIDATE_INT);
    if (!$requestedUserId || $requestedUserId !== $authenticatedUserId || !$postId || $postId < 1) {
        throw new DomainException('The requested post is unavailable.');
    }

    $content = null;
    if (array_key_exists('content', $_POST)) {
        if (!is_string($_POST['content'])) {
            throw new InvalidArgumentException('Post content is invalid.');
        }
        $content = trim($_POST['content']);
    }

    $requestedStatus = null;
    if (array_key_exists('status', $_POST)) {
        $requestedStatus = filter_var($_POST['status'], FILTER_VALIDATE_INT);
        if (!in_array($requestedStatus, [0, 1], true)) {
            throw new InvalidArgumentException('Post status is invalid.');
        }
    }

    $requestedVisibility = null;
    if (array_key_exists('visibility', $_POST)) {
        $requestedVisibility = validatePostVisibility($_POST['visibility']);
    }

    $decodeArray = static function (string $field, bool $mustBeList = false): array {
        if (!isset($_POST[$field])) {
            return [];
        }
        if (!is_string($_POST[$field])) {
            throw new InvalidArgumentException("Invalid {$field} data.");
        }
        try {
            $value = json_decode($_POST[$field], true, 512, JSON_THROW_ON_ERROR);
        } catch (JsonException) {
            throw new InvalidArgumentException("Invalid {$field} data.");
        }
        if (!is_array($value) || ($mustBeList && !array_is_list($value))) {
            throw new InvalidArgumentException("Invalid {$field} data.");
        }
        return $value;
    };

    $deletePhotos = $decodeArray('delete_photos', true);
    $newAlignments = $decodeArray('new_alignments');
    $updateAlignments = $decodeArray('update_alignments');
    foreach ($deletePhotos as $photoUrl) {
        if (!is_string($photoUrl) || !str_starts_with($photoUrl, 'uploads/posts/')
            || str_contains($photoUrl, '..') || str_contains($photoUrl, '\\')) {
            throw new InvalidArgumentException('A photo path is invalid.');
        }
    }

    $uploads = [];
    if (isset($_FILES['images'])) {
        $files = $_FILES['images'];
        foreach (validateUploadedPostImages($files) as $index => $upload) {
            $uploads[] = [
                'tmp_name' => $upload['tmp_name'],
                'extension' => $upload['extension'],
                'alignment' => $newAlignments[$index] ?? [],
            ];
        }
    }

    $aiSettings = aiModerationSettings($db);
    ensurePostVisibilitySchema($db);
    ensureContentFilterSchema($db);
    $contentChanged = $content !== null
        || $deletePhotos !== []
        || $uploads !== []
        || $updateAlignments !== [];
    $newFilePaths = [];
    $deletedFilePaths = [];
    $db->beginTransaction();
    try {
        $postQuery = $db->prepare(
            'SELECT id, content, status, visibility
             FROM posts WHERE id = :post_id AND user_id = :user_id LIMIT 1 FOR UPDATE'
        );
        $postQuery->execute([':post_id' => $postId, ':user_id' => $authenticatedUserId]);
        $post = $postQuery->fetch(PDO::FETCH_ASSOC);
        if (!$post) {
            throw new DomainException('The requested post is unavailable.');
        }
        if ($contentChanged || $requestedStatus === 1) {
            assertContentAllowed($db, $authenticatedUserId, $content ?? (string)$post['content'], true);
        }
        if ($contentChanged || $requestedStatus === 1) {
            $imagesToCheck = array_column($uploads, 'tmp_name');
            $deletedPhotoLookup = array_fill_keys($deletePhotos, true);
            $photos = $db->prepare('SELECT photo_url FROM post_photos WHERE post_id = :post_id');
            $photos->execute([':post_id' => $postId]);
            $uploadsDirectoryPath = realpath($storageRoot . '/uploads/posts');
            foreach ($photos->fetchAll(PDO::FETCH_COLUMN) as $photoUrl) {
                if (!is_string($photoUrl) || isset($deletedPhotoLookup[$photoUrl])) {
                    continue;
                }
                $photoPath = realpath($storageRoot . '/' . $photoUrl);
                if (
                    $uploadsDirectoryPath === false
                    || $photoPath === false
                    || !str_starts_with($photoPath, $uploadsDirectoryPath . DIRECTORY_SEPARATOR)
                ) {
                    throw new ContentFilterServiceUnavailableException(
                        'An existing post image is unavailable for local moderation.'
                    );
                }
                $imagesToCheck[] = $photoPath;
            }
            assertPostImagesPassLocalVision($db, $imagesToCheck);
        }

        $moderationStatusQuery = $db->prepare(
            "SELECT status FROM ai_moderation_jobs
             WHERE target_type = 'post' AND target_id = :post_id LIMIT 1"
        );
        $moderationStatusQuery->execute([':post_id' => $postId]);
        $moderationStatus = $moderationStatusQuery->fetchColumn();
        if (
            $aiSettings['enabled'] && $requestedStatus === 1 && !$contentChanged
            && (int)$post['status'] !== 1
            && !in_array($moderationStatus, ['approved', 'approved_by_admin'], true)
        ) {
            throw new DomainException('This post must pass moderation before it can be published.');
        }

        $fields = [];
        $params = [':post_id' => $postId];
        if ($content !== null) {
            $fields[] = 'content = :content';
            $params[':content'] = $content;
        }
        if ($requestedVisibility !== null && $requestedVisibility !== $post['visibility']) {
            $fields[] = 'visibility = :visibility';
            $params[':visibility'] = $requestedVisibility;
        }
        if ($aiSettings['enabled'] && $contentChanged) {
            $fields[] = 'status = 0';
        } elseif ($requestedStatus !== null) {
            $fields[] = 'status = :status';
            $params[':status'] = $requestedStatus;
        }
        if ($fields !== []) {
            $fields[] = 'updated_at = NOW()';
            $db->prepare('UPDATE posts SET ' . implode(', ', $fields) . ' WHERE id = :post_id')
                ->execute($params);
        }

        foreach ($updateAlignments as $photoUrl => $alignment) {
            if (!is_string($photoUrl) || !is_array($alignment)) {
                throw new InvalidArgumentException('Photo alignment data is invalid.');
            }
            $stmt = $db->prepare(
                'UPDATE post_photos
                 SET alignment_x = :x, alignment_y = :y, scale = :scale
                 WHERE post_id = :post_id AND photo_url = :photo_url'
            );
            $stmt->execute([
                ':x' => is_numeric($alignment['x'] ?? null) ? (float)$alignment['x'] : 0.0,
                ':y' => is_numeric($alignment['y'] ?? null) ? (float)$alignment['y'] : 0.0,
                ':scale' => is_numeric($alignment['scale'] ?? null) ? (float)$alignment['scale'] : 1.0,
                ':post_id' => $postId,
                ':photo_url' => $photoUrl,
            ]);
        }

        $uploadsDirectory = $storageRoot . '/uploads/posts';
        if ($uploads !== [] && !is_dir($uploadsDirectory)
            && !mkdir($uploadsDirectory, 0755, true) && !is_dir($uploadsDirectory)) {
            throw new RuntimeException('Post image storage is unavailable.');
        }
        foreach ($uploads as $index => $upload) {
            $filename = 'post_' . $authenticatedUserId . '_' . bin2hex(random_bytes(16))
                . '_upd_' . $index . '.' . $upload['extension'];
            $targetPath = $uploadsDirectory . '/' . $filename;
            if (!move_uploaded_file($upload['tmp_name'], $targetPath)) {
                throw new RuntimeException('Unable to store an uploaded post image.');
            }
            $newFilePaths[] = $targetPath;
            $relativeUrl = 'uploads/posts/' . $filename;
            $alignment = is_array($upload['alignment']) ? $upload['alignment'] : [];
            $db->prepare(
                'INSERT INTO post_photos (post_id, photo_url, alignment_x, alignment_y, scale)
                 VALUES (:post_id, :photo_url, :x, :y, :scale)'
            )->execute([
                ':post_id' => $postId,
                ':photo_url' => $relativeUrl,
                ':x' => is_numeric($alignment['x'] ?? null) ? (float)$alignment['x'] : 0.0,
                ':y' => is_numeric($alignment['y'] ?? null) ? (float)$alignment['y'] : 0.0,
                ':scale' => is_numeric($alignment['scale'] ?? null) ? (float)$alignment['scale'] : 1.0,
            ]);
        }

        $uploadsRoot = realpath($uploadsDirectory);
        foreach (array_unique($deletePhotos) as $photoUrl) {
            $photoQuery = $db->prepare(
                'SELECT photo_url FROM post_photos
                 WHERE post_id = :post_id AND photo_url = :photo_url LIMIT 1 FOR UPDATE'
            );
            $photoQuery->execute([':post_id' => $postId, ':photo_url' => $photoUrl]);
            $storedPhotoUrl = $photoQuery->fetchColumn();
            if ($storedPhotoUrl === false) {
                throw new InvalidArgumentException('A selected image does not belong to this post.');
            }
            $delete = $db->prepare(
                'DELETE FROM post_photos WHERE post_id = :post_id AND photo_url = :photo_url'
            );
            $delete->execute([':post_id' => $postId, ':photo_url' => $storedPhotoUrl]);
            $filePath = realpath($storageRoot . '/' . $storedPhotoUrl);
            if ($filePath !== false && $uploadsRoot !== false
                && str_starts_with($filePath, $uploadsRoot . DIRECTORY_SEPARATOR)
                && is_file($filePath)) {
                $deletedFilePaths[] = $filePath;
            }
        }

        if ($aiSettings['enabled'] && $contentChanged) {
            enqueueAiModeration($db, 'post', $postId, $requestedStatus ?? (int)$post['status']);
        }
        $db->commit();
    } catch (Throwable $error) {
        if ($db->inTransaction()) {
            $db->rollBack();
        }
        foreach ($newFilePaths as $newFilePath) {
            if (is_file($newFilePath)) {
                unlink($newFilePath);
            }
        }
        throw $error;
    }

    foreach ($deletedFilePaths as $deletedFilePath) {
        if (is_file($deletedFilePath) && !unlink($deletedFilePath)) {
            error_log('Unable to remove deleted post image: ' . $deletedFilePath);
        }
    }

    return [
        'success' => true,
        'message' => $aiSettings['enabled'] && $contentChanged
            ? 'Post updated and submitted for moderation.'
            : 'Post updated successfully!',
        'moderation_pending' => $aiSettings['enabled'] && $contentChanged,
    ];
}
