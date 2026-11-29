<?php
require_once '../config/cors.php';
require_once '../config/database.php';
require_once __DIR__ . '/libs/ApiAuth.php';

header('Cache-Control: no-store, no-cache, must-revalidate, max-age=0');
header('Pragma: no-cache');

try {
    $database = new Database();
    $db = $database->getConnection();
    $db->query('SELECT 1')->fetchColumn();
    $maintenance = apiMaintenanceState($db);

    echo json_encode([
        'success' => true,
        'status' => $maintenance['enabled'] ? 'maintenance' : 'online',
        'maintenance' => [
            'enabled' => $maintenance['enabled'],
            'message' => $maintenance['message'],
        ],
    ]);
} catch (Throwable $error) {
    error_log('Service status check failed: ' . $error->getMessage());
    http_response_code(503);
    echo json_encode([
        'success' => false,
        'status' => 'unavailable',
        'code' => 'service_unavailable',
        'message' => 'The service is temporarily unavailable.',
    ]);
}
