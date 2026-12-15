<?php

function ensurePublicUserIdentitySchema(PDO $db): void
{
    static $schemaReady = false;
    if ($schemaReady) {
        return;
    }

    $column = $db->query("SHOW COLUMNS FROM users LIKE 'public_user_id'");
    if ($column->fetch(PDO::FETCH_ASSOC) === false) {
        try {
            $db->exec('ALTER TABLE users ADD COLUMN public_user_id CHAR(7) NULL');
        } catch (PDOException $error) {
            if (($error->errorInfo[1] ?? null) !== 1060) {
                throw $error;
            }
        }
    }

    $index = $db->query("SHOW INDEX FROM users WHERE Key_name = 'uq_users_public_user_id'");
    if ($index->fetch(PDO::FETCH_ASSOC) === false) {
        try {
            $db->exec('ALTER TABLE users ADD UNIQUE INDEX uq_users_public_user_id (public_user_id)');
        } catch (PDOException $error) {
            if (($error->errorInfo[1] ?? null) !== 1061) {
                throw $error;
            }
        }
    }

    do {
        $pending = $db->query(
            'SELECT id FROM users WHERE public_user_id IS NULL ORDER BY id LIMIT 500'
        )->fetchAll(PDO::FETCH_COLUMN);
        foreach ($pending as $userId) {
            assignPublicUserId($db, (int)$userId);
        }
    } while ($pending !== []);

    $schemaReady = true;
}

function assignPublicUserId(PDO $db, int $userId): string
{
    $lookup = $db->prepare('SELECT public_user_id FROM users WHERE id = :id LIMIT 1');
    $lookup->execute([':id' => $userId]);
    $existingId = $lookup->fetchColumn();
    if ($existingId !== false && $existingId !== null) {
        return (string)$existingId;
    }

    $update = $db->prepare(
        'UPDATE users SET public_user_id = :public_user_id
         WHERE id = :id AND public_user_id IS NULL'
    );
    for ($attempt = 0; $attempt < 100; $attempt++) {
        $publicUserId = (string)random_int(1000000, 9999999);
        try {
            $update->execute([
                ':public_user_id' => $publicUserId,
                ':id' => $userId,
            ]);
        } catch (PDOException $error) {
            $sqlState = $error->errorInfo[0] ?? (string)$error->getCode();
            if ($sqlState === '23000') {
                continue;
            }
            throw $error;
        }

        if ($update->rowCount() > 0) {
            return $publicUserId;
        }

        $lookup->execute([':id' => $userId]);
        $existingId = $lookup->fetchColumn();
        if ($existingId !== false && $existingId !== null) {
            return (string)$existingId;
        }
    }

    throw new RuntimeException('Unable to allocate a unique seven-digit user ID.');
}

function resolveProfileUserId(PDO $db, string $requestedId): ?int
{
    if (preg_match('/^public:(\d{7})$/', $requestedId, $matches)) {
        $stmt = $db->prepare('SELECT id FROM users WHERE public_user_id = :public_user_id LIMIT 1');
        $stmt->execute([':public_user_id' => $matches[1]]);
        $userId = $stmt->fetchColumn();
        return $userId === false ? null : (int)$userId;
    }

    if (!preg_match('/^\d+$/', $requestedId)) {
        return null;
    }

    $userId = (int)$requestedId;
    return $userId > 0 ? $userId : null;
}

function profileFieldLength(string $value): int
{
    $length = preg_match_all('/./us', $value, $matches);
    if ($length === false) {
        throw new InvalidArgumentException('Profile text must be valid UTF-8.');
    }
    return $length;
}

function ensureUserProfileDetailsSchema(PDO $db): void
{
    static $schemaReady = false;
    if ($schemaReady) {
        return;
    }

    $db->exec("CREATE TABLE IF NOT EXISTS user_profile_details (
        user_id INT NOT NULL PRIMARY KEY,
        education VARCHAR(160) NULL,
        height_cm SMALLINT UNSIGNED NULL,
        marital_status VARCHAR(32) NULL,
        interests VARCHAR(500) NULL,
        show_education TINYINT(1) NOT NULL DEFAULT 0,
        show_height TINYINT(1) NOT NULL DEFAULT 0,
        show_marital_status TINYINT(1) NOT NULL DEFAULT 0,
        show_interests TINYINT(1) NOT NULL DEFAULT 0,
        profile_theme VARCHAR(32) NOT NULL DEFAULT 'classic',
        profile_effect VARCHAR(32) NOT NULL DEFAULT 'none',
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");

    foreach ([
        'profile_theme' => "VARCHAR(32) NOT NULL DEFAULT 'classic'",
        'profile_effect' => "VARCHAR(32) NOT NULL DEFAULT 'none'",
    ] as $column => $definition) {
        $columnStmt = $db->query("SHOW COLUMNS FROM user_profile_details LIKE " . $db->quote($column));
        if ($columnStmt->fetch(PDO::FETCH_ASSOC) === false) {
            try {
                $db->exec("ALTER TABLE user_profile_details ADD COLUMN `$column` $definition");
            } catch (PDOException $error) {
                if (($error->errorInfo[1] ?? null) !== 1060) {
                    throw $error;
                }
            }
        }
    }

    $schemaReady = true;
}

function getUserProfileDetails(PDO $db, int $userId): array
{
    ensureUserProfileDetailsSchema($db);
    $stmt = $db->prepare(
        'SELECT education, height_cm, marital_status, interests,
                show_education, show_height, show_marital_status, show_interests,
                profile_theme, profile_effect
         FROM user_profile_details WHERE user_id = :user_id LIMIT 1'
    );
    $stmt->execute([':user_id' => $userId]);
    $details = $stmt->fetch(PDO::FETCH_ASSOC);

    return $details ?: [
        'education' => null,
        'height_cm' => null,
        'marital_status' => null,
        'interests' => null,
        'show_education' => 0,
        'show_height' => 0,
        'show_marital_status' => 0,
        'show_interests' => 0,
        'profile_theme' => 'classic',
        'profile_effect' => 'none',
    ];
}
