<?php
require_once '../config/cors.php';
require_once '../config/database.php';
require_once __DIR__ . '/../libs/ApiAuth.php';
require_once __DIR__ . '/../libs/AiModeration.php';
require_once __DIR__ . '/../libs/ContentFilters.php';
require_once __DIR__ . '/../libs/PostVisibility.php';
require_once __DIR__ . '/../libs/PostUpdate.php';

$database = new Database();
$db = $database->getConnection();

try {
    $authenticatedUserId = authenticateApiUser($db);
    $response = updateUserPost($db, $authenticatedUserId, dirname(__DIR__, 2));
    echo json_encode($response);
} catch (DomainException $error) {
    http_response_code(403);
    echo json_encode(['success' => false, 'message' => $error->getMessage()]);
} catch (InvalidArgumentException $error) {
    http_response_code(400);
    echo json_encode(['success' => false, 'message' => $error->getMessage()]);
} catch (ContentPolicyViolationException $error) {
    http_response_code(422);
    echo json_encode(['success' => false, 'message' => $error->getMessage()]);
} catch (ContentFilterServiceUnavailableException $error) {
    http_response_code(503);
    echo json_encode(['success' => false, 'message' => $error->getMessage()]);
} catch (Throwable $error) {
    if ($db->inTransaction()) {
        $db->rollBack();
    }
    error_log('Post update failed: ' . $error->getMessage());
    http_response_code(500);
    echo json_encode(['success' => false, 'message' => 'Unable to update post.']);
}
?>
