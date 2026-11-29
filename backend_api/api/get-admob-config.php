<?php
require_once '../config/cors.php';
require_once '../config/database.php';
require_once __DIR__ . '/../libs/AdminTools.php';

header('Cache-Control: no-store, no-cache, must-revalidate, max-age=0');
header('Pragma: no-cache');

try {
    $database = new Database();
    $db = $database->getConnection();

    $readSetting = static fn (string $key, string $default = ''): string =>
        adminSettingValue($db, $key, $default) ?? $default;

    $platforms = [];
    foreach (['android', 'ios'] as $platform) {
        $adUnits = [];
        $adUnitEnabled = [];
        foreach (['banner', 'native', 'interstitial', 'rewarded', 'app_open'] as $format) {
            $adUnits[$format] = $readSetting('admob_' . $platform . '_' . $format . '_id');
            $adUnitEnabled[$format] = $readSetting(
                'admob_' . $platform . '_' . $format . '_enabled',
                $adUnits[$format] !== '' ? '1' : '0'
            ) === '1';
        }
        $platforms[$platform] = [
            'app_id' => $readSetting('admob_' . $platform . '_app_id'),
            'ad_units' => $adUnits,
            'ad_unit_enabled' => $adUnitEnabled,
        ];
    }

    echo json_encode([
        'success' => true,
        'data' => [
            'enabled' => $readSetting('admob_enabled', '0') === '1',
            'test_mode' => $readSetting('admob_test_mode', '1') === '1',
            'rewarded_coins' => max(1, (int)$readSetting('admob_rewarded_coins', '10')),
            'rewarded_daily_limit' => max(0, min(1000, (int)$readSetting('admob_rewarded_daily_limit', '10'))),
            'platforms' => $platforms,
        ],
    ], JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE);
} catch (Throwable $error) {
    error_log('AdMob configuration endpoint failed: ' . $error->getMessage());
    http_response_code(503);
    echo json_encode([
        'success' => false,
        'message' => 'Ad configuration is temporarily unavailable.',
    ]);
}
