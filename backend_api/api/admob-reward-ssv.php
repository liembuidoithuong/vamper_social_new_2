<?php
require_once '../config/cors.php';
require_once '../config/database.php';
require_once __DIR__ . '/libs/AdMobRewards.php';

function admobSsvFail(int $status, string $message): void
{
    http_response_code($status);
    echo json_encode(['success' => false, 'message' => $message]);
    exit;
}

try {
    $db = (new Database())->getConnection();
    ensureAdMobRewardSchema($db);
    $rawQuery = (string)($_SERVER['QUERY_STRING'] ?? '');
    $signatureMarker = '&signature=';
    $signaturePosition = strrpos($rawQuery, $signatureMarker);
    if ($signaturePosition === false || !isset($_GET['key_id'], $_GET['signature'])) {
        admobSsvFail(400, 'Invalid callback.');
    }
    $signedPayload = substr($rawQuery, 0, $signaturePosition);
    $keyId = filter_var($_GET['key_id'], FILTER_VALIDATE_INT);
    $signatureEncoded = strtr((string)$_GET['signature'], '-_', '+/');
    $signatureEncoded .= str_repeat('=', (4 - strlen($signatureEncoded) % 4) % 4);
    $signature = base64_decode($signatureEncoded, true);
    if ($keyId === false || $signature === false || $signedPayload === '') admobSsvFail(400, 'Invalid callback signature.');
    $pem = admobVerifierKey($db, (int)$keyId);
    $publicKey = $pem ? openssl_pkey_get_public($pem) : false;
    if ($publicKey === false || openssl_verify($signedPayload, $signature, $publicKey, OPENSSL_ALGO_SHA256) !== 1) {
        admobSsvFail(401, 'Callback signature verification failed.');
    }

    $userId = filter_var($_GET['user_id'] ?? null, FILTER_VALIDATE_INT);
    $rewardAmount = filter_var($_GET['reward_amount'] ?? null, FILTER_VALIDATE_INT);
    $nonce = (string)($_GET['custom_data'] ?? '');
    $transactionId = trim((string)($_GET['transaction_id'] ?? ''));
    $adUnit = trim((string)($_GET['ad_unit'] ?? ''));
    $rewardItem = trim((string)($_GET['reward_item'] ?? ''));
    $timestamp = filter_var($_GET['timestamp'] ?? null, FILTER_VALIDATE_INT);
    if ($userId === false || $rewardAmount === false || !preg_match('/^[a-f0-9]{64}$/D', $nonce)
        || $transactionId === '' || strlen($transactionId) > 160 || $timestamp === false
        || abs(time() - (int)$timestamp) > 86400) {
        admobSsvFail(400, 'Callback fields are invalid or expired.');
    }

    $db->beginTransaction();
    $find = $db->prepare('SELECT * FROM admob_reward_requests WHERE nonce_hash = :nonce_hash FOR UPDATE');
    $find->execute([':nonce_hash' => hash('sha256', $nonce)]);
    $request = $find->fetch(PDO::FETCH_ASSOC);
    if (!$request) {
        $existing = $db->prepare('SELECT request_id FROM admob_reward_requests WHERE transaction_id = :transaction_id LIMIT 1');
        $existing->execute([':transaction_id' => $transactionId]);
        if ($existing->fetchColumn()) {
            $db->commit();
            http_response_code(200);
            echo json_encode(['success' => true, 'message' => 'Already processed.']);
            exit;
        }
        $db->rollBack();
        admobSsvFail(404, 'Reward session not found.');
    }
    if ($request['status'] === 'credited' && hash_equals((string)$request['transaction_id'], $transactionId)) {
        $db->commit();
        http_response_code(200);
        echo json_encode(['success' => true, 'message' => 'Already processed.']);
        exit;
    }
    $requestAdUnit = (string)$request['ad_unit_id'];
    if ($request['status'] !== 'pending'
        || strtotime((string)$request['expires_at']) <= time()
        || (int)$request['user_id'] !== (int)$userId
        || (int)$request['reward_coins'] !== (int)$rewardAmount
        || !hash_equals($requestAdUnit, $adUnit)
        || strcasecmp($rewardItem, 'VPC') !== 0) {
        $db->rollBack();
        admobSsvFail(409, 'Reward callback does not match the active reward session.');
    }

    $balanceQuery = $db->prepare('SELECT coins FROM users WHERE id = :id AND is_active = 1 FOR UPDATE');
    $balanceQuery->execute([':id' => (int)$request['user_id']]);
    $before = $balanceQuery->fetchColumn();
    if ($before === false) {
        $db->rollBack();
        admobSsvFail(404, 'Reward account is unavailable.');
    }
    $after = (int)$before + (int)$request['reward_coins'];
    ensureVpcLedgerTable($db);
    $db->prepare('UPDATE users SET coins = :coins WHERE id = :id')->execute([
        ':coins' => $after, ':id' => (int)$request['user_id'],
    ]);
    $transaction = $db->prepare("INSERT INTO transactions (user_id, amount_usd, coins, gateway, status, created_at)
        VALUES (:user_id, 0, :coins, 'AdMob Rewarded Video', 'completed', NOW())");
    $transaction->execute([':user_id' => (int)$request['user_id'], ':coins' => (int)$request['reward_coins']]);
    recordVpcLedger(
        $db, (int)$request['user_id'], (int)$request['reward_coins'], (int)$before, $after,
        'admob_reward', 'Verified completed rewarded video', $transactionId
    );
    $db->prepare("UPDATE admob_reward_requests SET status = 'credited', transaction_id = :transaction_id,
        credited_at = UTC_TIMESTAMP() WHERE request_id = :request_id")->execute([
            ':transaction_id' => $transactionId, ':request_id' => $request['request_id'],
        ]);
    $db->commit();
    http_response_code(200);
    echo json_encode(['success' => true]);
} catch (Throwable $error) {
    if (isset($db) && $db instanceof PDO && $db->inTransaction()) $db->rollBack();
    error_log('AdMob SSV processing failed: ' . $error->getMessage());
    http_response_code(500);
    echo json_encode(['success' => false, 'message' => 'Reward processing is temporarily unavailable.']);
}
