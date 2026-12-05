<?php
require_once __DIR__ . '/../config/cors.php';
require_once __DIR__ . '/../config/database.php';
require_once __DIR__ . '/libs/ApiAuth.php';
require_once __DIR__ . '/libs/ContentFilters.php';

$database = new Database();
$db = $database->getConnection();

try {
    $userId = authenticateApiUser($db);
    ensureContentFilterSchema($db);
    $globalTerms = $db->query('SELECT term FROM content_filter_terms ORDER BY term')
        ->fetchAll(PDO::FETCH_COLUMN);
    echo json_encode([
        'success' => true,
        'data' => [
            'global_terms' => $globalTerms,
            'personal_post_terms' => personalPostFilterTerms($db, $userId),
        ],
    ], JSON_UNESCAPED_UNICODE | JSON_INVALID_UTF8_SUBSTITUTE);
} catch (Throwable $error) {
    error_log('Unable to load content filters: ' . $error->getMessage());
    http_response_code(500);
    echo json_encode(['success' => false, 'message' => 'Unable to load content filters.']);
}
?>
