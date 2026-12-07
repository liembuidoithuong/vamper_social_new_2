<?php
require_once '../config/cors.php';
require_once '../config/database.php';
require_once __DIR__ . '/libs/ApiAuth.php';

$database = new Database();
$db = $database->getConnection();

$user_id = authenticateApiUser($db, false, true);

try {
    // Ensure notifications table exists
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
    $settingsStmt = $db->prepare(
        "SELECT setting_key, setting_value FROM user_settings
         WHERE user_id = :user_id
           AND setting_key IN (
             'settings_push_notifications',
             'settings_match_notifications',
             'settings_party_notifications'
           )"
    );
    $settingsStmt->execute([':user_id' => $user_id]);
    $notificationSettings = [
        'settings_push_notifications' => true,
        'settings_match_notifications' => true,
        'settings_party_notifications' => true,
    ];
    foreach ($settingsStmt->fetchAll(PDO::FETCH_ASSOC) as $setting) {
        $decoded = json_decode((string)$setting['setting_value'], true);
        if (is_bool($decoded)) {
            $notificationSettings[$setting['setting_key']] = $decoded;
        }
    }

    $stmt = $db->prepare("SELECT id, sender_id, type, title, body, is_read, created_at
                          FROM notifications
                          WHERE user_id = :uid AND is_read = 0
                          ORDER BY created_at DESC, id DESC");
    $stmt->execute([':uid' => $user_id]);
    $notifications = $stmt->fetchAll(PDO::FETCH_ASSOC);

    $alwaysDeliverTypes = [
        'account_warning',
        'account_locked',
        'account_unlocked',
        'comment_moderation_review',
        'comment_moderation_approved',
    ];
    $notifications = array_values(array_filter(
        $notifications,
        static function (array $notification) use ($notificationSettings, $alwaysDeliverTypes): bool {
            $type = (string)$notification['type'];
            if (in_array($type, $alwaysDeliverTypes, true)) {
                return true;
            }
            if (!$notificationSettings['settings_push_notifications']) {
                return false;
            }
            if ($type === 'follow' && !$notificationSettings['settings_match_notifications']) {
                return false;
            }
            $isPartyGift = $type === 'party_gift'
                || (
                    $type === 'gift'
                    && str_contains((string)$notification['body'], ' in a Party')
                );
            if (
                (str_starts_with($type, 'party') || $isPartyGift)
                && !$notificationSettings['settings_party_notifications']
            ) {
                return false;
            }
            return true;
        }
    ));

    // The app polls this endpoint; consumed notifications should appear once.
    $upd = $db->prepare("UPDATE notifications SET is_read = 1 WHERE user_id = :uid AND is_read = 0");
    $upd->execute([':uid' => $user_id]);

    http_response_code(200);
    echo json_encode([
        "success" => true,
        "data" => $notifications
    ]);

} catch (PDOException $e) {
    http_response_code(500);
    echo json_encode(["success" => false, "message" => "Database error: " . $e->getMessage()]);
}
?>
