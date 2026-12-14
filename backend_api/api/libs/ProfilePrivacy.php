<?php

function ensureProfilePrivacySchema(PDO $db): void
{
    static $schemaReady = false;
    if ($schemaReady) {
        return;
    }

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
    $schemaReady = true;
}

function isProfilePrivate(PDO $db, int $userId): bool
{
    ensureProfilePrivacySchema($db);
    $stmt = $db->prepare(
        "SELECT setting_value FROM user_settings
         WHERE user_id = :user_id AND setting_key = 'settings_private_profile'
         LIMIT 1"
    );
    $stmt->execute([':user_id' => $userId]);
    $value = json_decode((string)$stmt->fetchColumn(), true);
    return $value === true || $value === 1 || $value === '1';
}

function areUsersMutuallyFollowing(PDO $db, int $viewerId, int $profileUserId): bool
{
    $stmt = $db->prepare(
        'SELECT
            EXISTS(
                SELECT 1 FROM follows
                WHERE follower_id = :viewer_following
                  AND followed_id = :profile_user_one
            )
            AND EXISTS(
                SELECT 1 FROM follows
                WHERE follower_id = :profile_user_two
                  AND followed_id = :viewer_following_back
            )'
    );
    $stmt->execute([
        ':viewer_following' => $viewerId,
        ':profile_user_one' => $profileUserId,
        ':profile_user_two' => $profileUserId,
        ':viewer_following_back' => $viewerId,
    ]);
    return (bool)$stmt->fetchColumn();
}

function canViewProfileDetails(PDO $db, int $profileUserId, ?int $viewerId): bool
{
    if ($viewerId === $profileUserId || !isProfilePrivate($db, $profileUserId)) {
        return true;
    }

    return $viewerId !== null
        && areUsersMutuallyFollowing($db, $viewerId, $profileUserId);
}
