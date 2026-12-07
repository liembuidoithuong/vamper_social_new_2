<?php
require_once __DIR__ . '/../config/cors.php';
require_once __DIR__ . '/../config/database.php';
require_once __DIR__ . '/libs/ApiAuth.php';

$database = new Database();
$db = $database->getConnection();
$userId = authenticateApiUser($db);
$currentToken = readBearerToken();
$currentTokenHash = hash('sha256', (string)$currentToken);

if ($_SERVER['REQUEST_METHOD'] === 'GET') {
    $stmt = $db->prepare(
        'SELECT token_hash, device_id, created_at, expires_at
         FROM api_tokens
         WHERE user_id = :user_id AND expires_at > UTC_TIMESTAMP()
         ORDER BY created_at DESC'
    );
    $stmt->execute([':user_id' => $userId]);
    $sessions = [];
    foreach ($stmt->fetchAll(PDO::FETCH_ASSOC) as $session) {
        $sessions[] = [
            'session_id' => $session['token_hash'],
            'device_id' => $session['device_id'],
            'created_at' => $session['created_at'],
            'expires_at' => $session['expires_at'],
            'is_current' => hash_equals($currentTokenHash, (string)$session['token_hash']),
        ];
    }
    echo json_encode(['success' => true, 'data' => $sessions]);
    exit();
}

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    http_response_code(405);
    header('Allow: GET, POST');
    echo json_encode(['success' => false, 'message' => 'Method not allowed.']);
    exit();
}

$data = json_decode(file_get_contents('php://input'));
$action = is_object($data) ? (string)($data->action ?? '') : '';

if ($action === 'revoke_others') {
    $stmt = $db->prepare(
        'DELETE FROM api_tokens
         WHERE user_id = :user_id AND token_hash <> :current_token_hash'
    );
    $stmt->execute([
        ':user_id' => $userId,
        ':current_token_hash' => $currentTokenHash,
    ]);
    echo json_encode([
        'success' => true,
        'message' => 'Other sessions have been signed out.',
        'data' => ['revoked_count' => $stmt->rowCount()],
    ]);
    exit();
}

if ($action === 'revoke') {
    $sessionId = is_object($data) ? (string)($data->session_id ?? '') : '';
    if (!preg_match('/^[a-f0-9]{64}$/i', $sessionId)) {
        http_response_code(400);
        echo json_encode(['success' => false, 'message' => 'A valid session is required.']);
        exit();
    }
    if (hash_equals($currentTokenHash, strtolower($sessionId))) {
        http_response_code(400);
        echo json_encode(['success' => false, 'message' => 'Use sign out to end the current session.']);
        exit();
    }
    $stmt = $db->prepare(
        'DELETE FROM api_tokens
         WHERE user_id = :user_id AND token_hash = :session_id'
    );
    $stmt->execute([
        ':user_id' => $userId,
        ':session_id' => strtolower($sessionId),
    ]);
    echo json_encode([
        'success' => true,
        'message' => $stmt->rowCount() > 0
            ? 'Session signed out.'
            : 'Session is no longer active.',
    ]);
    exit();
}

http_response_code(400);
echo json_encode(['success' => false, 'message' => 'Unsupported session action.']);
