<?php
require_once '../config/cors.php';
require_once '../config/database.php';
require_once __DIR__ . '/libs/ApiAuth.php';
require_once __DIR__ . '/libs/TwoFactorAuth.php';
require_once __DIR__ . '/libs/UserProfileMedia.php';
require_once __DIR__ . '/libs/ProfileExtras.php';

$database = new Database();
$db = $database->getConnection();
ensureUserProfileMediaSchema($db);

$data = json_decode(file_get_contents("php://input"));

$email = isset($data->email) ? strtolower(trim((string)$data->email)) : '';
$full_name = isset($data->full_name) ? trim((string)$data->full_name) : 'Vamper User';
$provider = isset($data->provider) ? trim((string)$data->provider) : 'google';
$social_id = isset($data->social_id) ? trim((string)$data->social_id) : '';
$photo_url = isset($data->photo_url) ? trim((string)$data->photo_url) : null;
$deviceId = normalizeDeviceId($data->device_id ?? null);

if (empty($email)) {
    http_response_code(400);
    echo json_encode(["success" => false, "message" => "Email is required for social sign-in."]);
    exit();
}
try {
    ensurePublicUserIdentitySchema($db);
    // 1. Check if user already exists
    $stmt = $db->prepare("SELECT id, public_user_id, full_name, email, role, gender, date_of_birth, profile_photo, cover_photo, coins, is_active, is_verified, created_at FROM users WHERE email = :email LIMIT 1");
    $stmt->bindParam(':email', $email);
    $stmt->execute();

    if ($stmt->rowCount() > 0) {
        // User exists -> Log in
        $user = $stmt->fetch(PDO::FETCH_ASSOC);

        if ($user['is_active'] == 0) {
            http_response_code(403);
            echo json_encode(["success" => false, "message" => "Your account has been deactivated."]);
            exit();
        }

        // Update photo if missing
        if (empty($user['profile_photo']) && !empty($photo_url)) {
            $upd = $db->prepare("UPDATE users SET profile_photo = :photo, is_verified = 1 WHERE id = :id");
            $upd->execute([':photo' => $photo_url, ':id' => $user['id']]);
            $user['profile_photo'] = $photo_url;
        }

        if (isTwoFactorEnabled($db, (int)$user['id'])) {
            $challenge = createTwoFactorLoginChallenge(
                $db,
                (int)$user['id'],
                $deviceId
            );
            echo json_encode([
                'success' => true,
                'requires_two_factor' => true,
                'challenge_id' => $challenge,
                'is_new_user' => false,
                'message' => 'Enter the code from your authenticator app.',
            ]);
            exit();
        }

        // User is only considered "new" if they haven't completed their gender/birthdate yet
        $is_new_user = empty($user['gender']);

        $token = issueApiToken($db, (int)$user['id'], $deviceId);

        http_response_code(200);
        echo json_encode([
            "success" => true,
            "is_new_user" => $is_new_user,
            "message" => "Logged in successfully via " . ucfirst($provider),
            "data" => [
                "user" => $user,
                "token" => $token
            ]
        ]);

    } else {
        // User does not exist -> Auto-Register brand NEW social user
        try {
            beginDeviceAccountRegistration($db, $deviceId);
        } catch (DomainException $e) {
            if ($db->inTransaction()) {
                $db->rollBack();
            }
            http_response_code(429);
            echo json_encode(["success" => false, "message" => $e->getMessage()]);
            exit();
        }

        $randomPass = password_hash(uniqid($provider . '_', true), PASSWORD_DEFAULT);

        $ins = $db->prepare("INSERT INTO users (full_name, email, password, role, profile_photo, coins, is_active, is_verified, created_at)
                             VALUES (:name, :email, :pass, 'user', :photo, 10, 1, 1, NOW())");
        $ins->execute([
            ':name' => $full_name,
            ':email' => $email,
            ':pass' => $randomPass,
            ':photo' => $photo_url
        ]);

        $new_id = $db->lastInsertId();
        assignPublicUserId($db, (int)$new_id);
        linkUserToDevice($db, (int)$new_id, $deviceId);
        $db->commit();

        $stmt_user = $db->prepare("SELECT id, public_user_id, full_name, email, role, gender, profile_photo, cover_photo, coins, is_active, is_verified, created_at FROM users WHERE id = :id LIMIT 1");
        $stmt_user->execute([':id' => $new_id]);
        $newUser = $stmt_user->fetch(PDO::FETCH_ASSOC);

        $token = issueApiToken($db, (int)$new_id, $deviceId);

        http_response_code(200);
        echo json_encode([
            "success" => true,
            "is_new_user" => true,
            "message" => "Account created via " . ucfirst($provider) . ". Please complete your profile!",
            "data" => [
                "user" => $newUser,
                "token" => $token
            ]
        ]);
    }

} catch (DomainException $e) {
    http_response_code(403);
    echo json_encode(["success" => false, "message" => $e->getMessage()]);
} catch (Throwable $e) {
    if ($db->inTransaction()) {
        $db->rollBack();
    }
    error_log('Social login failed: ' . $e->getMessage());
    http_response_code(500);
    echo json_encode(["success" => false, "message" => "Unable to complete social sign-in."]);
}
?>
