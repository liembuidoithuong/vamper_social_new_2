<?php
require_once '../config/cors.php';
require_once '../config/database.php';
require_once __DIR__ . '/libs/ApiAuth.php';
require_once __DIR__ . '/libs/AdMobRewards.php';

$db = (new Database())->getConnection();
$userId = authenticateApiUser($db);
$requestId = trim((string)($_GET['request_id'] ?? ''));
if (!preg_match('/^[a-f0-9]{32}$/D', $requestId)) {
    http_response_code(400);
    echo json_encode(['success' => false, 'message' => 'Invalid reward request.']);
    exit;
}
try {
    ensureAdMobRewardSchema($db);
    $query = $db->prepare('SELECT reward_coins, status, expires_at FROM admob_reward_requests WHERE request_id = :id AND user_id = :uid LIMIT 1');
    $query->execute([':id' => $requestId, ':uid' => $userId]);
    $reward = $query->fetch(PDO::FETCH_ASSOC);
    if (!$reward) {
        http_response_code(404);
        echo json_encode(['success' => false, 'message' => 'Reward request not found.']);
        exit;
    }
    if ($reward['status'] === 'pending' && strtotime((string)$reward['expires_at']) <= time()) {
        $db->prepare("UPDATE admob_reward_requests SET status = 'expired' WHERE request_id = :id AND status = 'pending'")->execute([':id' => $requestId]);
        $reward['status'] = 'expired';
    }
    $balanceQuery = $db->prepare('SELECT coins FROM users WHERE id = :id AND is_active = 1');
    $balanceQuery->execute([':id' => $userId]);
    $balance = $balanceQuery->fetchColumn();
    if ($balance === false) throw new RuntimeException('User balance unavailable.');
    echo json_encode(['success' => true, 'data' => [
        'status' => $reward['status'], 'coins' => (int)$reward['reward_coins'], 'balance' => (int)$balance,
    ]]);
} catch (Throwable $error) {
    error_log('Unable to read AdMob reward status: ' . $error->getMessage());
    http_response_code(500);
    echo json_encode(['success' => false, 'message' => 'Could not read reward status.']);
}
