<?php
require_once __DIR__ . '/ProfilePrivacy.php';

function ensurePostVisibilitySchema(PDO $db): void
{
    static $schemaReady = false;
    if ($schemaReady) {
        return;
    }

    $column = $db->query("SHOW COLUMNS FROM posts LIKE 'visibility'")->fetch(PDO::FETCH_ASSOC);
    if (!$column) {
        $db->exec(
            "ALTER TABLE posts
             ADD COLUMN visibility ENUM('public', 'private', 'friends')
             NOT NULL DEFAULT 'public' AFTER status"
        );
    }
    ensureProfilePrivacySchema($db);
    $schemaReady = true;
}

function validatePostVisibility(mixed $visibility): string
{
    if (!is_string($visibility) || !in_array($visibility, ['public', 'private', 'friends'], true)) {
        throw new InvalidArgumentException('Choose public, private, or mutual-friends visibility.');
    }
    return $visibility;
}

function postVisibilityCondition(
    string $postAlias,
    ?int $viewerId,
    string $parameterPrefix = 'post_visibility'
): array {
    if (!preg_match('/^[a-z][a-z0-9_]*$/', $postAlias)
        || !preg_match('/^[a-z][a-z0-9_]*$/', $parameterPrefix)) {
        throw new InvalidArgumentException('Invalid post visibility query alias.');
    }
    if ($viewerId === null) {
        return [
            "{$postAlias}.status = 1
             AND {$postAlias}.visibility = 'public'
             AND NOT EXISTS (
                 SELECT 1 FROM user_settings private_profile
                 WHERE private_profile.user_id = {$postAlias}.user_id
                   AND private_profile.setting_key = 'settings_private_profile'
                   AND COALESCE(JSON_UNQUOTE(private_profile.setting_value), 'false') IN ('true', '1')
             )",
            [],
        ];
    }

    $ownerParam = ':' . $parameterPrefix . '_owner';
    $viewerOneWayParam = ':' . $parameterPrefix . '_viewer_one_way';
    $authorOneWayParam = ':' . $parameterPrefix . '_author_one_way';
    $profileViewerParam = ':' . $parameterPrefix . '_profile_viewer';
    $profileOwnerParam = ':' . $parameterPrefix . '_profile_owner';
    $predicate = "(
        {$postAlias}.user_id = {$ownerParam}
        OR (
            {$postAlias}.status = 1
            AND (
                NOT EXISTS (
                    SELECT 1 FROM user_settings private_profile
                    WHERE private_profile.user_id = {$postAlias}.user_id
                      AND private_profile.setting_key = 'settings_private_profile'
                      AND COALESCE(JSON_UNQUOTE(private_profile.setting_value), 'false') IN ('true', '1')
                )
                OR (
                    EXISTS (
                        SELECT 1 FROM follows private_viewer_follows_author
                        WHERE private_viewer_follows_author.follower_id = {$profileViewerParam}
                          AND private_viewer_follows_author.followed_id = {$postAlias}.user_id
                    )
                    AND EXISTS (
                        SELECT 1 FROM follows private_author_follows_viewer
                        WHERE private_author_follows_viewer.follower_id = {$postAlias}.user_id
                          AND private_author_follows_viewer.followed_id = {$profileOwnerParam}
                    )
                )
            )
            AND (
                {$postAlias}.visibility = 'public'
                OR (
                    {$postAlias}.visibility = 'friends'
                    AND EXISTS (
                        SELECT 1 FROM follows viewer_follows_author
                        WHERE viewer_follows_author.follower_id = {$viewerOneWayParam}
                          AND viewer_follows_author.followed_id = {$postAlias}.user_id
                    )
                    AND EXISTS (
                        SELECT 1 FROM follows author_follows_viewer
                        WHERE author_follows_viewer.follower_id = {$postAlias}.user_id
                          AND author_follows_viewer.followed_id = {$authorOneWayParam}
                    )
                )
            )
        )
    )";

    return [
        $predicate,
        [
            $ownerParam => $viewerId,
            $viewerOneWayParam => $viewerId,
            $authorOneWayParam => $viewerId,
            $profileViewerParam => $viewerId,
            $profileOwnerParam => $viewerId,
        ],
    ];
}

function userCanViewPost(PDO $db, int $postId, ?int $viewerId): bool
{
    ensurePostVisibilitySchema($db);
    [$condition, $params] = postVisibilityCondition('p', $viewerId);
    $stmt = $db->prepare("SELECT 1 FROM posts p WHERE p.id = :post_id AND {$condition} LIMIT 1");
    $stmt->bindValue(':post_id', $postId, PDO::PARAM_INT);
    foreach ($params as $name => $value) {
        $stmt->bindValue($name, $value, PDO::PARAM_INT);
    }
    $stmt->execute();
    return (bool)$stmt->fetchColumn();
}

function postImageSignature(PDO $db, int $postId, int $photoId, int $viewerId, int $expires): string
{
    static $secret = null;
    if ($secret === null) {
        $db->exec(
            "CREATE TABLE IF NOT EXISTS post_image_signing_keys (
                id TINYINT UNSIGNED NOT NULL PRIMARY KEY,
                secret CHAR(64) NOT NULL
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4"
        );
        $insert = $db->prepare(
            'INSERT IGNORE INTO post_image_signing_keys (id, secret) VALUES (1, :secret)'
        );
        $insert->execute([':secret' => bin2hex(random_bytes(32))]);
        $secret = $db->query(
            'SELECT secret FROM post_image_signing_keys WHERE id = 1'
        )->fetchColumn();
        if (!is_string($secret) || strlen($secret) !== 64) {
            throw new RuntimeException('Post image signing key is unavailable.');
        }
    }

    $payload = implode(':', [$postId, $photoId, $viewerId, $expires]);
    return hash_hmac('sha256', $payload, $secret);
}

function protectedPostImageUrl(PDO $db, int $postId, int $photoId, ?int $viewerId): string
{
    $expires = time() + 3600;
    $signedViewerId = $viewerId ?? 0;
    $signature = postImageSignature($db, $postId, $photoId, $signedViewerId, $expires);
    return 'api/post-image.php?' . http_build_query([
        'post_id' => $postId,
        'photo_id' => $photoId,
        'viewer_id' => $signedViewerId,
        'expires' => $expires,
        'signature' => $signature,
    ]);
}
