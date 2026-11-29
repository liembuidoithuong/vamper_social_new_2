<?php
require_once '../config/cors.php';
require_once '../config/database.php';
require_once __DIR__ . '/libs/ApiAuth.php';
require_once __DIR__ . '/libs/AdMobRewards.php';

$db = (new Database())->getConnection();
$userId = authenticateApiUser($db);
$data = json_decode(file_get_contents('php://input'), true);
$platform = is_array($data) ? strtolower(trim((string)($data['platform'] ?? ''))) : '';
$timezoneId = is_array($data) ? trim((string)($data['timezone'] ?? 'Asia/Ho_Chi_Minh')) : 'Asia/Ho_Chi_Minh';
if (strlen($timezoneId) > 64) $timezoneId = 'Asia/Ho_Chi_Minh';
if (!in_array($platform, ['android', 'ios'], true)) {
    http_response_code(400);
    echo json_encode(['success' => false, 'message' => 'Unsupported ad platform.']);
    exit;
}
try {
    ensureAdMobRewardSchema($db);
    $config = adMobRewardConfig($db);
    $unit = $platform === 'ios' ? $config['ios_unit'] : $config['android_unit'];
    $unitEnabled = $platform === 'ios' ? $config['ios_rewarded_enabled'] : $config['android_rewarded_enabled'];
    if (!$config['enabled'] || !$unitEnabled || $config['test_mode'] || $unit === '' || !preg_match('~^ca-app-pub-\d+/\d+$~', $unit)) {
        http_response_code(409);
        echo json_encode(['success' => false, 'message' => 'Rewarded ads are not ready for production.']);
        exit;
    }

    $db->beginTransaction();
    $userLock = $db->prepare('SELECT id FROM users WHERE id = :id AND is_active = 1 FOR UPDATE');
    $userLock->execute([':id' => $userId]);
    if ($userLock->fetchColumn() === false) {
        $db->rollBack();
        http_response_code(404);
        echo json_encode(['success' => false, 'message' => 'Reward account is unavailable.']);
        exit;
    }
    $usedToday = admobRewardedViewsToday($db, $userId, $timezoneId);
    if ($config['daily_limit'] > 0 && $usedToday >= $config['daily_limit']) {
        $db->commit();
        http_response_code(429);
        echo json_encode([
            'success' => false,
            'message' => 'You have reached today’s rewarded video limit. Please come back tomorrow.',
            'data' => [
                'daily_limit' => $config['daily_limit'],
                'used_today' => $usedToday,
                'remaining_today' => 0,
            ],
        ], JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE);
        exit;
    }

    $requestId = bin2hex(random_bytes(16));
    $nonce = bin2hex(random_bytes(32));
    $insert = $db->prepare("INSERT INTO admob_reward_requests
        (request_id, nonce_hash, user_id, platform, ad_unit_id, reward_coins, timezone_id, expires_at)
        VALUES (:request_id, :nonce_hash, :user_id, :platform, :unit, :coins, :timezone_id, DATE_ADD(UTC_TIMESTAMP(), INTERVAL 1 DAY))");
    $insert->execute([
        ':request_id' => $requestId, ':nonce_hash' => hash('sha256', $nonce),
        ':user_id' => $userId, ':platform' => $platform, ':unit' => $unit, ':coins' => $config['coins'],
        ':timezone_id' => admobRewardTimezone($timezoneId)->getName(),
    ]);
    $db->commit();
    echo json_encode(['success' => true, 'data' => ['request_id' => $requestId, 'custom_data' => $nonce]]);
} catch (Throwable $error) {
    if (isset($db) && $db instanceof PDO && $db->inTransaction()) $db->rollBack();
    error_log('Unable to create AdMob reward session: ' . $error->getMessage());
    http_response_code(500);
    echo json_encode(['success' => false, 'message' => 'Could not start the rewarded ad.']);
}
