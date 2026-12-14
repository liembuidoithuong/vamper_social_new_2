<?php

function ensurePartyMusicSchema(PDO $db): void
{
    $db->exec("CREATE TABLE IF NOT EXISTS party_music_assets (
        asset_id CHAR(32) NOT NULL PRIMARY KEY,
        party_id INT NOT NULL,
        uploaded_by INT NOT NULL,
        original_name VARCHAR(160) NOT NULL,
        stored_name VARCHAR(48) NOT NULL,
        mime_type VARCHAR(80) NOT NULL,
        file_size BIGINT UNSIGNED NOT NULL,
        created_at DATETIME NOT NULL,
        expires_at DATETIME NOT NULL,
        KEY idx_party_music_expiry (expires_at),
        KEY idx_party_music_party (party_id, created_at)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");
    $db->exec("CREATE TABLE IF NOT EXISTS party_music_signing_keys (
        id TINYINT UNSIGNED NOT NULL PRIMARY KEY,
        secret CHAR(64) NOT NULL
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");
    $db->exec("CREATE TABLE IF NOT EXISTS party_music_uploads (
        upload_id CHAR(32) NOT NULL PRIMARY KEY,
        client_key CHAR(64) NOT NULL,
        party_id INT NOT NULL,
        uploaded_by INT NOT NULL,
        original_name VARCHAR(160) NOT NULL,
        extension VARCHAR(8) NOT NULL,
        file_size BIGINT UNSIGNED NOT NULL,
        chunk_size INT UNSIGNED NOT NULL,
        chunk_count INT UNSIGNED NOT NULL,
        completed_asset_id CHAR(32) NULL,
        expires_at DATETIME NOT NULL,
        created_at DATETIME NOT NULL,
        UNIQUE KEY idx_party_music_upload_client (party_id, uploaded_by, client_key),
        KEY idx_party_music_upload_expiry (expires_at)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");
    $completedAssetColumn = $db->query(
        "SELECT COUNT(*) FROM information_schema.COLUMNS
         WHERE TABLE_SCHEMA = DATABASE()
           AND TABLE_NAME = 'party_music_uploads'
           AND COLUMN_NAME = 'completed_asset_id'"
    )->fetchColumn();
    if ((int)$completedAssetColumn === 0) {
        $db->exec(
            'ALTER TABLE party_music_uploads
             ADD COLUMN completed_asset_id CHAR(32) NULL AFTER chunk_count'
        );
    }
    $db->exec("CREATE TABLE IF NOT EXISTS party_music_upload_chunks (
        upload_id CHAR(32) NOT NULL,
        chunk_index INT UNSIGNED NOT NULL,
        chunk_size INT UNSIGNED NOT NULL,
        chunk_sha256 CHAR(64) NOT NULL,
        PRIMARY KEY (upload_id, chunk_index),
        KEY idx_party_music_upload_chunks_id (upload_id)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");

    $fileSizeType = $db->query(
        "SELECT DATA_TYPE FROM information_schema.COLUMNS
         WHERE TABLE_SCHEMA = DATABASE()
           AND TABLE_NAME = 'party_music_assets'
           AND COLUMN_NAME = 'file_size'"
    )->fetchColumn();
    if ($fileSizeType !== 'bigint') {
        $db->exec(
            'ALTER TABLE party_music_assets
             MODIFY file_size BIGINT UNSIGNED NOT NULL'
        );
    }

    $statement = $db->prepare(
        'INSERT IGNORE INTO party_music_signing_keys (id, secret) VALUES (1, :secret)'
    );
    $statement->execute([':secret' => bin2hex(random_bytes(32))]);
}

function partyMusicStorageDirectory(): string
{
    return dirname(__DIR__) . '/uploads/party_music';
}

function partyMusicFileMatchesExtension(string $path, string $extension): bool
{
    $handle = fopen($path, 'rb');
    if ($handle === false) {
        return false;
    }
    $header = fread($handle, 16);
    fclose($handle);
    if (!is_string($header)) {
        return false;
    }

    return match ($extension) {
        'mp3' => str_starts_with($header, 'ID3')
            || (strlen($header) >= 2
                && ord($header[0]) === 0xff
                && (ord($header[1]) & 0xe0) === 0xe0),
        'mp4', 'm4a' => strlen($header) >= 8 && substr($header, 4, 4) === 'ftyp',
        'aac' => strlen($header) >= 2
            && ord($header[0]) === 0xff
            && (ord($header[1]) & 0xf6) === 0xf0,
        'wav' => strlen($header) >= 12
            && substr($header, 0, 4) === 'RIFF'
            && substr($header, 8, 4) === 'WAVE',
        default => false,
    };
}

function partyMusicProviderMediaIdIsValid($provider, $mediaId): bool
{
    if (!is_string($provider) || !is_string($mediaId)) {
        return false;
    }

    return match ($provider) {
        'youtube' => preg_match('/^[A-Za-z0-9_-]{11}$/', $mediaId) === 1,
        'tiktok' => preg_match('/^\d{15,20}$/', $mediaId) === 1,
        'spotify' => preg_match(
            '/^spotify:(track|album|playlist):[A-Za-z0-9]{22}$/',
            $mediaId
        ) === 1,
        default => false,
    };
}

function partyMusicSignature(
    PDO $db,
    string $assetId,
    int $partyId,
    int $viewerId,
    int $expires
): string {
    $secret = $db->query(
        'SELECT secret FROM party_music_signing_keys WHERE id = 1'
    )->fetchColumn();
    if (!is_string($secret) || strlen($secret) !== 64) {
        throw new RuntimeException('Party music signing key is unavailable.');
    }

    return hash_hmac(
        'sha256',
        implode(':', [$assetId, $partyId, $viewerId, $expires]),
        $secret
    );
}

function partyMusicStreamUrl(
    PDO $db,
    string $assetId,
    int $partyId,
    int $viewerId
): string {
    $expires = time() + 604800;
    $parameters = [
        'asset_id' => $assetId,
        'party_id' => $partyId,
        'viewer_id' => $viewerId,
        'expires' => $expires,
        'signature' => partyMusicSignature(
            $db,
            $assetId,
            $partyId,
            $viewerId,
            $expires
        ),
    ];
    $scriptDirectory = rtrim(dirname((string)($_SERVER['SCRIPT_NAME'] ?? '/api')), '/');

    return $scriptDirectory . '/party-music-stream.php?' . http_build_query($parameters);
}

function partyMusicPruneExpiredAssets(PDO $db): int
{
    $statement = $db->query(
        "SELECT asset_id, stored_name FROM party_music_assets
         WHERE expires_at < UTC_TIMESTAMP() LIMIT 100"
    );
    $expiredAssets = $statement->fetchAll(PDO::FETCH_ASSOC);
    if ($expiredAssets === []) {
        return 0;
    }

    function partyMusicPruneExpiredUploads(PDO $db): int
    {
        $statement = $db->query(
            "SELECT upload_id FROM party_music_uploads
             WHERE expires_at < UTC_TIMESTAMP() LIMIT 100"
        );
        $expiredUploads = $statement->fetchAll(PDO::FETCH_COLUMN);
        if ($expiredUploads === []) {
            return 0;
        }

        $deleteChunks = $db->prepare(
            'DELETE FROM party_music_upload_chunks WHERE upload_id = :upload_id'
        );
        $deleteUpload = $db->prepare(
            'DELETE FROM party_music_uploads WHERE upload_id = :upload_id'
        );
        $directory = partyMusicStorageDirectory();
        $deletedCount = 0;
        foreach ($expiredUploads as $uploadId) {
            if (!is_string($uploadId) || !preg_match('/^[a-f0-9]{32}$/', $uploadId)) {
                error_log('Skipping Party music upload with an invalid ID.');
                continue;
            }
            $path = $directory . '/' . $uploadId . '.uploading';
            if (is_file($path) && !unlink($path)) {
                error_log('Unable to remove expired Party music upload: ' . $uploadId);
                continue;
            }
            $deleteChunks->execute([':upload_id' => $uploadId]);
            $deleteUpload->execute([':upload_id' => $uploadId]);
            $deletedCount += $deleteUpload->rowCount();
        }

        return $deletedCount;
    }

    $delete = $db->prepare(
        'DELETE FROM party_music_assets WHERE asset_id = :asset_id'
    );
    $directory = partyMusicStorageDirectory();
    $deletedCount = 0;
    foreach ($expiredAssets as $asset) {
        $storedName = (string)$asset['stored_name'];
        if (!preg_match('/^[a-f0-9]{32}\.[a-z0-9]{2,5}$/', $storedName)) {
            error_log('Skipping Party music asset with an invalid stored filename.');
            $delete->execute([':asset_id' => $asset['asset_id']]);
            $deletedCount += $delete->rowCount();
            continue;
        }
        $path = $directory . '/' . $storedName;
        if (is_file($path) && !unlink($path)) {
            error_log('Unable to remove expired Party music file: ' . $storedName);
            continue;
        }
        $delete->execute([':asset_id' => $asset['asset_id']]);
        $deletedCount += $delete->rowCount();
    }

    return $deletedCount;
}

function partyMusicAsset(PDO $db, string $assetId, int $partyId): ?array
{
    $statement = $db->prepare(
        'SELECT asset_id, party_id, stored_name, mime_type, file_size
         FROM party_music_assets
         WHERE asset_id = :asset_id AND party_id = :party_id
           AND expires_at > UTC_TIMESTAMP()
         LIMIT 1'
    );
    $statement->execute([
        ':asset_id' => $assetId,
        ':party_id' => $partyId,
    ]);
    $asset = $statement->fetch(PDO::FETCH_ASSOC);

    return is_array($asset) ? $asset : null;
}

