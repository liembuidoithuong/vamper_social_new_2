<?php
require_once '../config/cors.php';
require_once '../config/database.php';
require_once __DIR__ . '/libs/ApiAuth.php';
require_once __DIR__ . '/libs/ChatTheme.php';

$database = new Database();
$db = $database->getConnection();
$userId = authenticateApiUser($db);
$data = json_decode(file_get_contents('php://input'), true);

if (!is_array($data)) {
    http_response_code(400);
    echo json_encode(["success" => false, "message" => "Invalid request payload."]);
    exit();
}

$conversationId = filter_var(
    $data['conversation_id'] ?? null,
    FILTER_VALIDATE_INT
);
$themeId = $data['chat_theme_id'] ?? null;
if ($conversationId === false || $conversationId === null || $conversationId <= 0) {
    http_response_code(400);
    echo json_encode(["success" => false, "message" => "A valid conversation ID is required."]);
    exit();
}
if (!is_string($themeId) || !in_array($themeId, chatThemeIds(), true)) {
    http_response_code(400);
    echo json_encode(["success" => false, "message" => "Choose a valid chat theme."]);
    exit();
}

try {
    ensureChatThemeSchema($db);
    $participantStmt = $db->prepare(
        'SELECT COUNT(*) FROM conversations
         WHERE id = :conversation_id
           AND (user1_id = :user_id_one OR user2_id = :user_id_two)'
    );
    $participantStmt->execute([
        ':conversation_id' => $conversationId,
        ':user_id_one' => $userId,
        ':user_id_two' => $userId,
    ]);
    if ((int)$participantStmt->fetchColumn() === 0) {
        http_response_code(403);
        echo json_encode([
            "success" => false,
            "message" => "You are not part of this conversation."
        ]);
        exit();
    }

    $updateStmt = $db->prepare(
        'UPDATE conversations
         SET chat_theme_id = :theme_id, updated_at = updated_at
         WHERE id = :conversation_id'
    );
    $updateStmt->execute([
        ':theme_id' => $themeId,
        ':conversation_id' => $conversationId,
    ]);

    http_response_code(200);
    echo json_encode([
        "success" => true,
        "message" => "Conversation theme updated.",
        "chat_theme_id" => $themeId,
    ]);
} catch (Throwable $error) {
    error_log('Unable to update conversation theme: ' . $error->getMessage());
    http_response_code(500);
    echo json_encode([
        "success" => false,
        "message" => "Unable to update this conversation theme."
    ]);
}
?>
