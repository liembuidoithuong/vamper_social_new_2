<?php
require_once __DIR__ . '/../config/cors.php';
require_once __DIR__ . '/../config/database.php';
require_once __DIR__ . '/libs/ApiAuth.php';
require_once __DIR__ . '/libs/TwoFactorAuth.php';

$database = new Database();
$db = $database->getConnection();
$userId = authenticateApiUser($db);
ensureTwoFactorSchema($db);

if ($_SERVER['REQUEST_METHOD'] === 'GET') {
    $stmt = $db->prepare(
        'SELECT enabled FROM user_two_factor WHERE user_id = :user_id LIMIT 1'
    );
    $stmt->execute([':user_id' => $userId]);
    echo json_encode([
        'success' => true,
        'data' => ['enabled' => (int)$stmt->fetchColumn() === 1],
    ]);
    exit();
}

$data = json_decode(file_get_contents('php://input'));
$action = is_object($data) ? (string)($data->action ?? '') : '';
$code = is_object($data) ? trim((string)($data->code ?? '')) : '';

try {
    if ($action === 'begin_setup') {
        if (isTwoFactorEnabled($db, $userId)) {
            http_response_code(409);
            echo json_encode([
                'success' => false,
                'message' => 'Disable the current authenticator before setting up another one.',
            ]);
            exit();
        }
        $secret = generateTwoFactorSecret();
        $encryptedSecret = encryptTwoFactorSecret($secret);
        $stmt = $db->prepare(
            'INSERT INTO user_two_factor
                (user_id, enabled, pending_secret_ciphertext, pending_expires_at)
             VALUES (:user_id, 0, :secret, DATE_ADD(UTC_TIMESTAMP(), INTERVAL 15 MINUTE))
             ON DUPLICATE KEY UPDATE
                pending_secret_ciphertext = VALUES(pending_secret_ciphertext),
                pending_expires_at = VALUES(pending_expires_at),
                updated_at = UTC_TIMESTAMP()'
        );
        $stmt->execute([':user_id' => $userId, ':secret' => $encryptedSecret]);
        echo json_encode([
            'success' => true,
            'data' => ['secret' => $secret],
        ]);
        exit();
    }

    if ($action === 'enable') {
        $stmt = $db->prepare(
            'SELECT pending_secret_ciphertext
             FROM user_two_factor
             WHERE user_id = :user_id
               AND pending_expires_at > UTC_TIMESTAMP()
             LIMIT 1'
        );
        $stmt->execute([':user_id' => $userId]);
        $pendingSecret = $stmt->fetchColumn();
        if (!is_string($pendingSecret) || $pendingSecret === '') {
            http_response_code(400);
            echo json_encode(['success' => false, 'message' => 'Authenticator setup expired. Start setup again.']);
            exit();
        }
        $secret = decryptTwoFactorSecret($pendingSecret);
        if (!verifyTotpCode($secret, $code)) {
            http_response_code(400);
            echo json_encode(['success' => false, 'message' => 'The authenticator code is incorrect.']);
            exit();
        }
        $update = $db->prepare(
            'UPDATE user_two_factor
             SET enabled = 1, secret_ciphertext = pending_secret_ciphertext,
                 pending_secret_ciphertext = NULL, pending_expires_at = NULL,
                 updated_at = UTC_TIMESTAMP()
             WHERE user_id = :user_id AND enabled = 0'
        );
        $update->execute([':user_id' => $userId]);
        if ($update->rowCount() !== 1) {
            http_response_code(409);
            echo json_encode([
                'success' => false,
                'message' => 'An authenticator is already enabled for this account.',
            ]);
            exit();
        }
        echo json_encode(['success' => true, 'message' => 'Two-factor authentication enabled.']);
        exit();
    }

    if ($action === 'disable') {
        $stmt = $db->prepare(
            'SELECT secret_ciphertext, enabled
             FROM user_two_factor WHERE user_id = :user_id LIMIT 1'
        );
        $stmt->execute([':user_id' => $userId]);
        $settings = $stmt->fetch(PDO::FETCH_ASSOC);
        if (
            !$settings
            || (int)$settings['enabled'] !== 1
            || !is_string($settings['secret_ciphertext'])
            || !verifyTotpCode(decryptTwoFactorSecret($settings['secret_ciphertext']), $code)
        ) {
            http_response_code(401);
            echo json_encode(['success' => false, 'message' => 'The authenticator code is incorrect.']);
            exit();
        }
        $update = $db->prepare(
            'UPDATE user_two_factor
             SET enabled = 0, secret_ciphertext = NULL,
                 pending_secret_ciphertext = NULL, pending_expires_at = NULL,
                 updated_at = UTC_TIMESTAMP()
             WHERE user_id = :user_id'
        );
        $update->execute([':user_id' => $userId]);
        echo json_encode(['success' => true, 'message' => 'Two-factor authentication disabled.']);
        exit();
    }

    http_response_code(400);
    echo json_encode(['success' => false, 'message' => 'Unsupported two-factor action.']);
} catch (RuntimeException $error) {
    error_log('Two-factor configuration error: ' . $error->getMessage());
    http_response_code(503);
    echo json_encode([
        'success' => false,
        'message' => 'Two-factor setup is unavailable. The server must configure its encryption key.',
    ]);
} catch (Throwable $error) {
    error_log('Two-factor request failed: ' . $error->getMessage());
    http_response_code(500);
    echo json_encode(['success' => false, 'message' => 'Unable to update two-factor authentication.']);
}
