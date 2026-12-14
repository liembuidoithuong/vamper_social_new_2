<?php
if (PHP_SAPI !== 'cli') {
    http_response_code(404);
    exit;
}

require_once __DIR__ . '/../config/database.php';
require_once __DIR__ . '/../api/libs/PartyMusic.php';

$database = new Database();
$db = $database->getConnection();
$tableExists = $db->prepare(
    'SELECT 1 FROM information_schema.tables
     WHERE table_schema = DATABASE() AND table_name = :table_name'
);
$tableExists->execute([':table_name' => 'party_music_assets']);
if (!$tableExists->fetchColumn()) {
    fwrite(STDOUT, "No Party music assets to clean up.\n");
    exit;
}

ensurePartyMusicSchema($db);
$deletedCount = 0;
$expiredUploadCount = 0;
do {
    $batchCount = partyMusicPruneExpiredAssets($db);
    $deletedCount += $batchCount;
} while ($batchCount === 100);
do {
    $batchCount = partyMusicPruneExpiredUploads($db);
    $expiredUploadCount += $batchCount;
} while ($batchCount === 100);

fwrite(
    STDOUT,
    "Removed $deletedCount expired Party music assets and "
        . "$expiredUploadCount incomplete uploads.\n"
);
