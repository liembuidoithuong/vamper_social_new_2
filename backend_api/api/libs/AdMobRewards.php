<?php
require_once __DIR__ . '/../../libs/AdminTools.php';

function ensureAdMobRewardSchema(PDO $db): void
{
    $db->exec("CREATE TABLE IF NOT EXISTS admob_reward_requests (
        request_id CHAR(32) NOT NULL PRIMARY KEY,
        nonce_hash CHAR(64) NOT NULL UNIQUE,
        user_id INT NOT NULL,
        platform VARCHAR(10) NOT NULL,
        ad_unit_id VARCHAR(120) NOT NULL,
        reward_coins INT NOT NULL,
        status ENUM('pending','credited','expired') NOT NULL DEFAULT 'pending',
        transaction_id VARCHAR(160) NULL UNIQUE,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        expires_at DATETIME NOT NULL,
        credited_at DATETIME NULL,
        INDEX idx_admob_reward_user (user_id, created_at),
        INDEX idx_admob_reward_expiry (status, expires_at)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");
}

function adMobRewardConfig(PDO $db): array
{
    $read = static fn (string $key, string $default = ''): string => adminSettingValue($db, $key, $default) ?? $default;
    $androidUnit = trim($read('admob_android_rewarded_id'));
    $iosUnit = trim($read('admob_ios_rewarded_id'));
    return [
        'enabled' => $read('admob_enabled', '0') === '1',
        'test_mode' => $read('admob_test_mode', '1') === '1',
        'coins' => max(1, min(100000, (int)$read('admob_rewarded_coins', '10'))),
        'android_unit' => $androidUnit,
        'ios_unit' => $iosUnit,
        'android_rewarded_enabled' => $read('admob_android_rewarded_enabled', $androidUnit !== '' ? '1' : '0') === '1',
        'ios_rewarded_enabled' => $read('admob_ios_rewarded_enabled', $iosUnit !== '' ? '1' : '0') === '1',
    ];
}

function admobVerifierKey(PDO $db, int $keyId): ?string
{
    $read = static fn (string $key, string $default = ''): string => adminSettingValue($db, $key, $default) ?? $default;
    $cache = json_decode($read('admob_verifier_keys_cache', '{}'), true);
    $cachedAt = (int)$read('admob_verifier_keys_cached_at', '0');
    if (!is_array($cache) || $cachedAt < time() - 86400 || !isset($cache[(string)$keyId])) {
        $url = 'https://www.gstatic.com/admob/reward/verifier-keys.json';
        $body = false;
        if (function_exists('curl_init')) {
            $curl = curl_init($url);
            curl_setopt_array($curl, [CURLOPT_RETURNTRANSFER => true, CURLOPT_TIMEOUT => 8, CURLOPT_CONNECTTIMEOUT => 5]);
            $body = curl_exec($curl);
            curl_close($curl);
        } else {
            $body = @file_get_contents($url, false, stream_context_create(['http' => ['timeout' => 8]]));
        }
        $decoded = is_string($body) ? json_decode($body, true) : null;
        if (!is_array($decoded) || !is_array($decoded['keys'] ?? null)) return null;
        $cache = [];
        foreach ($decoded['keys'] as $key) {
            if (isset($key['keyId'], $key['pem'])) $cache[(string)$key['keyId']] = (string)$key['pem'];
        }
        try {
            $db->exec("CREATE TABLE IF NOT EXISTS settings (`key` VARCHAR(120) NOT NULL PRIMARY KEY, `value` TEXT NULL) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");
            $save = $db->prepare("INSERT INTO settings (`key`, `value`) VALUES (:key, :value) ON DUPLICATE KEY UPDATE `value` = VALUES(`value`)");
            $save->execute([':key' => 'admob_verifier_keys_cache', ':value' => json_encode($cache, JSON_UNESCAPED_SLASHES)]);
            $save->execute([':key' => 'admob_verifier_keys_cached_at', ':value' => (string)time()]);
        } catch (Throwable $ignored) {
            // The keys still work for this callback; failing to cache is not fatal.
        }
    }
    return isset($cache[(string)$keyId]) ? (string)$cache[(string)$keyId] : null;
}
