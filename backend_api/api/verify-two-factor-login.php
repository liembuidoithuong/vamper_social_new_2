<?php
require_once __DIR__ . '/../config/cors.php';
require_once __DIR__ . '/../config/database.php';
require_once __DIR__ . '/libs/ApiAuth.php';
require_once __DIR__ . '/libs/TwoFactorAuth.php';
require_once __DIR__ . '/libs/UserProfileMedia.php';
require_once __DIR__ . '/libs/ProfileExtras.php';

$database = new Database();
$db = $database->getConnection();
ensureUserProfileMediaSchema($db);
$data = json_decode(file_get_contents('php://input'));
$challenge = is_object($data) ? trim((string)($data->challenge_id ?? '')) : '';
$code = is_object($data) ? trim((string)($data->code ?? '')) : '';

if (!preg_match('/^[a-f0-9]{64}$/i', $challenge) || !preg_match('/^\d{6}$/', $code)) {
    http_response_code(400);
    echo json_encode(['success' => false, 'message' => 'A valid challenge and six-digit code are required.']);
    exit();
}

try {
    ensureTwoFactorSchema($db);
    $db->beginTransaction();
    $stmt = $db->prepare(
        'SELECT c.user_id, c.device_id, c.attempts, c.expires_at, c.consumed_at,
                f.secret_ciphertext, f.enabled
         FROM two_factor_login_challenges c
         INNER JOIN user_two_factor f ON f.user_id = c.user_id
         WHERE c.challenge_hash = :challenge_hash
           AND c.expires_at > UTC_TIMESTAMP()
         LIMIT 1 FOR UPDATE'
    );
    $stmt->execute([':challenge_hash' => hash('sha256', $challenge)]);
    $record = $stmt->fetch(PDO::FETCH_ASSOC);
    if (
        !$record
        || $record['consumed_at'] !== null
        || (int)$record['attempts'] >= 5
        || (int)$record['enabled'] !== 1
    ) {
        $db->rollBack();
        http_response_code(401);
        echo json_encode(['success' => false, 'message' => 'This sign-in challenge expired. Sign in again.']);
        exit();
    }

    $secret = decryptTwoFactorSecret((string)$record['secret_ciphertext']);
    if (!verifyTotpCode($secret, $code)) {
        $db->prepare(
            'UPDATE two_factor_login_challenges
             SET attempts = attempts + 1
             WHERE challenge_hash = :challenge_hash'
        )->execute([':challenge_hash' => hash('sha256', $challenge)]);
        $db->commit();
        http_response_code(401);
        echo json_encode(['success' => false, 'message' => 'The authenticator code is incorrect.']);
        exit();
    }

    $db->prepare(
        'UPDATE two_factor_login_challenges
         SET consumed_at = UTC_TIMESTAMP()
         WHERE challenge_hash = :challenge_hash'
    )->execute([':challenge_hash' => hash('sha256', $challenge)]);
    $db->commit();

    $userId = (int)$record['user_id'];
    ensurePublicUserIdentitySchema($db);
    $userStmt = $db->prepare(
        'SELECT u.id, u.public_user_id, u.full_name, u.email, u.role, u.profile_photo, u.cover_photo, u.gender,
                u.date_of_birth, u.bio, u.location, u.is_verified, u.coins,
                u.is_active, u.created_at, u.active_profile_frame_id,
                u.active_party_frame_id,
                profile_frame.image_url AS active_profile_frame_code,
                party_frame.image_url AS active_party_frame_code
         FROM users u
         LEFT JOIN shop_items profile_frame
           ON profile_frame.id = u.active_profile_frame_id AND profile_frame.type = \'profile_frame\'
         LEFT JOIN shop_items party_frame
           ON party_frame.id = u.active_party_frame_id AND party_frame.type = \'party_frame\'
         WHERE u.id = :user_id AND u.is_active = 1 LIMIT 1'
    );
    $userStmt->execute([':user_id' => $userId]);
    $user = $userStmt->fetch(PDO::FETCH_ASSOC);
    if (!$user) {
        http_response_code(403);
        echo json_encode(['success' => false, 'message' => 'This account is unavailable.']);
        exit();
    }
    $token = issueApiToken(
        $db,
        $userId,
        $record['device_id'] !== null ? (string)$record['device_id'] : null
    );
    echo json_encode([
        'success' => true,
        'message' => 'Login successful.',
        'data' => ['user' => $user, 'token' => $token],
    ]);
} catch (Throwable $error) {
    if ($db->inTransaction()) {
        $db->rollBack();
    }
    error_log('Two-factor login verification failed: ' . $error->getMessage());
    http_response_code(500);
    echo json_encode(['success' => false, 'message' => 'Unable to verify the authenticator code.']);
}
