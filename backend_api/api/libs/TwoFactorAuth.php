<?php

function ensureTwoFactorSchema(PDO $db): void
{
    $db->exec("CREATE TABLE IF NOT EXISTS user_two_factor (
        user_id INT NOT NULL PRIMARY KEY,
        enabled TINYINT(1) NOT NULL DEFAULT 0,
        secret_ciphertext TEXT NULL,
        pending_secret_ciphertext TEXT NULL,
        pending_expires_at DATETIME NULL,
        created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");
    $db->exec("CREATE TABLE IF NOT EXISTS two_factor_login_challenges (
        challenge_hash CHAR(64) NOT NULL PRIMARY KEY,
        user_id INT NOT NULL,
        device_id CHAR(36) NULL,
        attempts TINYINT UNSIGNED NOT NULL DEFAULT 0,
        expires_at DATETIME NOT NULL,
        consumed_at DATETIME NULL,
        created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        KEY idx_two_factor_challenge_user (user_id),
        KEY idx_two_factor_challenge_expiry (expires_at)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");
}

function twoFactorEncryptionKey(): string
{
    $configuredKey = getenv('VAMPER_TOTP_ENCRYPTION_KEY');
    if (!is_string($configuredKey) || strlen($configuredKey) < 32) {
        throw new RuntimeException(
            'The server must configure VAMPER_TOTP_ENCRYPTION_KEY with at least 32 characters.'
        );
    }
    return hash('sha256', $configuredKey, true);
}

function encryptTwoFactorSecret(string $secret): string
{
    $key = twoFactorEncryptionKey();
    $iv = random_bytes(12);
    $tag = '';
    $ciphertext = openssl_encrypt(
        $secret,
        'aes-256-gcm',
        $key,
        OPENSSL_RAW_DATA,
        $iv,
        $tag
    );
    if (!is_string($ciphertext)) {
        throw new RuntimeException('Unable to protect the authenticator secret.');
    }
    return base64_encode($iv . $tag . $ciphertext);
}

function decryptTwoFactorSecret(string $ciphertext): string
{
    $raw = base64_decode($ciphertext, true);
    if (!is_string($raw) || strlen($raw) < 29) {
        throw new RuntimeException('The saved authenticator secret is invalid.');
    }
    $secret = openssl_decrypt(
        substr($raw, 28),
        'aes-256-gcm',
        twoFactorEncryptionKey(),
        OPENSSL_RAW_DATA,
        substr($raw, 0, 12),
        substr($raw, 12, 16)
    );
    if (!is_string($secret)) {
        throw new RuntimeException('Unable to read the authenticator secret.');
    }
    return $secret;
}

function generateTwoFactorSecret(): string
{
    return base32Encode(random_bytes(20));
}

function base32Encode(string $bytes): string
{
    $alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
    $bits = '';
    foreach (str_split($bytes) as $byte) {
        $bits .= str_pad(decbin(ord($byte)), 8, '0', STR_PAD_LEFT);
    }
    $encoded = '';
    foreach (str_split($bits, 5) as $chunk) {
        if (strlen($chunk) < 5) {
            $chunk = str_pad($chunk, 5, '0', STR_PAD_RIGHT);
        }
        $encoded .= $alphabet[bindec($chunk)];
    }
    return $encoded;
}

function base32Decode(string $encoded): string
{
    $alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
    $bits = '';
    foreach (str_split(strtoupper(rtrim($encoded, '='))) as $character) {
        $index = strpos($alphabet, $character);
        if ($index === false) {
            throw new InvalidArgumentException('Authenticator secret is malformed.');
        }
        $bits .= str_pad(decbin($index), 5, '0', STR_PAD_LEFT);
    }
    $bytes = '';
    foreach (str_split($bits, 8) as $chunk) {
        if (strlen($chunk) === 8) {
            $bytes .= chr(bindec($chunk));
        }
    }
    return $bytes;
}

function verifyTotpCode(string $secret, string $code, ?int $timestamp = null): bool
{
    if (!preg_match('/^\d{6}$/', $code)) {
        return false;
    }
    $key = base32Decode($secret);
    $counter = intdiv($timestamp ?? time(), 30);
    for ($window = -1; $window <= 1; $window++) {
        $step = $counter + $window;
        $message = pack('N2', ($step >> 32) & 0xffffffff, $step & 0xffffffff);
        $hash = hash_hmac('sha1', $message, $key, true);
        $offset = ord($hash[strlen($hash) - 1]) & 0x0f;
        $binary = ((ord($hash[$offset]) & 0x7f) << 24)
            | ((ord($hash[$offset + 1]) & 0xff) << 16)
            | ((ord($hash[$offset + 2]) & 0xff) << 8)
            | (ord($hash[$offset + 3]) & 0xff);
        if (hash_equals(str_pad((string)($binary % 1000000), 6, '0', STR_PAD_LEFT), $code)) {
            return true;
        }
    }
    return false;
}

function isTwoFactorEnabled(PDO $db, int $userId): bool
{
    ensureTwoFactorSchema($db);
    $stmt = $db->prepare(
        'SELECT enabled FROM user_two_factor WHERE user_id = :user_id LIMIT 1'
    );
    $stmt->execute([':user_id' => $userId]);
    return (int)$stmt->fetchColumn() === 1;
}

function createTwoFactorLoginChallenge(
    PDO $db,
    int $userId,
    ?string $deviceId
): string {
    ensureTwoFactorSchema($db);
    $db->exec(
        'DELETE FROM two_factor_login_challenges
         WHERE expires_at < UTC_TIMESTAMP() - INTERVAL 1 DAY'
    );
    $challenge = bin2hex(random_bytes(32));
    $stmt = $db->prepare(
        'INSERT INTO two_factor_login_challenges
            (challenge_hash, user_id, device_id, expires_at)
         VALUES (:challenge_hash, :user_id, :device_id, DATE_ADD(UTC_TIMESTAMP(), INTERVAL 5 MINUTE))'
    );
    $stmt->execute([
        ':challenge_hash' => hash('sha256', $challenge),
        ':user_id' => $userId,
        ':device_id' => $deviceId,
    ]);
    return $challenge;
}
