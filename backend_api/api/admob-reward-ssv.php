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

function admobSsvTimestampSeconds(int $timestamp): ?int
{
    if ($timestamp <= 0) return null;

    // AdMob SSV timestamp examples use microsecond-sized values, while some
    // integrations/documentation describe the field as milliseconds. Accept
    // both forms and normalize before comparing with PHP's epoch seconds.
    if ($timestamp >= 100_000_000_000_000) return intdiv($timestamp, 1_000_000);
    if ($timestamp >= 100_000_000_000) return intdiv($timestamp, 1_000);

    // Also accept a seconds value from older/test integrations.
    if ($timestamp >= 1_000_000_000) return $timestamp;
    return null;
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

    // AdMob's "Verify URL" tool sends a signed probe without the app's
    // per-view user_id/custom_data. Acknowledge that probe so AdMob can save
    // the callback URL, but never grant a reward without a matching session.
    if (!isset($_GET['user_id'], $_GET['custom_data'])) {
        error_log('AdMob SSV verification probe acknowledged without reward.');
        http_response_code(200);
        echo json_encode(['success' => true, 'message' => 'Callback URL verified; no reward session was supplied.']);
        exit;
    }

    $userId = filter_var($_GET['user_id'] ?? null, FILTER_VALIDATE_INT);
    $rewardAmount = filter_var($_GET['reward_amount'] ?? null, FILTER_VALIDATE_INT);
    $nonce = (string)($_GET['custom_data'] ?? '');
    $transactionId = trim((string)($_GET['transaction_id'] ?? ''));
    $adUnit = trim((string)($_GET['ad_unit'] ?? ''));
    $rewardItem = trim((string)($_GET['reward_item'] ?? ''));
    $timestamp = filter_var($_GET['timestamp'] ?? null, FILTER_VALIDATE_INT);
    $timestampSeconds = $timestamp === false
        ? null
        : admobSsvTimestampSeconds((int)$timestamp);
    if ($userId === false || $rewardAmount === false || !preg_match('/^[a-f0-9]{64}$/D', $nonce)
        || $transactionId === '' || strlen($transactionId) > 160 || $timestampSeconds === null
        || abs(time() - $timestampSeconds) > 86400) {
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
    // AdMob documents `ad_unit` in the SSV callback as the unit's numeric ID;
    // some callback paths provide the full ca-app-pub-.../ID form. The
    // callback is already signature-verified and bound to this session nonce,
    // so accept either representation of the same configured unit.
    $unitSeparator = strrpos($requestAdUnit, '/');
    $requestAdUnitId = $unitSeparator === false
        ? $requestAdUnit
        : substr($requestAdUnit, $unitSeparator + 1);
    $adUnitMatches = hash_equals($requestAdUnit, $adUnit)
        || ($requestAdUnitId !== '' && hash_equals($requestAdUnitId, $adUnit));
    if ($request['status'] !== 'pending'
        || strtotime((string)$request['expires_at']) <= time()
        || (int)$request['user_id'] !== (int)$userId
        || (int)$request['reward_coins'] !== (int)$rewardAmount
        || !$adUnitMatches
        || strcasecmp($rewardItem, 'VPC') !== 0) {
        error_log('AdMob SSV callback rejected: request state or reward fields did not match.');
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
    $rewardConfig = adMobRewardConfig($db);
    $sessionTimezone = (string)($request['timezone_id'] ?? 'Asia/Ho_Chi_Minh');
    $usedToday = admobRewardedViewsToday(
        $db,
        (int)$request['user_id'],
        $sessionTimezone,
        $timestampSeconds
    );
    if ($rewardConfig['daily_limit'] > 0 && $usedToday >= $rewardConfig['daily_limit']) {
        $db->prepare("UPDATE admob_reward_requests SET status = 'expired'
            WHERE request_id = :request_id AND status = 'pending'")->execute([
            ':request_id' => $request['request_id'],
        ]);
        $db->commit();
        error_log('AdMob reward acknowledged without credit: daily account limit reached.');
        http_response_code(200);
        echo json_encode(['success' => true, 'rewarded' => false, 'message' => 'Daily reward limit reached.']);
        exit;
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
        credited_at = :credited_at WHERE request_id = :request_id")->execute([
            ':transaction_id' => $transactionId,
            ':credited_at' => gmdate('Y-m-d H:i:s', $timestampSeconds),
            ':request_id' => $request['request_id'],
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
