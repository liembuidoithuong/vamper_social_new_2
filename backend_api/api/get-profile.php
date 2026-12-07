<?php
require_once '../config/cors.php';
require_once '../config/database.php';
require_once __DIR__ . '/libs/ApiAuth.php';

$database = new Database();
$db = $database->getConnection();

foreach (['active_profile_frame_id', 'active_party_frame_id'] as $column) {
    $columnStmt = $db->query("SHOW COLUMNS FROM users LIKE " . $db->quote($column));
    if ($columnStmt->rowCount() === 0) {
        $db->exec("ALTER TABLE users ADD COLUMN `$column` INT NULL");
    }
}

// Resolve the viewer from the bearer token; client-supplied IDs are not trusted.
$user_id = isset($_GET['user_id']) ? $_GET['user_id'] : null;
$viewer_id = null;
$bearerToken = readBearerToken();
if ($bearerToken !== null) {
    try {
        ensureApiTokensTable($db);
        $viewerStmt = $db->prepare(
            'SELECT t.user_id FROM api_tokens t
             INNER JOIN users u ON u.id = t.user_id AND u.is_active = 1
             LEFT JOIN device_installations d ON d.device_id = t.device_id
            LEFT JOIN device_security_config c ON c.id = 1
             WHERE t.token_hash = :token_hash
               AND t.expires_at > UTC_TIMESTAMP()
               AND (d.is_blocked IS NULL OR d.is_blocked = 0)
              AND (
                  t.device_id IS NOT NULL
                  OR COALESCE(c.enforcement_enabled, 0) = 0
              )
             LIMIT 1'
        );
        $viewerStmt->execute([':token_hash' => hash('sha256', $bearerToken)]);
        $authenticatedViewerId = $viewerStmt->fetchColumn();
        if ($authenticatedViewerId !== false) {
            $viewer_id = (int)$authenticatedViewerId;
        }
    } catch (PDOException $error) {
        error_log('Unable to resolve profile viewer: ' . $error->getMessage());
        http_response_code(500);
        echo json_encode(["success" => false, "message" => "Unable to load profile."]);
        exit;
    }
}

if (empty($user_id)) {
    http_response_code(400);
    echo json_encode(["success" => false, "message" => "User ID is required."]);
    exit;
}

// Check hard block between viewer and target user
if (!empty($viewer_id) && $viewer_id != $user_id) {
    try {
        $db->exec("CREATE TABLE IF NOT EXISTS blocked_users (
            id INT AUTO_INCREMENT PRIMARY KEY,
            blocker_id INT NOT NULL,
            blocked_id INT NOT NULL,
            created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
            UNIQUE KEY unique_block (blocker_id, blocked_id),
            INDEX idx_blocker (blocker_id),
            INDEX idx_blocked (blocked_id)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;");

        $bStmt = $db->prepare("SELECT id FROM blocked_users WHERE (blocker_id = :v AND blocked_id = :u) OR (blocker_id = :u AND blocked_id = :v) LIMIT 1");
        $bStmt->execute([':v' => $viewer_id, ':u' => $user_id]);
        if ($bStmt->rowCount() > 0) {
            http_response_code(403);
            echo json_encode(["success" => false, "is_blocked" => true, "message" => "This profile is unavailable due to user blocking."]);
            exit();
        }
    } catch (Throwable $error) {
        error_log('Unable to verify profile block status: ' . $error->getMessage());
        http_response_code(503);
        echo json_encode(["success" => false, "message" => "Unable to verify profile access."]);
        exit;
    }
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

    $settingsStmt = $db->prepare("SELECT setting_key, setting_value FROM user_settings WHERE user_id = :user_id");
    $settingsStmt->execute([':user_id' => $user_id]);
    $settings = [];
    while ($row = $settingsStmt->fetch(PDO::FETCH_ASSOC)) {
        $settings[$row['setting_key']] = json_decode($row['setting_value'], true);
    }

    $isPrivateProfile = !empty($settings['settings_private_profile']) && (bool)$settings['settings_private_profile'];
    $isSelfProfile = !empty($viewer_id) && (int)$viewer_id === (int)$user_id;
    $isMutualFollower = false;
    if ($isPrivateProfile && !$isSelfProfile && $viewer_id !== null) {
        $mutualFollowStmt = $db->prepare(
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
        $mutualFollowStmt->execute([
            ':viewer_following' => $viewer_id,
            ':profile_user_one' => $user_id,
            ':profile_user_two' => $user_id,
            ':viewer_following_back' => $viewer_id,
        ]);
        $isMutualFollower = (bool)$mutualFollowStmt->fetchColumn();
    }

    if ($isPrivateProfile && !$isSelfProfile && !$isMutualFollower) {
        http_response_code(403);
        echo json_encode([
            "success" => false,
            "message" => "This profile is private.",
            "private_profile" => true
        ]);
        exit;
    }

    // Fetch public user data
    $query = "SELECT u.id, u.full_name, u.profile_photo, u.gender, u.date_of_birth, u.bio,
                     u.location, u.is_verified, u.coins, u.created_at,
                     u.active_profile_frame_id, u.active_party_frame_id,
                     profile_frame.image_url AS active_profile_frame_code,
                     party_frame.image_url AS active_party_frame_code,
                     COALESCE(CAST(JSON_UNQUOTE(JSON_EXTRACT(s.setting_value, '$')) AS UNSIGNED), 1) AS show_online_status
              FROM users u
              LEFT JOIN shop_items profile_frame
                ON profile_frame.id = u.active_profile_frame_id AND profile_frame.type = 'profile_frame'
              LEFT JOIN shop_items party_frame
                ON party_frame.id = u.active_party_frame_id AND party_frame.type = 'party_frame'
              LEFT JOIN user_settings s
                ON s.user_id = u.id AND s.setting_key = 'settings_show_online_status'
              WHERE u.id = :id LIMIT 1";

    $stmt = $db->prepare($query);
    $stmt->bindParam(":id", $user_id);
    $stmt->execute();

    $user = $stmt->fetch(PDO::FETCH_ASSOC);

    if ($user) {
        $user['is_private_profile'] = $isPrivateProfile;
        $user['show_online_status'] = (isset($user['show_online_status']) ? (int)$user['show_online_status'] : 1) === 1;

        http_response_code(200);
        echo json_encode([
            "success" => true,
            "data" => $user
        ]);
    } else {
        http_response_code(404);
        echo json_encode(["success" => false, "message" => "User not found."]);
    }

} catch (PDOException $e) {
    http_response_code(500);
    echo json_encode(["success" => false, "message" => "Database error: " . $e->getMessage()]);
}
?>
