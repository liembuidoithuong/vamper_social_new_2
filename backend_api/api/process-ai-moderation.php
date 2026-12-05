<?php
require_once __DIR__ . '/../config/database.php';
require_once __DIR__ . '/libs/AiModeration.php';

if (PHP_SAPI !== 'cli') {
    http_response_code(404);
    exit;
}

$limit = isset($argv[1]) && ctype_digit((string)$argv[1])
    ? min(100, max(1, (int)$argv[1]))
    : 20;
$database = new Database();
$db = $database->getConnection();
ensureAiModerationSchema($db);
if (!aiModerationSettings($db)['enabled']) {
    fwrite(STDOUT, "AI moderation is disabled; queued jobs were left untouched.\n");
    exit(0);
}

$processed = 0;
while ($processed < $limit) {
    $db->beginTransaction();
    try {
        $job = $db->query(
            "SELECT id, target_type, target_id, attempts, post_status_after_moderation
             FROM ai_moderation_jobs
             WHERE status = 'queued'
                OR (status = 'processing' AND updated_at < UTC_TIMESTAMP() - INTERVAL 10 MINUTE)
             ORDER BY created_at, id
             LIMIT 1
             FOR UPDATE"
        )->fetch(PDO::FETCH_ASSOC);
        if (!$job) {
            $db->commit();
            break;
        }
        $db->prepare(
            "UPDATE ai_moderation_jobs
             SET status = 'processing', attempts = attempts + 1, last_error = NULL
             WHERE id = :id"
        )->execute([':id' => (int)$job['id']]);
        $db->commit();

        try {
            processAiModerationJob($db, $job);
        } catch (Throwable $error) {
            error_log('AI moderation job ' . (int)$job['id'] . ' failed: ' . $error->getMessage());
            $attempts = (int)$job['attempts'] + 1;
            $status = $attempts >= 3 ? 'failed' : 'queued';
            $db->prepare(
                'UPDATE ai_moderation_jobs
                 SET status = :status, last_error = :error
                 WHERE id = :id'
            )->execute([
                ':status' => $status,
                ':error' => mb_substr($error->getMessage(), 0, 500),
                ':id' => (int)$job['id'],
            ]);
        }
        $processed++;
    } catch (Throwable $error) {
        if ($db->inTransaction()) {
            $db->rollBack();
        }
        error_log('AI moderation worker stopped: ' . $error->getMessage());
        fwrite(STDERR, "AI moderation worker stopped; check server logs.\n");
        exit(1);
    }
}

fwrite(STDOUT, "Processed {$processed} AI moderation job(s).\n");
