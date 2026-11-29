<?php
require_once '../config/cors.php';
require_once '../config/database.php';
require_once __DIR__ . '/libs/ApiAuth.php';
require_once __DIR__ . '/libs/AdMobRewards.php';

header('Cache-Control: no-store, no-cache, must-revalidate, max-age=0');
header('Pragma: no-cache');

try {
    $db = (new Database())->getConnection();
    $userId = authenticateApiUser($db);
    ensureAdMobRewardSchema($db);
    $config = adMobRewardConfig($db);
    $timezoneId = trim((string)($_GET['timezone'] ?? 'Asia/Ho_Chi_Minh'));
    if (strlen($timezoneId) > 64) $timezoneId = 'Asia/Ho_Chi_Minh';
    $timezoneId = admobRewardTimezone($timezoneId)->getName();
    $usedToday = admobRewardedViewsToday($db, $userId, $timezoneId);
    $dailyLimit = $config['daily_limit'];

    echo json_encode([
        'success' => true,
        'data' => [
            'daily_limit' => $dailyLimit,
            'used_today' => $usedToday,
            'remaining_today' => $dailyLimit > 0 ? max(0, $dailyLimit - $usedToday) : null,
            'timezone' => $timezoneId,
        ],
    ], JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE);
} catch (Throwable $error) {
    error_log('Unable to read AdMob reward limit: ' . $error->getMessage());
    http_response_code(500);
    echo json_encode(['success' => false, 'message' => 'Could not read the daily reward limit.']);
}
