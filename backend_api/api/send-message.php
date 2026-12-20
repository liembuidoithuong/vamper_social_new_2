<?php
require_once '../config/cors.php';
require_once '../config/database.php';
require_once __DIR__ . '/libs/ApiAuth.php';

$database = new Database();
$db = $database->getConnection();
$authenticatedUserId = authenticateApiUser($db);

function iniSizeInBytes(string $value): int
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

$contentType = strtolower($_SERVER['CONTENT_TYPE'] ?? '');
$contentLength = (int)($_SERVER['CONTENT_LENGTH'] ?? 0);
$postMaxSize = ini_get('post_max_size') ?: '0';
$postMaxBytes = iniSizeInBytes($postMaxSize);
if (
    str_starts_with($contentType, 'multipart/form-data')
    && $postMaxBytes > 0
    && $contentLength > $postMaxBytes
    && empty($_POST)
    && empty($_FILES)
) {
    http_response_code(413);
    echo json_encode([
        "success" => false,
        "message" => "This upload exceeds the server's post_max_size limit ({$postMaxSize}). Increase PHP upload limits and try again."
    ]);
    exit();
}

$is_multipart = str_starts_with($contentType, 'multipart/form-data')
    || isset($_FILES['image']) || isset($_FILES['video'])
    || isset($_FILES['gif']) || isset($_FILES['media']);
$sender_id = $is_multipart ? ($_POST['sender_id'] ?? null) : null;
$receiver_id = $is_multipart ? ($_POST['receiver_id'] ?? null) : null;
$content = $is_multipart ? ($_POST['content'] ?? '') : null;
$conversation_id = $is_multipart ? ($_POST['conversation_id'] ?? null) : null;
$reply_to = $is_multipart ? ($_POST['reply_to'] ?? null) : null;
$requested_message_type = $is_multipart
    ? (is_string($_POST['message_type'] ?? null) ? $_POST['message_type'] : 'text')
    : 'text';

if (!$is_multipart) {
    $data = json_decode(file_get_contents("php://input"));
    $sender_id = $data->sender_id ?? null;
    $receiver_id = $data->receiver_id ?? null;
    $content = $data->content ?? '';
    $conversation_id = $data->conversation_id ?? null;
    $reply_to = $data->reply_to ?? null;
    $requested_message_type = is_string($data->message_type ?? null)
        ? $data->message_type
        : 'text';
}

if (empty($sender_id) || empty($receiver_id)) {
    http_response_code(400);
    echo json_encode(["success" => false, "message" => "Sender ID and Receiver ID are required."]);
    exit();
}

if ((int)$sender_id !== $authenticatedUserId) {
    http_response_code(403);
    echo json_encode(["success" => false, "message" => "Sender does not match the authenticated user."]);
    exit();
}

$stickerIds = [
    'love_heart',
    'heart_eyes',
    'hug',
    'kiss',
    'rose',
    'celebration',
    'sparkle',
    'unicorn',
    'crown',
    'fire',
    'teddy_bear',
    'laugh',
    'wow',
    'thumbs_up',
    'please',
    'cool',
    'sleepy',
    'cat_love',
];
if (
    $requested_message_type !== 'text'
    && $requested_message_type !== 'sticker'
    && $requested_message_type !== 'gif'
    && $requested_message_type !== 'image'
    && $requested_message_type !== 'video'
    && $requested_message_type !== 'media'
) {
    http_response_code(400);
    echo json_encode(["success" => false, "message" => "Unsupported message type."]);
    exit();
}
if (
    $requested_message_type === 'sticker'
    && (!is_string($content) || !in_array($content, $stickerIds, true))
) {
    http_response_code(400);
    echo json_encode(["success" => false, "message" => "Choose a valid Vamper sticker."]);
    exit();
}

