<?php

function chatThemeIds(): array
{
    return [
        'classic',
        'ocean',
        'sunset',
        'love',
        'midnight',
        'forest',
        'lavender',
    ];
}

function ensureChatThemeSchema(PDO $db): void
{
    $db->exec("CREATE TABLE IF NOT EXISTS conversations (
        id INT AUTO_INCREMENT PRIMARY KEY,
        user1_id INT NOT NULL,
        user2_id INT NOT NULL,
        last_message TEXT NULL,
        chat_theme_id VARCHAR(32) NOT NULL DEFAULT 'classic',
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        UNIQUE KEY unique_conv (user1_id, user2_id)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");

    $column = $db->query(
        "SHOW COLUMNS FROM conversations LIKE 'chat_theme_id'"
    );
    if ($column->fetch(PDO::FETCH_ASSOC) === false) {
        try {
            $db->exec(
                "ALTER TABLE conversations ADD COLUMN chat_theme_id VARCHAR(32) NOT NULL DEFAULT 'classic'"
            );
        } catch (PDOException $error) {
            if (($error->errorInfo[1] ?? null) !== 1060) {
                throw $error;
            }
        }
    }
}
