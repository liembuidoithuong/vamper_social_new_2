<?php
require_once __DIR__ . '/../config/cors.php';
require_once __DIR__ . '/../config/database.php';
require_once __DIR__ . '/libs/ApiAuth.php';
require_once __DIR__ . '/libs/ContentFilters.php';

$database = new Database();
$db = $database->getConnection();

try {
    $authenticatedUserId = authenticateApiUser($db);
    $data = json_decode(file_get_contents('php://input'), true);
    if (!is_array($data)) {
        throw new InvalidArgumentException('Invalid request payload.');
    }
    $requestedUserId = filter_var($data['user_id'] ?? null, FILTER_VALIDATE_INT);
    if (!$requestedUserId || $requestedUserId !== $authenticatedUserId) {
        http_response_code(403);
        echo json_encode(['success' => false, 'message' => 'You can only update your own filter list.']);
        exit;
    }
    $terms = validatePersonalPostFilterTerms($data['terms'] ?? null);
    savePersonalPostFilterTerms($db, $authenticatedUserId, $terms);
    echo json_encode([
        'success' => true,
        'message' => 'Your personal post filter list was saved.',
        'data' => ['personal_post_terms' => $terms],
    ], JSON_UNESCAPED_UNICODE | JSON_INVALID_UTF8_SUBSTITUTE);
} catch (InvalidArgumentException $error) {
    http_response_code(400);
    echo json_encode(['success' => false, 'message' => $error->getMessage()]);
} catch (Throwable $error) {
    error_log('Unable to save personal post filters: ' . $error->getMessage());
    http_response_code(500);
    echo json_encode(['success' => false, 'message' => 'Unable to save personal post filters.']);
}
?>
