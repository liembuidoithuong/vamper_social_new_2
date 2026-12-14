<?php

function ensureUserProfileMediaSchema(PDO $db): void
{
    static $schemaReady = false;
    if ($schemaReady) {
        return;
    }

    $column = $db->query("SHOW COLUMNS FROM users LIKE 'cover_photo'")->fetch(PDO::FETCH_ASSOC);
    if (!$column) {
        $db->exec('ALTER TABLE users ADD COLUMN cover_photo VARCHAR(255) NULL AFTER profile_photo');
    }
    $schemaReady = true;
}
