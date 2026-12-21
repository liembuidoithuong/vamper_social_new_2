<?php
require_once '../config/cors.php';
require_once '../config/database.php';
require_once __DIR__ . '/libs/ApiAuth.php';

function groupRespond(int $status, array $body): void
{
    http_response_code($status);
    echo json_encode($body, JSON_UNESCAPED_UNICODE);
    exit();
}

function groupChatThemeIds(): array
{
    return ['classic', 'ocean', 'sunset', 'love', 'midnight', 'forest', 'lavender'];
}

function groupIniSizeInBytes(string $value): int
{
    $value = trim($value);
    if ($value === '') return 0;

    $unit = strtolower(substr($value, -1));
    $number = (float)$value;
    return (int)match ($unit) {
        'g' => $number * 1024 * 1024 * 1024,
        'm' => $number * 1024 * 1024,
        'k' => $number * 1024,
        default => $number,
    };
}

function ensureGroupChatSchema(PDO $db): void
{
    $db->exec("CREATE TABLE IF NOT EXISTS chat_groups (
        id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
        owner_id INT NOT NULL,
        title VARCHAR(128) NOT NULL,
        description VARCHAR(255) NULL,
        photo_url VARCHAR(255) NULL,
        username VARCHAR(64) NULL,
        type ENUM('private','public','channel') NOT NULL DEFAULT 'private',
        visibility ENUM('private','link','public') NOT NULL DEFAULT 'private',
        chat_theme_id VARCHAR(32) NOT NULL DEFAULT 'classic',
        invite_link_token CHAR(32) NULL,
        join_approval_required TINYINT(1) NOT NULL DEFAULT 0,
        slow_mode_seconds INT UNSIGNED NOT NULL DEFAULT 0,
        send_text_enabled TINYINT(1) NOT NULL DEFAULT 1,
        send_media_enabled TINYINT(1) NOT NULL DEFAULT 1,
        send_sticker_enabled TINYINT(1) NOT NULL DEFAULT 1,
        send_link_enabled TINYINT(1) NOT NULL DEFAULT 1,
        participants_hidden TINYINT(1) NOT NULL DEFAULT 0,
        is_forum TINYINT(1) NOT NULL DEFAULT 0,
        is_deleted TINYINT(1) NOT NULL DEFAULT 0,
        last_message_id BIGINT UNSIGNED NULL,
        last_message_preview VARCHAR(255) NULL,
        last_message_at DATETIME NULL,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (id),
        UNIQUE KEY uq_chat_groups_username (username),
        UNIQUE KEY uq_chat_groups_invite_token (invite_link_token),
        KEY idx_chat_groups_owner (owner_id),
        KEY idx_chat_groups_last_message (last_message_at)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");

    $themeColumn = $db->query("SHOW COLUMNS FROM chat_groups LIKE 'chat_theme_id'");
    if (!$themeColumn->fetch(PDO::FETCH_ASSOC)) {
        try {
            $db->exec(
                "ALTER TABLE chat_groups
                 ADD COLUMN chat_theme_id VARCHAR(32) NOT NULL DEFAULT 'classic' AFTER visibility"
            );
        } catch (PDOException $error) {
            $themeColumn = $db->query("SHOW COLUMNS FROM chat_groups LIKE 'chat_theme_id'");
            if (!$themeColumn->fetch(PDO::FETCH_ASSOC)) {
                throw $error;
            }
        }
    }

    $db->exec("CREATE TABLE IF NOT EXISTS chat_group_members (
        group_id BIGINT UNSIGNED NOT NULL,
        user_id INT NOT NULL,
        role ENUM('owner','admin','member') NOT NULL DEFAULT 'member',
        status ENUM('active','left','kicked','banned') NOT NULL DEFAULT 'active',
        can_add_members TINYINT(1) NOT NULL DEFAULT 0,
        can_delete_messages TINYINT(1) NOT NULL DEFAULT 0,
        can_manage_members TINYINT(1) NOT NULL DEFAULT 0,
        can_pin_messages TINYINT(1) NOT NULL DEFAULT 0,
        can_manage_topics TINYINT(1) NOT NULL DEFAULT 0,
        can_change_info TINYINT(1) NOT NULL DEFAULT 0,
        can_post_messages TINYINT(1) NOT NULL DEFAULT 1,
        can_send_media TINYINT(1) NOT NULL DEFAULT 1,
        can_send_polls TINYINT(1) NOT NULL DEFAULT 1,
        is_anonymous TINYINT(1) NOT NULL DEFAULT 0,
        muted_until DATETIME NULL,
        prevent_reinvite TINYINT(1) NOT NULL DEFAULT 0,
        joined_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        left_at DATETIME NULL,
        invited_by INT NULL,
        last_read_message_id BIGINT UNSIGNED NOT NULL DEFAULT 0,
        last_read_at DATETIME NULL,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (group_id, user_id),
        KEY idx_group_members_user (user_id, status),
        KEY idx_group_members_role (group_id, role, status)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");

    $preventReinviteColumn = $db->query("SHOW COLUMNS FROM chat_group_members LIKE 'prevent_reinvite'");
    if (!$preventReinviteColumn->fetch(PDO::FETCH_ASSOC)) {
        try {
            $db->exec(
                "ALTER TABLE chat_group_members
                 ADD COLUMN prevent_reinvite TINYINT(1) NOT NULL DEFAULT 0 AFTER muted_until"
            );
        } catch (PDOException $error) {
            $preventReinviteColumn = $db->query("SHOW COLUMNS FROM chat_group_members LIKE 'prevent_reinvite'");
            if (!$preventReinviteColumn->fetch(PDO::FETCH_ASSOC)) {
                throw $error;
            }
        }
    }

    $db->exec("CREATE TABLE IF NOT EXISTS chat_group_messages (
        id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
        group_id BIGINT UNSIGNED NOT NULL,
        topic_id BIGINT UNSIGNED NULL,
        sender_id INT NULL,
        message_type ENUM('text','image','video','audio','voice','gif','sticker','file','location','contact','gift','poll','recalled','deleted','system') NOT NULL DEFAULT 'text',
        content TEXT NULL,
        media_url VARCHAR(255) NULL,
        media_name VARCHAR(255) NULL,
        media_mime_type VARCHAR(100) NULL,
        media_size BIGINT UNSIGNED NULL,
        metadata_json JSON NULL,
        reply_to_message_id BIGINT UNSIGNED NULL,
        forward_from_group_id BIGINT UNSIGNED NULL,
        forward_from_message_id BIGINT UNSIGNED NULL,
        thread_root_message_id BIGINT UNSIGNED NULL,
        is_anonymous TINYINT(1) NOT NULL DEFAULT 0,
        is_pinned TINYINT(1) NOT NULL DEFAULT 0,
        is_edited TINYINT(1) NOT NULL DEFAULT 0,
        is_deleted TINYINT(1) NOT NULL DEFAULT 0,
        edited_at DATETIME NULL,
        deleted_at DATETIME NULL,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (id),
        KEY idx_group_messages_timeline (group_id, topic_id, created_at, id),
        KEY idx_group_messages_sender (group_id, sender_id, created_at),
        KEY idx_group_messages_reply (reply_to_message_id)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");

    $db->exec("CREATE TABLE IF NOT EXISTS chat_group_reactions (
        message_id BIGINT UNSIGNED NOT NULL,
        user_id INT NOT NULL,
        reaction VARCHAR(32) NOT NULL,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (message_id, user_id, reaction),
        KEY idx_group_reactions_user (user_id, created_at)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");

    $db->exec("CREATE TABLE IF NOT EXISTS chat_group_message_receipts (
        message_id BIGINT UNSIGNED NOT NULL,
        user_id INT NOT NULL,
        delivered_at DATETIME NULL,
        read_at DATETIME NULL,
        PRIMARY KEY (message_id, user_id),
        KEY idx_group_receipts_user (user_id, read_at)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");

    $db->exec("CREATE TABLE IF NOT EXISTS chat_group_invites (
        id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
        group_id BIGINT UNSIGNED NOT NULL,
        code CHAR(32) NOT NULL,
        created_by INT NOT NULL,
        expires_at DATETIME NULL,
        max_uses INT UNSIGNED NULL,
        uses_count INT UNSIGNED NOT NULL DEFAULT 0,
        is_revoked TINYINT(1) NOT NULL DEFAULT 0,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (id),
        UNIQUE KEY uq_group_invite_code (code),
        KEY idx_group_invites_group (group_id, is_revoked, expires_at)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");

    $db->exec("CREATE TABLE IF NOT EXISTS chat_group_join_requests (
        group_id BIGINT UNSIGNED NOT NULL,
        user_id INT NOT NULL,
        invite_code CHAR(32) NULL,
        status ENUM('pending','approved','rejected') NOT NULL DEFAULT 'pending',
        reviewed_by INT NULL,
        requested_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        reviewed_at DATETIME NULL,
        PRIMARY KEY (group_id, user_id),
        KEY idx_group_join_requests_status (group_id, status, requested_at)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");

    $db->exec("CREATE TABLE IF NOT EXISTS chat_group_banned_users (
        group_id BIGINT UNSIGNED NOT NULL,
        user_id INT NOT NULL,
        banned_by INT NOT NULL,
        reason VARCHAR(255) NULL,
        banned_until DATETIME NULL,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (group_id, user_id),
        KEY idx_group_banned_until (banned_until)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");

    $db->exec("CREATE TABLE IF NOT EXISTS chat_group_events (
        id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
        group_id BIGINT UNSIGNED NOT NULL,
        actor_id INT NULL,
        target_id INT NULL,
        event_type VARCHAR(32) NOT NULL,
        payload_json JSON NULL,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (id),
        KEY idx_group_events_timeline (group_id, created_at, id)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");

    $db->exec("CREATE TABLE IF NOT EXISTS chat_group_pinned_messages (
        group_id BIGINT UNSIGNED NOT NULL,
        message_id BIGINT UNSIGNED NOT NULL,
        pinned_by INT NOT NULL,
        position INT UNSIGNED NOT NULL DEFAULT 0,
        pinned_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (group_id, message_id),
        KEY idx_group_pinned_position (group_id, position)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");

    $db->exec("CREATE TABLE IF NOT EXISTS chat_group_message_edits (
        id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
        message_id BIGINT UNSIGNED NOT NULL,
        editor_id INT NOT NULL,
        old_content TEXT NULL,
        new_content TEXT NULL,
        edited_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (id),
        KEY idx_group_message_edits_message (message_id, edited_at)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");

    $db->exec("CREATE TABLE IF NOT EXISTS chat_group_topics (
        id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
        group_id BIGINT UNSIGNED NOT NULL,
        title VARCHAR(128) NOT NULL,
        icon_emoji VARCHAR(32) NULL,
        is_closed TINYINT(1) NOT NULL DEFAULT 0,
        sort_order INT UNSIGNED NOT NULL DEFAULT 0,
        created_by INT NOT NULL,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (id),
        KEY idx_group_topics_group (group_id, sort_order)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");

    $db->exec("CREATE TABLE IF NOT EXISTS chat_group_polls (
        id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
        group_id BIGINT UNSIGNED NOT NULL,
        message_id BIGINT UNSIGNED NOT NULL,
        creator_id INT NOT NULL,
        question VARCHAR(255) NOT NULL,
        is_anonymous TINYINT(1) NOT NULL DEFAULT 1,
        allows_multiple_answers TINYINT(1) NOT NULL DEFAULT 0,
        is_closed TINYINT(1) NOT NULL DEFAULT 0,
        closes_at DATETIME NULL,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (id),
        UNIQUE KEY uq_group_poll_message (message_id),
        KEY idx_group_polls_group (group_id, created_at)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");

    $db->exec("CREATE TABLE IF NOT EXISTS chat_group_poll_options (
        id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
        poll_id BIGINT UNSIGNED NOT NULL,
        text VARCHAR(100) NOT NULL,
        position INT UNSIGNED NOT NULL,
        votes_count INT UNSIGNED NOT NULL DEFAULT 0,
        PRIMARY KEY (id),
        UNIQUE KEY uq_group_poll_option (poll_id, position)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");

    $db->exec("CREATE TABLE IF NOT EXISTS chat_group_poll_votes (
        poll_id BIGINT UNSIGNED NOT NULL,
        option_id BIGINT UNSIGNED NOT NULL,
        user_id INT NOT NULL,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (poll_id, option_id, user_id),
        KEY idx_group_poll_votes_user (user_id, created_at)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");
}

$database = new Database();
$db = $database->getConnection();
$userId = authenticateApiUser($db);

$contentType = strtolower((string)($_SERVER['CONTENT_TYPE'] ?? ''));
$isMultipart = str_starts_with($contentType, 'multipart/form-data');
$contentLength = (int)($_SERVER['CONTENT_LENGTH'] ?? 0);
$postMaxSize = ini_get('post_max_size') ?: '0';
$postMaxBytes = groupIniSizeInBytes($postMaxSize);
if (
    $isMultipart
    && $postMaxBytes > 0
    && $contentLength > $postMaxBytes
    && empty($_POST)
    && empty($_FILES)
) {
    groupRespond(413, [
        'success' => false,
        'message' => "This upload exceeds the server's post_max_size limit ({$postMaxSize}).",
    ]);
}
$raw = $isMultipart ? null : file_get_contents('php://input');
$data = $isMultipart ? $_POST : json_decode((string)$raw, true);
if (!is_array($data)) $data = [];
$action = trim((string)($data['action'] ?? ''));
$groupId = filter_var($data['group_id'] ?? null, FILTER_VALIDATE_INT);
$uploadedFilePath = null;

try {
    ensureGroupChatSchema($db);

    $group = null;
    $membership = null;
    if ($groupId && $action !== 'join') {
        $stmt = $db->prepare('SELECT * FROM chat_groups WHERE id = :id AND is_deleted = 0 LIMIT 1');
        $stmt->execute([':id' => $groupId]);
        $group = $stmt->fetch(PDO::FETCH_ASSOC);
        if (!$group) groupRespond(404, ['success' => false, 'message' => 'Group not found.']);

        $stmt = $db->prepare(
            'SELECT * FROM chat_group_members
             WHERE group_id = :group_id AND user_id = :user_id
               AND status = "active" LIMIT 1'
        );
        $stmt->execute([':group_id' => $groupId, ':user_id' => $userId]);
        $membership = $stmt->fetch(PDO::FETCH_ASSOC);
    }

    $isOwner = $group !== null && (int)$group['owner_id'] === $userId;
    $isAdmin = $membership !== null && in_array($membership['role'], ['owner', 'admin'], true);

    switch ($action) {
        case 'list':
            $stmt = $db->prepare(
                "SELECT g.*, m.role, m.status, m.last_read_message_id,
                        (SELECT COUNT(*) FROM chat_group_members gm
                         WHERE gm.group_id = g.id AND gm.status = 'active') AS member_count,
                        (SELECT COUNT(*) FROM chat_group_messages msg
                         WHERE msg.group_id = g.id AND msg.id > m.last_read_message_id
                           AND msg.is_deleted = 0 AND (msg.sender_id IS NULL OR msg.sender_id != :uid)
                        ) AS unread_count
                 FROM chat_groups g
                 INNER JOIN chat_group_members m
                   ON m.group_id = g.id AND m.user_id = :uid
                 WHERE g.is_deleted = 0 AND m.status = 'active'
                 ORDER BY COALESCE(g.last_message_at, g.updated_at) DESC"
            );
            $stmt->execute([':uid' => $userId]);
            groupRespond(200, ['success' => true, 'data' => $stmt->fetchAll(PDO::FETCH_ASSOC)]);

        case 'create':
            $title = trim((string)($data['title'] ?? ''));
            if ($title === '' || mb_strlen($title) > 128) {
                groupRespond(400, ['success' => false, 'message' => 'Group title must contain 1 to 128 characters.']);
            }
            $description = trim((string)($data['description'] ?? ''));
            $requestedVisibility = $data['visibility'] ?? 'private';
            $visibility = in_array($requestedVisibility, ['private','link','public'], true)
                ? $requestedVisibility : 'private';
            $requestedType = $data['type'] ?? 'private';
            $type = in_array($requestedType, ['private','public','channel'], true)
                ? $requestedType : 'private';
            $inviteToken = bin2hex(random_bytes(16));

            $db->beginTransaction();
            $stmt = $db->prepare(
                'INSERT INTO chat_groups
                 (owner_id, title, description, photo_url, type, visibility, invite_link_token)
                 VALUES (:owner_id, :title, :description, :photo_url, :type, :visibility, :invite_token)'
            );
            $stmt->execute([
                ':owner_id' => $userId,
                ':title' => $title,
                ':description' => $description !== '' ? mb_substr($description, 0, 255) : null,
                ':photo_url' => isset($data['photo_url']) ? mb_substr((string)$data['photo_url'], 0, 255) : null,
                ':type' => $type,
                ':visibility' => $visibility,
                ':invite_token' => $inviteToken,
            ]);
            $newGroupId = (int)$db->lastInsertId();
            $stmt = $db->prepare(
                'INSERT INTO chat_group_members
                 (group_id, user_id, role, status, can_add_members, can_delete_messages,
                  can_manage_members, can_pin_messages, can_manage_topics, can_change_info)
                 VALUES (:group_id, :user_id, "owner", "active", 1, 1, 1, 1, 1, 1)'
            );
            $stmt->execute([':group_id' => $newGroupId, ':user_id' => $userId]);
            $db->commit();
            groupRespond(200, [
                'success' => true,
                'data' => [
                    'id' => $newGroupId,
                    'owner_id' => $userId,
                    'title' => $title,
                    'description' => $description,
                    'type' => $type,
                    'visibility' => $visibility,
                    'chat_theme_id' => 'classic',
                    'invite_token' => $inviteToken,
                ],
            ]);

        case 'get':
            if (!$membership) groupRespond(403, ['success' => false, 'message' => 'You are not a member of this group.']);
            $stmt = $db->prepare(
                "SELECT g.*,
                        (SELECT COUNT(*) FROM chat_group_members gm
                         WHERE gm.group_id = g.id AND gm.status = 'active') AS member_count
                 FROM chat_groups g WHERE g.id = :id LIMIT 1"
            );
            $stmt->execute([':id' => $groupId]);
            groupRespond(200, ['success' => true, 'data' => $stmt->fetch(PDO::FETCH_ASSOC)]);

        case 'update_photo':
            if (!$membership) groupRespond(403, ['success' => false, 'message' => 'You are not a member of this group.']);
            if (!$membership['can_change_info'] && !$isOwner && !$isAdmin) {
                groupRespond(403, ['success' => false, 'message' => 'Only a group admin can change the group photo.']);
            }
            $photo = $_FILES['photo'] ?? null;
            if (!is_array($photo) || ($photo['error'] ?? UPLOAD_ERR_NO_FILE) !== UPLOAD_ERR_OK) {
                groupRespond(400, ['success' => false, 'message' => 'Choose a group photo to upload.']);
            }
            if ((int)$photo['size'] > 5 * 1024 * 1024) {
                groupRespond(413, ['success' => false, 'message' => 'Group photos must be 5 MB or smaller.']);
            }
            $mime = (new finfo(FILEINFO_MIME_TYPE))->file($photo['tmp_name']);
            $extensions = ['image/jpeg' => 'jpg', 'image/png' => 'png', 'image/webp' => 'webp'];
            if (!isset($extensions[$mime])) {
                groupRespond(400, ['success' => false, 'message' => 'Use a JPG, PNG, or WebP image.']);
            }
            $uploadDir = dirname(__DIR__) . '/uploads/group_photos';
            if (!is_dir($uploadDir) && !mkdir($uploadDir, 0755, true) && !is_dir($uploadDir)) {
                groupRespond(500, ['success' => false, 'message' => 'Could not prepare the group photo folder.']);
            }
            $filename = 'group_' . $groupId . '_' . bin2hex(random_bytes(12)) . '.' . $extensions[$mime];
            if (!move_uploaded_file($photo['tmp_name'], $uploadDir . '/' . $filename)) {
                groupRespond(500, ['success' => false, 'message' => 'Could not save the group photo.']);
            }
            $photoUrl = 'uploads/group_photos/' . $filename;
            $db->prepare('UPDATE chat_groups SET photo_url = :photo_url WHERE id = :id')
                ->execute([':photo_url' => $photoUrl, ':id' => $groupId]);
            groupRespond(200, ['success' => true, 'photo_url' => $photoUrl]);

        case 'update':
            if (!$membership) groupRespond(403, ['success' => false, 'message' => 'You are not a member of this group.']);
            if (!$membership['can_change_info'] && !$isOwner && !$isAdmin) {
                groupRespond(403, ['success' => false, 'message' => 'You cannot change group information.']);
            }
            if (array_key_exists('title', $data)) {
                $title = trim((string)$data['title']);
                if ($title === '' || mb_strlen($title) > 128) {
                    groupRespond(400, ['success' => false, 'message' => 'Group title must contain 1 to 128 characters.']);
                }
                $data['title'] = $title;
            }
            if (array_key_exists('description', $data)) {
                $description = trim((string)$data['description']);
                if (mb_strlen($description) > 255) {
                    groupRespond(400, ['success' => false, 'message' => 'Group description must be 255 characters or fewer.']);
                }
                $data['description'] = $description !== '' ? $description : null;
            }
            $fields = [];
            $params = [':id' => $groupId];
            foreach (['title','description','photo_url','username','visibility','join_approval_required','slow_mode_seconds','send_text_enabled','send_media_enabled','send_sticker_enabled','send_link_enabled','participants_hidden','is_forum'] as $field) {
                if (array_key_exists($field, $data)) {
                    $fields[] = "`$field` = :$field";
                    $params[":$field"] = $data[$field];
                }
            }
            if ($fields) {
                $stmt = $db->prepare('UPDATE chat_groups SET ' . implode(', ', $fields) . ' WHERE id = :id');
                $stmt->execute($params);
            }
            groupRespond(200, ['success' => true, 'message' => 'Group updated.']);

        case 'delete':
            if (!$isOwner) {
                groupRespond(403, ['success' => false, 'message' => 'Only the group owner can delete this group.']);
            }
            $stmt = $db->prepare(
                'UPDATE chat_groups SET is_deleted = 1 WHERE id = :id AND owner_id = :owner_id AND is_deleted = 0'
            );
            $stmt->execute([':id' => $groupId, ':owner_id' => $userId]);
            if ($stmt->rowCount() !== 1) {
                groupRespond(404, ['success' => false, 'message' => 'Group not found.']);
            }
            groupRespond(200, ['success' => true, 'message' => 'Group deleted.']);

        case 'set_theme':
            if (!$membership) groupRespond(403, ['success' => false, 'message' => 'You are not a member of this group.']);
            $themeId = $data['chat_theme_id'] ?? null;
            if (!is_string($themeId) || !in_array($themeId, groupChatThemeIds(), true)) {
                groupRespond(400, ['success' => false, 'message' => 'Choose a valid group theme.']);
            }
            $db->prepare('UPDATE chat_groups SET chat_theme_id = :theme_id WHERE id = :group_id')
               ->execute([':theme_id' => $themeId, ':group_id' => $groupId]);
            groupRespond(200, ['success' => true, 'chat_theme_id' => $themeId]);

        case 'join':
            $token = trim((string)($data['invite_token'] ?? ''));
            $query = $db->prepare('SELECT * FROM chat_groups WHERE invite_link_token = :token AND is_deleted = 0 LIMIT 1');
            $query->execute([':token' => $token]);
            $joinGroup = $query->fetch(PDO::FETCH_ASSOC);
            if (!$joinGroup) groupRespond(404, ['success' => false, 'message' => 'Invite link is invalid.']);
            $joinGroupId = (int)$joinGroup['id'];
            $memberCheck = $db->prepare('SELECT status FROM chat_group_members WHERE group_id = :group_id AND user_id = :user_id LIMIT 1');
            $memberCheck->execute([':group_id' => $joinGroupId, ':user_id' => $userId]);
            $existingStatus = $memberCheck->fetchColumn();
            if ($existingStatus === 'active') groupRespond(200, ['success' => true, 'group_id' => $joinGroupId]);
            if ($existingStatus === 'banned') groupRespond(403, ['success' => false, 'message' => 'You are banned from this group.']);
            $preventReinviteQuery = $db->prepare(
                'SELECT prevent_reinvite FROM chat_group_members
                 WHERE group_id = :group_id AND user_id = :user_id LIMIT 1'
            );
            $preventReinviteQuery->execute([
                ':group_id' => $joinGroupId,
                ':user_id' => $userId,
            ]);
            if ((int)$preventReinviteQuery->fetchColumn() === 1) {
                groupRespond(403, ['success' => false, 'message' => 'This account cannot rejoin or be invited back to this group.']);
            }
            // Invite-code joins require admin review by default. Direct
            // join-request approval remains centralized in this case.
            if ($token !== '') {
                $requestQuery = $db->prepare(
                    'SELECT status FROM chat_group_join_requests
                     WHERE group_id = :group_id AND user_id = :user_id LIMIT 1'
                );
                $requestQuery->execute([':group_id' => $joinGroupId, ':user_id' => $userId]);
                $requestStatus = $requestQuery->fetchColumn();
                if ($requestStatus === 'rejected') {
                    groupRespond(403, [
                        'success' => false,
                        'status' => 'rejected',
                        'message' => 'Your request to join this group was declined.',
                    ]);
                }
                if ($requestStatus === 'approved') {
                    $db->prepare(
                        'INSERT INTO chat_group_members (group_id, user_id, role, status)
                         VALUES (:group_id, :user_id, "member", "active")
                         ON DUPLICATE KEY UPDATE status = "active", left_at = NULL, joined_at = UTC_TIMESTAMP()'
                    )->execute([':group_id' => $joinGroupId, ':user_id' => $userId]);
                    groupRespond(200, ['success' => true, 'group_id' => $joinGroupId, 'status' => 'approved']);
                }
                if ($requestStatus === 'pending') {
                    groupRespond(200, [
                        'success' => true,
                        'pending' => true,
                        'status' => 'pending',
                        'message' => 'Your request is pending approval.',
                    ]);
                }
                $stmt = $db->prepare(
                    'INSERT INTO chat_group_join_requests (group_id, user_id, invite_code)
                     VALUES (:group_id, :user_id, :invite_code)
                     ON DUPLICATE KEY UPDATE status = "pending", requested_at = UTC_TIMESTAMP(), reviewed_at = NULL'
                );
                $stmt->execute([':group_id' => $joinGroupId, ':user_id' => $userId, ':invite_code' => $token]);
                groupRespond(200, ['success' => true, 'pending' => true, 'message' => 'Your request is pending approval.']);
            }
            $stmt = $db->prepare(
                'INSERT INTO chat_group_members (group_id, user_id, role, status)
                 VALUES (:group_id, :user_id, "member", "active")
                 ON DUPLICATE KEY UPDATE status = "active", left_at = NULL, joined_at = UTC_TIMESTAMP()'
            );
            $stmt->execute([':group_id' => $joinGroupId, ':user_id' => $userId]);
            groupRespond(200, ['success' => true, 'group_id' => $joinGroupId]);

        case 'join_requests':
            if (!$membership) groupRespond(403, ['success' => false, 'message' => 'You are not a member of this group.']);
            if (!$isOwner && !$isAdmin && !(int)$membership['can_manage_members']) {
                groupRespond(403, ['success' => false, 'message' => 'You cannot review join requests.']);
            }
            $stmt = $db->prepare(
                'SELECT jr.*, u.full_name, u.profile_photo, u.public_user_id
                 FROM chat_group_join_requests jr
                 LEFT JOIN users u ON u.id = jr.user_id
                 WHERE jr.group_id = :group_id AND jr.status = "pending"
                 ORDER BY jr.requested_at ASC'
            );
            $stmt->execute([':group_id' => $groupId]);
            groupRespond(200, ['success' => true, 'data' => $stmt->fetchAll(PDO::FETCH_ASSOC)]);

        case 'review_join_request':
            if (!$membership) groupRespond(403, ['success' => false, 'message' => 'You are not a member of this group.']);
            if (!$isOwner && !$isAdmin && !(int)$membership['can_manage_members']) {
                groupRespond(403, ['success' => false, 'message' => 'You cannot review join requests.']);
            }
            $targetId = filter_var($data['target_user_id'] ?? null, FILTER_VALIDATE_INT);
            $decision = $data['decision'] ?? '';
            if (!$targetId || !in_array($decision, ['approve', 'reject'], true)) {
                groupRespond(400, ['success' => false, 'message' => 'Choose a valid request and decision.']);
            }
            $requestStmt = $db->prepare(
                'SELECT status FROM chat_group_join_requests
                 WHERE group_id = :group_id AND user_id = :user_id LIMIT 1'
            );
            $requestStmt->execute([':group_id' => $groupId, ':user_id' => $targetId]);
            if ($requestStmt->fetchColumn() !== 'pending') {
                groupRespond(404, ['success' => false, 'message' => 'Pending join request not found.']);
            }
            if ($decision === 'approve') {
                $db->prepare(
                    'INSERT INTO chat_group_members (group_id, user_id, role, status)
                     VALUES (:group_id, :user_id, "member", "active")
                     ON DUPLICATE KEY UPDATE status = "active", left_at = NULL, joined_at = UTC_TIMESTAMP()'
                )->execute([':group_id' => $groupId, ':user_id' => $targetId]);
                $db->prepare(
                    'UPDATE chat_group_join_requests
                     SET status = "approved", reviewed_by = :reviewer, reviewed_at = UTC_TIMESTAMP()
                     WHERE group_id = :group_id AND user_id = :user_id'
                )->execute([
                    ':reviewer' => $userId,
                    ':group_id' => $groupId,
                    ':user_id' => $targetId,
                ]);
            } else {
                $db->prepare(
                    'UPDATE chat_group_join_requests
                     SET status = "rejected", reviewed_by = :reviewer, reviewed_at = UTC_TIMESTAMP()
                     WHERE group_id = :group_id AND user_id = :user_id'
                )->execute([
                    ':reviewer' => $userId,
                    ':group_id' => $groupId,
                    ':user_id' => $targetId,
                ]);
            }
            groupRespond(200, ['success' => true, 'decision' => $decision]);

        case 'add_member':
            if (!$membership) groupRespond(403, ['success' => false, 'message' => 'You are not a member of this group.']);
            if (!$isOwner && !(int)$membership['can_add_members']) {
                groupRespond(403, ['success' => false, 'message' => 'You cannot add members.']);
            }
            $targetInput = trim((string)($data['target_user_id'] ?? $data['target_public_user_id'] ?? ''));
            if ($targetInput === '') groupRespond(400, ['success' => false, 'message' => 'A valid target user is required.']);
            if (preg_match('/^\d{7}$/', $targetInput)) {
                $ensureIdentity = $db->query("SHOW COLUMNS FROM users LIKE 'public_user_id'");
                if (!$ensureIdentity->fetch(PDO::FETCH_ASSOC)) {
                    groupRespond(404, ['success' => false, 'message' => 'Public user IDs are unavailable on this server.']);
                }
                $userCheck = $db->prepare('SELECT id FROM users WHERE public_user_id = :public_id LIMIT 1');
                $userCheck->execute([':public_id' => $targetInput]);
            } else {
                $internalId = filter_var($targetInput, FILTER_VALIDATE_INT);
                if (!$internalId) groupRespond(400, ['success' => false, 'message' => 'A valid target user is required.']);
                $userCheck = $db->prepare('SELECT id FROM users WHERE id = :id LIMIT 1');
                $userCheck->execute([':id' => $internalId]);
            }
            $targetId = (int)$userCheck->fetchColumn();
            if ($targetId <= 0) {
                groupRespond(404, ['success' => false, 'message' => 'Target user not found.']);
            }
            $existingMember = $db->prepare(
                'SELECT status, prevent_reinvite FROM chat_group_members
                 WHERE group_id = :group_id AND user_id = :target_id LIMIT 1'
            );
            $existingMember->execute([':group_id' => $groupId, ':target_id' => $targetId]);
            $existingMemberData = $existingMember->fetch(PDO::FETCH_ASSOC);
            if ($existingMemberData && (int)$existingMemberData['prevent_reinvite'] === 1) {
                groupRespond(403, ['success' => false, 'message' => 'This member chose not to be invited back.']);
            }
            if ($existingMemberData && $existingMemberData['status'] === 'active') {
                groupRespond(409, ['success' => false, 'message' => 'This user is already a member.']);
            }
            $stmt = $db->prepare(
                'INSERT INTO chat_group_members (group_id, user_id, role, status, invited_by)
                 VALUES (:group_id, :target_id, "member", "active", :inviter)
                 ON DUPLICATE KEY UPDATE status = "active", left_at = NULL, joined_at = UTC_TIMESTAMP(), invited_by = :inviter'
            );
            $stmt->execute([':group_id' => $groupId, ':target_id' => $targetId, ':inviter' => $userId]);
            $targetNameQuery = $db->prepare('SELECT full_name FROM users WHERE id = :id LIMIT 1');
            $targetNameQuery->execute([':id' => $targetId]);
            $targetName = trim((string)$targetNameQuery->fetchColumn()) ?: 'A member';
            $inviterNameQuery = $db->prepare('SELECT full_name FROM users WHERE id = :id LIMIT 1');
            $inviterNameQuery->execute([':id' => $userId]);
            $inviterName = trim((string)$inviterNameQuery->fetchColumn()) ?: 'An admin';
            $systemMessageStmt = $db->prepare(
                'INSERT INTO chat_group_messages (group_id, sender_id, message_type, content)
                 VALUES (:group_id, NULL, "system", :content)'
            );
            $systemMessageStmt->execute([
                ':group_id' => $groupId,
                ':content' => $targetName . ' was added by ' . $inviterName,
            ]);
            $systemMessageId = (int)$db->lastInsertId();
            $db->prepare(
                'UPDATE chat_groups
                 SET last_message_id = :message_id,
                     last_message_preview = :preview,
                     last_message_at = UTC_TIMESTAMP(),
                     updated_at = UTC_TIMESTAMP()
                 WHERE id = :group_id'
            )->execute([
                ':message_id' => $systemMessageId,
                ':preview' => mb_substr($targetName . ' was added by ' . $inviterName, 0, 255),
                ':group_id' => $groupId,
            ]);
            groupRespond(200, ['success' => true, 'message' => 'Member added.']);

        case 'remove_member':
        case 'leave':
            if (!$membership) groupRespond(403, ['success' => false, 'message' => 'You are not a member of this group.']);
            $targetId = $action === 'leave'
                ? $userId
                : filter_var($data['target_user_id'] ?? null, FILTER_VALIDATE_INT);
            if (!$targetId) groupRespond(400, ['success' => false, 'message' => 'A valid target user is required.']);
            if ($targetId === $userId && $action !== 'leave') $action = 'leave';
            if ($action === 'remove_member' && !$isOwner && !(int)$membership['can_manage_members']) {
                groupRespond(403, ['success' => false, 'message' => 'You cannot remove members.']);
            }
            if ($action === 'remove_member' && $targetId !== $userId) {
                $targetQuery = $db->prepare(
                    'SELECT role FROM chat_group_members
                     WHERE group_id = :group_id AND user_id = :target_id AND status = "active"
                     LIMIT 1'
                );
                $targetQuery->execute([':group_id' => $groupId, ':target_id' => $targetId]);
                $targetRole = $targetQuery->fetchColumn();
                if ($targetRole === false) {
                    groupRespond(404, ['success' => false, 'message' => 'Active group member not found.']);
                }
                if ($targetRole === 'owner' || ($targetRole === 'admin' && !$isOwner)) {
                    groupRespond(403, ['success' => false, 'message' => 'You cannot remove this member.']);
                }
            }
            if ($targetId === (int)$group['owner_id'] && $targetId !== $userId) {
                groupRespond(403, ['success' => false, 'message' => 'The owner cannot be removed.']);
            }
            $preventReinvite = $action === 'leave'
                && filter_var($data['prevent_reinvite'] ?? false, FILTER_VALIDATE_BOOLEAN);
            $stmt = $db->prepare(
                'UPDATE chat_group_members
                 SET status = "left", left_at = UTC_TIMESTAMP(),
                     prevent_reinvite = CASE WHEN :prevent_reinvite = 1 THEN 1 ELSE prevent_reinvite END
                 WHERE group_id = :group_id AND user_id = :target_id'
            );
            $stmt->execute([
                ':prevent_reinvite' => $preventReinvite ? 1 : 0,
                ':group_id' => $groupId,
                ':target_id' => $targetId,
            ]);
            if ($targetId === $userId && $isOwner) {
                $stmt = $db->prepare(
                    'SELECT user_id FROM chat_group_members
                     WHERE group_id = :group_id AND status = "active" AND role = "admin"
                     ORDER BY joined_at ASC LIMIT 1'
                );
                $stmt->execute([':group_id' => $groupId]);
                $successor = $stmt->fetchColumn();
                if ($successor) {
                    $db->prepare('UPDATE chat_groups SET owner_id = :owner_id WHERE id = :group_id')
                       ->execute([':owner_id' => $successor, ':group_id' => $groupId]);
                    $db->prepare('UPDATE chat_group_members SET role = "owner" WHERE group_id = :group_id AND user_id = :user_id')
                       ->execute([':group_id' => $groupId, ':user_id' => $successor]);
                } else {
                    $db->prepare('UPDATE chat_groups SET is_deleted = 1 WHERE id = :group_id')
                       ->execute([':group_id' => $groupId]);
                }
            }
            groupRespond(200, ['success' => true, 'message' => 'Membership updated.']);

        case 'mute_member':
        case 'unmute_member':
        case 'kick_member':
            if (
                !$membership
                || (!$isOwner && !(int)$membership['can_manage_members'])
            ) {
                groupRespond(403, ['success' => false, 'message' => 'You cannot manage group members.']);
            }
            $targetId = filter_var($data['target_user_id'] ?? null, FILTER_VALIDATE_INT);
            if (!$targetId || $targetId === $userId) {
                groupRespond(400, ['success' => false, 'message' => 'Choose another valid group member.']);
            }
            $targetQuery = $db->prepare(
                'SELECT role FROM chat_group_members
                 WHERE group_id = :group_id AND user_id = :target_id AND status = "active"
                 LIMIT 1'
            );
            $targetQuery->execute([':group_id' => $groupId, ':target_id' => $targetId]);
            $targetRole = $targetQuery->fetchColumn();
            if ($targetRole === false) {
                groupRespond(404, ['success' => false, 'message' => 'Active group member not found.']);
            }
            if ($targetRole === 'owner' || ($targetRole === 'admin' && !$isOwner)) {
                groupRespond(403, ['success' => false, 'message' => 'You cannot manage this member.']);
            }

            if ($action === 'mute_member') {
                $duration = filter_var($data['duration_seconds'] ?? null, FILTER_VALIDATE_INT);
                $allowedDurations = [0, 3600, 86400, 604800];
                if ($duration === false || !in_array($duration, $allowedDurations, true)) {
                    groupRespond(400, ['success' => false, 'message' => 'Choose a supported mute duration.']);
                }
                $mutedUntil = $duration === 0
                    ? '9999-12-31 23:59:59'
                    : gmdate('Y-m-d H:i:s', time() + $duration);
                $db->prepare(
                    'UPDATE chat_group_members SET muted_until = :muted_until
                     WHERE group_id = :group_id AND user_id = :target_id AND status = "active"'
                )->execute([
                    ':muted_until' => $mutedUntil,
                    ':group_id' => $groupId,
                    ':target_id' => $targetId,
                ]);
                groupRespond(200, ['success' => true, 'message' => 'Member muted.']);
            }

            if ($action === 'unmute_member') {
                $db->prepare(
                    'UPDATE chat_group_members SET muted_until = NULL
                     WHERE group_id = :group_id AND user_id = :target_id AND status = "active"'
                )->execute([':group_id' => $groupId, ':target_id' => $targetId]);
                groupRespond(200, ['success' => true, 'message' => 'Member can send messages again.']);
            }

            $db->prepare(
                'UPDATE chat_group_members
                 SET status = "kicked", left_at = UTC_TIMESTAMP(), muted_until = NULL
                 WHERE group_id = :group_id AND user_id = :target_id AND status = "active"'
            )->execute([':group_id' => $groupId, ':target_id' => $targetId]);
            groupRespond(200, ['success' => true, 'message' => 'Member removed from the group.']);

        case 'set_role':
            if (!$isOwner) groupRespond(403, ['success' => false, 'message' => 'Only the owner can change roles.']);
            $targetId = filter_var($data['target_user_id'] ?? null, FILTER_VALIDATE_INT);
            $role = in_array($data['role'] ?? '', ['admin','member'], true) ? $data['role'] : null;
            if (!$targetId || !$role) groupRespond(400, ['success' => false, 'message' => 'Choose a valid member and role.']);
            if ($targetId === (int)$group['owner_id']) {
                groupRespond(403, ['success' => false, 'message' => 'The group owner role cannot be changed here.']);
            }
            $adminDefaults = $role === 'admin';
            $stmt = $db->prepare(
                'UPDATE chat_group_members SET role = :role,
                 can_delete_messages = :admin, can_manage_members = :admin,
                 can_pin_messages = :admin, can_change_info = :admin, can_add_members = :admin
                 WHERE group_id = :group_id AND user_id = :target_id AND status = "active"'
            );
            $stmt->execute([
                ':role' => $role,
                ':admin' => $adminDefaults ? 1 : 0,
                ':group_id' => $groupId,
                ':target_id' => $targetId,
            ]);
            groupRespond(200, ['success' => true, 'message' => 'Member role updated.']);

        case 'members':
            if (!$membership) groupRespond(403, ['success' => false, 'message' => 'You are not a member of this group.']);
            $stmt = $db->prepare(
                'SELECT gm.*, u.full_name, u.profile_photo, u.is_verified
                 FROM chat_group_members gm
                 INNER JOIN users u ON u.id = gm.user_id
                 WHERE gm.group_id = :group_id AND gm.status = "active"
                 ORDER BY FIELD(gm.role, "owner", "admin", "member"), u.full_name'
            );
            $stmt->execute([':group_id' => $groupId]);
            groupRespond(200, ['success' => true, 'data' => $stmt->fetchAll(PDO::FETCH_ASSOC)]);

        case 'send_message':
            if (!$membership) groupRespond(403, ['success' => false, 'message' => 'You are not a member of this group.']);
            if (!$membership['can_post_messages']) groupRespond(403, ['success' => false, 'message' => 'Posting is disabled for you.']);
            if (!empty($membership['muted_until'])) {
                $utc = new DateTimeZone('UTC');
                $mutedUntil = DateTimeImmutable::createFromFormat(
                    'Y-m-d H:i:s',
                    (string)$membership['muted_until'],
                    $utc
                );
                if ($mutedUntil && $mutedUntil > new DateTimeImmutable('now', $utc)) {
                    groupRespond(403, ['success' => false, 'message' => 'You are muted and cannot send messages in this group yet.']);
                }
            }
            $text = trim((string)($data['content'] ?? ''));
            $replyTo = filter_var($data['reply_to_message_id'] ?? null, FILTER_VALIDATE_INT) ?: null;
            $requestedMessageType = $data['message_type'] ?? 'text';
            $messageType = in_array($requestedMessageType, ['text','image','video','audio','voice','gif','sticker','file','location','contact','poll'], true)
                ? $requestedMessageType : 'text';
            $gifUpload = $_FILES['gif'] ?? null;
            $mediaUpload = $_FILES['media'] ?? null;
            $stickerUpload = $_FILES['sticker'] ?? null;
            // Accept GIFs from both the legacy `gif` field and the common
            // group attachment field used by current Flutter clients.
            if ($gifUpload === null && $messageType === 'gif' && $mediaUpload !== null) {
                $gifUpload = $mediaUpload;
                $mediaUpload = null;
            }
            if ($messageType === 'sticker' && $stickerUpload !== null) {
                $mediaUpload = $stickerUpload;
            }
            if ($gifUpload !== null && $mediaUpload !== null) {
                groupRespond(400, ['success' => false, 'message' => 'Send one attachment at a time.']);
            }
            if ($gifUpload !== null) {
                $messageType = 'gif';
            }
            if (mb_strlen($text) > 10000) {
                groupRespond(400, ['success' => false, 'message' => 'Message is too long.']);
            }
            if ($messageType === 'text' && !(int)$group['send_text_enabled']) {
                groupRespond(403, ['success' => false, 'message' => 'Text messages are disabled in this group.']);
            }
            if (
                in_array($messageType, ['image','video','audio','voice','gif','file'], true)
                && (!(int)$group['send_media_enabled'] || !(int)$membership['can_send_media'])
            ) {
                groupRespond(403, ['success' => false, 'message' => 'Media messages are disabled for this group or member.']);
            }
            if (
                $messageType === 'sticker'
                && (!(int)$group['send_sticker_enabled'] || !(int)$membership['can_send_media'])
            ) {
                groupRespond(403, ['success' => false, 'message' => 'Stickers are disabled for this group or member.']);
            }
            $mediaUrl = isset($data['media_url'])
                ? mb_substr((string)$data['media_url'], 0, 255)
                : null;
            $mediaName = null;
            $mediaMimeType = null;
            $mediaSize = null;

            if ($gifUpload !== null || $messageType === 'gif') {
                if (!is_array($gifUpload)) {
                    groupRespond(400, ['success' => false, 'message' => 'Select a GIF to send.']);
                }
                if (($gifUpload['error'] ?? UPLOAD_ERR_NO_FILE) !== UPLOAD_ERR_OK) {
                    $uploadError = (int)($gifUpload['error'] ?? UPLOAD_ERR_NO_FILE);
                    $message = match ($uploadError) {
                        UPLOAD_ERR_INI_SIZE, UPLOAD_ERR_FORM_SIZE => 'GIF files must be 10 MB or smaller.',
                        UPLOAD_ERR_PARTIAL => 'The GIF upload was interrupted. Try again.',
                        UPLOAD_ERR_NO_TMP_DIR, UPLOAD_ERR_CANT_WRITE, UPLOAD_ERR_EXTENSION => 'The server could not save the GIF.',
                        default => 'No GIF file was received.',
                    };
                    groupRespond(400, ['success' => false, 'message' => $message]);
                }
                if ((int)$gifUpload['size'] > 10 * 1024 * 1024) {
                    groupRespond(413, ['success' => false, 'message' => 'GIF files must be 10 MB or smaller.']);
                }
                $extension = strtolower(pathinfo((string)$gifUpload['name'], PATHINFO_EXTENSION));
                $signature = file_get_contents($gifUpload['tmp_name'], false, null, 0, 6);
                if ($extension !== 'gif' || !in_array($signature, ['GIF87a', 'GIF89a'], true)) {
                    groupRespond(400, ['success' => false, 'message' => 'The selected file is not a valid GIF.']);
                }

                $uploadDirectory = dirname(__DIR__) . '/uploads/messages';
                if (
                    !is_dir($uploadDirectory)
                    && !mkdir($uploadDirectory, 0775, true)
                    && !is_dir($uploadDirectory)
                ) {
                    throw new RuntimeException('Unable to prepare the group GIF upload directory.');
                }
                $filename = 'group_' . $groupId . '_' . bin2hex(random_bytes(12)) . '.gif';
                $uploadedFilePath = $uploadDirectory . DIRECTORY_SEPARATOR . $filename;
                if (!move_uploaded_file($gifUpload['tmp_name'], $uploadedFilePath)) {
                    $uploadedFilePath = null;
                    throw new RuntimeException('Unable to save the uploaded group GIF.');
                }
                $messageType = 'gif';
                $mediaUrl = 'uploads/messages/' . $filename;
                $mediaName = basename((string)$gifUpload['name']);
                $mediaMimeType = 'image/gif';
                $mediaSize = (int)$gifUpload['size'];
            } elseif ($mediaUpload !== null || in_array($messageType, ['image', 'video', 'file'], true)) {
                if (!in_array($messageType, ['image', 'video', 'file', 'sticker'], true) || !is_array($mediaUpload)) {
                    groupRespond(400, ['success' => false, 'message' => 'Select an image, video or supported document to send.']);
                }
                if (($mediaUpload['error'] ?? UPLOAD_ERR_NO_FILE) !== UPLOAD_ERR_OK) {
                    $uploadError = (int)($mediaUpload['error'] ?? UPLOAD_ERR_NO_FILE);
                    $message = match ($uploadError) {
                        UPLOAD_ERR_INI_SIZE, UPLOAD_ERR_FORM_SIZE => 'Attachments must be 10 MB or smaller. Check the PHP upload_max_filesize and post_max_size settings.',
                        UPLOAD_ERR_PARTIAL => 'The upload was interrupted. Try again.',
                        UPLOAD_ERR_NO_TMP_DIR, UPLOAD_ERR_CANT_WRITE, UPLOAD_ERR_EXTENSION => 'The server could not save the attachment.',
                        default => 'No attachment was received.',
                    };
                    groupRespond(400, ['success' => false, 'message' => $message]);
                }
                $attachmentMaxSize = $messageType === 'sticker' ? 5 * 1024 * 1024 : 10 * 1024 * 1024;
                if ((int)$mediaUpload['size'] > $attachmentMaxSize) {
                    groupRespond(413, ['success' => false, 'message' => $messageType === 'sticker' ? 'Sticker images must be 5 MB or smaller.' : 'Attachments must be 10 MB or smaller.']);
                }

                $extension = strtolower(pathinfo((string)$mediaUpload['name'], PATHINFO_EXTENSION));
                $finfo = new finfo(FILEINFO_MIME_TYPE);
                $detectedMime = $finfo->file((string)$mediaUpload['tmp_name']);
                $allowedExtensions = [
                    'image' => ['jpg', 'jpeg', 'png', 'webp'],
                    'sticker' => ['jpg', 'jpeg', 'png', 'webp'],
                    'video' => ['mp4', 'mov', 'webm'],
                    'file' => ['pdf', 'txt', 'csv', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx'],
                ];
                if (!in_array($extension, $allowedExtensions[$messageType], true)) {
                    groupRespond(400, ['success' => false, 'message' => 'This attachment type is not supported.']);
                }

                if ($messageType === 'image' || $messageType === 'sticker') {
                    $imageInfo = @getimagesize((string)$mediaUpload['tmp_name']);
                    $expectedMime = match ($extension) {
                        'jpg', 'jpeg' => 'image/jpeg',
                        'png' => 'image/png',
                        'webp' => 'image/webp',
                    };
                    if (
                        !$imageInfo
                        || $detectedMime !== $expectedMime
                        || ($imageInfo['mime'] ?? null) !== $expectedMime
                    ) {
                        groupRespond(400, ['success' => false, 'message' => 'The selected image is invalid or unsupported.']);
                    }
                    $uploadFolder = 'messages';
                } elseif ($messageType === 'video') {
                    $allowedVideoMimes = [
                        'mp4' => ['video/mp4', 'application/mp4'],
                        'mov' => ['video/quicktime'],
                        'webm' => ['video/webm'],
                    ];
                    if (!in_array($detectedMime, $allowedVideoMimes[$extension], true)) {
                        groupRespond(400, ['success' => false, 'message' => 'The selected video is invalid or unsupported.']);
                    }
                    $uploadFolder = 'videos';
                } else {
                    $allowedDocumentMimes = [
                        'pdf' => ['application/pdf'],
                        'txt' => ['text/plain'],
                        'csv' => ['text/plain', 'text/csv', 'application/vnd.ms-excel'],
                        'doc' => ['application/msword', 'application/x-ole-storage'],
                        'docx' => ['application/vnd.openxmlformats-officedocument.wordprocessingml.document', 'application/zip'],
                        'xls' => ['application/vnd.ms-excel', 'application/x-ole-storage'],
                        'xlsx' => ['application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', 'application/zip'],
                        'ppt' => ['application/vnd.ms-powerpoint', 'application/x-ole-storage'],
                        'pptx' => ['application/vnd.openxmlformats-officedocument.presentationml.presentation', 'application/zip'],
                    ];
                    if (!in_array($detectedMime, $allowedDocumentMimes[$extension], true)) {
                        groupRespond(400, ['success' => false, 'message' => 'The selected document is invalid or unsupported.']);
                    }
                    $uploadFolder = 'files';
                }

                $uploadDirectory = dirname(__DIR__) . '/uploads/' . $uploadFolder;
                if (
                    !is_dir($uploadDirectory)
                    && !mkdir($uploadDirectory, 0775, true)
                    && !is_dir($uploadDirectory)
                ) {
                    throw new RuntimeException('Unable to prepare the group attachment directory.');
                }
                $filename = 'group_' . $groupId . '_' . bin2hex(random_bytes(12)) . '.' . $extension;
                $uploadedFilePath = $uploadDirectory . DIRECTORY_SEPARATOR . $filename;
                if (!move_uploaded_file($mediaUpload['tmp_name'], $uploadedFilePath)) {
                    $uploadedFilePath = null;
                    throw new RuntimeException('Unable to save the group attachment.');
                }
                $mediaUrl = 'uploads/' . $uploadFolder . '/' . $filename;
                $mediaName = mb_substr(basename((string)$mediaUpload['name']), 0, 255);
                $mediaMimeType = $detectedMime;
                $mediaSize = (int)$mediaUpload['size'];
                if ($text === '' && $messageType !== 'sticker') {
                    $text = match ($messageType) {
                        'image' => '📷 [Photo]',
                        'video' => '🎬 [Video]',
                        default => '📎 ' . $mediaName,
                    };
                }
            }

            if ($messageType === 'sticker' && $mediaUrl === null && !in_array($text, [
                'love_heart', 'heart_eyes', 'hug', 'kiss', 'rose', 'celebration',
                'sparkle', 'unicorn', 'crown', 'fire', 'teddy_bear', 'laugh',
                'wow', 'thumbs_up', 'please', 'cool', 'sleepy', 'cat_love',
            ], true)) {
                groupRespond(400, ['success' => false, 'message' => 'Choose a valid Vamper sticker.']);
            }
            if ($text === '' && $mediaUrl === null) {
                groupRespond(400, ['success' => false, 'message' => 'Message content is required.']);
            }
            $db->beginTransaction();
            $stmt = $db->prepare(
                'INSERT INTO chat_group_messages
                 (group_id, sender_id, message_type, content, media_url, media_name,
                  media_mime_type, media_size, reply_to_message_id)
                 VALUES (:group_id, :sender_id, :message_type, :content, :media_url, :media_name,
                         :media_mime_type, :media_size, :reply_to)'
            );
            $stmt->execute([
                ':group_id' => $groupId,
                ':sender_id' => $membership['is_anonymous'] ? null : $userId,
                ':message_type' => $messageType,
                ':content' => $text !== '' ? $text : null,
                ':media_url' => $mediaUrl,
                ':media_name' => $mediaName,
                ':media_mime_type' => $mediaMimeType,
                ':media_size' => $mediaSize,
                ':reply_to' => $replyTo,
            ]);
            $messageId = (int)$db->lastInsertId();
            $preview = match ($messageType) {
                'gif' => '🎞️ GIF',
                'sticker' => '✨ Sticker',
                'image' => '📷 Photo',
                'video' => '🎬 Video',
                'file' => '📎 ' . mb_substr($mediaName ?? 'Document', 0, 245),
                default => $text !== '' ? mb_substr($text, 0, 255) : strtoupper($messageType),
            };
            $db->prepare(
                'UPDATE chat_groups SET last_message_id = :message_id, last_message_preview = :preview,
                 last_message_at = UTC_TIMESTAMP(), updated_at = UTC_TIMESTAMP() WHERE id = :group_id'
            )->execute([':message_id' => $messageId, ':preview' => $preview, ':group_id' => $groupId]);
            $db->prepare(
                'UPDATE chat_group_members SET last_read_message_id = :message_id, last_read_at = UTC_TIMESTAMP()
                 WHERE group_id = :group_id AND user_id = :user_id'
            )->execute([':message_id' => $messageId, ':group_id' => $groupId, ':user_id' => $userId]);
            $db->commit();
            $uploadedFilePath = null;
            groupRespond(200, ['success' => true, 'data' => ['id' => $messageId, 'group_id' => $groupId]]);

        case 'sync':
            if (!$membership) groupRespond(403, ['success' => false, 'message' => 'You are not a member of this group.']);
            $afterId = max(0, (int)($data['after_message_id'] ?? 0));
            $changedAfter = gmdate(
                'Y-m-d H:i:s',
                max(0, (int)($data['changed_after'] ?? time() - 5))
            );
            $stmt = $db->prepare(
                'SELECT m.*, u.full_name, u.profile_photo,
                        (SELECT COUNT(*) FROM chat_group_reactions r
                         WHERE r.message_id = m.id) AS reaction_count
                 FROM chat_group_messages m
                 LEFT JOIN users u ON u.id = m.sender_id
                 WHERE m.group_id = :group_id
                   AND (
                       m.id > :after_id
                       OR m.edited_at >= :edited_after
                       OR m.deleted_at >= :deleted_after
                   )
                 ORDER BY m.id ASC LIMIT 100'
            );
            $stmt->execute([
                ':group_id' => $groupId,
                ':after_id' => $afterId,
                ':edited_after' => $changedAfter,
                ':deleted_after' => $changedAfter,
            ]);
            groupRespond(200, [
                'success' => true,
                'data' => $stmt->fetchAll(PDO::FETCH_ASSOC),
                'chat_theme_id' => $group['chat_theme_id'] ?? 'classic',
                'server_time' => time(),
            ]);

        case 'mark_read':
            if (!$membership) groupRespond(403, ['success' => false, 'message' => 'You are not a member of this group.']);
            $messageId = max(0, (int)($data['message_id'] ?? 0));
            $stmt = $db->prepare(
                'UPDATE chat_group_members SET last_read_message_id = GREATEST(last_read_message_id, :message_id),
                 last_read_at = UTC_TIMESTAMP() WHERE group_id = :group_id AND user_id = :user_id'
            );
            $stmt->execute([':message_id' => $messageId, ':group_id' => $groupId, ':user_id' => $userId]);
            if ($messageId > 0) {
                $db->prepare(
                    'INSERT INTO chat_group_message_receipts (message_id, user_id, read_at)
                     VALUES (:message_id, :user_id, UTC_TIMESTAMP())
                     ON DUPLICATE KEY UPDATE read_at = UTC_TIMESTAMP()'
                )->execute([':message_id' => $messageId, ':user_id' => $userId]);
            }
            groupRespond(200, ['success' => true]);

        case 'react':
            if (!$membership) groupRespond(403, ['success' => false, 'message' => 'You are not a member of this group.']);
            $messageId = filter_var($data['message_id'] ?? null, FILTER_VALIDATE_INT);
            $reaction = trim((string)($data['reaction'] ?? ''));
            if (!$messageId) groupRespond(400, ['success' => false, 'message' => 'A valid message is required.']);
            if ($reaction === '') {
                $db->prepare('DELETE FROM chat_group_reactions WHERE message_id = :message_id AND user_id = :user_id')
                   ->execute([':message_id' => $messageId, ':user_id' => $userId]);
            } else {
                if (mb_strlen($reaction) > 32) groupRespond(400, ['success' => false, 'message' => 'Reaction is too long.']);
                $db->prepare(
                    'INSERT IGNORE INTO chat_group_reactions (message_id, user_id, reaction)
                     VALUES (:message_id, :user_id, :reaction)'
                )->execute([':message_id' => $messageId, ':user_id' => $userId, ':reaction' => mb_substr($reaction, 0, 32)]);
            }
            groupRespond(200, ['success' => true]);

        case 'edit_message':
            if (!$membership) groupRespond(403, ['success' => false, 'message' => 'You are not a member of this group.']);
            $messageId = filter_var($data['message_id'] ?? null, FILTER_VALIDATE_INT);
            $text = trim((string)($data['content'] ?? ''));
            if (!$messageId || mb_strlen($text) > 10000) groupRespond(400, ['success' => false, 'message' => 'Invalid message content.']);
            $stmt = $db->prepare(
                'SELECT sender_id, content, message_type, is_deleted
                 FROM chat_group_messages WHERE id = :id AND group_id = :group_id LIMIT 1'
            );
            $stmt->execute([':id' => $messageId, ':group_id' => $groupId]);
            $message = $stmt->fetch(PDO::FETCH_ASSOC);
            if (!$message) groupRespond(404, ['success' => false, 'message' => 'Message not found.']);
            if ((int)$message['is_deleted'] === 1 || $message['message_type'] === 'recalled') {
                groupRespond(409, ['success' => false, 'message' => 'Deleted or recalled messages cannot be edited.']);
            }
            if ((int)$message['sender_id'] !== $userId && !$isAdmin) {
                groupRespond(403, ['success' => false, 'message' => 'You cannot edit this message.']);
            }
            $db->prepare(
                'UPDATE chat_group_messages SET content = :content, is_edited = 1, edited_at = UTC_TIMESTAMP()
                 WHERE id = :id'
            )->execute([':content' => $text, ':id' => $messageId]);
            $db->prepare(
                'INSERT INTO chat_group_message_edits (message_id, editor_id, old_content, new_content)
                 VALUES (:message_id, :editor_id, :old_content, :new_content)'
            )->execute([
                ':message_id' => $messageId,
                ':editor_id' => $userId,
                ':old_content' => $message['content'],
                ':new_content' => $text,
            ]);
            $db->prepare(
                'UPDATE chat_groups SET last_message_preview = :preview
                 WHERE id = :group_id AND last_message_id = :message_id'
            )->execute([
                ':preview' => mb_substr($text, 0, 255),
                ':group_id' => $groupId,
                ':message_id' => $messageId,
            ]);
            groupRespond(200, ['success' => true]);

        case 'recall_message':
            if (!$membership) groupRespond(403, ['success' => false, 'message' => 'You are not a member of this group.']);
            $messageId = filter_var($data['message_id'] ?? null, FILTER_VALIDATE_INT);
            if (!$messageId) groupRespond(400, ['success' => false, 'message' => 'A valid message is required.']);
            $stmt = $db->prepare(
                'SELECT sender_id, message_type, is_deleted
                 FROM chat_group_messages WHERE id = :id AND group_id = :group_id LIMIT 1'
            );
            $stmt->execute([':id' => $messageId, ':group_id' => $groupId]);
            $message = $stmt->fetch(PDO::FETCH_ASSOC);
            if (!$message) groupRespond(404, ['success' => false, 'message' => 'Message not found.']);
            if ((int)$message['sender_id'] !== $userId) {
                groupRespond(403, ['success' => false, 'message' => 'You can only recall your own messages.']);
            }
            if ($message['message_type'] === 'gift') {
                groupRespond(400, ['success' => false, 'message' => 'Gift messages cannot be recalled.']);
            }
            if ((int)$message['is_deleted'] === 1 || $message['message_type'] === 'recalled') {
                groupRespond(409, ['success' => false, 'message' => 'This message has already been recalled or deleted.']);
            }
            $db->beginTransaction();
            $db->prepare(
                'UPDATE chat_group_messages
                 SET message_type = "recalled", content = "[Message recalled]",
                     media_url = NULL, media_name = NULL, media_mime_type = NULL,
                     media_size = NULL, metadata_json = NULL, is_pinned = 0,
                     deleted_at = UTC_TIMESTAMP()
                 WHERE id = :id AND group_id = :group_id'
            )->execute([':id' => $messageId, ':group_id' => $groupId]);
            $db->prepare(
                'DELETE FROM chat_group_pinned_messages
                 WHERE group_id = :group_id AND message_id = :message_id'
            )->execute([':group_id' => $groupId, ':message_id' => $messageId]);
            $db->prepare(
                'DELETE FROM chat_group_reactions WHERE message_id = :message_id'
            )->execute([':message_id' => $messageId]);
            $db->prepare(
                'UPDATE chat_groups SET last_message_preview = "[Message recalled]"
                 WHERE id = :group_id AND last_message_id = :message_id'
            )->execute([':group_id' => $groupId, ':message_id' => $messageId]);
            $db->commit();
            groupRespond(200, ['success' => true]);

        case 'delete_message':
            if (!$membership) groupRespond(403, ['success' => false, 'message' => 'You are not a member of this group.']);
            $messageId = filter_var($data['message_id'] ?? null, FILTER_VALIDATE_INT);
            if (!$messageId) groupRespond(400, ['success' => false, 'message' => 'A valid message is required.']);
            $stmt = $db->prepare('SELECT sender_id FROM chat_group_messages WHERE id = :id AND group_id = :group_id LIMIT 1');
            $stmt->execute([':id' => $messageId, ':group_id' => $groupId]);
            $message = $stmt->fetch(PDO::FETCH_ASSOC);
            if (!$message) groupRespond(404, ['success' => false, 'message' => 'Message not found.']);
            $canDelete = (int)$message['sender_id'] === $userId
                || $isAdmin
                || (int)$membership['can_delete_messages'] === 1;
            if (!$canDelete) groupRespond(403, ['success' => false, 'message' => 'You cannot delete this message.']);
            $db->prepare(
                'UPDATE chat_group_messages
                 SET message_type = "deleted", content = NULL, media_url = NULL,
                     media_name = NULL, media_mime_type = NULL, media_size = NULL,
                     is_deleted = 1, deleted_at = UTC_TIMESTAMP()
                 WHERE id = :id AND group_id = :group_id'
            )->execute([':id' => $messageId, ':group_id' => $groupId]);
            $db->prepare(
                'UPDATE chat_groups SET last_message_preview = "Message deleted"
                 WHERE id = :group_id AND last_message_id = :message_id'
            )->execute([':group_id' => $groupId, ':message_id' => $messageId]);
            groupRespond(200, ['success' => true]);

        case 'pin_message':
        case 'unpin_message':
            if (!$membership) groupRespond(403, ['success' => false, 'message' => 'You are not a member of this group.']);
            if (!$isAdmin && !(int)$membership['can_pin_messages']) {
                groupRespond(403, ['success' => false, 'message' => 'You cannot manage pinned messages.']);
            }
            $messageId = filter_var($data['message_id'] ?? null, FILTER_VALIDATE_INT);
            if (!$messageId) groupRespond(400, ['success' => false, 'message' => 'A valid message is required.']);
            if ($action === 'pin_message') {
                $db->prepare(
                    'INSERT IGNORE INTO chat_group_pinned_messages (group_id, message_id, pinned_by)
                     VALUES (:group_id, :message_id, :user_id)'
                )->execute([':group_id' => $groupId, ':message_id' => $messageId, ':user_id' => $userId]);
                $db->prepare('UPDATE chat_group_messages SET is_pinned = 1 WHERE id = :id AND group_id = :group_id')
                   ->execute([':id' => $messageId, ':group_id' => $groupId]);
            } else {
                $db->prepare('DELETE FROM chat_group_pinned_messages WHERE group_id = :group_id AND message_id = :message_id')
                   ->execute([':group_id' => $groupId, ':message_id' => $messageId]);
                $db->prepare('UPDATE chat_group_messages SET is_pinned = 0 WHERE id = :id AND group_id = :group_id')
                   ->execute([':id' => $messageId, ':group_id' => $groupId]);
            }
            groupRespond(200, ['success' => true]);

        default:
            groupRespond(400, ['success' => false, 'message' => 'Unsupported group action.']);
    }
} catch (Throwable $error) {
    if ($db->inTransaction()) $db->rollBack();
    if ($uploadedFilePath !== null && is_file($uploadedFilePath) && !unlink($uploadedFilePath)) {
        error_log('Unable to remove failed group upload: ' . $uploadedFilePath);
    }
    $requestId = bin2hex(random_bytes(8));
    $diagnosticCode = $error instanceof PDOException
        ? 'SQLSTATE ' . (string)($error->errorInfo[0] ?? $error->getCode())
            . ', driver ' . (string)($error->errorInfo[1] ?? 'unknown')
        : 'PHP ' . get_class($error);
    error_log(
        'Group chat API error [' . $requestId . '] action=' . $action . ': '
        . $error->getMessage()
    );
    groupRespond(500, [
        'success' => false,
        'message' => 'Unable to process the group request. ' . $diagnosticCode
            . '. Reference: ' . $requestId,
        'diagnostic_code' => $diagnosticCode,
        'request_id' => $requestId,
    ]);
}