try {
    $db->exec("CREATE TABLE IF NOT EXISTS user_settings (
        id INT AUTO_INCREMENT PRIMARY KEY,
        user_id INT NOT NULL,
        setting_key VARCHAR(100) NOT NULL,
        setting_value JSON NULL,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        UNIQUE KEY unique_user_setting (user_id, setting_key),
        KEY idx_user_id (user_id)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");

    $settingsStmt = $db->prepare("SELECT setting_value FROM user_settings WHERE user_id = :user_id AND setting_key = 'settings_allow_messages' LIMIT 1");
    $settingsStmt->execute([':user_id' => (int)$receiver_id]);
    $allowMessagesSetting = $settingsStmt->fetchColumn();
    $allowMessages = true;

    if ($allowMessagesSetting !== false && $allowMessagesSetting !== null) {
        $allowMessages = (bool)json_decode($allowMessagesSetting, true);
    }

    if ((int)$sender_id !== (int)$receiver_id && !$allowMessages) {
        http_response_code(403);
        echo json_encode([
            "success" => false,
            "message" => "This user does not accept direct messages at the moment."
        ]);
        exit();
    }
    // 1. Ensure conversation exists
    if (empty($conversation_id)) {
        $u1 = min(intval($sender_id), intval($receiver_id));
        $u2 = max(intval($sender_id), intval($receiver_id));

        $cStmt = $db->prepare("SELECT id FROM conversations WHERE user1_id = :u1 AND user2_id = :u2 LIMIT 1");
        $cStmt->execute([':u1' => $u1, ':u2' => $u2]);

        if ($cStmt->rowCount() > 0) {
            $conversation_id = $cStmt->fetchColumn();
        } else {
            $insStmt = $db->prepare("INSERT INTO conversations (user1_id, user2_id, updated_at) VALUES (:u1, :u2, NOW())");
            $insStmt->execute([':u1' => $u1, ':u2' => $u2]);
            $conversation_id = $db->lastInsertId();
        }
    }

    $conversationStmt = $db->prepare(
        'SELECT COUNT(*) FROM conversations
         WHERE id = :cid
           AND ((user1_id = :sender AND user2_id = :receiver)
             OR (user1_id = :receiver AND user2_id = :sender))'
    );
    $conversationStmt->execute([
        ':cid' => $conversation_id,
        ':sender' => (int)$sender_id,
        ':receiver' => (int)$receiver_id,
    ]);
    if ((int)$conversationStmt->fetchColumn() === 0) {
        http_response_code(403);
        echo json_encode(["success" => false, "message" => "Conversation participants do not match."]);
        exit();
    }

    $message_type = $requested_message_type;
    $media_url = null;

    // 2. Handle Media Upload (Image or Video)
    $uploaded_file = $_FILES['gif'] ?? ($_FILES['image'] ?? ($_FILES['video'] ?? ($_FILES['media'] ?? null)));
    $is_gif = isset($_FILES['gif']);
    if (
        $is_multipart
        && in_array($requested_message_type, ['gif', 'image', 'video', 'media'], true)
        && $uploaded_file === null
    ) {
        http_response_code(400);
        echo json_encode([
            "success" => false,
            "message" => "No file was received. Please select the sticker or GIF again."
        ]);
        exit();
    }
    if ($is_multipart && $uploaded_file) {
        if ($uploaded_file['error'] !== UPLOAD_ERR_OK) {
            $uploadErrorMessage = match ($uploaded_file['error']) {
                UPLOAD_ERR_INI_SIZE => "This file exceeds the server's upload_max_filesize limit (" . (ini_get('upload_max_filesize') ?: 'unknown') . "). Increase the PHP upload limits and try again.",
                UPLOAD_ERR_FORM_SIZE => "This file exceeds the form's upload size limit.",
                UPLOAD_ERR_PARTIAL => "The upload was interrupted. Check your connection and try again.",
                UPLOAD_ERR_NO_FILE => "No file was received. Please select the sticker or GIF again.",
                UPLOAD_ERR_NO_TMP_DIR => "The server is missing its temporary upload directory. Contact the server administrator.",
                UPLOAD_ERR_CANT_WRITE => "The server could not save the uploaded file. Contact the server administrator.",
                UPLOAD_ERR_EXTENSION => "A server extension stopped the upload. Contact the server administrator.",
                default => "The media upload did not complete. Please try again.",
            };
            http_response_code(
                in_array($uploaded_file['error'], [UPLOAD_ERR_INI_SIZE, UPLOAD_ERR_FORM_SIZE], true)
                    ? 413
                    : 400
            );
            echo json_encode(["success" => false, "message" => $uploadErrorMessage]);
            exit();
        }

        $is_video = isset($_FILES['video']) || (isset($_FILES['media']) && strpos($uploaded_file['type'], 'video') !== false);
        $max_size = $is_video ? (15 * 1024 * 1024) : ($is_gif ? (10 * 1024 * 1024) : (5 * 1024 * 1024));

        if ($uploaded_file['size'] > $max_size) {
            http_response_code(400);
            $sizeMessage = $is_video
                ? "Video too large. Max size is 15MB."
                : ($is_gif ? "GIF too large. Max size is 10MB." : "Image too large. Max size is 5MB.");
            echo json_encode(["success" => false, "message" => $sizeMessage]);
            exit();
        }

        // Do not trust the keyboard/provider filename or its declared MIME type.
        // Gboard and other keyboards may provide opaque filenames for stickers.
        $detectedMime = (new finfo(FILEINFO_MIME_TYPE))->file($uploaded_file['tmp_name']);
        $allowedImageTypes = [
            'image/jpeg' => 'jpg',
            'image/png' => 'png',
            'image/webp' => 'webp',
            'image/gif' => 'gif',
        ];
        $extension = strtolower(pathinfo($uploaded_file['name'], PATHINFO_EXTENSION));
        if ($is_gif) {
            $signature = file_get_contents($uploaded_file['tmp_name'], false, null, 0, 6);
            if (
                $detectedMime !== 'image/gif'
                || !in_array($signature, ['GIF87a', 'GIF89a'], true)
            ) {
                http_response_code(400);
                echo json_encode(["success" => false, "message" => "The selected file is not a valid GIF."]);
                exit();
            }
            $extension = 'gif';
        } elseif (!$is_video) {
            if (!isset($allowedImageTypes[$detectedMime])) {
                http_response_code(400);
                echo json_encode(["success" => false, "message" => "This sticker or image format is not supported. Use JPEG, PNG, WebP, or GIF."]);
                exit();
            }
            // A keyboard may provide a GIF as an image attachment. Preserve it
            // as an animated GIF instead of saving it with an unrelated suffix.
            $extension = $allowedImageTypes[$detectedMime];
            if ($detectedMime === 'image/gif') {
                $is_gif = true;
                $message_type = 'gif';
            }
        } else {
            $extension = preg_replace('/[^a-z0-9]/', '', $extension);
            if ($extension === '') $extension = 'mp4';
        }

        $upload_dir = $is_video ? '../uploads/videos/' : '../uploads/messages/';
        if (!is_dir($upload_dir) && !mkdir($upload_dir, 0777, true) && !is_dir($upload_dir)) {
            throw new RuntimeException('Unable to prepare the message upload directory.');
        }

        $prefix = $is_video ? 'vid_' : 'msg_';
        $filename = $prefix . $sender_id . '_' . uniqid() . '.' . $extension;
        $target_path = $upload_dir . $filename;

        if (!is_uploaded_file($uploaded_file['tmp_name']) || !move_uploaded_file($uploaded_file['tmp_name'], $target_path)) {
            throw new RuntimeException('The server could not save the attachment. Check write access to the message uploads folder and try again.');
        }
        $message_type = $is_video ? 'video' : ($is_gif ? 'gif' : 'image');
        $media_url = ($is_video ? 'uploads/videos/' : 'uploads/messages/') . $filename;
        if (empty($content)) {
            $content = $is_video ? '🎬 [Video]' : ($is_gif ? '🎞️ [GIF]' : '📷 [Photo]');
        }
    }

    if (empty($content) && empty($media_url)) {
        http_response_code(400);
        echo json_encode(["success" => false, "message" => "Message content or media required."]);
        exit();
    }

    // Ensure reply_to and reaction columns exist safely
    try {
        $colCheck = $db->query("SHOW COLUMNS FROM messages LIKE 'reply_to'");
        if ($colCheck->rowCount() == 0) {
            $db->exec("ALTER TABLE messages ADD COLUMN reply_to TEXT NULL");
        }
        $colCheck2 = $db->query("SHOW COLUMNS FROM messages LIKE 'reaction'");
        if ($colCheck2->rowCount() == 0) {
            $db->exec("ALTER TABLE messages ADD COLUMN reaction VARCHAR(50) NULL");
        }
    } catch (Exception $e) {}

    // 3. Insert Message
    $msgStmt = $db->prepare("INSERT INTO messages (conversation_id, sender_id, receiver_id, message_type, content, media_url, reply_to, is_read, created_at)
                             VALUES (:cid, :sid, :rid, :mtype, :content, :media, :reply_to, 0, NOW())");
    $msgStmt->execute([
        ':cid' => $conversation_id,
        ':sid' => $sender_id,
        ':rid' => $receiver_id,
        ':mtype' => $message_type,
        ':content' => $content,
        ':media' => $media_url,
        ':reply_to' => $reply_to
    ]);

    $message_id = $db->lastInsertId();

    // Insert notification for receiver
    try {
        $db->exec("CREATE TABLE IF NOT EXISTS notifications (
            id INT AUTO_INCREMENT PRIMARY KEY,
            user_id INT NOT NULL,
            sender_id INT NULL,
            type VARCHAR(50) NOT NULL,
            title VARCHAR(255) NOT NULL,
            body TEXT NOT NULL,
            is_read INT DEFAULT 0,
            created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
            INDEX idx_user (user_id)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;");

        $notifStmt = $db->prepare("INSERT INTO notifications (user_id, sender_id, type, title, body, is_read, created_at)
                                   VALUES (:uid, :sid, 'message', 'New Message', 'You received a new message!', 0, NOW())");
        $notifStmt->execute([':uid' => $receiver_id, ':sid' => $sender_id]);
    } catch (Exception $e) {}

    // 4. Update Conversation's last_message and updated_at
    $last_snippet = match ($message_type) {
        'image' => '📷 [Photo]',
        'video' => '🎬 [Video]',
        'gif' => '🎞️ [GIF]',
        'sticker' => '✨ Sticker',
        default => $content,
    };
    $updConv = $db->prepare("UPDATE conversations SET last_message = :snippet, updated_at = NOW() WHERE id = :cid");
    $updConv->execute([':snippet' => $last_snippet, ':cid' => $conversation_id]);

    http_response_code(200);
    echo json_encode([
        "success" => true,
        "message" => "Message sent!",
        "data" => [
            "id" => (int)$message_id,
            "conversation_id" => (int)$conversation_id,
            "sender_id" => (int)$sender_id,
            "receiver_id" => (int)$receiver_id,
            "message_type" => $message_type,
            "content" => $content,
            "media_url" => $media_url,
            "reply_to" => $reply_to,
            "is_read" => 0,
            "created_at" => date('Y-m-d H:i:s')
        ]
    ]);

} catch (Exception $e) {
    http_response_code(500);
    echo json_encode(["success" => false, "message" => "Database error: " . $e->getMessage()]);
}
?>
