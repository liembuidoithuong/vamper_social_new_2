-- Telegram-style group chat schema migration for vamper_social
-- Compatible with MySQL 8.0 / MariaDB 10.5+
-- Import this file after vamper_social.sql.

SET SQL_MODE = "NO_AUTO_VALUE_ON_ZERO";
START TRANSACTION;

CREATE TABLE IF NOT EXISTS `chat_groups` (
  `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `owner_id` INT NOT NULL,
  `title` VARCHAR(128) NOT NULL,
  `description` VARCHAR(255) NULL,
  `photo_url` VARCHAR(255) NULL,
  `username` VARCHAR(64) NULL,
  `type` ENUM('private','public','channel') NOT NULL DEFAULT 'private',
  `visibility` ENUM('private','link','public') NOT NULL DEFAULT 'private',
  `chat_theme_id` VARCHAR(32) NOT NULL DEFAULT 'classic',
  `invite_link_token` CHAR(32) NULL,
  `join_approval_required` TINYINT(1) NOT NULL DEFAULT 0,
  `slow_mode_seconds` INT UNSIGNED NOT NULL DEFAULT 0,
  `send_text_enabled` TINYINT(1) NOT NULL DEFAULT 1,
  `send_media_enabled` TINYINT(1) NOT NULL DEFAULT 1,
  `send_sticker_enabled` TINYINT(1) NOT NULL DEFAULT 1,
  `send_link_enabled` TINYINT(1) NOT NULL DEFAULT 1,
  `participants_hidden` TINYINT(1) NOT NULL DEFAULT 0,
  `is_forum` TINYINT(1) NOT NULL DEFAULT 0,
  `is_deleted` TINYINT(1) NOT NULL DEFAULT 0,
  `last_message_id` BIGINT UNSIGNED NULL,
  `last_message_preview` VARCHAR(255) NULL,
  `last_message_at` DATETIME NULL,
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_chat_groups_username` (`username`),
  UNIQUE KEY `uq_chat_groups_invite_token` (`invite_link_token`),
  KEY `idx_chat_groups_owner` (`owner_id`),
  KEY `idx_chat_groups_visibility` (`visibility`),
  KEY `idx_chat_groups_last_message` (`last_message_at`),
  CONSTRAINT `fk_chat_groups_owner`
    FOREIGN KEY (`owner_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `chat_group_topics` (
  `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `group_id` BIGINT UNSIGNED NOT NULL,
  `title` VARCHAR(128) NOT NULL,
  `icon_emoji` VARCHAR(32) NULL,
  `is_closed` TINYINT(1) NOT NULL DEFAULT 0,
  `sort_order` INT UNSIGNED NOT NULL DEFAULT 0,
  `created_by` INT NOT NULL,
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_group_topics_group` (`group_id`, `sort_order`),
  CONSTRAINT `fk_group_topics_group`
    FOREIGN KEY (`group_id`) REFERENCES `chat_groups` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_group_topics_creator`
    FOREIGN KEY (`created_by`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `chat_group_members` (
  `group_id` BIGINT UNSIGNED NOT NULL,
  `user_id` INT NOT NULL,
  `role` ENUM('owner','admin','member') NOT NULL DEFAULT 'member',
  `status` ENUM('active','left','kicked','banned') NOT NULL DEFAULT 'active',
  `can_add_members` TINYINT(1) NOT NULL DEFAULT 0,
  `can_delete_messages` TINYINT(1) NOT NULL DEFAULT 0,
  `can_manage_members` TINYINT(1) NOT NULL DEFAULT 0,
  `can_pin_messages` TINYINT(1) NOT NULL DEFAULT 0,
  `can_manage_topics` TINYINT(1) NOT NULL DEFAULT 0,
  `can_change_info` TINYINT(1) NOT NULL DEFAULT 0,
  `can_post_messages` TINYINT(1) NOT NULL DEFAULT 1,
  `can_send_media` TINYINT(1) NOT NULL DEFAULT 1,
  `can_send_polls` TINYINT(1) NOT NULL DEFAULT 1,
  `is_anonymous` TINYINT(1) NOT NULL DEFAULT 0,
  `muted_until` DATETIME NULL,
  `joined_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `left_at` DATETIME NULL,
  `invited_by` INT NULL,
  `last_read_message_id` BIGINT UNSIGNED NOT NULL DEFAULT 0,
  `last_read_at` DATETIME NULL,
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`group_id`, `user_id`),
  KEY `idx_group_members_user` (`user_id`, `status`),
  KEY `idx_group_members_role` (`group_id`, `role`, `status`),
  CONSTRAINT `fk_group_members_group`
    FOREIGN KEY (`group_id`) REFERENCES `chat_groups` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_group_members_user`
    FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_group_members_inviter`
    FOREIGN KEY (`invited_by`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `chat_group_messages` (
  `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `group_id` BIGINT UNSIGNED NOT NULL,
  `topic_id` BIGINT UNSIGNED NULL,
  `sender_id` INT NULL,
  `message_type` ENUM(
    'text','image','video','audio','voice','gif','sticker','file',
    'location','contact','gift','poll','recalled','deleted','system'
  ) NOT NULL DEFAULT 'text',
  `content` TEXT NULL,
  `media_url` VARCHAR(255) NULL,
  `media_name` VARCHAR(255) NULL,
  `media_mime_type` VARCHAR(100) NULL,
  `media_size` BIGINT UNSIGNED NULL,
  `metadata_json` JSON NULL,
  `reply_to_message_id` BIGINT UNSIGNED NULL,
  `forward_from_group_id` BIGINT UNSIGNED NULL,
  `forward_from_message_id` BIGINT UNSIGNED NULL,
  `thread_root_message_id` BIGINT UNSIGNED NULL,
  `is_anonymous` TINYINT(1) NOT NULL DEFAULT 0,
  `is_pinned` TINYINT(1) NOT NULL DEFAULT 0,
  `is_edited` TINYINT(1) NOT NULL DEFAULT 0,
  `is_deleted` TINYINT(1) NOT NULL DEFAULT 0,
  `edited_at` DATETIME NULL,
  `deleted_at` DATETIME NULL,
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_group_messages_timeline` (`group_id`, `topic_id`, `created_at`, `id`),
  KEY `idx_group_messages_sender` (`group_id`, `sender_id`, `created_at`),
  KEY `idx_group_messages_reply` (`reply_to_message_id`),
  KEY `idx_group_messages_thread` (`thread_root_message_id`, `created_at`),
  CONSTRAINT `fk_group_messages_group`
    FOREIGN KEY (`group_id`) REFERENCES `chat_groups` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_group_messages_topic`
    FOREIGN KEY (`topic_id`) REFERENCES `chat_group_topics` (`id`) ON DELETE SET NULL,
  CONSTRAINT `fk_group_messages_sender`
    FOREIGN KEY (`sender_id`) REFERENCES `users` (`id`) ON DELETE SET NULL,
  CONSTRAINT `fk_group_messages_reply`
    FOREIGN KEY (`reply_to_message_id`) REFERENCES `chat_group_messages` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `chat_group_message_edits` (
  `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `message_id` BIGINT UNSIGNED NOT NULL,
  `editor_id` INT NOT NULL,
  `old_content` TEXT NULL,
  `new_content` TEXT NULL,
  `edited_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_group_message_edits_message` (`message_id`, `edited_at`),
  CONSTRAINT `fk_group_message_edits_message`
    FOREIGN KEY (`message_id`) REFERENCES `chat_group_messages` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_group_message_edits_editor`
    FOREIGN KEY (`editor_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `chat_group_reactions` (
  `message_id` BIGINT UNSIGNED NOT NULL,
  `user_id` INT NOT NULL,
  `reaction` VARCHAR(32) NOT NULL,
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`message_id`, `user_id`, `reaction`),
  KEY `idx_group_reactions_user` (`user_id`, `created_at`),
  CONSTRAINT `fk_group_reactions_message`
    FOREIGN KEY (`message_id`) REFERENCES `chat_group_messages` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_group_reactions_user`
    FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `chat_group_message_receipts` (
  `message_id` BIGINT UNSIGNED NOT NULL,
  `user_id` INT NOT NULL,
  `delivered_at` DATETIME NULL,
  `read_at` DATETIME NULL,
  PRIMARY KEY (`message_id`, `user_id`),
  KEY `idx_group_receipts_user` (`user_id`, `read_at`),
  CONSTRAINT `fk_group_receipts_message`
    FOREIGN KEY (`message_id`) REFERENCES `chat_group_messages` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_group_receipts_user`
    FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `chat_group_pinned_messages` (
  `group_id` BIGINT UNSIGNED NOT NULL,
  `message_id` BIGINT UNSIGNED NOT NULL,
  `pinned_by` INT NOT NULL,
  `position` INT UNSIGNED NOT NULL DEFAULT 0,
  `pinned_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`group_id`, `message_id`),
  KEY `idx_group_pinned_position` (`group_id`, `position`),
  CONSTRAINT `fk_group_pinned_group`
    FOREIGN KEY (`group_id`) REFERENCES `chat_groups` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_group_pinned_message`
    FOREIGN KEY (`message_id`) REFERENCES `chat_group_messages` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_group_pinned_user`
    FOREIGN KEY (`pinned_by`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `chat_group_invites` (
  `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `group_id` BIGINT UNSIGNED NOT NULL,
  `code` CHAR(32) NOT NULL,
  `created_by` INT NOT NULL,
  `expires_at` DATETIME NULL,
  `max_uses` INT UNSIGNED NULL,
  `uses_count` INT UNSIGNED NOT NULL DEFAULT 0,
  `is_revoked` TINYINT(1) NOT NULL DEFAULT 0,
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_group_invite_code` (`code`),
  KEY `idx_group_invites_group` (`group_id`, `is_revoked`, `expires_at`),
  CONSTRAINT `fk_group_invites_group`
    FOREIGN KEY (`group_id`) REFERENCES `chat_groups` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_group_invites_creator`
    FOREIGN KEY (`created_by`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `chat_group_join_requests` (
  `group_id` BIGINT UNSIGNED NOT NULL,
  `user_id` INT NOT NULL,
  `invite_code` CHAR(32) NULL,
  `status` ENUM('pending','approved','rejected') NOT NULL DEFAULT 'pending',
  `reviewed_by` INT NULL,
  `requested_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `reviewed_at` DATETIME NULL,
  PRIMARY KEY (`group_id`, `user_id`),
  KEY `idx_group_join_requests_status` (`group_id`, `status`, `requested_at`),
  CONSTRAINT `fk_group_join_requests_group`
    FOREIGN KEY (`group_id`) REFERENCES `chat_groups` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_group_join_requests_user`
    FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_group_join_requests_reviewer`
    FOREIGN KEY (`reviewed_by`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `chat_group_banned_users` (
  `group_id` BIGINT UNSIGNED NOT NULL,
  `user_id` INT NOT NULL,
  `banned_by` INT NOT NULL,
  `reason` VARCHAR(255) NULL,
  `banned_until` DATETIME NULL,
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`group_id`, `user_id`),
  KEY `idx_group_banned_until` (`banned_until`),
  CONSTRAINT `fk_group_banned_group`
    FOREIGN KEY (`group_id`) REFERENCES `chat_groups` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_group_banned_user`
    FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_group_banned_moderator`
    FOREIGN KEY (`banned_by`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `chat_group_events` (
  `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `group_id` BIGINT UNSIGNED NOT NULL,
  `actor_id` INT NULL,
  `target_id` INT NULL,
  `event_type` VARCHAR(32) NOT NULL,
  `payload_json` JSON NULL,
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_group_events_timeline` (`group_id`, `created_at`, `id`),
  KEY `idx_group_events_actor` (`actor_id`, `created_at`),
  CONSTRAINT `fk_group_events_group`
    FOREIGN KEY (`group_id`) REFERENCES `chat_groups` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_group_events_actor`
    FOREIGN KEY (`actor_id`) REFERENCES `users` (`id`) ON DELETE SET NULL,
  CONSTRAINT `fk_group_events_target`
    FOREIGN KEY (`target_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `chat_group_polls` (
  `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `group_id` BIGINT UNSIGNED NOT NULL,
  `message_id` BIGINT UNSIGNED NOT NULL,
  `creator_id` INT NOT NULL,
  `question` VARCHAR(255) NOT NULL,
  `is_anonymous` TINYINT(1) NOT NULL DEFAULT 1,
  `allows_multiple_answers` TINYINT(1) NOT NULL DEFAULT 0,
  `is_closed` TINYINT(1) NOT NULL DEFAULT 0,
  `closes_at` DATETIME NULL,
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_group_poll_message` (`message_id`),
  KEY `idx_group_polls_group` (`group_id`, `created_at`),
  CONSTRAINT `fk_group_polls_group`
    FOREIGN KEY (`group_id`) REFERENCES `chat_groups` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_group_polls_message`
    FOREIGN KEY (`message_id`) REFERENCES `chat_group_messages` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_group_polls_creator`
    FOREIGN KEY (`creator_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `chat_group_poll_options` (
  `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `poll_id` BIGINT UNSIGNED NOT NULL,
  `text` VARCHAR(100) NOT NULL,
  `position` INT UNSIGNED NOT NULL,
  `votes_count` INT UNSIGNED NOT NULL DEFAULT 0,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_group_poll_option` (`poll_id`, `position`),
  CONSTRAINT `fk_group_poll_options_poll`
    FOREIGN KEY (`poll_id`) REFERENCES `chat_group_polls` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `chat_group_poll_votes` (
  `poll_id` BIGINT UNSIGNED NOT NULL,
  `option_id` BIGINT UNSIGNED NOT NULL,
  `user_id` INT NOT NULL,
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`poll_id`, `option_id`, `user_id`),
  KEY `idx_group_poll_votes_user` (`user_id`, `created_at`),
  CONSTRAINT `fk_group_poll_votes_poll`
    FOREIGN KEY (`poll_id`) REFERENCES `chat_group_polls` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_group_poll_votes_option`
    FOREIGN KEY (`option_id`) REFERENCES `chat_group_poll_options` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_group_poll_votes_user`
    FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

SET @group_theme_column_exists = (
  SELECT COUNT(*)
  FROM information_schema.columns
  WHERE table_schema = DATABASE()
    AND table_name = 'chat_groups'
    AND column_name = 'chat_theme_id'
);
SET @group_theme_migration = IF(
  @group_theme_column_exists = 0,
  'ALTER TABLE `chat_groups` ADD COLUMN `chat_theme_id` VARCHAR(32) NOT NULL DEFAULT ''classic'' AFTER `visibility`',
  'SELECT 1'
);
PREPARE group_theme_migration_stmt FROM @group_theme_migration;
EXECUTE group_theme_migration_stmt;
DEALLOCATE PREPARE group_theme_migration_stmt;

COMMIT;
