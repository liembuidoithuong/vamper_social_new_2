<?php
require_once '../config/cors.php';
require_once '../config/database.php';
require_once __DIR__ . '/libs/ApiAuth.php';
require_once __DIR__ . '/libs/ProfilePrivacy.php';
require_once __DIR__ . '/libs/UserProfileMedia.php';
require_once __DIR__ . '/libs/ProfileExtras.php';

$database = new Database();
$db = $database->getConnection();
try {
    ensureProfilePrivacySchema($db);
    ensureUserProfileMediaSchema($db);
    ensurePublicUserIdentitySchema($db);
    ensureUserProfileDetailsSchema($db);
} catch (Throwable $error) {
    error_log('Unable to prepare profile data: ' . $error->getMessage());
    http_response_code(500);
    echo json_encode(["success" => false, "message" => "Unable to load profile."]);
    exit;
}

foreach (['active_profile_frame_id', 'active_party_frame_id'] as $column) {
    $columnStmt = $db->query("SHOW COLUMNS FROM users LIKE " . $db->quote($column));
    if ($columnStmt->rowCount() === 0) {
        $db->exec("ALTER TABLE users ADD COLUMN `$column` INT NULL");
    }
}

// Resolve the viewer from the bearer token; client-supplied IDs are not trusted.
$requestedUserId = isset($_GET['user_id']) ? trim((string)$_GET['user_id']) : '';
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

if ($requestedUserId === '') {
    http_response_code(400);
    echo json_encode(["success" => false, "message" => "User ID is required."]);
    exit;
}

try {
    $profileUserId = resolveProfileUserId($db, $requestedUserId);
} catch (Throwable $error) {
    error_log('Unable to resolve profile ID: ' . $error->getMessage());
    http_response_code(500);
    echo json_encode(["success" => false, "message" => "Unable to load profile."]);
    exit;
}
if ($profileUserId === null) {
    http_response_code(400);
    echo json_encode(["success" => false, "message" => "A valid user ID is required."]);
    exit;
}

// Check hard block between viewer and target user
if ($viewer_id !== null && $viewer_id !== $profileUserId) {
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
        $bStmt->execute([':v' => $viewer_id, ':u' => $profileUserId]);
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
    $isPrivateProfile = isProfilePrivate($db, $profileUserId);
    $canViewDetails = !$isPrivateProfile
        || $viewer_id === $profileUserId
        || ($viewer_id !== null && areUsersMutuallyFollowing($db, $viewer_id, $profileUserId));

    $query = "SELECT u.id, u.public_user_id, u.full_name, u.profile_photo, u.gender, u.date_of_birth, u.bio,
                     u.cover_photo, u.location, u.is_verified, u.coins, u.created_at,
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
    $stmt->bindParam(":id", $profileUserId, PDO::PARAM_INT);
    $stmt->execute();

    $user = $stmt->fetch(PDO::FETCH_ASSOC);

    if ($user) {
        $details = getUserProfileDetails($db, $profileUserId);
        $user = array_merge($user, $details);
        if (!$canViewDetails) {
            $user = array_intersect_key($user, array_flip([
                'id',
                'public_user_id',
                'full_name',
                'profile_photo',
                'cover_photo',
                'is_verified',
                'active_profile_frame_code',
                'profile_theme',
                'profile_effect',
            ]));
        } elseif ($viewer_id !== $profileUserId) {
            foreach ([
                'education' => 'show_education',
                'height_cm' => 'show_height',
                'marital_status' => 'show_marital_status',
                'interests' => 'show_interests',
            ] as $field => $visibilityField) {
                if ((int)$user[$visibilityField] !== 1) {
                    unset($user[$field]);
                }
                unset($user[$visibilityField]);
            }
        }
        $user['is_private_profile'] = $isPrivateProfile;
        $user['can_view_profile_details'] = $canViewDetails;
        if ($canViewDetails) {
            $user['show_online_status'] =
                (isset($user['show_online_status']) ? (int)$user['show_online_status'] : 1) === 1;
        }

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
} catch (Throwable $error) {
    error_log('Profile lookup failed: ' . $error->getMessage());
    http_response_code(500);
    echo json_encode(["success" => false, "message" => "Unable to load profile."]);
}
?>
