<?php
require_once __DIR__ . '/libs/AdminTools.php';
require_once __DIR__ . '/api/libs/PolygonUsdcPayments.php';
require_once __DIR__ . '/api/libs/SolanaPayments.php';
require_once __DIR__ . '/api/libs/ConfiguredCryptoPayments.php';
require_once __DIR__ . '/api/libs/DeviceSecurity.php';
require_once __DIR__ . '/api/libs/AiModeration.php';
require_once __DIR__ . '/api/libs/ContentFilters.php';
require_once __DIR__ . '/api/libs/LiveKit.php';
require_once __DIR__ . '/api/libs/ProfileExtras.php';

function adminQueryString(string $key, string $default = ''): string
{
    return isset($_GET[$key]) && is_string($_GET[$key]) ? $_GET[$key] : $default;
}

function adminDeleteRowsIfTableExists(PDO $db, string $table, string $where, array $params): void
{
    if (!adminTableExists($db, $table)) {
        return;
    }

    $stmt = $db->prepare("DELETE FROM `$table` WHERE $where");
    $stmt->execute($params);
}

function adminCollectUploadPath(array &$paths, mixed $value): void
{
    if (!is_string($value) || $value === '') {
        return;
    }

    $path = parse_url($value, PHP_URL_PATH);
    if (!is_string($path)) {
        return;
    }
    $marker = strpos($path, 'uploads/');
    if ($marker === false) {
        return;
    }

    $relativePath = substr($path, $marker);
    if (str_contains($relativePath, '..') || str_contains($relativePath, "\\")) {
        return;
    }

    $paths[$relativePath] = true;
}

function adminDeleteUploads(array $paths): void
{
    $uploadRoot = realpath(__DIR__ . '/uploads');
    if ($uploadRoot === false) {
        return;
    }

    foreach (array_keys($paths) as $relativePath) {
        $absolutePath = realpath(__DIR__ . '/' . $relativePath);
        if ($absolutePath !== false
            && str_starts_with($absolutePath, $uploadRoot . DIRECTORY_SEPARATOR)
            && is_file($absolutePath)) {
            @unlink($absolutePath);
        }
    }
}

function adminIsHttpsUrl(string $url): bool
{
    $parts = parse_url($url);
    return filter_var($url, FILTER_VALIDATE_URL) !== false
        && is_array($parts)
        && strtolower((string)($parts['scheme'] ?? '')) === 'https'
        && isset($parts['host'])
        && !isset($parts['user'])
        && !isset($parts['pass']);
}

function adminClosePartyMedia(PDO $db, int $partyId): bool
{
    $settings = liveKitSettings($db);
    if ($settings === null) {
        return false;
    }

    $roomName = 'vamper-party-' . $partyId;
    $rooms = liveKitAdminRequest($settings, 'ListRooms', ['names' => [$roomName]]);
    if (!empty($rooms['rooms'])) {
        liveKitAdminRequest($settings, 'DeleteRoom', ['room' => $roomName]);
    }
    return true;
}

ini_set('session.use_strict_mode', '1');
session_name('vamper_admin');
session_set_cookie_params([
    'httponly' => true,
    'secure' => !empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off',
    'samesite' => 'Lax',
]);
session_start();

$host = getenv('VAMPER_DB_HOST') ?: 'localhost';
$db_name = getenv('VAMPER_DB_NAME') ?: 'vamper_social';
$username = getenv('VAMPER_DB_USER') ?: 'root';
$password = getenv('VAMPER_DB_PASSWORD') ?: '';

try {
    $db = new PDO(
        "mysql:host=$host;dbname=$db_name;charset=utf8mb4",
        $username,
        $password,
        [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]
    );
    if ($_SERVER['REQUEST_METHOD'] === 'POST' || !empty($_SESSION['admin_logged_in'])) {
        ensureAdminToolsSchema($db);
    }
} catch (Throwable $e) {
    error_log('Admin database initialization failed: ' . $e->getMessage());
    http_response_code(500);
    exit('Admin database initialization failed. Check database access and migration permissions.');
}

if (empty($_SESSION['admin_csrf'])) {
    $_SESSION['admin_csrf'] = bin2hex(random_bytes(32));
}
$csrfToken = $_SESSION['admin_csrf'];
$postInputInvalid = false;
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    foreach ($_POST as $value) {
        if (!is_string($value)) {
            $postInputInvalid = true;
            break;
        }
    }
}

$tab = $_SERVER['REQUEST_METHOD'] === 'POST' && is_string($_POST['tab'] ?? null)
    ? $_POST['tab']
    : adminQueryString('tab', 'users');
$requestedAiSection = $_SERVER['REQUEST_METHOD'] === 'POST'
    ? (is_string($_POST['ai_section'] ?? null) ? $_POST['ai_section'] : '')
    : adminQueryString('ai_section', 'ai');
$aiSection = in_array($requestedAiSection, ['ai', 'manual'], true)
    ? $requestedAiSection
    : 'ai';
$requestedFilterPage = $_SERVER['REQUEST_METHOD'] === 'POST'
    ? (is_string($_POST['ai_filter_page'] ?? null) ? $_POST['ai_filter_page'] : '1')
    : adminQueryString('ai_filter_page', '1');
$contentFilterPage = max(1, min(100000, (int)$requestedFilterPage));
$contentFilterPageSize = 100;
$contentFilterTotalPages = 1;
$contentFilterTotal = 0;
$search = trim(adminQueryString('search'));
$page = min(100000, max(1, intval(adminQueryString('page', '1'))));
$limit = 10;
$offset = ($page - 1) * $limit;

// Posts pagination
$postPage = min(100000, max(1, intval(adminQueryString('post_page', '1'))));
$postLimit = 10;
$postOffset = ($postPage - 1) * $postLimit;

// Transactions pagination
$txPage = min(100000, max(1, intval(adminQueryString('tx_page', '1'))));
$txLimit = 10;
$txOffset = ($txPage - 1) * $txLimit;
$userStatus = adminQueryString('status');
$dateFrom = adminQueryString('date_from', date('Y-m-01'));
$dateTo = adminQueryString('date_to', date('Y-m-d'));
$txSearch = trim(adminQueryString('tx_search'));
$txStatus = adminQueryString('tx_status');
$txDateFrom = adminQueryString('tx_from');
$txDateTo = adminQueryString('tx_to');
$partySearch = trim(adminQueryString('party_search'));
$partyPage = min(100000, max(1, intval(adminQueryString('party_page', '1'))));
$partyLimit = 20;
$deviceSearch = trim(adminQueryString('device_search'));
$devicePage = min(100000, max(1, intval(adminQueryString('device_page', '1'))));
$deviceLimit = 25;

$error = '';
$success = '';

// Handle Login POST
if ($_SERVER['REQUEST_METHOD'] === 'POST' && isset($_POST['login'])) {
    $email = is_string($_POST['email'] ?? null) ? trim($_POST['email']) : '';
    $pass = is_string($_POST['password'] ?? null) ? $_POST['password'] : '';

    if ($postInputInvalid || !is_string($_POST['csrf_token'] ?? null) || !hash_equals($csrfToken, $_POST['csrf_token'])) {
        $error = "Phiên đăng nhập không hợp lệ. Vui lòng tải lại trang.";
    } elseif (empty($email) || empty($pass)) {
        $error = "Vui lòng nhập đầy đủ email và mật khẩu.";
    } else {
        $stmt = $db->prepare(
            "SELECT u.id, u.full_name, u.email, u.password, u.role, u.is_active,
                    a.admin_role
             FROM users u
             INNER JOIN admin_accounts a ON a.user_id = u.id
             WHERE u.email = :email AND u.role = 'admin' LIMIT 1"
        );
        $stmt->execute([':email' => strtolower($email)]);

        if ($stmt->rowCount() > 0) {
            $user = $stmt->fetch(PDO::FETCH_ASSOC);
            if (password_verify($pass, $user['password'])) {
                if ($user['is_active'] == 0) {
                    $error = "Tài khoản admin này đã bị khóa.";
                } else {
                    session_regenerate_id(true);
                    $_SESSION['admin_logged_in'] = true;
                    $_SESSION['admin_id'] = (int)$user['id'];
                    $_SESSION['admin_name'] = $user['full_name'];
                    $_SESSION['admin_role'] = $user['admin_role'];
                    $_SESSION['admin_csrf'] = bin2hex(random_bytes(32));
                    header('Location: admin.php');
                    exit;
                }
            } else {
                $error = "Sai thông tin đăng nhập hoặc không có quyền admin.";
            }
        } else {
            $error = "Sai thông tin đăng nhập hoặc không có quyền admin.";
        }
    }
}

// Rotate stale or revoked admin sessions.
$isAdminLoggedIn = isset($_SESSION['admin_logged_in'], $_SESSION['admin_id'])
    && $_SESSION['admin_logged_in'] === true;
if ($isAdminLoggedIn) {
    $sessionAdmin = $db->prepare(
        "SELECT u.full_name, a.admin_role FROM users u
         INNER JOIN admin_accounts a ON a.user_id = u.id
         WHERE u.id = :id AND u.role = 'admin' AND u.is_active = 1"
    );
    $sessionAdmin->execute([':id' => $_SESSION['admin_id']]);
    $currentAdmin = $sessionAdmin->fetch(PDO::FETCH_ASSOC);
    if (!$currentAdmin) {
        $_SESSION = [];
        session_destroy();
        $isAdminLoggedIn = false;
        $error = 'Tài khoản quản trị không còn quyền truy cập.';
    } else {
        $_SESSION['admin_name'] = $currentAdmin['full_name'];
        $_SESSION['admin_role'] = $currentAdmin['admin_role'];
    }
}

if ($isAdminLoggedIn) {
    ensurePartyManagementSchema($db);
    ensureConfiguredCryptoSchema($db);
    ensureDeviceSecuritySchema($db);
    ensureAiModerationSchema($db);
    ensureContentFilterSchema($db);
    $db->exec("CREATE TABLE IF NOT EXISTS settings (
        `key` VARCHAR(255) PRIMARY KEY,
        `value` TEXT NOT NULL
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");
}

// Handle CRUD & Dashboard Actions
if ($isAdminLoggedIn && $_SERVER['REQUEST_METHOD'] === 'POST') {
    $postAction = is_string($_POST['action'] ?? null) ? $_POST['action'] : '';
    $requiredPermission = match ($postAction) {
        'set_user_status', 'send_user_warning', 'create_user', 'edit_user', 'delete_user' => 'users',
        'save_device_policy', 'set_device_status' => 'devices',
        'save_ai_moderation_settings', 'delete_ai_moderation_model', 'activate_ai_moderation_model',
        'save_local_vision_settings', 'add_content_filter_term', 'delete_content_filter_term',
        'import_content_filter_file' => 'settings',
        'save_livekit_settings' => 'settings',
        'review_ai_moderation' => 'ai_moderation',
        'adjust_coins', 'save_polygon_payment_settings', 'save_solana_payment_settings',
        'save_configured_crypto_method' => 'finance',
        'save_app_maintenance' => 'finance',
        'save_admob_config' => 'settings',
        'create_party', 'save_party', 'set_party_status', 'delete_party' => 'parties',
        'set_post_status', 'delete_post', 'review_report', 'delete_report' => 'reports',
        'create_shop_item', 'save_shop_item', 'toggle_shop_item', 'delete_shop_item' => 'shop',
        'delete_transaction' => 'finance',
        'set_admin_role' => 'admins',
        'logout' => 'dashboard',
        default => null,
    };

    if ($postInputInvalid) {
        $error = 'Form data is invalid.';
    } elseif (!is_string($_POST['csrf_token'] ?? null) || !hash_equals($csrfToken, $_POST['csrf_token'])) {
        $error = 'Yêu cầu không hợp lệ hoặc đã hết hạn. Vui lòng tải lại trang.';
    } elseif ($postAction === 'logout') {
        $_SESSION = [];
        session_destroy();
        header('Location: admin.php');
        exit;
    } elseif ($requiredPermission === null) {
        $error = 'Thao tác không được hỗ trợ.';
    } elseif (!adminHasPermission($_SESSION['admin_role'], $requiredPermission)) {
        http_response_code(403);
        $error = 'Tài khoản của bạn không được cấp quyền cho thao tác này.';
    } elseif ($postAction === 'add_content_filter_term') {
        $term = trim(preg_replace('/\s+/u', ' ', $_POST['content_filter_term'] ?? '') ?? '');
        if (mb_strlen($term, 'UTF-8') < 2 || mb_strlen($term, 'UTF-8') > 120) {
            $error = 'Từ/cụm từ cấm phải dài từ 2 đến 120 ký tự.';
        } else {
            try {
                $db->beginTransaction();
                $insertTerm = $db->prepare(
                    'INSERT INTO content_filter_terms (term, created_by) VALUES (:term, :admin_id)'
                );
                $insertTerm->execute([
                    ':term' => $term,
                    ':admin_id' => (int)$_SESSION['admin_id'],
                ]);
                writeAdminAudit(
                    $db,
                    (int)$_SESSION['admin_id'],
                    'content_filter_term_added',
                    'content_filter_term',
                    (int)$db->lastInsertId(),
                    ['term' => $term]
                );
                $db->commit();
                $success = 'Đã thêm từ khóa cấm.';
            } catch (PDOException $exception) {
                if ($db->inTransaction()) $db->rollBack();
                if ($exception->getCode() === '23000') {
                    $error = 'Từ/cụm từ này đã có trong danh sách.';
                } else {
                    error_log('Content filter term insert failed: ' . $exception->getMessage());
                    $error = 'Không thể thêm từ khóa cấm.';
                }
            } catch (Throwable $exception) {
                if ($db->inTransaction()) $db->rollBack();
                error_log('Content filter term insert failed: ' . $exception->getMessage());
                $error = 'Không thể thêm từ khóa cấm.';
            }
        }
    } elseif ($postAction === 'import_content_filter_file') {
        $upload = $_FILES['content_filter_file'] ?? null;
        if (!is_array($upload) || !is_int($upload['error'] ?? null)) {
            $error = 'Vui lòng chọn một tệp danh sách hợp lệ để nhập.';
        } elseif ($upload['error'] !== UPLOAD_ERR_OK) {
            $error = match ($upload['error']) {
                UPLOAD_ERR_NO_FILE => 'Vui lòng chọn tệp danh sách cần nhập.',
                UPLOAD_ERR_INI_SIZE, UPLOAD_ERR_FORM_SIZE => 'Tệp vượt giới hạn tải lên của PHP. Hãy tăng upload_max_filesize và post_max_size.',
                default => 'Tải tệp lên thất bại. Vui lòng thử lại.',
            };
        } elseif (
            !is_string($upload['tmp_name'] ?? null)
            || !is_uploaded_file($upload['tmp_name'])
        ) {
            $error = 'Tệp tải lên không hợp lệ.';
        } else {
            $originalName = is_string($upload['name'] ?? null) ? $upload['name'] : '';
            $extension = strtolower(pathinfo($originalName, PATHINFO_EXTENSION));
            $fileSize = filesize($upload['tmp_name']);
            if (!in_array($extension, ['txt', 'docx', 'pdf'], true)) {
                $error = 'Chỉ hỗ trợ tệp .txt, .docx và .pdf.';
            } elseif (!is_int($fileSize) || $fileSize < 1 || $fileSize > 10 * 1024 * 1024) {
                $error = 'Tệp phải có dung lượng từ 1 byte đến 10 MB.';
            } else {
                $mimeType = (new finfo(FILEINFO_MIME_TYPE))->file($upload['tmp_name']);
                $fileHeader = file_get_contents($upload['tmp_name'], false, null, 0, 5);
                if (
                    ($extension === 'pdf' && ($mimeType !== 'application/pdf' || $fileHeader !== '%PDF-'))
                    || ($extension === 'docx' && (!is_string($fileHeader) || !str_starts_with($fileHeader, 'PK')))
                    || ($extension === 'txt' && !in_array($mimeType, ['text/plain', 'application/octet-stream'], true))
                ) {
                    $error = 'Nội dung tệp không khớp với định dạng đã chọn.';
                } else {
                    try {
                        $importText = contentFilterExtractImportText($upload['tmp_name'], $extension);
                        $importTerms = parseContentFilterImportTerms($importText);
                        $db->beginTransaction();
                        $insertTerm = $db->prepare(
                            'INSERT IGNORE INTO content_filter_terms (term, created_by)
                             VALUES (:term, :admin_id)'
                        );
                        $insertedCount = 0;
                        foreach ($importTerms as $term) {
                            $insertTerm->execute([
                                ':term' => $term,
                                ':admin_id' => (int)$_SESSION['admin_id'],
                            ]);
                            $insertedCount += $insertTerm->rowCount();
                        }
                        writeAdminAudit(
                            $db,
                            (int)$_SESSION['admin_id'],
                            'content_filter_terms_imported',
                            'content_filter_terms',
                            null,
                            [
                                'extension' => $extension,
                                'inserted_count' => $insertedCount,
                                'duplicate_count' => count($importTerms) - $insertedCount,
                            ]
                        );
                        $db->commit();
                        $success = sprintf(
                            'Đã nhập %d từ/cụm từ mới; bỏ qua %d mục trùng lặp.',
                            $insertedCount,
                            count($importTerms) - $insertedCount
                        );
                    } catch (InvalidArgumentException $exception) {
                        if ($db->inTransaction()) $db->rollBack();
                        $error = $exception->getMessage();
                    } catch (Throwable $exception) {
                        if ($db->inTransaction()) $db->rollBack();
                        error_log('Content filter file import failed: ' . $exception->getMessage());
                        $error = 'Không thể đọc hoặc nhập tệp danh sách.';
                    }
                }
            }
        }
    } elseif ($postAction === 'delete_content_filter_term') {
        $termId = filter_var($_POST['content_filter_term_id'] ?? null, FILTER_VALIDATE_INT);
        if (!$termId || $termId < 1) {
            $error = 'Từ khóa cấm không hợp lệ.';
        } else {
            try {
                $db->beginTransaction();
                $termQuery = $db->prepare('SELECT term FROM content_filter_terms WHERE id = :id FOR UPDATE');
                $termQuery->execute([':id' => $termId]);
                $term = $termQuery->fetchColumn();
                if (!is_string($term)) {
                    throw new DomainException('Không tìm thấy từ khóa cấm.');
                }
                $db->prepare('DELETE FROM content_filter_terms WHERE id = :id')->execute([':id' => $termId]);
                writeAdminAudit(
                    $db,
                    (int)$_SESSION['admin_id'],
                    'content_filter_term_deleted',
                    'content_filter_term',
                    $termId,
                    ['term' => $term]
                );
                $db->commit();
                $success = 'Đã xóa từ khóa cấm.';
            } catch (DomainException $exception) {
                if ($db->inTransaction()) $db->rollBack();
                $error = $exception->getMessage();
            } catch (Throwable $exception) {
                if ($db->inTransaction()) $db->rollBack();
                error_log('Content filter term deletion failed: ' . $exception->getMessage());
                $error = 'Không thể xóa từ khóa cấm.';
            }
        }
    } elseif ($postAction === 'save_local_vision_settings') {
        $enabled = filter_var($_POST['local_vision_enabled'] ?? null, FILTER_VALIDATE_INT);
        $model = trim(is_string($_POST['local_vision_model'] ?? null) ? $_POST['local_vision_model'] : '');
        if (!in_array($enabled, [0, 1], true) || strlen($model) > 120 || ($enabled === 1 && $model === '')) {
            $error = 'Hãy chọn trạng thái và tên model Ollama hợp lệ.';
        } else {
            try {
                $db->prepare(
                    'UPDATE ai_moderation_settings
                     SET local_vision_enabled = :enabled, local_vision_model = :model
                     WHERE id = 1'
                )->execute([
                    ':enabled' => $enabled,
                    ':model' => $model !== '' ? $model : null,
                ]);
                writeAdminAudit(
                    $db,
                    (int)$_SESSION['admin_id'],
                    'local_image_moderation_settings_updated',
                    'ai_moderation_settings',
                    '1',
                    ['enabled' => $enabled === 1, 'model' => $model]
                );
                $success = $enabled === 1
                    ? 'Đã bật kiểm tra ảnh bằng Ollama local. Bài có ảnh sẽ bị từ chối nếu model báo nhạy cảm hoặc không thể kiểm tra.'
                    : 'Đã tắt kiểm tra ảnh Ollama local.';
            } catch (Throwable $exception) {
                error_log('Local image moderation settings update failed: ' . $exception->getMessage());
                $error = 'Không thể lưu cấu hình kiểm tra ảnh local.';
            }
        }
    } elseif ($postAction === 'save_ai_moderation_settings') {
        $enabled = filter_var($_POST['ai_enabled'] ?? null, FILTER_VALIDATE_INT);
        $provider = is_string($_POST['ai_provider'] ?? null) ? $_POST['ai_provider'] : '';
        $endpoint = trim(is_string($_POST['ai_endpoint'] ?? null) ? $_POST['ai_endpoint'] : '');
        $model = trim(is_string($_POST['ai_model'] ?? null) ? $_POST['ai_model'] : '');
        $apiKey = trim(is_string($_POST['ai_api_key'] ?? null) ? $_POST['ai_api_key'] : '');
        $profileId = ($_POST['ai_model_profile_id'] ?? '') === ''
            ? null
            : filter_var($_POST['ai_model_profile_id'], FILTER_VALIDATE_INT);
        $hideThreshold = filter_var($_POST['auto_hide_threshold'] ?? null, FILTER_VALIDATE_FLOAT);
        $reviewThreshold = filter_var($_POST['review_threshold'] ?? null, FILTER_VALIDATE_FLOAT);
        $currentAiSettings = aiModerationSettings($db);

        if (
            !in_array($enabled, [0, 1], true)
            || ($profileId !== null && (!is_int($profileId) || $profileId < 1))
            || !in_array($provider, AI_MODERATION_PROVIDERS, true)
            || $model === '' || strlen($model) > 120
            || $hideThreshold === false || $hideThreshold <= 0 || $hideThreshold > 1
            || $reviewThreshold === false || $reviewThreshold < 0
            || $reviewThreshold >= $hideThreshold
            || strlen($endpoint) > 2048
            || ($provider === 'openai_compatible' && $endpoint === '')
        ) {
            $error = 'Vui lòng kiểm tra provider, model, endpoint và hai ngưỡng (0–1, review thấp hơn auto-hide).';
        } else {
            try {
                $resolvedEndpoint = aiModerationEndpoint($provider, $endpoint !== '' ? $endpoint : null);
                aiModerationValidateEndpoint($resolvedEndpoint, $provider);
                $profile = null;
                if ($profileId !== null) {
                    $profileStmt = $db->prepare('SELECT * FROM ai_moderation_models WHERE id = :id');
                    $profileStmt->execute([':id' => $profileId]);
                    $profile = $profileStmt->fetch(PDO::FETCH_ASSOC);
                    if (!$profile) {
                        throw new DomainException('Model đã chọn không còn tồn tại. Vui lòng tải lại trang.');
                    }
                }
                $savedKey = $profile['api_key_encrypted'] ?? null;
                if ($profileId === null
                    && $provider === $currentAiSettings['provider']
                    && !empty($currentAiSettings['api_key_encrypted'])) {
                    $savedKey = $currentAiSettings['api_key_encrypted'];
                }
                $encryptedKey = $apiKey !== '' ? aiModerationEncrypt($apiKey) : $savedKey;
                $plainKey = $apiKey !== ''
                    ? $apiKey
                    : aiModerationDecrypt($encryptedKey);
                if ($enabled === 1 && (!$encryptedKey || !$plainKey || $model === '')) {
                    throw new DomainException('Cần có API key và model trước khi bật AI moderation.');
                }

                $db->beginTransaction();
                if ($profileId === null) {
                    $db->prepare(
                        'INSERT INTO ai_moderation_models (provider, endpoint, model, api_key_encrypted)
                         VALUES (:provider, :endpoint, :model, :api_key)'
                    )->execute([
                        ':provider' => $provider,
                        ':endpoint' => $endpoint !== '' ? $endpoint : null,
                        ':model' => $model,
                        ':api_key' => $encryptedKey,
                    ]);
                    $profileId = (int)$db->lastInsertId();
                } else {
                    $db->prepare(
                        'UPDATE ai_moderation_models
                         SET provider = :provider, endpoint = :endpoint, model = :model,
                             api_key_encrypted = :api_key
                         WHERE id = :id'
                    )->execute([
                        ':provider' => $provider,
                        ':endpoint' => $endpoint !== '' ? $endpoint : null,
                        ':model' => $model,
                        ':api_key' => $encryptedKey,
                        ':id' => $profileId,
                    ]);
                }
                $db->prepare(
                    'UPDATE ai_moderation_settings
                     SET active_model_id = :active_model_id, enabled = :enabled,
                         provider = :provider, endpoint = :endpoint,
                         model = :model, api_key_encrypted = :api_key,
                         auto_hide_threshold = :hide_threshold, review_threshold = :review_threshold
                     WHERE id = 1'
                )->execute([
                    ':active_model_id' => $profileId,
                    ':enabled' => $enabled,
                    ':provider' => $provider,
                    ':endpoint' => $endpoint !== '' ? $endpoint : null,
                    ':model' => $model,
                    ':api_key' => $encryptedKey,
                    ':hide_threshold' => $hideThreshold,
                    ':review_threshold' => $reviewThreshold,
                ]);
                writeAdminAudit(
                    $db,
                    (int)$_SESSION['admin_id'],
                    'ai_moderation_settings_updated',
                    'ai_moderation_settings',
                    '1',
                    [
                        'enabled' => $enabled === 1,
                        'provider' => $provider,
                        'model' => $model,
                        'model_profile_id' => $profileId,
                        'api_key_changed' => $apiKey !== '',
                    ]
                );
                $db->commit();
                $success = $enabled === 1
                    ? 'Đã lưu và bật cấu hình AI moderation.'
                    : 'Đã lưu cấu hình AI moderation (đang tắt).';
            } catch (DomainException $exception) {
                if ($db->inTransaction()) $db->rollBack();
                $error = $exception->getMessage();
            } catch (Throwable $exception) {
                if ($db->inTransaction()) $db->rollBack();
                error_log('AI moderation configuration update failed: ' . $exception->getMessage());
                $error = 'Không thể lưu cấu hình AI. Kiểm tra khóa mã hóa trên server và endpoint.';
            }
        }
    } elseif ($postAction === 'activate_ai_moderation_model') {
        $profileId = filter_var($_POST['ai_model_profile_id'] ?? null, FILTER_VALIDATE_INT);
        if (!$profileId || $profileId < 1) {
            $error = 'Model không hợp lệ.';
        } else {
            try {
                $profileStmt = $db->prepare('SELECT * FROM ai_moderation_models WHERE id = :id');
                $profileStmt->execute([':id' => $profileId]);
                $profile = $profileStmt->fetch(PDO::FETCH_ASSOC);
                if (!$profile) {
                    throw new DomainException('Model đã chọn không còn tồn tại.');
                }
                $settings = aiModerationSettings($db);
                if (!empty($settings['enabled']) && !aiModerationDecrypt($profile['api_key_encrypted'])) {
                    throw new DomainException('Model này chưa có API key nên không thể dùng khi AI đang bật.');
                }
                aiModerationValidateEndpoint(
                    aiModerationEndpoint($profile['provider'], $profile['endpoint']),
                    $profile['provider']
                );
                $db->beginTransaction();
                $db->prepare(
                    'UPDATE ai_moderation_settings
                     SET active_model_id = :id, provider = :provider, endpoint = :endpoint,
                         model = :model, api_key_encrypted = :api_key
                     WHERE id = 1'
                )->execute([
                    ':id' => $profileId,
                    ':provider' => $profile['provider'],
                    ':endpoint' => $profile['endpoint'],
                    ':model' => $profile['model'],
                    ':api_key' => $profile['api_key_encrypted'],
                ]);
                writeAdminAudit(
                    $db,
                    (int)$_SESSION['admin_id'],
                    'ai_moderation_model_activated',
                    'ai_moderation_model',
                    $profileId,
                    ['provider' => $profile['provider'], 'model' => $profile['model']]
                );
                $db->commit();
                $success = 'Đã chuyển sang model AI đã chọn.';
            } catch (DomainException $exception) {
                if ($db->inTransaction()) $db->rollBack();
                $error = $exception->getMessage();
            } catch (Throwable $exception) {
                if ($db->inTransaction()) $db->rollBack();
                error_log('AI moderation model activation failed: ' . $exception->getMessage());
                $error = 'Không thể chuyển model AI. Kiểm tra endpoint và khóa mã hóa server.';
            }
        }
    } elseif ($postAction === 'delete_ai_moderation_model') {
        $profileId = filter_var($_POST['ai_model_profile_id'] ?? null, FILTER_VALIDATE_INT);
        if (!$profileId || $profileId < 1) {
            $error = 'Model không hợp lệ.';
        } else {
            try {
                $profileStmt = $db->prepare('SELECT id, provider, model FROM ai_moderation_models WHERE id = :id');
                $profileStmt->execute([':id' => $profileId]);
                $profile = $profileStmt->fetch(PDO::FETCH_ASSOC);
                if (!$profile) {
                    throw new DomainException('Model đã chọn không còn tồn tại.');
                }
                $settings = aiModerationSettings($db);
                if ((int)$settings['active_model_id'] === $profileId && !empty($settings['enabled'])) {
                    throw new DomainException('Không thể xóa model đang hoạt động khi AI moderation đang bật. Hãy chuyển model hoặc tắt AI trước.');
                }
                $db->beginTransaction();
                $db->prepare('DELETE FROM ai_moderation_models WHERE id = :id')->execute([':id' => $profileId]);
                if ((int)($settings['active_model_id'] ?? 0) === $profileId) {
                    $db->exec(
                        "UPDATE ai_moderation_settings
                         SET active_model_id = NULL, enabled = 0, provider = 'openai_compatible',
                             endpoint = NULL, model = NULL, api_key_encrypted = NULL
                         WHERE id = 1"
                    );
                }
                writeAdminAudit(
                    $db,
                    (int)$_SESSION['admin_id'],
                    'ai_moderation_model_deleted',
                    'ai_moderation_model',
                    $profileId,
                    ['provider' => $profile['provider'], 'model' => $profile['model']]
                );
                $db->commit();
                $success = 'Đã xóa model AI.';
            } catch (DomainException $exception) {
                if ($db->inTransaction()) $db->rollBack();
                $error = $exception->getMessage();
            } catch (Throwable $exception) {
                if ($db->inTransaction()) $db->rollBack();
                error_log('AI moderation model deletion failed: ' . $exception->getMessage());
                $error = 'Không thể xóa model AI.';
            }
        }
    } elseif ($postAction === 'review_ai_moderation') {
        $jobId = filter_var($_POST['job_id'] ?? null, FILTER_VALIDATE_INT);
        $decision = is_string($_POST['decision'] ?? null) ? $_POST['decision'] : '';
        if (!$jobId || !in_array($decision, ['approve', 'hide', 'reviewed', 'retry'], true)) {
            $error = 'Quyết định kiểm duyệt AI không hợp lệ.';
        } else {
            try {
                $db->beginTransaction();
                $jobQuery = $db->prepare(
                    'SELECT id, target_type, target_id, status, post_status_after_moderation
                     FROM ai_moderation_jobs WHERE id = :id FOR UPDATE'
                );
                $jobQuery->execute([':id' => $jobId]);
                $job = $jobQuery->fetch(PDO::FETCH_ASSOC);
                if (!$job) {
                    throw new DomainException('Không tìm thấy mục kiểm duyệt AI.');
                }
                if ($decision === 'retry') {
                    if ($job['status'] !== 'failed') {
                        throw new DomainException('Chỉ có thể chạy lại mục kiểm duyệt đã thất bại.');
                    }
                    $db->prepare(
                        "UPDATE ai_moderation_jobs
                         SET status = 'queued', attempts = 0, last_error = NULL,
                             risk_score = NULL, confidence = NULL, categories_json = NULL,
                             explanation = NULL, provider = NULL, model = NULL
                         WHERE id = :id"
                    )->execute([':id' => $jobId]);
                    $jobStatus = 'retried';
                } elseif (
                    in_array($job['target_type'], ['post', 'comment'], true)
                    && in_array($decision, ['approve', 'hide'], true)
                ) {
                    if ($job['status'] === 'processing') {
                        throw new DomainException('Mục này đang được worker xử lý. Hãy đợi worker dừng rồi tải lại trang.');
                    }
                    if ($job['target_type'] === 'post') {
                        $db->prepare('UPDATE posts SET status = :status WHERE id = :id')
                            ->execute([
                                ':status' => $decision === 'approve'
                                    ? (int)($job['post_status_after_moderation'] ?? 1)
                                    : 0,
                                ':id' => (int)$job['target_id'],
                            ]);
                    } else {
                        $commentOwner = $db->prepare(
                            'SELECT user_id FROM post_comments WHERE id = :id LIMIT 1 FOR UPDATE'
                        );
                        $commentOwner->execute([':id' => (int)$job['target_id']]);
                        $commentUserId = $commentOwner->fetchColumn();
                        if ($commentUserId === false) {
                            throw new DomainException('Bình luận không còn tồn tại.');
                        }
                        createUserNotification(
                            $db,
                            (int)$commentUserId,
                            (int)$_SESSION['admin_id'],
                            $decision === 'approve' ? 'comment_moderation_approved' : 'account_warning',
                            $decision === 'approve' ? 'Comment approved' : 'Comment warning',
                            $decision === 'approve'
                                ? 'An administrator approved your comment. It is now visible.'
                                : 'An administrator reviewed your comment and confirmed it violates our Community Guidelines. It will remain hidden. Please follow the guidelines.'
                        );
                    }
                    $jobStatus = $decision === 'approve' ? 'approved_by_admin' : 'hidden_by_admin';
                } elseif ($job['target_type'] === 'report' && $decision === 'reviewed') {
                    $jobStatus = 'reviewed';
                } else {
                    throw new DomainException('Quyết định không áp dụng cho loại mục này.');
                }
                $db->prepare(
                    'UPDATE ai_moderation_jobs
                     SET status = :status, reviewed_by = :admin, reviewed_at = UTC_TIMESTAMP()
                     WHERE id = :id'
                )->execute([
                    ':status' => $jobStatus,
                    ':admin' => (int)$_SESSION['admin_id'],
                    ':id' => $jobId,
                ]);
                writeAdminAudit(
                    $db,
                    (int)$_SESSION['admin_id'],
                    'ai_moderation_' . $jobStatus,
                    $job['target_type'],
                    (int)$job['target_id'],
                    ['job_id' => $jobId]
                );
                $db->commit();
                $success = 'Đã lưu quyết định kiểm duyệt AI.';
            } catch (DomainException $exception) {
                if ($db->inTransaction()) $db->rollBack();
                $error = $exception->getMessage();
            } catch (Throwable $exception) {
                if ($db->inTransaction()) $db->rollBack();
                error_log('AI moderation review failed: ' . $exception->getMessage());
                $error = 'Không thể lưu quyết định kiểm duyệt AI.';
            }
        }
    } elseif ($postAction === 'create_party') {
        $title = trim($_POST['title'] ?? '');
        $theme = trim($_POST['theme'] ?? '');
        $isPrivate = filter_var($_POST['is_private'] ?? null, FILTER_VALIDATE_INT);
        $password = trim($_POST['password'] ?? '');
        if (
            $title === '' || mb_strlen($title) > 255 || $theme === '' || mb_strlen($theme) > 100
            || !in_array($isPrivate, [0, 1], true)
            || ($isPrivate === 1 && ($password === '' || strlen($password) > 72))
        ) {
            $error = 'Vui lòng kiểm tra tên, chủ đề, chế độ riêng tư và mật khẩu phòng.';
        } else {
            try {
                $db->beginTransaction();
                $insertParty = $db->prepare(
                    'INSERT INTO parties (host_id, title, theme, is_private, password, participants_count, is_live, created_at)
                     VALUES (:host_id, :title, :theme, :is_private, :password, 1, 1, NOW())'
                );
                $insertParty->execute([
                    ':host_id' => (int)$_SESSION['admin_id'],
                    ':title' => $title,
                    ':theme' => $theme,
                    ':is_private' => $isPrivate,
                    ':password' => $isPrivate === 1 ? password_hash($password, PASSWORD_DEFAULT) : null,
                ]);
                $partyId = (int)$db->lastInsertId();
                writeAdminAudit($db, (int)$_SESSION['admin_id'], 'party_created', 'party', $partyId, [
                    'title' => $title,
                    'host_id' => (int)$_SESSION['admin_id'],
                ]);
                $db->commit();
                $success = 'Đã tạo phòng Party mới.';
            } catch (Throwable $exception) {
                if ($db->inTransaction()) $db->rollBack();
                error_log('Admin party creation failed: ' . $exception->getMessage());
                $error = 'Không thể tạo phòng Party.';
            }
        }
    } elseif (in_array($postAction, ['save_party', 'set_party_status'], true)) {
        $partyId = filter_var($_POST['party_id'] ?? null, FILTER_VALIDATE_INT);
        $partyQuery = $db->prepare('SELECT * FROM parties WHERE id = :id LIMIT 1');
        if (!$partyId || $partyId < 1) {
            $error = 'Phòng Party không hợp lệ.';
        } else {
            $partyQuery->execute([':id' => $partyId]);
            $party = $partyQuery->fetch(PDO::FETCH_ASSOC);
            if (!$party) {
                $error = 'Không tìm thấy phòng Party.';
            } else {
                $title = $postAction === 'set_party_status' ? (string)$party['title'] : trim($_POST['title'] ?? '');
                $theme = $postAction === 'set_party_status' ? (string)$party['theme'] : trim($_POST['theme'] ?? '');
                $isPrivate = $postAction === 'set_party_status'
                    ? (int)$party['is_private']
                    : filter_var($_POST['is_private'] ?? null, FILTER_VALIDATE_INT);
                $password = trim($_POST['password'] ?? '');
                $isLive = filter_var($_POST['is_live'] ?? null, FILTER_VALIDATE_INT);

                if (
                    $title === '' || mb_strlen($title) > 255 || $theme === '' || mb_strlen($theme) > 100
                    || !in_array($isPrivate, [0, 1], true) || !in_array($isLive, [0, 1], true)
                    || ($isPrivate === 1 && $password !== '' && strlen($password) > 72)
                    || ($isPrivate === 1 && $password === '' && empty($party['password']))
                ) {
                    $error = 'Vui lòng kiểm tra lại thông tin phòng và mật khẩu nếu bật chế độ riêng tư.';
                } else {
                    try {
                        $mediaServerAvailable = true;
                        if ((int)$party['is_live'] === 1 && $isLive === 0) {
                            $mediaServerAvailable = adminClosePartyMedia($db, (int)$partyId);
                        }
                        $db->beginTransaction();
                        $savedPassword = $isPrivate === 0
                            ? null
                            : ($password !== '' ? password_hash($password, PASSWORD_DEFAULT) : $party['password']);
                        $updateParty = $db->prepare(
                            'UPDATE parties
                             SET title = :title, theme = :theme, is_private = :is_private,
                                 password = :password, is_live = :is_live
                             WHERE id = :id'
                        );
                        $updateParty->execute([
                            ':title' => $title,
                            ':theme' => $theme,
                            ':is_private' => $isPrivate,
                            ':password' => $savedPassword,
                            ':is_live' => $isLive,
                            ':id' => $partyId,
                        ]);
                        if ($isLive === 0 && adminTableExists($db, 'party_admin_monitors')) {
                            $db->prepare(
                                'UPDATE party_admin_monitors SET ended_at = UTC_TIMESTAMP()
                                 WHERE party_id = :party_id AND ended_at IS NULL'
                            )->execute([':party_id' => $partyId]);
                        }
                        writeAdminAudit(
                            $db,
                            (int)$_SESSION['admin_id'],
                            'party_updated',
                            'party',
                            $partyId,
                            ['is_live' => $isLive === 1, 'is_private' => $isPrivate === 1]
                        );
                        $db->commit();
                        $success = $isLive === 1
                            ? 'Đã lưu cấu hình phòng Party.'
                            : ($mediaServerAvailable
                                ? 'Đã đóng phòng Party.'
                                : 'Đã đóng phòng trong ứng dụng; LiveKit chưa cấu hình nên không thể xác nhận trạng thái media.');
                    } catch (Throwable $exception) {
                        if ($db->inTransaction()) $db->rollBack();
                        error_log('Admin party update failed: ' . $exception->getMessage());
                        $error = $exception instanceof DomainException
                            ? $exception->getMessage()
                            : 'Không thể cập nhật phòng Party.';
                    }
                }
            }
        }
    } elseif ($postAction === 'delete_party') {
        $partyId = filter_var($_POST['party_id'] ?? null, FILTER_VALIDATE_INT);
        if (!$partyId || $partyId < 1) {
            $error = 'Phòng Party không hợp lệ.';
        } else {
            try {
                $db->beginTransaction();
                $partyQuery = $db->prepare('SELECT title, is_live FROM parties WHERE id = :id FOR UPDATE');
                $partyQuery->execute([':id' => $partyId]);
                $party = $partyQuery->fetch(PDO::FETCH_ASSOC);
                if (!$party) {
                    throw new DomainException('Không tìm thấy phòng Party.');
                }
                $mediaServerAvailable = true;
                if ((int)$party['is_live'] === 1) {
                    $mediaServerAvailable = adminClosePartyMedia($db, (int)$partyId);
                }
                foreach (['party_members', 'party_messages', 'party_events', 'party_admin_monitors'] as $table) {
                    adminDeleteRowsIfTableExists($db, $table, 'party_id = :party_id', [':party_id' => $partyId]);
                }
                $db->prepare('DELETE FROM parties WHERE id = :id')->execute([':id' => $partyId]);
                writeAdminAudit($db, (int)$_SESSION['admin_id'], 'party_deleted', 'party', $partyId, [
                    'title' => $party['title'],
                ]);
                $db->commit();
                $success = $mediaServerAvailable
                    ? 'Đã xóa phòng Party và dữ liệu liên quan.'
                    : 'Đã xóa dữ liệu phòng; LiveKit chưa cấu hình nên không thể xác nhận trạng thái media.';
            } catch (DomainException $exception) {
                if ($db->inTransaction()) $db->rollBack();
                $error = $exception->getMessage();
            } catch (Throwable $exception) {
                if ($db->inTransaction()) $db->rollBack();
                error_log('Admin party deletion failed: ' . $exception->getMessage());
                $error = 'Không thể xóa phòng Party.';
            }
        }
    } elseif ($postAction === 'save_device_policy') {
        $enabled = filter_var($_POST['enforcement_enabled'] ?? null, FILTER_VALIDATE_INT);
        $maxAccounts = filter_var($_POST['max_accounts'] ?? null, FILTER_VALIDATE_INT);
        if (!in_array($enabled, [0, 1], true) || $maxAccounts === false || $maxAccounts < 1 || $maxAccounts > 20) {
            $error = 'Chọn trạng thái và giới hạn từ 1 đến 20 tài khoản trên mỗi thiết bị.';
        } else {
            try {
                $db->beginTransaction();
                $db->prepare(
                    'INSERT INTO device_security_config (id, enforcement_enabled, max_accounts)
                     VALUES (1, :enabled, :max_accounts)
                     ON DUPLICATE KEY UPDATE enforcement_enabled = VALUES(enforcement_enabled),
                                             max_accounts = VALUES(max_accounts)'
                )->execute([':enabled' => $enabled, ':max_accounts' => $maxAccounts]);
                writeAdminAudit(
                    $db,
                    (int)$_SESSION['admin_id'],
                    'device_policy_updated',
                    'device_policy',
                    '1',
                    ['enabled' => $enabled === 1, 'max_accounts' => $maxAccounts]
                );
                $db->commit();
                $success = $enabled === 1
                    ? "Đã bật giới hạn {$maxAccounts} tài khoản trên mỗi thiết bị."
                    : 'Đã tắt giới hạn tạo tài khoản theo thiết bị.';
            } catch (Throwable $exception) {
                if ($db->inTransaction()) $db->rollBack();
                error_log('Admin device policy update failed: ' . $exception->getMessage());
                $error = 'Không thể lưu chính sách thiết bị.';
            }
        }
    } elseif ($postAction === 'set_device_status') {
        $deviceId = normalizeDeviceId($_POST['device_id'] ?? null);
        $isBlocked = filter_var($_POST['is_blocked'] ?? null, FILTER_VALIDATE_INT);
        $reason = trim($_POST['reason'] ?? '');
        if ($deviceId === null || !in_array($isBlocked, [0, 1], true)
            || ($isBlocked === 1 && ($reason === '' || strlen($reason) > 500))) {
            $error = 'Thiết bị, trạng thái hoặc lý do khóa không hợp lệ.';
        } else {
            try {
                $db->beginTransaction();
                $deviceQuery = $db->prepare(
                    'SELECT device_id FROM device_installations WHERE device_id = :device_id FOR UPDATE'
                );
                $deviceQuery->execute([':device_id' => $deviceId]);
                if (!$deviceQuery->fetchColumn()) {
                    throw new DomainException('Không tìm thấy thiết bị.');
                }
                $db->prepare(
                    'UPDATE device_installations
                     SET is_blocked = :is_blocked,
                         block_reason = :reason,
                         blocked_by = :actor,
                         blocked_at = ' . ($isBlocked === 1 ? 'UTC_TIMESTAMP()' : 'NULL') . '
                     WHERE device_id = :device_id'
                )->execute([
                    ':is_blocked' => $isBlocked,
                    ':reason' => $isBlocked === 1 ? $reason : null,
                    ':actor' => $isBlocked === 1 ? (int)$_SESSION['admin_id'] : null,
                    ':device_id' => $deviceId,
                ]);
                if ($isBlocked === 1) {
                    $db->prepare('DELETE FROM api_tokens WHERE device_id = :device_id')
                        ->execute([':device_id' => $deviceId]);
                }
                writeAdminAudit(
                    $db,
                    (int)$_SESSION['admin_id'],
                    $isBlocked === 1 ? 'device_blocked' : 'device_unblocked',
                    'device',
                    $deviceId,
                    ['reason' => $isBlocked === 1 ? $reason : null]
                );
                $db->commit();
                $success = $isBlocked === 1
                    ? 'Đã khóa thiết bị và thu hồi các phiên đăng nhập gắn với thiết bị.'
                    : 'Đã mở khóa thiết bị.';
            } catch (DomainException $exception) {
                if ($db->inTransaction()) $db->rollBack();
                $error = $exception->getMessage();
            } catch (Throwable $exception) {
                if ($db->inTransaction()) $db->rollBack();
                error_log('Admin device status update failed: ' . $exception->getMessage());
                $error = 'Không thể cập nhật trạng thái thiết bị.';
            }
        }
    } elseif ($postAction === 'set_user_status') {
        $userId = filter_var($_POST['user_id'] ?? null, FILTER_VALIDATE_INT);
        $newStatus = filter_var($_POST['is_active'] ?? null, FILTER_VALIDATE_INT);
        $reason = trim($_POST['reason'] ?? '');
        if (!$userId || !in_array($newStatus, [0, 1], true) || $reason === '' || strlen($reason) > 500) {
            $error = 'Cần chọn tài khoản, trạng thái và nhập lý do.';
        } else {
            ensureUserNotificationsTable($db);
            try {
                $db->beginTransaction();
                $target = $db->prepare('SELECT role, is_active FROM users WHERE id = :id FOR UPDATE');
                $target->execute([':id' => $userId]);
                $oldStatus = $target->fetch(PDO::FETCH_ASSOC);
                if (!$oldStatus || $oldStatus['role'] === 'admin' || $userId === (int)$_SESSION['admin_id']) {
                    throw new DomainException('Không thể thay đổi trạng thái tài khoản quản trị hoặc tài khoản không tồn tại.');
                }
                if ((int)$oldStatus['is_active'] === $newStatus) {
                    throw new DomainException('Trạng thái tài khoản đã được cập nhật trước đó.');
                }

                $isUnlock = $newStatus === 1;
                $update = $db->prepare('UPDATE users SET is_active = :status WHERE id = :id');
                $update->execute([':status' => $newStatus, ':id' => $userId]);
                createUserNotification(
                    $db,
                    $userId,
                    (int)$_SESSION['admin_id'],
                    $isUnlock ? 'account_unlocked' : 'account_locked',
                    $isUnlock ? 'Account restored' : 'Account locked',
                    ($isUnlock
                        ? 'Your account has been restored.'
                        : 'Your account has been locked.')
                        . ' Reason: ' . $reason
                        . ($isUnlock ? '' : ' If you believe this is a mistake, please contact support.')
                );
                writeAdminAudit(
                    $db,
                    (int)$_SESSION['admin_id'],
                    $isUnlock ? 'user_unblocked' : 'user_blocked',
                    'user',
                    $userId,
                    ['reason' => $reason]
                );
                $db->commit();
                $success = $isUnlock
                    ? 'Đã mở khóa tài khoản và gửi thông báo cho người dùng.'
                    : 'Đã khóa tài khoản và gửi thông báo cho người dùng.';
            } catch (DomainException $exception) {
                if ($db->inTransaction()) $db->rollBack();
                $error = $exception->getMessage();
            } catch (Throwable $exception) {
                if ($db->inTransaction()) $db->rollBack();
                error_log('Admin user status update failed: ' . $exception->getMessage());
                $error = 'Không thể cập nhật trạng thái tài khoản hoặc gửi thông báo.';
            }
        }
    } elseif ($postAction === 'send_user_warning') {
        $userId = filter_var($_POST['user_id'] ?? null, FILTER_VALIDATE_INT);
        $reason = trim($_POST['reason'] ?? '');
        if (!$userId || $reason === '' || strlen($reason) > 500) {
            $error = 'Cần chọn tài khoản và nhập lý do cảnh báo (tối đa 500 ký tự).';
        } else {
            ensureUserNotificationsTable($db);
            try {
                $db->beginTransaction();
                $target = $db->prepare('SELECT role FROM users WHERE id = :id FOR UPDATE');
                $target->execute([':id' => $userId]);
                $targetUser = $target->fetch(PDO::FETCH_ASSOC);
                if (!$targetUser || $targetUser['role'] === 'admin' || $userId === (int)$_SESSION['admin_id']) {
                    throw new DomainException('Không thể cảnh báo tài khoản quản trị hoặc tài khoản không tồn tại.');
                }

                createUserNotification(
                    $db,
                    $userId,
                    (int)$_SESSION['admin_id'],
                    'account_warning',
                    'Account warning',
                    'Your account has received a Community Guidelines warning. Reason: '
                        . $reason
                        . ' Please follow the guidelines to avoid account restrictions.'
                );
                writeAdminAudit(
                    $db,
                    (int)$_SESSION['admin_id'],
                    'user_warning_sent',
                    'user',
                    $userId,
                    ['reason' => $reason]
                );
                $db->commit();
                $success = 'Đã gửi cảnh báo cho người dùng.';
            } catch (DomainException $exception) {
                if ($db->inTransaction()) $db->rollBack();
                $error = $exception->getMessage();
            } catch (Throwable $exception) {
                if ($db->inTransaction()) $db->rollBack();
                error_log('Admin user warning failed: ' . $exception->getMessage());
                $error = 'Không thể gửi cảnh báo cho người dùng.';
            }
        }
    } elseif ($postAction === 'delete_user') {
        $userId = filter_var($_POST['user_id'] ?? null, FILTER_VALIDATE_INT);
        if (!$userId) {
            $error = 'Tài khoản người dùng không hợp lệ.';
        } else {
            $uploadPaths = [];
            try {
                $db->beginTransaction();
                $targetQuery = $db->prepare('SELECT id, full_name, role, email, profile_photo FROM users WHERE id = :id FOR UPDATE');
                $targetQuery->execute([':id' => $userId]);
                $targetUser = $targetQuery->fetch(PDO::FETCH_ASSOC);
                if (!$targetUser || $targetUser['role'] === 'admin' || $userId === (int)$_SESSION['admin_id']) {
                    throw new DomainException('Không thể xóa tài khoản admin hoặc tài khoản không tồn tại.');
                }

                adminCollectUploadPath($uploadPaths, $targetUser['profile_photo'] ?? null);
                if (adminTableExists($db, 'user_photos')) {
                    $photos = $db->prepare('SELECT photo_url FROM user_photos WHERE user_id = :id');
                    $photos->execute([':id' => $userId]);
                    foreach ($photos->fetchAll(PDO::FETCH_COLUMN) as $photo) {
                        adminCollectUploadPath($uploadPaths, $photo);
                    }
                }

                if (adminTableExists($db, 'posts')) {
                    $ownedPosts = $db->prepare('SELECT id, image_url FROM posts WHERE user_id = :id');
                    $ownedPosts->execute([':id' => $userId]);
                    $postRows = $ownedPosts->fetchAll(PDO::FETCH_ASSOC);
                    foreach ($postRows as $postRow) {
                        adminCollectUploadPath($uploadPaths, $postRow['image_url'] ?? null);
                    }
                    if ($postRows && adminTableExists($db, 'post_photos')) {
                        $postIds = array_column($postRows, 'id');
                        $photoPlaceholders = implode(',', array_fill(0, count($postIds), '?'));
                        $postPhotos = $db->prepare("SELECT photo_url FROM post_photos WHERE post_id IN ($photoPlaceholders)");
                        $postPhotos->execute($postIds);
                        foreach ($postPhotos->fetchAll(PDO::FETCH_COLUMN) as $photo) {
                            adminCollectUploadPath($uploadPaths, $photo);
                        }
                    }
                }

                if (adminTableExists($db, 'messages')) {
                    $messages = $db->prepare('SELECT media_url FROM messages WHERE sender_id = :sender OR receiver_id = :receiver');
                    $messages->execute([':sender' => $userId, ':receiver' => $userId]);
                    foreach ($messages->fetchAll(PDO::FETCH_COLUMN) as $media) {
                        adminCollectUploadPath($uploadPaths, $media);
                    }
                }

                if (adminTableExists($db, 'parties')) {
                    $hostedParties = $db->prepare('SELECT id FROM parties WHERE host_id = :id');
                    $hostedParties->execute([':id' => $userId]);
                    $partyIds = $hostedParties->fetchAll(PDO::FETCH_COLUMN);
                    foreach ($partyIds as $partyId) {
                        foreach (['party_members', 'party_messages', 'party_events', 'party_admin_monitors'] as $table) {
                            adminDeleteRowsIfTableExists($db, $table, 'party_id = :party_id', [':party_id' => $partyId]);
                        }
                    }
                    adminDeleteRowsIfTableExists($db, 'parties', 'host_id = :id', [':id' => $userId]);
                }

                adminDeleteRowsIfTableExists(
                    $db,
                    'comment_interactions',
                    'user_id = :user_id OR comment_id IN (SELECT id FROM post_comments WHERE user_id = :comment_user)',
                    [':user_id' => $userId, ':comment_user' => $userId]
                );
                adminDeleteRowsIfTableExists(
                    $db,
                    'post_comments',
                    'user_id = :comment_user OR post_id IN (SELECT id FROM posts WHERE user_id = :post_user)',
                    [':comment_user' => $userId, ':post_user' => $userId]
                );
                adminDeleteRowsIfTableExists(
                    $db,
                    'post_likes',
                    'user_id = :liker OR post_id IN (SELECT id FROM posts WHERE user_id = :owner)',
                    [':liker' => $userId, ':owner' => $userId]
                );
                adminDeleteRowsIfTableExists(
                    $db,
                    'post_hashtags',
                    'post_id IN (SELECT id FROM posts WHERE user_id = :owner)',
                    [':owner' => $userId]
                );
                adminDeleteRowsIfTableExists(
                    $db,
                    'post_photos',
                    'post_id IN (SELECT id FROM posts WHERE user_id = :owner)',
                    [':owner' => $userId]
                );
                adminDeleteRowsIfTableExists($db, 'posts', 'user_id = :id', [':id' => $userId]);

                adminDeleteRowsIfTableExists(
                    $db,
                    'messages',
                    'sender_id = :sender OR receiver_id = :receiver OR conversation_id IN (SELECT id FROM conversations WHERE user1_id = :user_one OR user2_id = :user_two)',
                    [':sender' => $userId, ':receiver' => $userId, ':user_one' => $userId, ':user_two' => $userId]
                );
                adminDeleteRowsIfTableExists(
                    $db,
                    'conversations',
                    'user1_id = :user_one OR user2_id = :user_two',
                    [':user_one' => $userId, ':user_two' => $userId]
                );
                adminDeleteRowsIfTableExists(
                    $db,
                    'chat_calls',
                    'caller_id = :caller OR receiver_id = :receiver',
                    [':caller' => $userId, ':receiver' => $userId]
                );
                adminDeleteRowsIfTableExists(
                    $db,
                    'notifications',
                    'user_id = :recipient OR sender_id = :sender',
                    [':recipient' => $userId, ':sender' => $userId]
                );
                adminDeleteRowsIfTableExists(
                    $db,
                    'blocked_users',
                    'blocker_id = :blocker OR blocked_id = :blocked',
                    [':blocker' => $userId, ':blocked' => $userId]
                );
                adminDeleteRowsIfTableExists($db, 'user_settings', 'user_id = :id', [':id' => $userId]);
                adminDeleteRowsIfTableExists($db, 'api_tokens', 'user_id = :id', [':id' => $userId]);
                adminDeleteRowsIfTableExists($db, 'party_creation_stats', 'user_id = :id', [':id' => $userId]);
                adminDeleteRowsIfTableExists($db, 'user_items', 'user_id = :id', [':id' => $userId]);
                adminDeleteRowsIfTableExists($db, 'user_photos', 'user_id = :id', [':id' => $userId]);
                adminDeleteRowsIfTableExists($db, 'user_interests', 'user_id = :id', [':id' => $userId]);
                adminDeleteRowsIfTableExists($db, 'follows', 'follower_id = :follower OR followed_id = :followed', [':follower' => $userId, ':followed' => $userId]);
                adminDeleteRowsIfTableExists($db, 'likes', 'from_user_id = :sender OR to_user_id = :receiver', [':sender' => $userId, ':receiver' => $userId]);
                adminDeleteRowsIfTableExists($db, 'matches', 'user1_id = :user_one OR user2_id = :user_two', [':user_one' => $userId, ':user_two' => $userId]);
                adminDeleteRowsIfTableExists($db, 'soul_matches', 'user1_id = :user_one OR user2_id = :user_two', [':user_one' => $userId, ':user_two' => $userId]);
                adminDeleteRowsIfTableExists($db, 'card_swipes', 'user_id = :user OR target_id = :target', [':user' => $userId, ':target' => $userId]);
                adminDeleteRowsIfTableExists($db, 'match_queue', 'user_id = :id', [':id' => $userId]);
                adminDeleteRowsIfTableExists($db, 'voice_match_queue', 'user_id = :id', [':id' => $userId]);
                adminDeleteRowsIfTableExists($db, 'voice_match_active_users', 'user_id = :id', [':id' => $userId]);
                adminDeleteRowsIfTableExists(
                    $db,
                    'voice_match_sessions',
                    'user1_id = :user_one OR user2_id = :user_two',
                    [':user_one' => $userId, ':user_two' => $userId]
                );
                adminDeleteRowsIfTableExists($db, 'party_members', 'user_id = :id', [':id' => $userId]);
                adminDeleteRowsIfTableExists($db, 'party_messages', 'user_id = :id', [':id' => $userId]);
                adminDeleteRowsIfTableExists($db, 'party_events', 'user_id = :id', [':id' => $userId]);
                adminDeleteRowsIfTableExists($db, 'otp_codes', 'email = :email', [':email' => $targetUser['email']]);
                adminDeleteRowsIfTableExists($db, 'processed_sandbox_payments', 'user_id = :id', [':id' => $userId]);

                $db->prepare('DELETE FROM users WHERE id = :id')->execute([':id' => $userId]);
                writeAdminAudit($db, (int)$_SESSION['admin_id'], 'user_deleted', 'user', $userId, [
                    'name' => $targetUser['full_name'],
                    'email' => $targetUser['email'],
                    'financial_records_retained' => true,
                ]);
                $db->commit();
                adminDeleteUploads($uploadPaths);
                $success = 'Đã xóa tài khoản và dữ liệu cá nhân liên quan. Giao dịch VPC và nhật ký kiểm toán được giữ lại.';
            } catch (DomainException $exception) {
                if ($db->inTransaction()) $db->rollBack();
                $error = $exception->getMessage();
            } catch (Throwable $exception) {
                if ($db->inTransaction()) $db->rollBack();
                error_log('Admin user deletion failed: ' . $exception->getMessage());
                $error = 'Không thể xóa tài khoản. Chưa có thay đổi nào được lưu.';
            }
        }
    } elseif ($postAction === 'adjust_coins') {
        $userId = filter_var($_POST['user_id'] ?? null, FILTER_VALIDATE_INT);
        $delta = filter_var($_POST['amount_delta'] ?? null, FILTER_VALIDATE_INT);
        $reason = trim($_POST['reason'] ?? '');
        if (!$userId || $delta === false || $delta === 0 || $reason === '' || strlen($reason) > 500) {
            $error = 'Số xu điều chỉnh và lý do là bắt buộc.';
        } else {
            try {
                $db->beginTransaction();
                $balanceQuery = $db->prepare('SELECT coins FROM users WHERE id = :id FOR UPDATE');
                $balanceQuery->execute([':id' => $userId]);
                $balance = $balanceQuery->fetchColumn();
                if ($balance === false || (int)$balance + $delta < 0) {
                    throw new DomainException('Tài khoản không tồn tại hoặc số dư không đủ để trừ.');
                }
                $newBalance = (int)$balance + $delta;
                $db->prepare('UPDATE users SET coins = :coins WHERE id = :id')
                    ->execute([':coins' => $newBalance, ':id' => $userId]);
                $db->prepare(
                    "INSERT INTO vpc_ledger
                        (user_id, amount_delta, balance_before, balance_after, source_type, reason, actor_id)
                     VALUES (:uid, :delta, :before, :after, 'admin_adjustment', :reason, :actor)"
                )->execute([
                    ':uid' => $userId, ':delta' => $delta, ':before' => (int)$balance,
                    ':after' => $newBalance, ':reason' => $reason, ':actor' => (int)$_SESSION['admin_id'],
                ]);
                writeAdminAudit($db, (int)$_SESSION['admin_id'], 'vpc_adjusted', 'user', $userId, ['delta' => $delta, 'reason' => $reason]);
                $db->commit();
                $success = 'Đã điều chỉnh VPC và ghi vào sổ cái.';
            } catch (DomainException $e) {
                if ($db->inTransaction()) $db->rollBack();
                $error = $e->getMessage();
            } catch (Throwable $e) {
                if ($db->inTransaction()) $db->rollBack();
                error_log('Admin VPC adjustment failed: ' . $e->getMessage());
                $error = 'Không thể điều chỉnh VPC. Chưa có thay đổi nào được lưu.';
            }
        }
    } elseif ($postAction === 'create_user') {
        $fullName = trim($_POST['full_name'] ?? '');
        $email = trim($_POST['email'] ?? '');
        $pass = $_POST['password'] ?? '';
        $role = $_POST['role'] ?? 'user';
        $gender = $_POST['gender'] ?? 'other';
        $coins = intval($_POST['coins'] ?? 0);

        if (empty($fullName) || strlen($fullName) > 100 || strlen($email) > 100
            || !filter_var($email, FILTER_VALIDATE_EMAIL) || strlen($pass) < 10
            || !in_array($role, ['user', 'admin'], true) || $coins < 0
            || !in_array($gender, ['male', 'female', 'other'], true)) {
            $error = "Vui lòng điền đầy đủ Họ tên, Email và Mật khẩu.";
        } elseif ($role === 'admin' && !adminHasPermission($_SESSION['admin_role'], 'admins')) {
            $error = 'Chỉ quản trị viên cấp cao mới được tạo tài khoản admin.';
        } else {
            $hashedPass = password_hash($pass, PASSWORD_DEFAULT);
            try {
                ensurePublicUserIdentitySchema($db);
                $db->beginTransaction();
                $stmt = $db->prepare("INSERT INTO users (full_name, email, password, role, gender, coins, is_active, created_at) VALUES (:name, :email, :pass, :role, :gender, :coins, 1, NOW())");
                $stmt->execute([
                    ':name' => $fullName,
                    ':email' => strtolower(trim($email)),
                    ':pass' => $hashedPass,
                    ':role' => $role,
                    ':gender' => $gender,
                    ':coins' => $coins
                ]);
                $newUserId = (int)$db->lastInsertId();
                assignPublicUserId($db, $newUserId);
                if ($role === 'admin') {
                    $db->prepare("INSERT INTO admin_accounts (user_id, admin_role) VALUES (:id, 'support')")
                        ->execute([':id' => $newUserId]);
                }
                if ($coins !== 0) {
                    $db->prepare(
                        "INSERT INTO vpc_ledger (user_id, amount_delta, balance_before, balance_after, source_type, reason, actor_id)
                         VALUES (:uid, :delta, 0, :after, 'admin_initial_balance', 'Initial balance on account creation', :actor)"
                    )->execute([':uid' => $newUserId, ':delta' => $coins, ':after' => $coins, ':actor' => (int)$_SESSION['admin_id']]);
                }
                writeAdminAudit($db, (int)$_SESSION['admin_id'], 'user_created', 'user', $newUserId);
                $db->commit();
                $success = "Đã thêm người dùng mới thành công!";
            } catch (Throwable $e) {
                if ($db->inTransaction()) $db->rollBack();
                error_log('Admin user creation failed: ' . $e->getMessage());
                $error = "Không thể tạo tài khoản. Hãy kiểm tra email và dữ liệu nhập.";
            }
        }
    } elseif ($postAction === 'edit_user') {
        $userId = $_POST['user_id'] ?? null;
        $fullName = trim($_POST['full_name'] ?? '');
        $email = trim($_POST['email'] ?? '');
        $gender = $_POST['gender'] ?? 'other';

        if ($userId && !empty($fullName) && strlen($fullName) <= 100 && strlen($email) <= 100
            && filter_var($email, FILTER_VALIDATE_EMAIL) && in_array($gender, ['male', 'female', 'other'], true)) {
            $stmt = $db->prepare("UPDATE users SET full_name = :name, email = :email, gender = :gender WHERE id = :id");
            $stmt->execute([
                ':name' => $fullName, ':email' => strtolower(trim($email)),
                ':gender' => $gender, ':id' => $userId,
            ]);
            writeAdminAudit($db, (int)$_SESSION['admin_id'], 'user_updated', 'user', $userId);
            $success = "Đã cập nhật thông tin người dùng thành công!";
        } else {
            $error = 'Thông tin người dùng không hợp lệ.';
        }
    } elseif ($postAction === 'set_post_status') {
        $postId = filter_var($_POST['post_id'] ?? null, FILTER_VALIDATE_INT);
        $status = filter_var($_POST['status'] ?? null, FILTER_VALIDATE_INT);
        if ($postId && in_array($status, [0, 1], true)) {
            $db->beginTransaction();
            $db->prepare('UPDATE posts SET status = :status WHERE id = :id')
                ->execute([':status' => $status, ':id' => $postId]);
            $db->prepare(
                "UPDATE ai_moderation_jobs
                 SET status = :job_status, reviewed_by = :admin, reviewed_at = UTC_TIMESTAMP()
                 WHERE target_type = 'post' AND target_id = :post_id
                   AND status IN ('queued', 'processing', 'needs_review', 'auto_hidden', 'failed')"
            )->execute([
                ':job_status' => $status ? 'approved_by_admin' : 'hidden_by_admin',
                ':admin' => (int)$_SESSION['admin_id'],
                ':post_id' => $postId,
            ]);
            writeAdminAudit($db, (int)$_SESSION['admin_id'], $status ? 'post_restored' : 'post_hidden', 'post', $postId);
            $db->commit();
            $success = $status ? 'Đã khôi phục bài viết.' : 'Đã ẩn bài viết; dữ liệu vẫn được giữ lại.';
        } else {
            $error = 'Bài viết hoặc trạng thái không hợp lệ.';
        }
    } elseif ($postAction === 'delete_post') {
        $postId = filter_var($_POST['post_id'] ?? null, FILTER_VALIDATE_INT);
        if (!$postId) {
            $error = 'Bài viết không hợp lệ.';
        } else {
            $uploadPaths = [];
            try {
                $db->beginTransaction();
                $postQuery = $db->prepare('SELECT id, user_id, content, image_url FROM posts WHERE id = :id FOR UPDATE');
                $postQuery->execute([':id' => $postId]);
                $post = $postQuery->fetch(PDO::FETCH_ASSOC);
                if (!$post) {
                    throw new DomainException('Không tìm thấy bài đăng.');
                }

                adminCollectUploadPath($uploadPaths, $post['image_url'] ?? null);
                if (adminTableExists($db, 'post_photos')) {
                    $photos = $db->prepare('SELECT photo_url FROM post_photos WHERE post_id = :id');
                    $photos->execute([':id' => $postId]);
                    foreach ($photos->fetchAll(PDO::FETCH_COLUMN) as $photo) {
                        adminCollectUploadPath($uploadPaths, $photo);
                    }
                }

                adminDeleteRowsIfTableExists($db, 'comment_interactions', 'comment_id IN (SELECT id FROM post_comments WHERE post_id = :id)', [':id' => $postId]);
                adminDeleteRowsIfTableExists($db, 'post_comments', 'post_id = :id', [':id' => $postId]);
                adminDeleteRowsIfTableExists($db, 'post_likes', 'post_id = :id', [':id' => $postId]);
                adminDeleteRowsIfTableExists($db, 'post_hashtags', 'post_id = :id', [':id' => $postId]);
                adminDeleteRowsIfTableExists($db, 'post_photos', 'post_id = :id', [':id' => $postId]);
                $db->prepare('DELETE FROM posts WHERE id = :id')->execute([':id' => $postId]);
                writeAdminAudit($db, (int)$_SESSION['admin_id'], 'post_deleted', 'post', $postId, [
                    'author_id' => (int)$post['user_id'],
                    'content_preview' => mb_substr((string)($post['content'] ?? ''), 0, 120),
                ]);
                $db->commit();
                adminDeleteUploads($uploadPaths);
                $success = 'Đã xóa vĩnh viễn bài đăng và ảnh liên quan.';
            } catch (DomainException $exception) {
                if ($db->inTransaction()) $db->rollBack();
                $error = $exception->getMessage();
            } catch (Throwable $exception) {
                if ($db->inTransaction()) $db->rollBack();
                error_log('Admin post deletion failed: ' . $exception->getMessage());
                $error = 'Không thể xóa bài đăng. Chưa có thay đổi nào được lưu.';
            }
        }
    } elseif ($postAction === 'review_report') {
        $reportId = filter_var($_POST['report_id'] ?? null, FILTER_VALIDATE_INT);
        $status = $_POST['status'] ?? '';
        $note = trim($_POST['review_note'] ?? '');
        if (!$reportId || !in_array($status, ['reviewing', 'resolved', 'dismissed'], true) || strlen($note) > 500) {
            $error = 'Trạng thái xử lý tố cáo không hợp lệ.';
        } else {
            $reportQuery = $db->prepare('SELECT target_type, target_id FROM reports WHERE id = :id');
            $reportQuery->execute([':id' => $reportId]);
            $report = $reportQuery->fetch(PDO::FETCH_ASSOC);
            if (!$report) {
                $error = 'Không tìm thấy tố cáo.';
            } else {
                $db->beginTransaction();
                if ($status === 'resolved' && $report['target_type'] === 'post') {
                    $db->prepare('UPDATE posts SET status = 0 WHERE id = :id')->execute([':id' => $report['target_id']]);
                } elseif ($status === 'resolved' && $report['target_type'] === 'user') {
                    $db->prepare('UPDATE users SET is_active = 0 WHERE id = :id AND role <> \'admin\'')
                        ->execute([':id' => $report['target_id']]);
                }
                $db->prepare(
                    'UPDATE reports SET status = :status, reviewed_by = :admin, reviewed_at = NOW(), review_note = :note WHERE id = :id'
                )->execute([
                    ':status' => $status, ':admin' => (int)$_SESSION['admin_id'],
                    ':note' => $note, ':id' => $reportId,
                ]);
                writeAdminAudit($db, (int)$_SESSION['admin_id'], 'report_' . $status, 'report', $reportId, ['note' => $note]);
                $db->commit();
                $success = 'Đã cập nhật kết quả xử lý tố cáo.';
            }
        }
    } elseif ($postAction === 'delete_report') {
        $reportId = filter_var($_POST['report_id'] ?? null, FILTER_VALIDATE_INT);
        if (!$reportId) {
            $error = 'Tố cáo không hợp lệ.';
        } else {
            try {
                $db->beginTransaction();
                $reportQuery = $db->prepare('SELECT * FROM reports WHERE id = :id FOR UPDATE');
                $reportQuery->execute([':id' => $reportId]);
                $report = $reportQuery->fetch(PDO::FETCH_ASSOC);
                if (!$report) {
                    throw new DomainException('Không tìm thấy tố cáo.');
                }

                $db->prepare('DELETE FROM reports WHERE id = :id')->execute([':id' => $reportId]);
                writeAdminAudit($db, (int)$_SESSION['admin_id'], 'report_deleted', 'report', $reportId, [
                    'reporter_id' => (int)$report['reporter_id'],
                    'target_type' => $report['target_type'],
                    'target_id' => (int)$report['target_id'],
                    'reason' => $report['reason'],
                    'status' => $report['status'],
                ]);
                $db->commit();
                $success = 'Đã xóa tố cáo; thông tin xử lý được lưu trong nhật ký kiểm toán.';
            } catch (DomainException $exception) {
                if ($db->inTransaction()) $db->rollBack();
                $error = $exception->getMessage();
            } catch (Throwable $exception) {
                if ($db->inTransaction()) $db->rollBack();
                error_log('Admin report deletion failed: ' . $exception->getMessage());
                $error = 'Không thể xóa tố cáo. Chưa có thay đổi nào được lưu.';
            }
        }
    } elseif ($postAction === 'create_shop_item') {
        $type = $_POST['type'] ?? '';
        $name = trim($_POST['name'] ?? '');
        $imageUrl = trim($_POST['image_url'] ?? '');
        $price = filter_var($_POST['price_coins'] ?? null, FILTER_VALIDATE_INT);
        $supportedFrameCodes = [
            'frame_white', 'frame_blue', 'frame_emerald', 'frame_neon', 'frame_gold',
            'frame_flame', 'frame_galaxy', 'frame_dragon', 'frame_rose', 'frame_ice',
            'frame_sakura', 'frame_ocean', 'frame_sunset', 'frame_mint', 'frame_obsidian',
            'frame_holo', 'frame_rainbow', 'frame_solar',
        ];
        $validImage = $type === 'avatar'
            ? filter_var($imageUrl, FILTER_VALIDATE_URL) && str_starts_with(strtolower($imageUrl), 'https://')
            : ($type === 'profile_frame' && in_array($imageUrl, $supportedFrameCodes, true));
        if (!in_array($type, ['avatar', 'profile_frame'], true) || $name === '' || strlen($name) > 255 || strlen($imageUrl) > 255
            || !$validImage || $price === false || $price < 0) {
            $error = 'Tên, loại, ảnh hoặc giá vật phẩm không hợp lệ.';
        } else {
            $exists = $db->prepare('SELECT id FROM shop_items WHERE type = :type AND image_url = :image LIMIT 1');
            $exists->execute([':type' => $type, ':image' => $imageUrl]);
            if ($exists->fetchColumn()) {
                $error = 'Vật phẩm này đã có trong catalog.';
            } else {
                $db->beginTransaction();
                $db->prepare('INSERT INTO shop_items (name, type, image_url, price_coins, is_active) VALUES (:name, :type, :image, :price, 1)')
                    ->execute([':name' => $name, ':type' => $type, ':image' => $imageUrl, ':price' => $price]);
                $newItemId = (int)$db->lastInsertId();
                writeAdminAudit($db, (int)$_SESSION['admin_id'], 'shop_item_created', 'shop_item', $newItemId, ['type' => $type, 'price_coins' => $price]);
                $db->commit();
                $success = 'Đã thêm vật phẩm vào shop.';
            }
        }
    } elseif ($postAction === 'save_shop_item') {
        $itemId = filter_var($_POST['item_id'] ?? null, FILTER_VALIDATE_INT);
        $name = trim($_POST['name'] ?? '');
        $price = filter_var($_POST['price_coins'] ?? null, FILTER_VALIDATE_INT);
        if (!$itemId || $name === '' || strlen($name) > 255 || $price === false || $price < 0) {
            $error = 'Tên vật phẩm và giá VPC hợp lệ là bắt buộc.';
        } else {
            $db->beginTransaction();
            $db->prepare('UPDATE shop_items SET name = :name, price_coins = :price WHERE id = :id')
                ->execute([':name' => $name, ':price' => $price, ':id' => $itemId]);
            writeAdminAudit($db, (int)$_SESSION['admin_id'], 'shop_item_updated', 'shop_item', $itemId, ['price_coins' => $price]);
            $db->commit();
            $success = 'Đã cập nhật vật phẩm shop.';
        }
    } elseif ($postAction === 'toggle_shop_item') {
        $itemId = filter_var($_POST['item_id'] ?? null, FILTER_VALIDATE_INT);
        if ($itemId) {
            $db->beginTransaction();
            $db->prepare('UPDATE shop_items SET is_active = 1 - is_active WHERE id = :id')->execute([':id' => $itemId]);
            writeAdminAudit($db, (int)$_SESSION['admin_id'], 'shop_item_toggled', 'shop_item', $itemId);
            $db->commit();
            $success = 'Đã cập nhật trạng thái vật phẩm shop.';
        } else {
            $error = 'ID vật phẩm không hợp lệ.';
        }
    } elseif ($postAction === 'delete_shop_item') {
        $itemId = filter_var($_POST['item_id'] ?? null, FILTER_VALIDATE_INT);
        if (!$itemId) {
            $error = 'ID vật phẩm không hợp lệ.';
        } else {
            try {
                $db->beginTransaction();
                $itemQuery = $db->prepare('SELECT id, name, type, image_url, price_coins FROM shop_items WHERE id = :id FOR UPDATE');
                $itemQuery->execute([':id' => $itemId]);
                $item = $itemQuery->fetch(PDO::FETCH_ASSOC);
                if (!$item) {
                    throw new DomainException('Không tìm thấy vật phẩm.');
                }

                $hasOwners = false;
                if (adminTableExists($db, 'user_items')) {
                    $ownerQuery = $db->prepare('SELECT 1 FROM user_items WHERE item_id = :id LIMIT 1');
                    $ownerQuery->execute([':id' => $itemId]);
                    $hasOwners = (bool)$ownerQuery->fetchColumn();
                }
                foreach (['active_profile_frame_id', 'active_party_frame_id'] as $column) {
                    if (adminColumnExists($db, 'users', $column)) {
                        $equippedQuery = $db->prepare("SELECT 1 FROM users WHERE `$column` = :id LIMIT 1");
                        $equippedQuery->execute([':id' => $itemId]);
                        $hasOwners = $hasOwners || (bool)$equippedQuery->fetchColumn();
                    }
                }
                if ($hasOwners) {
                    throw new DomainException('Vật phẩm đã được mua hoặc đang trang bị; hãy dùng nút Ẩn để ngừng bán mà không ảnh hưởng người dùng.');
                }

                $db->prepare('DELETE FROM shop_items WHERE id = :id')->execute([':id' => $itemId]);
                writeAdminAudit($db, (int)$_SESSION['admin_id'], 'shop_item_deleted', 'shop_item', $itemId, [
                    'name' => $item['name'],
                    'type' => $item['type'],
                    'image_url' => $item['image_url'],
                    'price_coins' => (int)$item['price_coins'],
                ]);
                $db->commit();
                $success = 'Đã xóa vật phẩm chưa được người dùng sở hữu.';
            } catch (DomainException $exception) {
                if ($db->inTransaction()) $db->rollBack();
                $error = $exception->getMessage();
            } catch (Throwable $exception) {
                if ($db->inTransaction()) $db->rollBack();
                error_log('Admin shop item deletion failed: ' . $exception->getMessage());
                $error = 'Không thể xóa vật phẩm. Chưa có thay đổi nào được lưu.';
            }
        }
    } elseif ($postAction === 'delete_transaction') {
        $transactionId = filter_var($_POST['transaction_id'] ?? null, FILTER_VALIDATE_INT);
        if (!$transactionId) {
            $error = 'Giao dịch không hợp lệ.';
        } else {
            try {
                $db->beginTransaction();
                $transactionQuery = $db->prepare('SELECT * FROM transactions WHERE id = :id FOR UPDATE');
                $transactionQuery->execute([':id' => $transactionId]);
                $transaction = $transactionQuery->fetch(PDO::FETCH_ASSOC);
                if (!$transaction) {
                    throw new DomainException('Không tìm thấy giao dịch.');
                }

                $db->prepare('DELETE FROM transactions WHERE id = :id')->execute([':id' => $transactionId]);
                writeAdminAudit($db, (int)$_SESSION['admin_id'], 'transaction_deleted', 'transaction', $transactionId, [
                    'user_id' => (int)$transaction['user_id'],
                    'amount_usd' => $transaction['amount_usd'],
                    'coins' => (int)$transaction['coins'],
                    'gateway' => $transaction['gateway'],
                    'status' => $transaction['status'],
                    'created_at' => $transaction['created_at'],
                    'coin_balance_changed' => false,
                ]);
                $db->commit();
                $success = 'Đã xóa bản ghi khỏi danh sách giao dịch; số dư người dùng và sổ cái VPC không thay đổi.';
            } catch (DomainException $exception) {
                if ($db->inTransaction()) $db->rollBack();
                $error = $exception->getMessage();
            } catch (Throwable $exception) {
                if ($db->inTransaction()) $db->rollBack();
                error_log('Admin transaction deletion failed: ' . $exception->getMessage());
                $error = 'Không thể xóa giao dịch. Chưa có thay đổi nào được lưu.';
            }
        }
    } elseif ($postAction === 'set_admin_role') {
        $userId = filter_var($_POST['user_id'] ?? null, FILTER_VALIDATE_INT);
        $role = $_POST['admin_role'] ?? '';
        if (!$userId || $userId === (int)$_SESSION['admin_id'] || !in_array($role, ['super_admin', 'moderator', 'finance', 'support', 'remove'], true)) {
            $error = 'Không thể đổi vai trò của tài khoản này.';
        } else {
            $currentRole = $db->prepare('SELECT admin_role FROM admin_accounts WHERE user_id = :id');
            $currentRole->execute([':id' => $userId]);
            $oldRole = $currentRole->fetchColumn();
            $removingSuperAdmin = $oldRole === 'super_admin' && $role !== 'super_admin';
            $superAdminCount = (int)$db->query("SELECT COUNT(*) FROM admin_accounts WHERE admin_role = 'super_admin'")->fetchColumn();
            if ($oldRole === false) {
                $error = 'Không tìm thấy tài khoản quản trị.';
            } elseif ($removingSuperAdmin && $superAdminCount <= 1) {
                $error = 'Không thể hạ quyền của quản trị viên cấp cao cuối cùng.';
            } elseif ($role === 'remove') {
                $db->beginTransaction();
                $db->prepare('DELETE FROM admin_accounts WHERE user_id = :id')->execute([':id' => $userId]);
                $db->prepare("UPDATE users SET role = 'user' WHERE id = :id")->execute([':id' => $userId]);
                writeAdminAudit($db, (int)$_SESSION['admin_id'], 'admin_role_removed', 'admin', $userId);
                $db->commit();
                $success = 'Đã thu hồi quyền quản trị.';
            } else {
                $db->beginTransaction();
                $db->prepare("UPDATE admin_accounts SET admin_role = :role WHERE user_id = :id")
                    ->execute([':role' => $role, ':id' => $userId]);
                writeAdminAudit($db, (int)$_SESSION['admin_id'], 'admin_role_changed', 'admin', $userId, ['role' => $role]);
                $db->commit();
                $success = 'Đã cập nhật quyền quản trị.';
            }
        }
    } elseif ($postAction === 'save_admob_config') {
        if (($_SESSION['admin_role'] ?? '') !== 'super_admin') {
            http_response_code(403);
            $error = 'Chỉ super admin mới có thể cấu hình AdMob.';
        } else {
            $admobEnabled = $_POST['admob_enabled'] ?? '';
            $admobTestMode = $_POST['admob_test_mode'] ?? '';
            $rewardedCoins = filter_var($_POST['admob_rewarded_coins'] ?? null, FILTER_VALIDATE_INT);
            $rewardedDailyLimit = filter_var($_POST['admob_rewarded_daily_limit'] ?? null, FILTER_VALIDATE_INT);
            $admobFields = [
                'android_app_id' => trim((string)($_POST['android_app_id'] ?? '')),
                'android_banner_id' => trim((string)($_POST['android_banner_id'] ?? '')),
                'android_native_id' => trim((string)($_POST['android_native_id'] ?? '')),
                'android_interstitial_id' => trim((string)($_POST['android_interstitial_id'] ?? '')),
                'android_rewarded_id' => trim((string)($_POST['android_rewarded_id'] ?? '')),
                'android_app_open_id' => trim((string)($_POST['android_app_open_id'] ?? '')),
                'ios_app_id' => trim((string)($_POST['ios_app_id'] ?? '')),
                'ios_banner_id' => trim((string)($_POST['ios_banner_id'] ?? '')),
                'ios_native_id' => trim((string)($_POST['ios_native_id'] ?? '')),
                'ios_interstitial_id' => trim((string)($_POST['ios_interstitial_id'] ?? '')),
                'ios_rewarded_id' => trim((string)($_POST['ios_rewarded_id'] ?? '')),
                'ios_app_open_id' => trim((string)($_POST['ios_app_open_id'] ?? '')),
            ];

            $invalidAdmobValue = !in_array($admobEnabled, ['0', '1'], true)
                || !in_array($admobTestMode, ['0', '1'], true)
                || $rewardedCoins === false
                || $rewardedCoins < 1
                || $rewardedCoins > 100000
                || $rewardedDailyLimit === false
                || $rewardedDailyLimit < 0
                || $rewardedDailyLimit > 1000;
            foreach ($admobFields as $key => $value) {
                $isAppId = str_ends_with($key, '_app_id');
                $pattern = $isAppId
                    ? '/^ca-app-pub-\\d{16}~\\d{10}$/D'
                    : '/^ca-app-pub-\\d{16}\\/\\d{10}$/D';
                if ($value !== '' && !preg_match($pattern, $value)) {
                    $invalidAdmobValue = true;
                }
            }

            foreach (['android', 'ios'] as $platform) {
                $hasAdUnit = false;
                foreach (['banner', 'native', 'interstitial', 'rewarded', 'app_open'] as $format) {
                    $hasAdUnit = $hasAdUnit || $admobFields[$platform . '_' . $format . '_id'] !== '';
                }
                if ($hasAdUnit && $admobFields[$platform . '_app_id'] === '') {
                    $invalidAdmobValue = true;
                }
            }

            $hasAnyAdUnit = false;
            foreach ($admobFields as $key => $value) {
                if (!str_ends_with($key, '_app_id') && $value !== '') {
                    $hasAnyAdUnit = true;
                    break;
                }
            }
            if ($admobEnabled === '1' && !$hasAnyAdUnit) {
                $invalidAdmobValue = true;
            }

            if ($invalidAdmobValue) {
                $error = 'Cấu hình AdMob chưa hợp lệ. Hãy kiểm tra ID, chế độ và số coin thưởng.';
            } else {
                try {
                    $db->beginTransaction();
                    $saveAdmobSetting = $db->prepare(
                        'INSERT INTO settings (`key`, `value`) VALUES (:key, :value)
                         ON DUPLICATE KEY UPDATE `value` = VALUES(`value`)'
                    );
                    $values = [
                        'admob_enabled' => $admobEnabled,
                        'admob_test_mode' => $admobTestMode,
                        'admob_rewarded_coins' => (string)$rewardedCoins,
                        'admob_rewarded_daily_limit' => (string)$rewardedDailyLimit,
                    ];
                    foreach ($admobFields as $key => $value) {
                        $values['admob_' . $key] = $value;
                    }
                    foreach (['android', 'ios'] as $platform) {
                        foreach (['banner', 'native', 'interstitial', 'rewarded', 'app_open'] as $format) {
                            $unitValue = $admobFields[$platform . '_' . $format . '_id'];
                            $unitIdKey = 'admob_' . $platform . '_' . $format . '_id';
                            $enabledKey = 'admob_' . $platform . '_' . $format . '_enabled';
                            $storedEnabled = adminSettingValue($db, $enabledKey);
                            $storedUnitId = adminSettingValue($db, $unitIdKey, '') ?? '';
                            if ($unitValue === '') {
                                $values[$enabledKey] = '0';
                            } elseif ($storedEnabled === null || $unitValue !== $storedUnitId) {
                                $values[$enabledKey] = '1';
                            }
                        }
                    }
                    foreach ($values as $key => $value) {
                        $saveAdmobSetting->execute([':key' => $key, ':value' => $value]);
                    }
                    writeAdminAudit(
                        $db,
                        (int)$_SESSION['admin_id'],
                        'admob_config_updated',
                        'settings',
                        'admob',
                        [
                            'enabled' => $admobEnabled === '1',
                            'test_mode' => $admobTestMode === '1',
                            'rewarded_coins' => $rewardedCoins,
                        ]
                    );
                    $db->commit();
                    $success = 'Đã lưu cấu hình AdMob.';
                } catch (Throwable $exception) {
                    if ($db->inTransaction()) $db->rollBack();
                    error_log('Admin AdMob configuration update failed: ' . $exception->getMessage());
                    $error = 'Không thể lưu cấu hình AdMob. Chưa có thay đổi nào được lưu.';
                }
            }
        }
    } elseif ($postAction === 'toggle_admob_unit') {
        if (($_SESSION['admin_role'] ?? '') !== 'super_admin') {
            http_response_code(403);
            $error = 'Chỉ super admin mới có thể quản lý đơn vị quảng cáo.';
        } else {
            $platform = trim((string)($_POST['platform'] ?? ''));
            $format = trim((string)($_POST['format'] ?? ''));
            $enabled = (string)($_POST['enabled'] ?? '');
            if (!in_array($platform, ['android', 'ios'], true)
                || !in_array($format, ['banner', 'native', 'interstitial', 'rewarded', 'app_open'], true)
                || !in_array($enabled, ['0', '1'], true)) {
                $error = 'Thông tin đơn vị quảng cáo không hợp lệ.';
            } else {
                $unitId = adminSettingValue($db, 'admob_' . $platform . '_' . $format . '_id', '') ?? '';
                if ($unitId === '') {
                    $error = 'Hãy thêm Ad Unit ID trước khi bật đơn vị quảng cáo.';
                } else {
                    $key = 'admob_' . $platform . '_' . $format . '_enabled';
                    $save = $db->prepare('INSERT INTO settings (`key`, `value`) VALUES (:key, :value) ON DUPLICATE KEY UPDATE `value` = VALUES(`value`)');
                    $save->execute([':key' => $key, ':value' => $enabled]);
                    writeAdminAudit($db, (int)$_SESSION['admin_id'], $enabled === '1' ? 'admob_unit_enabled' : 'admob_unit_disabled', 'settings', $platform . '_' . $format);
                    $success = $enabled === '1' ? 'Đã bật đơn vị quảng cáo.' : 'Đã tắt đơn vị quảng cáo.';
                }
            }
        }
    } elseif ($postAction === 'delete_admob_unit') {
        if (($_SESSION['admin_role'] ?? '') !== 'super_admin') {
            http_response_code(403);
            $error = 'Chỉ super admin mới có thể quản lý đơn vị quảng cáo.';
        } else {
            $platform = trim((string)($_POST['platform'] ?? ''));
            $format = trim((string)($_POST['format'] ?? ''));
            if (!in_array($platform, ['android', 'ios'], true)
                || !in_array($format, ['banner', 'native', 'interstitial', 'rewarded', 'app_open'], true)) {
                $error = 'Thông tin đơn vị quảng cáo không hợp lệ.';
            } else {
                $key = 'admob_' . $platform . '_' . $format;
                $db->beginTransaction();
                try {
                    $save = $db->prepare('INSERT INTO settings (`key`, `value`) VALUES (:key, :value) ON DUPLICATE KEY UPDATE `value` = VALUES(`value`)');
                    $save->execute([':key' => $key . '_id', ':value' => '']);
                    $save->execute([':key' => $key . '_enabled', ':value' => '0']);
                    writeAdminAudit($db, (int)$_SESSION['admin_id'], 'admob_unit_deleted', 'settings', $platform . '_' . $format);
                    $db->commit();
                    $success = 'Đã xóa mã đơn vị quảng cáo khỏi cấu hình.';
                } catch (Throwable $exception) {
                    if ($db->inTransaction()) $db->rollBack();
                    throw $exception;
                }
            }
        }
    } elseif ($postAction === 'save_livekit_settings') {
        if (($_SESSION['admin_role'] ?? '') !== 'super_admin') {
            http_response_code(403);
            $error = 'Chỉ super admin mới có thể cấu hình LiveKit.';
        } else {
            $source = is_string($_POST['livekit_source'] ?? null)
                ? $_POST['livekit_source']
                : '';
            $url = trim(is_string($_POST['livekit_url'] ?? null) ? $_POST['livekit_url'] : '');
            $apiKey = trim(is_string($_POST['livekit_api_key'] ?? null) ? $_POST['livekit_api_key'] : '');
            $apiSecret = trim(is_string($_POST['livekit_api_secret'] ?? null) ? $_POST['livekit_api_secret'] : '');

            if (!in_array($source, ['environment', 'database'], true)) {
                $error = 'Nguồn cấu hình LiveKit không hợp lệ.';
            } elseif ($source === 'environment') {
                $environmentUrl = trim((string)getenv('LIVEKIT_URL'));
                $environmentKey = trim((string)getenv('LIVEKIT_API_KEY'));
                $environmentSecret = trim((string)getenv('LIVEKIT_API_SECRET'));
                if ($environmentUrl === '' || $environmentKey === '' || $environmentSecret === '') {
                    $error = 'Cấu hình LiveKit trong biến môi trường chưa đầy đủ.';
                } else {
                    try {
                        $settings = liveKitSettingsFromValues(
                            $environmentUrl,
                            $environmentKey,
                            $environmentSecret
                        );
                        liveKitAdminRequest($settings, 'ListRooms', ['names' => []]);
                        $db->beginTransaction();
                        $saveSource = $db->prepare(
                            'INSERT INTO settings (`key`, `value`) VALUES (:key, :value)
                             ON DUPLICATE KEY UPDATE `value` = VALUES(`value`)'
                        );
                        $saveSource->execute([
                            ':key' => 'livekit_source',
                            ':value' => 'environment',
                        ]);
                        writeAdminAudit(
                            $db,
                            (int)$_SESSION['admin_id'],
                            'livekit_source_updated',
                            'settings',
                            'livekit',
                            ['source' => 'environment']
                        );
                        $db->commit();
                        $success = 'Đã chuyển LiveKit về cấu hình biến môi trường.';
                    } catch (Throwable $exception) {
                        if ($db->inTransaction()) $db->rollBack();
                        error_log('LiveKit environment configuration test failed: ' . $exception->getMessage());
                        $error = 'Không thể kết nối LiveKit bằng cấu hình biến môi trường.';
                    }
                }
            } else {
                $storedSecret = adminSettingValue($db, 'livekit_api_secret');
                if ($apiSecret === '' && is_string($storedSecret)) {
                    $apiSecret = $storedSecret;
                }
                if ($url === '' || $apiKey === '' || $apiSecret === '') {
                    $error = 'Hãy nhập đủ URL, API key và API secret của LiveKit.';
                } else {
                    try {
                        $settings = liveKitSettingsFromValues($url, $apiKey, $apiSecret);
                        liveKitAdminRequest($settings, 'ListRooms', ['names' => []]);
                        $db->beginTransaction();
                        $saveSetting = $db->prepare(
                            'INSERT INTO settings (`key`, `value`) VALUES (:key, :value)
                             ON DUPLICATE KEY UPDATE `value` = VALUES(`value`)'
                        );
                        foreach (
                            [
                                'livekit_source' => 'database',
                                'livekit_url' => $url,
                                'livekit_api_key' => $apiKey,
                                'livekit_api_secret' => $apiSecret,
                            ] as $key => $value
                        ) {
                            $saveSetting->execute([':key' => $key, ':value' => $value]);
                        }
                        writeAdminAudit(
                            $db,
                            (int)$_SESSION['admin_id'],
                            'livekit_database_config_updated',
                            'settings',
                            'livekit',
                            ['source' => 'database', 'url' => $url, 'api_key' => $apiKey]
                        );
                        $db->commit();
                        $success = 'Đã lưu và kiểm tra cấu hình LiveKit tự chủ.';
                    } catch (Throwable $exception) {
                        if ($db->inTransaction()) $db->rollBack();
                        error_log('LiveKit database configuration update failed: ' . $exception->getMessage());
                        $error = 'Không thể kết nối hoặc lưu cấu hình LiveKit tự chủ.';
                    }
                }
            }
        }
    } elseif ($postAction === 'save_app_maintenance') {
        if (($_SESSION['admin_role'] ?? '') !== 'super_admin') {
            http_response_code(403);
            $error = 'Chỉ super admin mới có thể bật hoặc tắt bảo trì toàn hệ thống.';
        } else {
            $maintenanceEnabled = $_POST['maintenance_enabled'] ?? '';
            $maintenanceMessage = trim((string)($_POST['maintenance_message'] ?? ''));
            if (!in_array($maintenanceEnabled, ['0', '1'], true) || strlen($maintenanceMessage) > 500) {
                $error = 'Trạng thái hoặc thông báo bảo trì không hợp lệ.';
            } else {
                if ($maintenanceMessage === '') {
                    $maintenanceMessage = 'We are performing scheduled maintenance. Please try again soon.';
                }
                try {
                    $db->beginTransaction();
                    $saveSetting = $db->prepare(
                        'INSERT INTO settings (`key`, `value`) VALUES (:key, :value)
                         ON DUPLICATE KEY UPDATE `value` = VALUES(`value`)'
                    );
                    $saveSetting->execute([':key' => 'app_maintenance_enabled', ':value' => $maintenanceEnabled]);
                    $saveSetting->execute([':key' => 'app_maintenance_message', ':value' => $maintenanceMessage]);
                    writeAdminAudit(
                        $db,
                        (int)$_SESSION['admin_id'],
                        'app_maintenance_updated',
                        'settings',
                        'app_maintenance',
                        ['enabled' => $maintenanceEnabled === '1']
                    );
                    $db->commit();
                    $success = $maintenanceEnabled === '1'
                        ? 'Đã bật chế độ bảo trì. Ứng dụng sẽ nhận trạng thái mới trong lần kiểm tra tiếp theo.'
                        : 'Đã tắt chế độ bảo trì. Ứng dụng sẽ tự kết nối lại trong lần kiểm tra tiếp theo.';
                } catch (Throwable $exception) {
                    if ($db->inTransaction()) $db->rollBack();
                    error_log('Admin app maintenance update failed: ' . $exception->getMessage());
                    $error = 'Không thể lưu trạng thái bảo trì. Chưa có thay đổi nào được lưu.';
                }
            }
        }
    } elseif ($postAction === 'save_configured_crypto_method') {
        $method = [
            'id' => trim((string)($_POST['id'] ?? '')),
            'label' => trim((string)($_POST['label'] ?? '')),
            'asset' => strtoupper(trim((string)($_POST['asset'] ?? ''))),
            'asset_type' => trim((string)($_POST['asset_type'] ?? '')),
            'network_key' => strtolower(trim((string)($_POST['network_key'] ?? ''))),
            'network_name' => trim((string)($_POST['network_name'] ?? '')),
            'is_testnet' => $_POST['is_testnet'] ?? '',
            'chain_id' => trim((string)($_POST['chain_id'] ?? '')) ?: null,
            'genesis_hash' => trim((string)($_POST['genesis_hash'] ?? '')) ?: null,
            'rpc_url' => trim((string)($_POST['rpc_url'] ?? '')),
            'recipient_address' => trim((string)($_POST['recipient_address'] ?? '')),
            'token_address' => trim((string)($_POST['token_address'] ?? '')) ?: null,
            'decimals' => filter_var($_POST['decimals'] ?? null, FILTER_VALIDATE_INT),
            'pricing_mode' => trim((string)($_POST['pricing_mode'] ?? '')),
            'market_coin_id' => strtolower(trim((string)($_POST['market_coin_id'] ?? ''))) ?: null,
            'manual_price_usd' => trim((string)($_POST['manual_price_usd'] ?? '')) ?: null,
            'min_confirmations' => filter_var($_POST['min_confirmations'] ?? null, FILTER_VALIDATE_INT),
            'expires_minutes' => filter_var($_POST['expires_minutes'] ?? null, FILTER_VALIDATE_INT),
            'enabled' => $_POST['enabled'] ?? '',
        ];
        try {
            if (
                !in_array($method['is_testnet'], ['0', '1', 0, 1], true)
                || !in_array($method['enabled'], ['0', '1', 0, 1], true)
                || $method['decimals'] === false
                || $method['min_confirmations'] === false
                || $method['expires_minutes'] === false
                || ($method['chain_id'] !== null && filter_var($method['chain_id'], FILTER_VALIDATE_INT) === false)
                || !adminIsHttpsUrl($method['rpc_url'])
            ) {
                throw new DomainException('Check the network, RPC URL, and numeric settings.');
            }
            $method['is_testnet'] = (int)$method['is_testnet'];
            $method['enabled'] = (int)$method['enabled'];
            $method['chain_id'] = $method['chain_id'] === null ? null : (int)$method['chain_id'];
            configuredCryptoValidateMethod($method);
            if ($method['enabled'] === 1) {
                configuredCryptoVerifyNetwork($method);
            }

            $db->beginTransaction();
            $saveMethod = $db->prepare(
                "INSERT INTO crypto_payment_methods
                    (id, label, asset, asset_type, network_key, network_name, is_testnet,
                     chain_id, genesis_hash, rpc_url, recipient_address, token_address, decimals,
                     pricing_mode, market_coin_id, manual_price_usd, min_confirmations,
                     expires_minutes, enabled)
                 VALUES
                    (:id, :label, :asset, :asset_type, :network_key, :network_name, :is_testnet,
                     :chain_id, :genesis_hash, :rpc_url, :recipient_address, :token_address, :decimals,
                     :pricing_mode, :market_coin_id, :manual_price_usd, :min_confirmations,
                     :expires_minutes, :enabled)
                 ON DUPLICATE KEY UPDATE
                    label = VALUES(label), asset = VALUES(asset), asset_type = VALUES(asset_type),
                    network_key = VALUES(network_key), network_name = VALUES(network_name),
                    is_testnet = VALUES(is_testnet), chain_id = VALUES(chain_id),
                    genesis_hash = VALUES(genesis_hash), rpc_url = VALUES(rpc_url),
                    recipient_address = VALUES(recipient_address), token_address = VALUES(token_address),
                    decimals = VALUES(decimals), pricing_mode = VALUES(pricing_mode),
                    market_coin_id = VALUES(market_coin_id), manual_price_usd = VALUES(manual_price_usd),
                    min_confirmations = VALUES(min_confirmations), expires_minutes = VALUES(expires_minutes),
                    enabled = VALUES(enabled)"
            );
            $saveMethod->execute([
                ':id' => $method['id'],
                ':label' => $method['label'],
                ':asset' => $method['asset'],
                ':asset_type' => $method['asset_type'],
                ':network_key' => $method['network_key'],
                ':network_name' => $method['network_name'],
                ':is_testnet' => $method['is_testnet'],
                ':chain_id' => $method['chain_id'],
                ':genesis_hash' => $method['genesis_hash'],
                ':rpc_url' => $method['rpc_url'],
                ':recipient_address' => $method['recipient_address'],
                ':token_address' => $method['token_address'],
                ':decimals' => $method['decimals'],
                ':pricing_mode' => $method['pricing_mode'],
                ':market_coin_id' => $method['market_coin_id'],
                ':manual_price_usd' => $method['manual_price_usd'],
                ':min_confirmations' => $method['min_confirmations'],
                ':expires_minutes' => $method['expires_minutes'],
                ':enabled' => $method['enabled'],
            ]);
            writeAdminAudit(
                $db,
                (int)$_SESSION['admin_id'],
                'configured_crypto_method_saved',
                'crypto_payment_method',
                $method['id'],
                [
                    'asset' => $method['asset'],
                    'asset_type' => $method['asset_type'],
                    'network_key' => $method['network_key'],
                    'is_testnet' => (bool)$method['is_testnet'],
                    'enabled' => (bool)$method['enabled'],
                ]
            );
            $db->commit();
            $success = 'Đã lưu phương thức crypto. Cấu hình chỉ áp dụng cho đơn mới.';
        } catch (DomainException $exception) {
            if ($db->inTransaction()) $db->rollBack();
            $error = $exception->getMessage();
        } catch (Throwable $exception) {
            if ($db->inTransaction()) $db->rollBack();
            error_log('Configured crypto payment method save failed: ' . $exception->getMessage());
            $error = 'Không thể lưu phương thức crypto. Hãy kiểm tra kết nối mạng, token và cấu hình.';
        }
    } elseif (in_array($postAction, ['save_polygon_payment_settings', 'save_solana_payment_settings'], true)) {
        $method = $postAction === 'save_polygon_payment_settings' ? 'polygon' : 'solana';
        $network = trim($_POST['payment_network'] ?? '');
        $rpcUrl = trim($_POST['rpc_url'] ?? '');
        $recipient = trim($_POST['recipient_address'] ?? '');
        $enabled = $_POST['enabled'] ?? '';
        $validNetworks = $method === 'polygon' ? ['amoy', 'mainnet'] : ['devnet', 'mainnet-beta'];
        $validRecipient = $method === 'polygon'
            ? preg_match('/^0x[a-fA-F0-9]{40}$/D', $recipient) === 1
                && strtolower($recipient) !== '0x' . str_repeat('0', 40)
            : preg_match('/^[1-9A-HJ-NP-Za-km-z]{32,44}$/D', $recipient) === 1;

        if (
            !in_array($network, $validNetworks, true)
            || !adminIsHttpsUrl($rpcUrl)
            || !$validRecipient
            || !in_array($enabled, ['0', '1'], true)
        ) {
            $error = 'Cài đặt mạng, RPC hoặc địa chỉ nhận không hợp lệ. Hãy kiểm tra lại thông tin.';
        } else {
            $prefix = 'crypto_' . $method . '_' . $network;
            try {
                $db->beginTransaction();
                $findSetting = $db->prepare('SELECT 1 FROM settings WHERE `key` = :key LIMIT 1');
                $updateSetting = $db->prepare('UPDATE settings SET `value` = :value WHERE `key` = :key');
                $insertSetting = $db->prepare('INSERT INTO settings (`key`, `value`) VALUES (:key, :value)');
                foreach ([
                    'crypto_' . $method . '_active_network' => $network,
                    $prefix . '_enabled' => $enabled,
                    $prefix . '_rpc_url' => $rpcUrl,
                    $prefix . '_recipient_address' => $recipient,
                ] as $settingKey => $value) {
                    $findSetting->execute([':key' => $settingKey]);
                    if ($findSetting->fetchColumn() !== false) {
                        $updateSetting->execute([':key' => $settingKey, ':value' => $value]);
                    } else {
                        $insertSetting->execute([':key' => $settingKey, ':value' => $value]);
                    }
                }
                writeAdminAudit(
                    $db,
                    (int)$_SESSION['admin_id'],
                    'payment_settings_updated',
                    'settings',
                    $method . '_' . $network,
                    ['network' => $network, 'enabled' => $enabled === '1']
                );
                $db->commit();
                $success = 'Đã lưu cấu hình blockchain. App sẽ dùng địa chỉ và mạng này cho các đơn mới.';
            } catch (Throwable $exception) {
                if ($db->inTransaction()) $db->rollBack();
                error_log('Admin blockchain payment settings update failed: ' . $exception->getMessage());
                $error = 'Không thể lưu cấu hình blockchain. Chưa có thay đổi nào được lưu.';
            }
        }
    }
}
?>
<!DOCTYPE html>
<html lang="vi">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Vamper Admin Dashboard</title>
    <!-- Tailwind CSS CDN -->
    <link href="https://cdn.jsdelivr.net/npm/tailwindcss@2.2.19/dist/tailwind.min.css" rel="stylesheet">
    <link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.0.0/css/all.min.css">
</head>
<body class="bg-gray-100 font-sans">

<?php if (!$isAdminLoggedIn): ?>
    <!-- LOGIN SCREEN -->
    <div class="min-h-screen flex items-center justify-center bg-gradient-to-br from-pink-500 to-red-600 px-4">
        <div class="bg-white p-8 rounded-2xl shadow-2xl w-full max-w-md">
            <div class="text-center mb-8">
                <div class="inline-block p-3 bg-red-100 rounded-full text-red-500 text-3xl mb-3">
                    <i class="fa-solid fa-heart-pulse"></i>
                </div>
                <h1 class="text-2xl font-bold text-gray-800">Vamper Admin Portal</h1>
                <p class="text-gray-500 text-sm mt-1">Đăng nhập để quản lý hệ thống</p>
            </div>

            <?php if ($error): ?>
                <div class="mb-4 p-3 bg-red-50 border-l-4 border-red-500 text-red-700 text-sm rounded">
                    <?= htmlspecialchars($error) ?>
                </div>
            <?php endif; ?>

            <form method="POST" class="space-y-4">
                <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                <div>
                    <label class="block text-gray-700 text-sm font-semibold mb-2">Email Admin</label>
                    <input type="email" name="email" required class="w-full px-4 py-3 border border-gray-300 rounded-lg focus:outline-none focus:ring-2 focus:ring-red-500 text-sm" placeholder="admin@vamper.com">
                </div>
                <div>
                    <label class="block text-gray-700 text-sm font-semibold mb-2">Mật khẩu</label>
                    <input type="password" name="password" required class="w-full px-4 py-3 border border-gray-300 rounded-lg focus:outline-none focus:ring-2 focus:ring-red-500 text-sm" placeholder="••••••••">
                </div>
                <button type="submit" name="login" class="w-full py-3 bg-red-500 text-white font-semibold rounded-lg shadow-md hover:bg-red-600 transition duration-200">
                    Đăng Nhập Quản Trị
                </button>
            </form>
        </div>
    </div>
<?php else:
    if (!adminTableExists($db, 'settings')) {
        $db->exec("CREATE TABLE IF NOT EXISTS settings (
            `key` VARCHAR(255) PRIMARY KEY,
            `value` TEXT NOT NULL
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");
    }
    if (!adminTableExists($db, 'transactions')) {
        $db->exec("CREATE TABLE IF NOT EXISTS transactions (
            id INT AUTO_INCREMENT PRIMARY KEY,
            user_id INT NOT NULL,
            amount_usd DECIMAL(10,2) NOT NULL,
            coins INT NOT NULL,
            gateway VARCHAR(50) DEFAULT 'PayPal',
            status VARCHAR(50) DEFAULT 'completed',
            created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");
    }

    $adminRole = $_SESSION['admin_role'];
    $appMaintenanceEnabled = (adminSettingValue($db, 'app_maintenance_enabled', '0') ?? '0') === '1';
    $appMaintenanceMessage = adminSettingValue(
        $db,
        'app_maintenance_message',
        'We are performing scheduled maintenance. Please try again soon.'
    ) ?? 'We are performing scheduled maintenance. Please try again soon.';
    $liveKitSource = adminSettingValue($db, 'livekit_source', 'environment') ?? 'environment';
    if (!in_array($liveKitSource, ['environment', 'database'], true)) {
        $liveKitSource = 'environment';
    }
    $liveKitUrl = $liveKitSource === 'database'
        ? (adminSettingValue($db, 'livekit_url', '') ?? '')
        : trim((string)getenv('LIVEKIT_URL'));
    $liveKitApiKey = $liveKitSource === 'database'
        ? (adminSettingValue($db, 'livekit_api_key', '') ?? '')
        : trim((string)getenv('LIVEKIT_API_KEY'));
    $liveKitSecretConfigured =
        adminSettingValue($db, 'livekit_api_secret') !== null
        || trim((string)getenv('LIVEKIT_API_SECRET')) !== '';
    if ($_SERVER['REQUEST_METHOD'] === 'POST'
        && ($_POST['action'] ?? '') === 'save_livekit_settings'
        && $error !== '') {
        $liveKitSource = is_string($_POST['livekit_source'] ?? null)
            ? $_POST['livekit_source']
            : $liveKitSource;
        $liveKitUrl = is_string($_POST['livekit_url'] ?? null)
            ? trim($_POST['livekit_url'])
            : $liveKitUrl;
        $liveKitApiKey = is_string($_POST['livekit_api_key'] ?? null)
            ? trim($_POST['livekit_api_key'])
            : $liveKitApiKey;
    }
    $admobConfig = [
        'enabled' => adminSettingValue($db, 'admob_enabled', '0') ?? '0',
        'test_mode' => adminSettingValue($db, 'admob_test_mode', '1') ?? '1',
        'rewarded_coins' => adminSettingValue($db, 'admob_rewarded_coins', '10') ?? '10',
        'rewarded_daily_limit' => adminSettingValue($db, 'admob_rewarded_daily_limit', '10') ?? '10',
        'android_app_id' => '',
        'android_banner_id' => '',
        'android_native_id' => '',
        'android_interstitial_id' => '',
        'android_rewarded_id' => '',
        'android_app_open_id' => '',
        'ios_app_id' => '',
        'ios_banner_id' => '',
        'ios_native_id' => '',
        'ios_interstitial_id' => '',
        'ios_rewarded_id' => '',
        'ios_app_open_id' => '',
    ];
    foreach (array_keys($admobConfig) as $admobKey) {
        if (in_array($admobKey, ['enabled', 'test_mode', 'rewarded_coins', 'rewarded_daily_limit'], true)) continue;
        $admobConfig[$admobKey] = adminSettingValue($db, 'admob_' . $admobKey, '') ?? '';
    }
    if ($_SERVER['REQUEST_METHOD'] === 'POST'
        && ($_POST['action'] ?? '') === 'save_admob_config'
        && $error !== '') {
        foreach (array_keys($admobConfig) as $admobKey) {
            $postKey = match ($admobKey) {
                'enabled' => 'admob_enabled',
                'test_mode' => 'admob_test_mode',
                'rewarded_coins' => 'admob_rewarded_coins',
                'rewarded_daily_limit' => 'admob_rewarded_daily_limit',
                default => $admobKey,
            };
            if (isset($_POST[$postKey]) && is_string($_POST[$postKey])) {
                $admobConfig[$admobKey] = trim($_POST[$postKey]);
            }
        }
    }
    $polygonActiveNetwork = adminSettingValue(
        $db,
        'crypto_polygon_active_network',
        strtolower(trim((string)getenv('POLYGON_USDC_NETWORK'))) ?: 'amoy'
    ) ?? 'amoy';
    if (!in_array($polygonActiveNetwork, ['amoy', 'mainnet'], true)) {
        $polygonActiveNetwork = 'amoy';
    }
    $polygonAdminNetwork = $_SERVER['REQUEST_METHOD'] === 'POST'
        && ($_POST['action'] ?? '') === 'save_polygon_payment_settings'
        ? (is_string($_POST['payment_network'] ?? null) ? $_POST['payment_network'] : $polygonActiveNetwork)
        : adminQueryString('polygon_network', $polygonActiveNetwork);
    if (!in_array($polygonAdminNetwork, ['amoy', 'mainnet'], true)) {
        $polygonAdminNetwork = $polygonActiveNetwork;
    }
    $polygonAdminSettings = polygonUsdcSettings($db, $polygonAdminNetwork);

    $solanaActiveNetwork = adminSettingValue(
        $db,
        'crypto_solana_active_network',
        strtolower(trim((string)getenv('SOLANA_NETWORK'))) ?: 'devnet'
    ) ?? 'devnet';
    if (!in_array($solanaActiveNetwork, ['devnet', 'mainnet-beta'], true)) {
        $solanaActiveNetwork = 'devnet';
    }
    $solanaAdminNetwork = $_SERVER['REQUEST_METHOD'] === 'POST'
        && ($_POST['action'] ?? '') === 'save_solana_payment_settings'
        ? (is_string($_POST['payment_network'] ?? null) ? $_POST['payment_network'] : $solanaActiveNetwork)
        : adminQueryString('solana_network', $solanaActiveNetwork);
    if (!in_array($solanaAdminNetwork, ['devnet', 'mainnet-beta'], true)) {
        $solanaAdminNetwork = $solanaActiveNetwork;
    }
    $solanaAdminSettings = solanaPaymentSettings($db, $solanaAdminNetwork);

    $configuredCryptoMethods = $db->query(
        'SELECT id, label, asset, asset_type, network_name, is_testnet, enabled
         FROM crypto_payment_methods ORDER BY created_at DESC, id'
    )->fetchAll(PDO::FETCH_ASSOC);
    $editConfiguredCryptoId = adminQueryString('edit_crypto_method');
    $configuredCryptoEdit = null;
    if ($editConfiguredCryptoId !== '') {
        $editMethodQuery = $db->prepare('SELECT * FROM crypto_payment_methods WHERE id = :id LIMIT 1');
        $editMethodQuery->execute([':id' => $editConfiguredCryptoId]);
        $configuredCryptoEdit = $editMethodQuery->fetch(PDO::FETCH_ASSOC) ?: null;
    }
    $configuredCryptoForm = $_SERVER['REQUEST_METHOD'] === 'POST'
        && ($_POST['action'] ?? '') === 'save_configured_crypto_method'
        ? $_POST
        : ($configuredCryptoEdit ?? [
            'id' => '',
            'label' => '',
            'asset' => '',
            'asset_type' => 'evm_token',
            'network_key' => '',
            'network_name' => '',
            'is_testnet' => '1',
            'chain_id' => '',
            'genesis_hash' => '',
            'rpc_url' => '',
            'recipient_address' => '',
            'token_address' => '',
            'decimals' => '18',
            'pricing_mode' => 'manual',
            'market_coin_id' => '',
            'manual_price_usd' => '',
            'min_confirmations' => '1',
            'expires_minutes' => '1440',
            'enabled' => '0',
        ]);

    $tabPermissions = [
        'dashboard' => 'dashboard', 'users' => 'users', 'posts' => 'reports',
        'reports' => 'reports', 'parties' => 'parties', 'wallet' => 'finance', 'ledger' => 'finance',
        'shop' => 'shop', 'admins' => 'admins', 'audit' => 'audit', 'devices' => 'devices',
        'settings' => 'settings', 'ads' => 'settings', 'ai_moderation' => 'ai_moderation',
    ];
    if (!isset($tabPermissions[$tab]) || !adminHasPermission($adminRole, $tabPermissions[$tab])) {
        $tab = 'dashboard';
    }

    $dateFrom = preg_match('/^\d{4}-\d{2}-\d{2}$/', $dateFrom) ? $dateFrom : date('Y-m-01');
    $dateTo = preg_match('/^\d{4}-\d{2}-\d{2}$/', $dateTo) ? $dateTo : date('Y-m-d');
    if ($dateFrom > $dateTo) {
        [$dateFrom, $dateTo] = [$dateTo, $dateFrom];
    }

    // Fetch stats
    $statsStmt = $db->query("SELECT
        (SELECT COUNT(*) FROM users) as total_users,
        (SELECT COUNT(*) FROM posts) as total_posts,
        (SELECT COUNT(*) FROM users WHERE is_active = 0) as banned_users,
        (SELECT COUNT(*) FROM users WHERE role = 'admin') as total_admins,
        (SELECT COUNT(*) FROM reports WHERE status IN ('pending', 'reviewing')) as pending_reports,
        (SELECT COALESCE(SUM(amount_usd), 0) FROM transactions WHERE status = 'completed') as total_revenue,
        (SELECT COALESCE(SUM(coins), 0) FROM transactions WHERE status = 'completed') as total_coins_sold,
        (SELECT COUNT(*) FROM transactions WHERE status = 'completed') as total_transactions");
    $stats = $statsStmt->fetch(PDO::FETCH_ASSOC);
    $periodStatsStmt = $db->prepare(
        "SELECT
            (SELECT COUNT(*) FROM users WHERE created_at >= :users_from AND created_at < DATE_ADD(:users_to, INTERVAL 1 DAY)) AS new_users,
            (SELECT COUNT(*) FROM posts WHERE created_at >= :posts_from AND created_at < DATE_ADD(:posts_to, INTERVAL 1 DAY)) AS new_posts,
            (SELECT COUNT(*) FROM reports WHERE status IN ('pending', 'reviewing') AND created_at >= :reports_from AND created_at < DATE_ADD(:reports_to, INTERVAL 1 DAY)) AS new_reports,
            (SELECT COALESCE(SUM(amount_usd), 0) FROM transactions WHERE status = 'completed' AND created_at >= :tx_from AND created_at < DATE_ADD(:tx_to, INTERVAL 1 DAY)) AS period_revenue"
    );
    $periodStatsStmt->execute([
        ':users_from' => $dateFrom, ':users_to' => $dateTo,
        ':posts_from' => $dateFrom, ':posts_to' => $dateTo,
        ':reports_from' => $dateFrom, ':reports_to' => $dateTo,
        ':tx_from' => $dateFrom, ':tx_to' => $dateTo,
    ]);
    $periodStats = $periodStatsStmt->fetch(PDO::FETCH_ASSOC);

    // Search, status filter, and pagination for user operations.
    $userConditions = [];
    $userParams = [];
    if ($search !== '') {
        $userConditions[] = '(full_name LIKE :name_search OR email LIKE :email_search)';
        $userParams[':name_search'] = '%' . $search . '%';
        $userParams[':email_search'] = '%' . $search . '%';
    }
    if (in_array($userStatus, ['active', 'banned'], true)) {
        $userConditions[] = 'is_active = :active';
        $userParams[':active'] = $userStatus === 'active' ? 1 : 0;
    } else {
        $userStatus = '';
    }
    $userWhere = $userConditions ? ' WHERE ' . implode(' AND ', $userConditions) : '';
    $userCount = $db->prepare('SELECT COUNT(*) FROM users' . $userWhere);
    $userCount->execute($userParams);
    $totalUsers = (int)$userCount->fetchColumn();
    $totalPages = max(1, (int)ceil($totalUsers / $limit));
    $page = min($page, $totalPages);
    $offset = ($page - 1) * $limit;
    $stmtUsers = $db->prepare(
        'SELECT id, full_name, email, role, gender, coins, is_active, created_at FROM users' .
        $userWhere . ' ORDER BY created_at DESC LIMIT :limit OFFSET :offset'
    );
    foreach ($userParams as $key => $value) {
        $stmtUsers->bindValue($key, $value, is_int($value) ? PDO::PARAM_INT : PDO::PARAM_STR);
    }
    $stmtUsers->bindValue(':limit', $limit, PDO::PARAM_INT);
    $stmtUsers->bindValue(':offset', $offset, PDO::PARAM_INT);
    $stmtUsers->execute();
    $users = $stmtUsers->fetchAll(PDO::FETCH_ASSOC);

    // Fetch posts for moderation with pagination
    $totalPosts = $db->query("SELECT COUNT(*) FROM posts")->fetchColumn();
    $totalPostPages = max(1, (int)ceil($totalPosts / $postLimit));
    $postPage = min($postPage, $totalPostPages);
    $postOffset = ($postPage - 1) * $postLimit;

    $postsStmt = $db->prepare("SELECT p.id, p.content, p.image_url, p.status, p.created_at, u.full_name, u.email FROM posts p LEFT JOIN users u ON p.user_id = u.id ORDER BY p.created_at DESC LIMIT :limit OFFSET :offset");
    $postsStmt->bindValue(':limit', $postLimit, PDO::PARAM_INT);
    $postsStmt->bindValue(':offset', $postOffset, PDO::PARAM_INT);
    $postsStmt->execute();
    $posts = $postsStmt->fetchAll(PDO::FETCH_ASSOC);

    // Fetch reports
    $reportsStmt = $db->query("SELECT r.*, u.full_name as reporter_name, u.email as reporter_email,
                                      p.content as post_content, p.image_url AS post_image,
                                      author.full_name as author_name,
                                      target_user.full_name AS reported_user_name,
                                      target_user.email AS reported_user_email
                               FROM reports r
                               LEFT JOIN users u ON r.reporter_id = u.id
                               LEFT JOIN posts p ON r.target_id = p.id AND r.target_type = 'post'
                               LEFT JOIN users author ON p.user_id = author.id
                               LEFT JOIN users target_user ON r.target_id = target_user.id AND r.target_type = 'user'
                               ORDER BY r.created_at DESC");
    $reports = $reportsStmt->fetchAll(PDO::FETCH_ASSOC);

    // Fetch searchable transactions with pagination.
    $txConditions = [];
    $txParams = [];
    if ($txSearch !== '') {
        $txConditions[] = '(u.full_name LIKE :tx_name OR u.email LIKE :tx_email)';
        $txParams[':tx_name'] = '%' . $txSearch . '%';
        $txParams[':tx_email'] = '%' . $txSearch . '%';
    }
    if (in_array($txStatus, ['completed', 'pending', 'failed', 'sandbox_mock'], true)) {
        $txConditions[] = 't.status = :tx_status';
        $txParams[':tx_status'] = $txStatus;
    } else {
        $txStatus = '';
    }
    if (preg_match('/^\d{4}-\d{2}-\d{2}$/', $txDateFrom)) {
        $txConditions[] = 't.created_at >= :tx_from';
        $txParams[':tx_from'] = $txDateFrom;
    } else {
        $txDateFrom = '';
    }
    if (preg_match('/^\d{4}-\d{2}-\d{2}$/', $txDateTo)) {
        $txConditions[] = 't.created_at < DATE_ADD(:tx_to, INTERVAL 1 DAY)';
        $txParams[':tx_to'] = $txDateTo;
    } else {
        $txDateTo = '';
    }
    $txWhere = $txConditions ? ' WHERE ' . implode(' AND ', $txConditions) : '';
    $txCount = $db->prepare('SELECT COUNT(*) FROM transactions t LEFT JOIN users u ON u.id = t.user_id' . $txWhere);
    $txCount->execute($txParams);
    $totalTx = (int)$txCount->fetchColumn();
    $totalTxPages = max(1, (int)ceil($totalTx / $txLimit));
    $txPage = min($txPage, $totalTxPages);
    $txOffset = ($txPage - 1) * $txLimit;

    $txStmt = $db->prepare("SELECT t.*, u.full_name, u.email FROM transactions t LEFT JOIN users u ON t.user_id = u.id $txWhere ORDER BY t.created_at DESC LIMIT :limit OFFSET :offset");
    foreach ($txParams as $key => $value) {
        $txStmt->bindValue($key, $value, PDO::PARAM_STR);
    }
    $txStmt->bindValue(':limit', $txLimit, PDO::PARAM_INT);
    $txStmt->bindValue(':offset', $txOffset, PDO::PARAM_INT);
    $txStmt->execute();
    $transactions = $txStmt->fetchAll(PDO::FETCH_ASSOC);

    $partyConditions = [];
    $partyParams = [];
    if ($partySearch !== '') {
        $partyConditions[] = '(p.title LIKE :party_title OR u.full_name LIKE :party_host)';
        $partyParams[':party_title'] = '%' . $partySearch . '%';
        $partyParams[':party_host'] = '%' . $partySearch . '%';
    }
    $partyWhere = $partyConditions ? ' WHERE ' . implode(' AND ', $partyConditions) : '';
    $partyCount = $db->prepare(
        'SELECT COUNT(*) FROM parties p LEFT JOIN users u ON u.id = p.host_id' . $partyWhere
    );
    $partyCount->execute($partyParams);
    $totalPartyPages = max(1, (int)ceil((int)$partyCount->fetchColumn() / $partyLimit));
    $partyPage = min($partyPage, $totalPartyPages);
    $partyOffset = ($partyPage - 1) * $partyLimit;
    $partyMemberCount = adminTableExists($db, 'party_members')
        ? '(SELECT COUNT(*) FROM party_members pm
            WHERE pm.party_id = p.id AND pm.last_seen >= UTC_TIMESTAMP() - INTERVAL 30 SECOND)'
        : '0';
    $partyStmt = $db->prepare(
        "SELECT p.id, p.host_id, p.title, p.theme, p.is_private, p.is_live, p.created_at,
                u.full_name AS host_name, $partyMemberCount AS active_participants
         FROM parties p LEFT JOIN users u ON u.id = p.host_id
         $partyWhere
         ORDER BY p.is_live DESC, p.created_at DESC, p.id DESC
         LIMIT :limit OFFSET :offset"
    );
    foreach ($partyParams as $key => $value) {
        $partyStmt->bindValue($key, $value, PDO::PARAM_STR);
    }
    $partyStmt->bindValue(':limit', $partyLimit, PDO::PARAM_INT);
    $partyStmt->bindValue(':offset', $partyOffset, PDO::PARAM_INT);
    $partyStmt->execute();
    $partyRows = $partyStmt->fetchAll(PDO::FETCH_ASSOC);

    $ledgerStmt = $db->query("SELECT l.*, u.full_name, u.email, a.full_name AS admin_name
        FROM vpc_ledger l LEFT JOIN users u ON u.id = l.user_id
        LEFT JOIN users a ON a.id = l.actor_id ORDER BY l.id DESC LIMIT 100");
    $ledgerEntries = $ledgerStmt->fetchAll(PDO::FETCH_ASSOC);
    $shopItems = $db->query("SELECT id, name, type, image_url, price_coins, is_active FROM shop_items ORDER BY type, price_coins, id")
        ->fetchAll(PDO::FETCH_ASSOC);
    $adminRows = $db->query("SELECT u.id, u.full_name, u.email, u.is_active, a.admin_role
        FROM users u JOIN admin_accounts a ON a.user_id = u.id
        WHERE u.role = 'admin' ORDER BY a.admin_role, u.id")->fetchAll(PDO::FETCH_ASSOC);
    $auditRows = $db->query("SELECT l.*, u.full_name AS admin_name
        FROM admin_audit_log l LEFT JOIN users u ON u.id = l.actor_id
        ORDER BY l.id DESC LIMIT 100")->fetchAll(PDO::FETCH_ASSOC);
    $devicePolicy = deviceSecurityConfig($db);
    $aiSettings = aiModerationSettings($db);
    $aiEncryptionConfigured = true;
    try {
        aiModerationMasterKey();
    } catch (RuntimeException) {
        $aiEncryptionConfigured = false;
    }
    $aiModels = [];
    $contentFilterTerms = [];
    $editingAiModel = null;
    $aiJobs = [];
    if ($tab === 'ai_moderation') {
        if ($aiSection === 'manual') {
            $contentFilterTotal = (int)$db->query('SELECT COUNT(*) FROM content_filter_terms')->fetchColumn();
            $contentFilterTotalPages = max(
                1,
                (int)ceil($contentFilterTotal / $contentFilterPageSize)
            );
            $contentFilterPage = min($contentFilterPage, $contentFilterTotalPages);
            $contentFilterQuery = $db->prepare(
                'SELECT id, term, created_at FROM content_filter_terms
                 ORDER BY term LIMIT :limit OFFSET :offset'
            );
            $contentFilterQuery->bindValue(':limit', $contentFilterPageSize, PDO::PARAM_INT);
            $contentFilterQuery->bindValue(
                ':offset',
                ($contentFilterPage - 1) * $contentFilterPageSize,
                PDO::PARAM_INT
            );
            $contentFilterQuery->execute();
            $contentFilterTerms = $contentFilterQuery->fetchAll(PDO::FETCH_ASSOC);
        } else {
            $aiModels = aiModerationModels($db);
            $requestedModelId = $_SERVER['REQUEST_METHOD'] === 'POST'
                ? filter_var($_POST['ai_model_profile_id'] ?? null, FILTER_VALIDATE_INT)
                : filter_var(adminQueryString('edit_ai_model'), FILTER_VALIDATE_INT);
            if ($requestedModelId && $requestedModelId > 0) {
                foreach ($aiModels as $savedModel) {
                    if ((int)$savedModel['id'] === $requestedModelId) {
                        $editingAiModel = $savedModel;
                        break;
                    }
                }
            }
            $aiJobs = $db->query(
                "SELECT j.*, p.content AS post_content, p.user_id AS post_author_id,
                        post_user.full_name AS post_author_name, post_user.email AS post_author_email,
                        r.reason AS report_reason, r.description AS report_description,
                        r.target_type AS report_target_type, r.target_id AS report_target_id,
                        report_target.content AS reported_post_content,
                        COALESCE(report_post_user.full_name, report_user.full_name) AS report_target_name,
                        COALESCE(report_post_user.email, report_user.email) AS report_target_email,
                        moderated_comment.comment AS comment_text,
                        comment_author.full_name AS comment_author_name,
                        comment_author.email AS comment_author_email,
                        comment_post.content AS comment_post_content
                 FROM ai_moderation_jobs j
                 LEFT JOIN posts p ON j.target_type = 'post' AND p.id = j.target_id
                 LEFT JOIN users post_user ON post_user.id = p.user_id
                 LEFT JOIN reports r ON j.target_type = 'report' AND r.id = j.target_id
                 LEFT JOIN posts report_target ON r.target_type = 'post' AND report_target.id = r.target_id
                 LEFT JOIN users report_post_user ON report_post_user.id = report_target.user_id
                 LEFT JOIN users report_user ON r.target_type = 'user' AND report_user.id = r.target_id
                 LEFT JOIN post_comments moderated_comment
                   ON j.target_type = 'comment' AND moderated_comment.id = j.target_id
                 LEFT JOIN users comment_author ON comment_author.id = moderated_comment.user_id
                 LEFT JOIN posts comment_post ON comment_post.id = moderated_comment.post_id
                 WHERE j.status IN ('queued', 'processing', 'needs_review', 'auto_hidden', 'failed')
                 ORDER BY j.risk_score DESC, j.created_at DESC
                 LIMIT 100"
            )->fetchAll(PDO::FETCH_ASSOC);
        }
    }
    $deviceRows = [];
    $totalDevicePages = 1;
    $totalDevices = 0;
    if ($tab === 'devices') {
        $deviceConditions = [];
        $deviceParams = [];
        if ($deviceSearch !== '') {
            $deviceConditions[] = "(d.device_id LIKE :device_id OR EXISTS (
                SELECT 1 FROM user_devices search_ud
                INNER JOIN users search_user ON search_user.id = search_ud.user_id
                WHERE search_ud.device_id = d.device_id
                  AND (search_user.email LIKE :device_email OR search_user.full_name LIKE :device_name)
            ))";
            $deviceParams = [
                ':device_id' => '%' . $deviceSearch . '%',
                ':device_email' => '%' . $deviceSearch . '%',
                ':device_name' => '%' . $deviceSearch . '%',
            ];
        }
        $deviceWhere = $deviceConditions ? ' WHERE ' . implode(' AND ', $deviceConditions) : '';
        $deviceCount = $db->prepare('SELECT COUNT(*) FROM device_installations d' . $deviceWhere);
        $deviceCount->execute($deviceParams);
        $totalDevices = (int)$deviceCount->fetchColumn();
        $totalDevicePages = max(1, (int)ceil($totalDevices / $deviceLimit));
        $devicePage = min($devicePage, $totalDevicePages);
        $deviceOffset = ($devicePage - 1) * $deviceLimit;

        $deviceStmt = $db->prepare(
            "SELECT d.device_id, d.is_blocked, d.block_reason, d.first_seen_at, d.last_seen_at,
                    COUNT(DISTINCT ud.user_id) AS account_count,
                    GROUP_CONCAT(DISTINCT CONCAT(u.full_name, ' <', u.email, '>') ORDER BY u.id SEPARATOR ', ') AS accounts
             FROM device_installations d
             LEFT JOIN user_devices ud ON ud.device_id = d.device_id
             LEFT JOIN users u ON u.id = ud.user_id
             $deviceWhere
             GROUP BY d.device_id
             ORDER BY d.last_seen_at DESC, d.device_id
             LIMIT :limit OFFSET :offset"
        );
        foreach ($deviceParams as $key => $value) {
            $deviceStmt->bindValue($key, $value, PDO::PARAM_STR);
        }
        $deviceStmt->bindValue(':limit', $deviceLimit, PDO::PARAM_INT);
        $deviceStmt->bindValue(':offset', $deviceOffset, PDO::PARAM_INT);
        $deviceStmt->execute();
        $deviceRows = $deviceStmt->fetchAll(PDO::FETCH_ASSOC);
    }
?>
    <!-- RESPONSIVE DASHBOARD LAYOUT -->
    <div class="flex h-screen overflow-hidden bg-gray-100">
        <!-- Sidebar Backdrop for Mobile -->
        <div id="sidebarBackdrop" onclick="toggleSidebar()" class="fixed inset-0 bg-black bg-opacity-50 z-40 hidden md:hidden"></div>

        <!-- Sidebar -->
        <div id="sidebar" class="fixed inset-y-0 left-0 z-50 w-64 bg-gray-900 text-white flex flex-col shadow-xl transform -translate-x-full md:translate-x-0 md:static md:inset-auto transition duration-300 ease-in-out">
            <div class="p-5 text-center border-b border-gray-800 flex justify-between items-center md:block">
                <h2 class="text-xl font-bold text-red-500 flex items-center justify-center gap-2">
                    <i class="fa-solid fa-fire"></i> Vamper Admin
                </h2>
                <button onclick="toggleSidebar()" class="md:hidden text-gray-400 hover:text-white focus:outline-none">
                    <i class="fa-solid fa-xmark text-xl"></i>
                </button>
                <span class="text-xs text-gray-400 hidden md:block mt-1">Management Panel</span>
            </div>
            <nav class="flex-1 p-4 space-y-2 overflow-y-auto">
                <?php
                $navItems = [
                    'dashboard' => ['dashboard', 'fa-chart-line', 'Tổng Quan'],
                    'users' => ['users', 'fa-users', 'Quản Lý Người Dùng'],
                    'devices' => ['devices', 'fa-mobile-screen-button', 'Quản Lý Thiết Bị'],
                    'parties' => ['parties', 'fa-headphones', 'Quản Lý Phòng Party'],
                    'posts' => ['reports', 'fa-newspaper', 'Kiểm Duyệt Bài Đăng'],
                    'reports' => ['reports', 'fa-flag', 'Quản Lý Tố Cáo'],
                    'ai_moderation' => ['ai_moderation', 'fa-shield-halved', 'AI Kiểm Duyệt'],
                    'wallet' => ['finance', 'fa-wallet', 'Ví & Giao Dịch'],
                    'ledger' => ['finance', 'fa-book', 'Sổ Cái VPC'],
                    'shop' => ['shop', 'fa-store', 'Quản Lý Shop'],
                    'settings' => ['settings', 'fa-gear', 'Cài Đặt'],
                    'ads' => ['settings', 'fa-rectangle-ad', 'Quản Lý Quảng Cáo'],
                    'admins' => ['admins', 'fa-user-shield', 'Phân Quyền Admin'],
                    'audit' => ['audit', 'fa-clipboard-list', 'Nhật Ký Quản Trị'],
                ];
                foreach ($navItems as $navTab => [$permission, $icon, $label]):
                    if (!adminHasPermission($adminRole, $permission)) continue;
                ?>
                    <a href="admin.php?tab=<?= $navTab ?>" class="flex items-center gap-3 px-4 py-3 rounded-lg text-sm font-medium transition <?= $tab === $navTab ? 'bg-red-500 text-white shadow-lg' : 'text-gray-400 hover:bg-gray-800 hover:text-white' ?>">
                        <i class="fa-solid <?= $icon ?> w-5"></i> <?= $label ?>
                    </a>
                <?php endforeach; ?>
            </nav>
            <div class="p-4 border-t border-gray-800">
                <form method="POST">
                    <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                    <input type="hidden" name="action" value="logout">
                    <button class="w-full text-left flex items-center gap-3 px-4 py-3 rounded-lg text-sm font-medium text-red-400 hover:bg-red-500 hover:text-white transition">
                        <i class="fa-solid fa-right-from-bracket w-5"></i> Đăng Xuất
                    </button>
                </form>
            </div>
        </div>

        <!-- Main Content Area -->
        <div class="flex-1 flex flex-col overflow-y-auto">
            <!-- Top Header -->
            <header class="bg-white shadow-sm px-4 md:px-8 py-4 flex justify-between items-center sticky top-0 z-30">
                <div class="flex items-center gap-3">
                    <button onclick="toggleSidebar()" class="md:hidden text-gray-700 focus:outline-none text-xl p-1">
                        <i class="fa-solid fa-bars"></i>
                    </button>
                    <h1 class="text-base md:text-xl font-bold text-gray-800 truncate">
                        <?= htmlspecialchars([
                            'dashboard' => 'Tổng Quan',
                            'users' => 'Quản Lý Người Dùng',
                            'devices' => 'Quản Lý Thiết Bị',
                            'posts' => 'Kiểm Duyệt Bài Đăng',
                            'reports' => 'Quản Lý Tố Cáo',
                            'ai_moderation' => 'AI Kiểm Duyệt Nội Dung',
                            'wallet' => 'Ví & Giao Dịch Tài Chính',
                            'ledger' => 'Sổ Cái VPC',
                            'shop' => 'Quản Lý Shop',
                            'settings' => 'Cài Đặt Hệ Thống',
                            'ads' => 'Quản Lý Quảng Cáo AdMob',
                            'admins' => 'Phân Quyền Admin',
                            'audit' => 'Nhật Ký Quản Trị',
                        ][$tab] ?? 'Tổng Quan') ?>
                    </h1>
                </div>
                <div class="flex items-center gap-3">
                    <div class="text-right hidden sm:block">
                        <p class="text-sm font-semibold text-gray-800"><?= htmlspecialchars($_SESSION['admin_name']) ?></p>
                        <p class="text-xs text-gray-500"><?= htmlspecialchars(str_replace('_', ' ', $adminRole)) ?></p>
                    </div>
                    <div class="w-9 h-9 md:w-10 md:h-10 rounded-full bg-red-500 text-white flex items-center justify-center font-bold text-sm md:text-base">
                        <?= strtoupper(substr($_SESSION['admin_name'], 0, 1)) ?>
                    </div>
                </div>
            </header>

            <!-- Content Body -->
            <main class="p-4 md:p-8 flex-1">
                <?php if ($success): ?>
                    <div class="mb-6 p-4 bg-green-50 border-l-4 border-green-500 text-green-700 text-sm rounded shadow-sm flex items-center justify-between">
                        <span><?= htmlspecialchars($success) ?></span>
                        <button onclick="this.parentElement.style.display='none'" class="text-green-700 font-bold">&times;</button>
                    </div>
                <?php endif; ?>
                <?php if ($error): ?>
                    <div class="mb-6 p-4 bg-red-50 border-l-4 border-red-500 text-red-700 text-sm rounded shadow-sm flex items-center justify-between">
                        <span><?= htmlspecialchars($error) ?></span>
                        <button onclick="this.parentElement.style.display='none'" class="text-red-700 font-bold">&times;</button>
                    </div>
                <?php endif; ?>

                <?php if ($tab === 'dashboard'): ?>
                    <form method="GET" class="bg-white rounded-xl shadow-sm p-4 mb-6 flex flex-wrap items-end gap-3">
                        <input type="hidden" name="tab" value="dashboard">
                        <label class="text-sm">Từ ngày<input class="block border rounded px-3 py-2" type="date" name="date_from" value="<?= htmlspecialchars($dateFrom) ?>"></label>
                        <label class="text-sm">Đến ngày<input class="block border rounded px-3 py-2" type="date" name="date_to" value="<?= htmlspecialchars($dateTo) ?>"></label>
                        <button class="px-4 py-2 bg-gray-800 text-white rounded">Lọc thống kê</button>
                    </form>
                    <div class="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-4 gap-4">
                        <?php
                        $dashboardCards = [
                            'Người dùng mới' => $periodStats['new_users'],
                            'Bài đăng mới' => $periodStats['new_posts'],
                            'Tố cáo mới' => $periodStats['new_reports'],
                            'Tổng người dùng' => $stats['total_users'],
                            'Tổng bài đăng' => $stats['total_posts'],
                            'Tố cáo đang chờ' => $stats['pending_reports'],
                        ];
                        if (adminHasPermission($adminRole, 'finance')) {
                            $dashboardCards['Doanh thu kỳ này'] = '$' . number_format((float)$periodStats['period_revenue'], 2);
                            $dashboardCards['Tổng VPC đã bán'] = number_format((int)$stats['total_coins_sold']);
                        }
                        foreach ($dashboardCards as $label => $value): ?>
                            <div class="bg-white rounded-xl shadow-sm p-5">
                                <p class="text-sm text-gray-500"><?= htmlspecialchars($label) ?></p>
                                <p class="text-2xl font-bold text-gray-800 mt-2"><?= htmlspecialchars((string)$value) ?></p>
                            </div>
                        <?php endforeach; ?>
                    </div>
                <?php elseif ($tab === 'users'): ?>
                    <!-- Stats Grid -->
                    <div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4 md:gap-6 mb-8">
                        <div class="bg-white p-5 md:p-6 rounded-xl shadow-sm border border-gray-100 flex items-center justify-between">
                            <div>
                                <p class="text-xs font-semibold text-gray-400 uppercase tracking-wider">Tổng Người Dùng</p>
                                <h3 class="text-xl md:text-2xl font-bold text-gray-800 mt-1"><?= $stats['total_users'] ?></h3>
                            </div>
                            <div class="p-3 bg-blue-50 text-blue-500 rounded-xl text-lg md:text-xl"><i class="fa-solid fa-users"></i></div>
                        </div>
                        <div class="bg-white p-5 md:p-6 rounded-xl shadow-sm border border-gray-100 flex items-center justify-between">
                            <div>
                                <p class="text-xs font-semibold text-gray-400 uppercase tracking-wider">Tổng Bài Đăng</p>
                                <h3 class="text-xl md:text-2xl font-bold text-gray-800 mt-1"><?= $stats['total_posts'] ?></h3>
                            </div>
                            <div class="p-3 bg-green-50 text-green-500 rounded-xl text-lg md:text-xl"><i class="fa-solid fa-newspaper"></i></div>
                        </div>
                        <div class="bg-white p-5 md:p-6 rounded-xl shadow-sm border border-gray-100 flex items-center justify-between">
                            <div>
                                <p class="text-xs font-semibold text-gray-400 uppercase tracking-wider">Tố Cáo Chưa Xử Lý</p>
                                <h3 class="text-xl md:text-2xl font-bold text-red-600 mt-1"><?= $stats['pending_reports'] ?></h3>
                            </div>
                            <div class="p-3 bg-red-50 text-red-500 rounded-xl text-lg md:text-xl"><i class="fa-solid fa-flag"></i></div>
                        </div>
                        <div class="bg-white p-5 md:p-6 rounded-xl shadow-sm border border-gray-100 flex items-center justify-between">
                            <div>
                                <p class="text-xs font-semibold text-gray-400 uppercase tracking-wider">Quản Trị Viên</p>
                                <h3 class="text-xl md:text-2xl font-bold text-gray-800 mt-1"><?= $stats['total_admins'] ?></h3>
                            </div>
                            <div class="p-3 bg-purple-50 text-purple-500 rounded-xl text-lg md:text-xl"><i class="fa-solid fa-shield-halved"></i></div>
                        </div>
                    </div>

                    <!-- USERS TAB -->
                    <div class="bg-white rounded-xl shadow-sm border border-gray-100 overflow-hidden mb-8">
                        <div class="p-4 md:p-6 border-b border-gray-100 flex flex-col md:flex-row justify-between items-center gap-4">
                            <div class="flex items-center gap-3 w-full md:w-auto">
                                <h3 class="text-base md:text-lg font-bold text-gray-800">Danh Sách Người Dùng</h3>
                                <button onclick="openAddModal()" class="px-3.5 py-2 bg-red-500 text-white rounded-lg text-xs md:text-sm font-semibold hover:bg-red-600 transition flex items-center gap-2 whitespace-nowrap">
                                    <i class="fa-solid fa-user-plus"></i> Thêm Người Dùng
                                </button>
                            </div>
                            <form method="GET" class="flex flex-wrap gap-2 w-full md:w-auto">
                                <input type="hidden" name="tab" value="users">
                                <input type="text" name="search" value="<?= htmlspecialchars($search) ?>" placeholder="Tìm kiếm tên hoặc email..." class="px-4 py-2 border border-gray-300 rounded-lg text-sm focus:outline-none focus:ring-2 focus:ring-red-500 w-full md:w-72">
                                <select name="status" class="px-3 py-2 border rounded-lg text-sm">
                                    <option value="">Mọi trạng thái</option>
                                    <option value="active" <?= $userStatus === 'active' ? 'selected' : '' ?>>Đang hoạt động</option>
                                    <option value="banned" <?= $userStatus === 'banned' ? 'selected' : '' ?>>Đã khóa</option>
                                </select>
                                <button type="submit" class="px-4 py-2 bg-gray-800 text-white rounded-lg text-sm font-semibold hover:bg-gray-700 transition">Tìm</button>
                                <?php if ($search): ?>
                                    <a href="admin.php?tab=users" class="px-4 py-2 bg-gray-200 text-gray-700 rounded-lg text-sm font-semibold hover:bg-gray-300 transition flex items-center">Reset</a>
                                <?php endif; ?>
                            </form>
                        </div>
                        <div class="overflow-x-auto">
                            <table class="w-full text-left border-collapse min-w-[800px]">
                                <thead>
                                    <tr class="bg-gray-50 text-gray-600 text-xs uppercase font-semibold tracking-wider">
                                        <th class="py-3 px-4 md:px-6">ID</th>
                                        <th class="py-3 px-4 md:px-6">Họ Tên</th>
                                        <th class="py-3 px-4 md:px-6">Email</th>
                                        <th class="py-3 px-4 md:px-6">Vai Trò</th>
                                        <th class="py-3 px-4 md:px-6">Giới Tính</th>
                                        <th class="py-3 px-4 md:px-6">Số Xu</th>
                                        <th class="py-3 px-4 md:px-6">Trạng Thái</th>
                                        <th class="py-3 px-4 md:px-6">Ngày Tạo</th>
                                        <th class="py-3 px-4 md:px-6 text-center">Thao Tác</th>
                                    </tr>
                                </thead>
                                <tbody class="divide-y divide-gray-200 text-sm">
                                    <?php if (empty($users)): ?>
                                        <tr><td colspan="9" class="py-6 text-center text-gray-400">Không tìm thấy người dùng nào.</td></tr>
                                    <?php else: foreach ($users as $u):
                                        $statusBadge = $u['is_active'] == 1 ? '<span class="px-2.5 py-1 bg-green-100 text-green-800 rounded-full text-xs font-semibold">Active</span>' : '<span class="px-2.5 py-1 bg-red-100 text-red-800 rounded-full text-xs font-semibold">Banned</span>';
                                        $roleBadge = $u['role'] === 'admin' ? '<span class="px-2.5 py-1 bg-purple-100 text-purple-800 rounded-full text-xs font-semibold">Admin</span>' : '<span class="text-gray-600">User</span>';
                                        $toggleText = $u['is_active'] == 1 ? 'Khóa' : 'Mở Khóa';
                                        $toggleClass = $u['is_active'] == 1 ? 'bg-red-500 hover:bg-red-600' : 'bg-green-500 hover:bg-green-600';
                                    ?>
                                    <tr class="hover:bg-gray-50 transition">
                                        <td class="py-4 px-4 md:px-6 text-gray-500">#<?= $u['id'] ?></td>
                                        <td class="py-4 px-4 md:px-6 font-semibold text-gray-800"><?= htmlspecialchars($u['full_name'] ?? '') ?></td>
                                        <td class="py-4 px-4 md:px-6 text-gray-600"><?= htmlspecialchars($u['email']) ?></td>
                                        <td class="py-4 px-4 md:px-6"><?= $roleBadge ?></td>
                                        <td class="py-4 px-4 md:px-6 text-gray-600"><?= htmlspecialchars($u['gender'] ?? '-') ?></td>
                                        <td class="py-4 px-4 md:px-6">
                                            <?php if (adminHasPermission($adminRole, 'finance')): ?>
                                            <form method="POST" class="flex items-center gap-1.5">
                                                <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                                <input type="hidden" name="action" value="adjust_coins">
                                                <input type="hidden" name="user_id" value="<?= $u['id'] ?>">
                                                <input type="number" name="amount_delta" required placeholder="+/- VPC" class="w-20 px-2 py-1 border border-gray-300 rounded text-sm" title="Số dương để cộng, số âm để trừ">
                                                <input type="text" name="reason" required maxlength="500" placeholder="Lý do" class="w-24 px-2 py-1 border border-gray-300 rounded text-sm">
                                                <button type="submit" class="px-2.5 py-1 bg-blue-500 text-white rounded text-xs font-semibold hover:bg-blue-600 transition">Điều chỉnh</button>
                                            </form>
                                            <?php else: ?>
                                                <?= number_format((int)$u['coins']) ?> VPC
                                            <?php endif; ?>
                                        </td>
                                        <td class="py-4 px-4 md:px-6"><?= $statusBadge ?></td>
                                        <td class="py-4 px-4 md:px-6 text-gray-500 text-xs"><?= substr($u['created_at'], 0, 10) ?></td>
                                        <td class="py-4 px-4 md:px-6 text-center space-x-1 whitespace-nowrap">
                                            <button onclick='openEditModal(<?= json_encode($u) ?>)' class="px-2.5 py-1.5 bg-yellow-500 text-white rounded text-xs font-semibold hover:bg-yellow-600 transition" title="Sửa">
                                                <i class="fa-solid fa-pen"></i>
                                            </button>
                                            <?php if ($u['role'] !== 'admin' && adminHasPermission($adminRole, 'users')): ?><form method="POST" class="inline" onsubmit="return confirm('Bạn có chắc chắn muốn thay đổi trạng thái tài khoản này?');">
                                                <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                                <input type="hidden" name="action" value="set_user_status">
                                                <input type="hidden" name="user_id" value="<?= $u['id'] ?>">
                                                <input type="hidden" name="is_active" value="<?= $u['is_active'] ? 0 : 1 ?>">
                                                <input type="text" name="reason" required maxlength="500" placeholder="Lý do khóa/mở" class="w-24 px-2 py-1 border rounded text-xs">
                                                <button type="submit" class="px-2.5 py-1.5 text-white rounded text-xs font-semibold shadow-sm transition <?= $toggleClass ?>" title="<?= $toggleText ?>"><?= $toggleText ?></button>
                                            </form>
                                            <form method="POST" class="inline-flex items-center gap-1 mt-1" onsubmit="return confirm('Gửi cảnh báo vi phạm chính sách cho người dùng này?');">
                                                <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                                <input type="hidden" name="action" value="send_user_warning">
                                                <input type="hidden" name="user_id" value="<?= (int)$u['id'] ?>">
                                                <input type="text" name="reason" required maxlength="500" placeholder="Lý do cảnh báo" class="w-28 px-2 py-1 border rounded text-xs">
                                                <button type="submit" class="px-2.5 py-1.5 bg-amber-500 text-white rounded text-xs font-semibold shadow-sm hover:bg-amber-600 transition">Gửi cảnh báo</button>
                                            </form>
                                            <form method="POST" class="inline" onsubmit="return confirm('XÓA VĨNH VIỄN tài khoản #<?= (int)$u['id'] ?> và dữ liệu cá nhân liên quan? Giao dịch VPC và nhật ký kiểm toán sẽ được giữ lại. Thao tác này không thể hoàn tác.');">
                                                <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                                <input type="hidden" name="action" value="delete_user">
                                                <input type="hidden" name="user_id" value="<?= (int)$u['id'] ?>">
                                                <button type="submit" class="px-2.5 py-1.5 bg-gray-900 text-white rounded text-xs font-semibold shadow-sm hover:bg-black transition" title="Xóa vĩnh viễn người dùng">
                                                    <i class="fa-solid fa-trash"></i> Xóa
                                                </button>
                                            </form>
                                            <?php else: ?><span class="text-xs text-gray-400"><?= $u['role'] === 'admin' ? 'Admin protected' : 'Không có quyền' ?></span><?php endif; ?>
                                        </td>
                                    </tr>
                                    <?php endforeach; endif; ?>
                                </tbody>
                            </table>
                        </div>

                        <!-- Pagination -->
                        <?php if ($totalPages > 1): ?>
                            <div class="p-4 md:p-6 border-t border-gray-100 flex flex-col sm:flex-row justify-between items-center gap-4">
                                <span class="text-xs md:text-sm text-gray-500">Trang <?= $page ?> / <?= $totalPages ?> (Tổng <?= $totalUsers ?> người dùng)</span>
                                <div class="flex flex-wrap gap-1">
                                    <?php if ($page > 1): ?>
                                        <a href="admin.php?<?= htmlspecialchars(http_build_query(['tab' => 'users', 'page' => $page - 1, 'search' => $search, 'status' => $userStatus])) ?>" class="px-3 py-1.5 bg-gray-200 text-gray-700 rounded text-sm hover:bg-gray-300">Trước</a>
                                    <?php endif; ?>
                                    <span class="px-3 py-1.5 text-sm font-semibold"><?= $page ?> / <?= $totalPages ?></span>
                                    <?php if ($page < $totalPages): ?>
                                        <a href="admin.php?<?= htmlspecialchars(http_build_query(['tab' => 'users', 'page' => $page + 1, 'search' => $search, 'status' => $userStatus])) ?>" class="px-3 py-1.5 bg-gray-200 text-gray-700 rounded text-sm hover:bg-gray-300">Sau</a>
                                    <?php endif; ?>
                                </div>
                            </div>
                        <?php endif; ?>
                    </div>
                <?php elseif ($tab === 'posts'): ?>
                    <!-- POSTS MODERATION TAB -->
                    <div class="bg-white rounded-xl shadow-sm border border-gray-100 overflow-hidden">
                        <div class="p-4 md:p-6 border-b border-gray-100">
                            <h3 class="text-base md:text-lg font-bold text-gray-800">Kiểm Duyệt Bài Đăng</h3>
                        </div>
                        <div class="overflow-x-auto">
                            <table class="w-full text-left border-collapse min-w-[700px]">
                                <thead>
                                    <tr class="bg-gray-50 text-gray-600 text-xs uppercase font-semibold tracking-wider">
                                        <th class="py-3 px-4 md:px-6">ID</th>
                                        <th class="py-3 px-4 md:px-6">Tác Giả</th>
                                        <th class="py-3 px-4 md:px-6">Nội Dung</th>
                                        <th class="py-3 px-4 md:px-6">Hình Ảnh</th>
                                        <th class="py-3 px-4 md:px-6">Ngày Đăng</th>
                                        <th class="py-3 px-4 md:px-6 text-center">Thao Tác</th>
                                    </tr>
                                </thead>
                                <tbody class="divide-y divide-gray-200 text-sm">
                                    <?php if (empty($posts)): ?>
                                        <tr><td colspan="6" class="py-6 text-center text-gray-400">Không có bài đăng nào.</td></tr>
                                    <?php else: foreach ($posts as $p): ?>
                                    <tr class="hover:bg-gray-50 transition">
                                        <td class="py-4 px-4 md:px-6 text-gray-500">#<?= $p['id'] ?></td>
                                        <td class="py-4 px-4 md:px-6 font-semibold text-gray-800">
                                            <?= htmlspecialchars($p['full_name']) ?>
                                            <div class="text-xs text-gray-400 font-normal"><?= htmlspecialchars($p['email']) ?></div>
                                        </td>
                                        <td class="py-4 px-4 md:px-6 text-gray-700 max-w-xs truncate"><?= htmlspecialchars($p['content'] ?? '') ?></td>
                                        <td class="py-4 px-4 md:px-6">
                                            <?php if (!empty($p['image_url'])): ?>
                                                <a href="<?= htmlspecialchars($p['image_url']) ?>" target="_blank" class="text-blue-500 underline text-xs">Xem ảnh</a>
                                            <?php else: ?>
                                                <span class="text-gray-400 text-xs">Không có</span>
                                            <?php endif; ?>
                                        </td>
                                        <td class="py-4 px-4 md:px-6 text-gray-500 text-xs"><?= $p['created_at'] ?></td>
                                        <td class="py-4 px-4 md:px-6 text-center">
                                            <?php if (adminHasPermission($adminRole, 'reports')): ?>
                                            <div class="flex justify-center items-center gap-2">
                                            <form method="POST">
                                                <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                                <input type="hidden" name="action" value="set_post_status">
                                                <input type="hidden" name="post_id" value="<?= $p['id'] ?>">
                                                <input type="hidden" name="status" value="<?= $p['status'] ? 0 : 1 ?>">
                                                <button type="submit" class="px-3 py-1.5 <?= $p['status'] ? 'bg-red-500' : 'bg-green-600' ?> text-white rounded text-xs font-semibold shadow-sm"><?= $p['status'] ? 'Ẩn Bài' : 'Khôi Phục' ?></button>
                                            </form>
                                            <form method="POST" onsubmit="return confirm('Xóa vĩnh viễn bài đăng #<?= (int)$p['id'] ?> cùng tất cả bình luận và hình ảnh? Thao tác này không thể hoàn tác.');">
                                                <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                                <input type="hidden" name="action" value="delete_post">
                                                <input type="hidden" name="post_id" value="<?= (int)$p['id'] ?>">
                                                <button type="submit" class="px-3 py-1.5 bg-gray-900 text-white rounded text-xs font-semibold shadow-sm hover:bg-black">Xóa</button>
                                            </form>
                                            </div>
                                            <?php else: ?>
                                                <span class="text-xs text-gray-400">Không có quyền</span>
                                            <?php endif; ?>
                                        </td>
                                    </tr>
                                    <?php endforeach; endif; ?>
                                </tbody>
                            </table>
                        </div>

                        <!-- Posts Pagination -->
                        <?php if ($totalPostPages > 1): ?>
                            <div class="p-4 md:p-6 border-t border-gray-100 flex flex-col sm:flex-row justify-between items-center gap-4">
                                <span class="text-xs md:text-sm text-gray-500">Trang <?= $postPage ?> / <?= $totalPostPages ?> (Tổng <?= $totalPosts ?> bài viết)</span>
                                <div class="flex flex-wrap gap-1">
                                    <?php if ($postPage > 1): ?>
                                        <a href="admin.php?tab=posts&post_page=<?= $postPage - 1 ?>" class="px-3 py-1.5 bg-gray-200 text-gray-700 rounded text-sm hover:bg-gray-300">Trước</a>
                                    <?php endif; ?>

                                    <span class="px-3 py-1.5 text-sm font-semibold"><?= $postPage ?> / <?= $totalPostPages ?></span>

                                    <?php if ($postPage < $totalPostPages): ?>
                                        <a href="admin.php?tab=posts&post_page=<?= $postPage + 1 ?>" class="px-3 py-1.5 bg-gray-200 text-gray-700 rounded text-sm hover:bg-gray-300">Sau</a>
                                    <?php endif; ?>
                                </div>
                            </div>
                        <?php endif; ?>
                    </div>
                <?php elseif ($tab === 'reports'): ?>
                    <!-- REPORTS TAB -->
                    <div class="bg-white rounded-xl shadow-sm border border-gray-100 overflow-hidden">
                        <div class="p-4 md:p-6 border-b border-gray-100">
                            <h3 class="text-base md:text-lg font-bold text-gray-800">Quản Lý Tố Cáo (Reports)</h3>
                        </div>
                        <div class="overflow-x-auto">
                            <table class="w-full text-left border-collapse min-w-[800px]">
                                <thead>
                                    <tr class="bg-gray-50 text-gray-600 text-xs uppercase font-semibold tracking-wider">
                                        <th class="py-3 px-4 md:px-6">ID</th>
                                        <th class="py-3 px-4 md:px-6">Người Tố Cáo</th>
                                        <th class="py-3 px-4 md:px-6">Nội Dung Bị Tố Cáo</th>
                                        <th class="py-3 px-4 md:px-6">Lý Do</th>
                                        <th class="py-3 px-4 md:px-6">Mô Tả</th>
                                        <th class="py-3 px-4 md:px-6">Trạng Thái</th>
                                        <th class="py-3 px-4 md:px-6">Thời Gian</th>
                                        <th class="py-3 px-4 md:px-6 text-center">Thao Tác</th>
                                    </tr>
                                </thead>
                                <tbody class="divide-y divide-gray-200 text-sm">
                                    <?php if (empty($reports)): ?>
                                        <tr><td colspan="8" class="py-6 text-center text-gray-400">Không có tố cáo nào.</td></tr>
                                    <?php else: foreach ($reports as $r):
                                        $statusBadge = $r['status'] === 'pending'
                                            ? '<span class="px-2.5 py-1 bg-yellow-100 text-yellow-800 rounded-full text-xs font-semibold">Pending</span>'
                                            : ($r['status'] === 'reviewing'
                                                ? '<span class="px-2.5 py-1 bg-blue-100 text-blue-800 rounded-full text-xs font-semibold">Reviewing</span>'
                                                : ($r['status'] === 'resolved'
                                                    ? '<span class="px-2.5 py-1 bg-green-100 text-green-800 rounded-full text-xs font-semibold">Resolved</span>'
                                                    : '<span class="px-2.5 py-1 bg-gray-100 text-gray-800 rounded-full text-xs font-semibold">Dismissed</span>'));
                                    ?>
                                    <tr class="hover:bg-gray-50 transition">
                                        <td class="py-4 px-4 md:px-6 text-gray-500">#<?= $r['id'] ?></td>
                                        <td class="py-4 px-4 md:px-6 font-semibold text-gray-800">
                                            <?= htmlspecialchars($r['reporter_name'] ?? 'Tài khoản không còn tồn tại') ?>
                                            <div class="text-xs text-gray-400 font-normal"><?= htmlspecialchars($r['reporter_email'] ?? '') ?></div>
                                        </td>
                                        <td class="py-4 px-4 md:px-6 text-gray-700 max-w-xs">
                                            <?php if ($r['target_type'] === 'post' && $r['post_content'] !== null): ?>
                                                <div class="font-semibold text-xs text-gray-500 mb-1">Tác giả: <?= htmlspecialchars($r['author_name'] ?? 'Unknown') ?></div>
                                                <div class="truncate"><?= htmlspecialchars($r['post_content']) ?></div>
                                            <?php elseif ($r['target_type'] === 'user' && $r['reported_user_name']): ?>
                                                <div><?= htmlspecialchars($r['reported_user_name']) ?></div>
                                                <div class="text-xs text-gray-400"><?= htmlspecialchars($r['reported_user_email']) ?></div>
                                            <?php else: ?>
                                                <span class="text-red-500 text-xs font-semibold">Đối tượng không còn tồn tại hoặc loại chưa hỗ trợ: <?= htmlspecialchars($r['target_type']) ?></span>
                                            <?php endif; ?>
                                        </td>
                                        <td class="py-4 px-4 md:px-6 font-semibold text-red-600"><?= htmlspecialchars($r['reason']) ?></td>
                                        <td class="py-4 px-4 md:px-6 text-gray-600 text-xs"><?= htmlspecialchars($r['description'] ?? '-') ?></td>
                                        <td class="py-4 px-4 md:px-6"><?= $statusBadge ?></td>
                                        <td class="py-4 px-4 md:px-6 text-gray-500 text-xs"><?= $r['created_at'] ?></td>
                                        <td class="py-4 px-4 md:px-6 text-center space-x-2 whitespace-nowrap">
                                            <?php if (in_array($r['status'], ['pending', 'reviewing'], true)): ?>
                                                <form method="POST" class="inline-flex items-center gap-1">
                                                    <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                                    <input type="hidden" name="action" value="review_report">
                                                    <input type="hidden" name="report_id" value="<?= $r['id'] ?>">
                                                    <select name="status" class="border rounded px-1 py-1 text-xs">
                                                        <option value="reviewing" <?= $r['status'] === 'reviewing' ? 'selected' : '' ?>>Đang xem</option>
                                                        <option value="resolved">Giải quyết</option>
                                                        <option value="dismissed">Bỏ qua</option>
                                                    </select>
                                                    <input name="review_note" maxlength="500" placeholder="Ghi chú" class="border rounded px-1 py-1 text-xs w-20">
                                                    <button type="submit" class="px-2 py-1 bg-gray-800 text-white rounded text-xs">Lưu</button>
                                                </form>
                                                <?php if (!empty($r['reviewed_by'])): ?>
                                                    <div class="text-xs text-gray-500 mt-1">Đã xem bởi #<?= (int)$r['reviewed_by'] ?>: <?= htmlspecialchars($r['review_note'] ?? '') ?></div>
                                                <?php endif; ?>
                                            <?php endif; ?>
                                            <?php if (!in_array($r['status'], ['pending', 'reviewing'], true)): ?>
                                                <span class="text-xs text-gray-400 italic">Đã xử lý</span>
                                            <?php endif; ?>
                                            <?php if (adminHasPermission($adminRole, 'reports')): ?>
                                                <form method="POST" class="inline" onsubmit="return confirm('Xóa vĩnh viễn tố cáo #<?= (int)$r['id'] ?>? Thông tin sẽ được lưu vào nhật ký kiểm toán.');">
                                                    <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                                    <input type="hidden" name="action" value="delete_report">
                                                    <input type="hidden" name="report_id" value="<?= (int)$r['id'] ?>">
                                                    <button type="submit" class="px-2 py-1 bg-gray-900 text-white rounded text-xs hover:bg-black">Xóa</button>
                                                </form>
                                            <?php endif; ?>
                                        </td>
                                    </tr>
                                    <?php endforeach; endif; ?>
                                </tbody>
                            </table>
                        </div>
                    </div>
                <?php elseif ($tab === 'parties'): ?>
                    <div class="space-y-5">
                        <div class="flex flex-col gap-3 md:flex-row md:items-center md:justify-between">
                            <div>
                                <h2 class="text-xl font-bold text-gray-800">Quản lý phòng Party</h2>
                                <p class="mt-1 text-xs text-gray-500">Danh sách phòng đã tạo trên server, gồm cả phòng đang đóng.</p>
                            </div>
                            <button type="button" onclick="openCreatePartyModal()" class="rounded-lg bg-red-500 px-4 py-2.5 text-sm font-semibold text-white hover:bg-red-600">
                                <i class="fa-solid fa-plus mr-1"></i> Tạo phòng
                            </button>
                        </div>

                        <div class="rounded-lg border border-amber-200 bg-amber-50 p-3 text-xs text-amber-900">
                            Khi admin nghe trực tiếp, thành viên trong phòng sẽ thấy thông báo đang được giám sát âm thanh. Admin chỉ nghe, không thể bật mic và không có chức năng ghi âm.
                        </div>

                        <form method="GET" class="flex gap-2 rounded-xl bg-white p-4 shadow-sm">
                            <input type="hidden" name="tab" value="parties">
                            <input type="search" name="party_search" value="<?= htmlspecialchars($partySearch) ?>" placeholder="Tìm tên phòng hoặc chủ phòng" class="min-w-0 flex-1 rounded-lg border px-3 py-2 text-sm">
                            <button type="submit" class="rounded-lg bg-gray-800 px-4 py-2 text-sm font-semibold text-white">Tìm</button>
                        </form>

                        <div class="overflow-x-auto rounded-xl bg-white shadow-sm">
                            <table class="w-full min-w-[1000px] text-left text-sm">
                                <thead class="bg-gray-50 text-xs uppercase text-gray-500">
                                    <tr>
                                        <th class="px-4 py-3">Phòng</th>
                                        <th class="px-4 py-3">Chủ phòng</th>
                                        <th class="px-4 py-3">Chủ đề</th>
                                        <th class="px-4 py-3">Trạng thái</th>
                                        <th class="px-4 py-3">Người tham gia</th>
                                        <th class="px-4 py-3">Ngày tạo</th>
                                        <th class="px-4 py-3 text-right">Thao tác</th>
                                    </tr>
                                </thead>
                                <tbody class="divide-y divide-gray-100">
                                    <?php if (!$partyRows): ?>
                                        <tr><td colspan="7" class="px-4 py-8 text-center text-gray-500">Chưa có phòng Party phù hợp.</td></tr>
                                    <?php else: foreach ($partyRows as $partyRow): ?>
                                        <tr class="hover:bg-gray-50">
                                            <td class="px-4 py-3">
                                                <div class="font-semibold text-gray-800"><?= htmlspecialchars($partyRow['title']) ?></div>
                                                <div class="text-xs text-gray-400">#<?= (int)$partyRow['id'] ?> · <?= (int)$partyRow['is_private'] === 1 ? 'Riêng tư' : 'Công khai' ?></div>
                                            </td>
                                            <td class="px-4 py-3 text-gray-700"><?= htmlspecialchars($partyRow['host_name'] ?? 'Tài khoản không còn tồn tại') ?></td>
                                            <td class="px-4 py-3 text-gray-600"><?= htmlspecialchars($partyRow['theme'] ?? 'General') ?></td>
                                            <td class="px-4 py-3">
                                                <?php if ((int)$partyRow['is_live'] === 1): ?>
                                                    <span class="rounded-full bg-green-100 px-2.5 py-1 text-xs font-semibold text-green-700">Đang mở</span>
                                                <?php else: ?>
                                                    <span class="rounded-full bg-gray-100 px-2.5 py-1 text-xs font-semibold text-gray-600">Đã đóng</span>
                                                <?php endif; ?>
                                            </td>
                                            <td class="px-4 py-3 text-gray-600"><?= (int)$partyRow['active_participants'] ?></td>
                                            <td class="px-4 py-3 text-xs text-gray-500"><?= htmlspecialchars((string)$partyRow['created_at']) ?></td>
                                            <td class="px-4 py-3 text-right">
                                                <div class="inline-flex flex-wrap justify-end gap-1">
                                                    <?php if ((int)$partyRow['is_live'] === 1 && adminHasPermission($adminRole, 'party_monitoring')): ?>
                                                        <button type="button" class="rounded bg-purple-600 px-2.5 py-1.5 text-xs font-semibold text-white hover:bg-purple-700" onclick="startPartyMonitor(<?= (int)$partyRow['id'] ?>, <?= htmlspecialchars(json_encode($partyRow['title'], JSON_HEX_APOS | JSON_HEX_QUOT | JSON_HEX_TAG | JSON_HEX_AMP)) ?>)">
                                                            <i class="fa-solid fa-headphones mr-1"></i> Nghe
                                                        </button>
                                                    <?php endif; ?>
                                                    <button type="button" class="rounded bg-blue-600 px-2.5 py-1.5 text-xs font-semibold text-white hover:bg-blue-700"
                                                        data-id="<?= (int)$partyRow['id'] ?>"
                                                        data-title="<?= htmlspecialchars($partyRow['title'], ENT_QUOTES) ?>"
                                                        data-theme="<?= htmlspecialchars($partyRow['theme'] ?? 'General', ENT_QUOTES) ?>"
                                                        data-private="<?= (int)$partyRow['is_private'] ?>"
                                                        data-live="<?= (int)$partyRow['is_live'] ?>"
                                                        onclick="openEditPartyModal(this)">Sửa</button>
                                                    <form method="POST" class="inline" onsubmit="return confirm('<?= (int)$partyRow['is_live'] === 1 ? 'Đóng' : 'Mở' ?> phòng Party này?');">
                                                        <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                                        <input type="hidden" name="tab" value="parties">
                                                        <input type="hidden" name="action" value="set_party_status">
                                                        <input type="hidden" name="party_id" value="<?= (int)$partyRow['id'] ?>">
                                                        <input type="hidden" name="is_live" value="<?= (int)$partyRow['is_live'] === 1 ? 0 : 1 ?>">
                                                        <button type="submit" class="rounded bg-gray-700 px-2.5 py-1.5 text-xs font-semibold text-white hover:bg-gray-800"><?= (int)$partyRow['is_live'] === 1 ? 'Đóng' : 'Mở' ?></button>
                                                    </form>
                                                    <form method="POST" class="inline" onsubmit="return confirm('Xóa vĩnh viễn phòng Party và dữ liệu liên quan? Thao tác này không thể hoàn tác.');">
                                                        <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                                        <input type="hidden" name="tab" value="parties">
                                                        <input type="hidden" name="action" value="delete_party">
                                                        <input type="hidden" name="party_id" value="<?= (int)$partyRow['id'] ?>">
                                                        <button type="submit" class="rounded bg-red-600 px-2.5 py-1.5 text-xs font-semibold text-white hover:bg-red-700">Xóa</button>
                                                    </form>
                                                </div>
                                            </td>
                                        </tr>
                                    <?php endforeach; endif; ?>
                                </tbody>
                            </table>
                        </div>

                        <?php if ($totalPartyPages > 1): ?>
                            <div class="flex items-center justify-between text-sm text-gray-600">
                                <span>Trang <?= $partyPage ?> / <?= $totalPartyPages ?></span>
                                <div class="flex gap-2">
                                    <?php if ($partyPage > 1): ?>
                                        <a class="rounded bg-white px-3 py-1.5 shadow-sm" href="admin.php?<?= htmlspecialchars(http_build_query(['tab' => 'parties', 'party_search' => $partySearch, 'party_page' => $partyPage - 1])) ?>">Trước</a>
                                    <?php endif; ?>
                                    <?php if ($partyPage < $totalPartyPages): ?>
                                        <a class="rounded bg-white px-3 py-1.5 shadow-sm" href="admin.php?<?= htmlspecialchars(http_build_query(['tab' => 'parties', 'party_search' => $partySearch, 'party_page' => $partyPage + 1])) ?>">Sau</a>
                                    <?php endif; ?>
                                </div>
                            </div>
                        <?php endif; ?>
                    </div>

                    <div id="createPartyModal" class="fixed inset-0 z-50 hidden items-center justify-center bg-black bg-opacity-50 p-4">
                        <form method="POST" class="w-full max-w-lg space-y-4 rounded-xl bg-white p-6 shadow-xl">
                            <div class="flex items-center justify-between">
                                <h3 class="text-lg font-bold text-gray-800">Tạo phòng Party</h3>
                                <button type="button" onclick="closePartyModal('createPartyModal')" class="text-gray-500 hover:text-gray-800"><i class="fa-solid fa-xmark"></i></button>
                            </div>
                            <p class="text-xs text-gray-500">Phòng được tạo dưới tài khoản quản trị đang đăng nhập.</p>
                            <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                            <input type="hidden" name="tab" value="parties">
                            <input type="hidden" name="action" value="create_party">
                            <label class="block text-sm font-medium text-gray-700">Tên phòng
                                <input name="title" maxlength="255" required class="mt-1 w-full rounded-lg border px-3 py-2">
                            </label>
                            <label class="block text-sm font-medium text-gray-700">Chủ đề
                                <input name="theme" maxlength="100" value="General" required class="mt-1 w-full rounded-lg border px-3 py-2">
                            </label>
                            <label class="block text-sm font-medium text-gray-700">Quyền truy cập
                                <select name="is_private" onchange="togglePartyPassword(this, 'createPartyPassword')" class="mt-1 w-full rounded-lg border px-3 py-2">
                                    <option value="0">Công khai</option>
                                    <option value="1">Riêng tư</option>
                                </select>
                            </label>
                            <label class="block text-sm font-medium text-gray-700">Mật khẩu phòng
                                <input id="createPartyPassword" name="password" maxlength="72" disabled class="mt-1 w-full rounded-lg border px-3 py-2" placeholder="Bắt buộc với phòng riêng tư">
                            </label>
                            <div class="flex justify-end gap-2">
                                <button type="button" onclick="closePartyModal('createPartyModal')" class="rounded-lg border px-4 py-2">Hủy</button>
                                <button type="submit" class="rounded-lg bg-red-500 px-4 py-2 font-semibold text-white">Tạo phòng</button>
                            </div>
                        </form>
                    </div>

                    <div id="editPartyModal" class="fixed inset-0 z-50 hidden items-center justify-center bg-black bg-opacity-50 p-4">
                        <form method="POST" class="w-full max-w-lg space-y-4 rounded-xl bg-white p-6 shadow-xl">
                            <div class="flex items-center justify-between">
                                <h3 class="text-lg font-bold text-gray-800">Chỉnh sửa phòng Party</h3>
                                <button type="button" onclick="closePartyModal('editPartyModal')" class="text-gray-500 hover:text-gray-800"><i class="fa-solid fa-xmark"></i></button>
                            </div>
                            <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                            <input type="hidden" name="tab" value="parties">
                            <input type="hidden" name="action" value="save_party">
                            <input type="hidden" name="party_id" id="edit_party_id">
                            <label class="block text-sm font-medium text-gray-700">Tên phòng
                                <input name="title" id="edit_party_title" maxlength="255" required class="mt-1 w-full rounded-lg border px-3 py-2">
                            </label>
                            <label class="block text-sm font-medium text-gray-700">Chủ đề
                                <input name="theme" id="edit_party_theme" maxlength="100" required class="mt-1 w-full rounded-lg border px-3 py-2">
                            </label>
                            <label class="block text-sm font-medium text-gray-700">Quyền truy cập
                                <select name="is_private" id="edit_party_private" onchange="togglePartyPassword(this, 'editPartyPassword')" class="mt-1 w-full rounded-lg border px-3 py-2">
                                    <option value="0">Công khai</option>
                                    <option value="1">Riêng tư</option>
                                </select>
                            </label>
                            <label class="block text-sm font-medium text-gray-700">Mật khẩu mới (để trống để giữ nguyên)
                                <input id="editPartyPassword" name="password" maxlength="72" disabled class="mt-1 w-full rounded-lg border px-3 py-2">
                            </label>
                            <label class="block text-sm font-medium text-gray-700">Trạng thái
                                <select name="is_live" id="edit_party_live" class="mt-1 w-full rounded-lg border px-3 py-2">
                                    <option value="1">Đang mở</option>
                                    <option value="0">Đã đóng</option>
                                </select>
                            </label>
                            <div class="flex justify-end gap-2">
                                <button type="button" onclick="closePartyModal('editPartyModal')" class="rounded-lg border px-4 py-2">Hủy</button>
                                <button type="submit" class="rounded-lg bg-blue-600 px-4 py-2 font-semibold text-white">Lưu thay đổi</button>
                            </div>
                        </form>
                    </div>

                    <div id="partyMonitorModal" class="fixed inset-0 z-50 hidden items-center justify-center bg-black bg-opacity-60 p-4">
                        <div class="w-full max-w-lg space-y-4 rounded-xl bg-white p-6 shadow-xl">
                            <div class="flex items-center justify-between">
                                <h3 class="text-lg font-bold text-gray-800">Nghe phòng Party</h3>
                                <button type="button" onclick="stopPartyMonitor()" class="text-gray-500 hover:text-gray-800"><i class="fa-solid fa-xmark"></i></button>
                            </div>
                            <p id="partyMonitorStatus" class="text-sm text-gray-600">Đang kết nối...</p>
                            <div id="partyMonitorAudio" class="space-y-2"></div>
                            <button id="partyMonitorStop" type="button" onclick="stopPartyMonitor()" class="w-full rounded-lg bg-red-600 px-4 py-2 font-semibold text-white">Dừng nghe</button>
                        </div>
                    </div>
                    <script>
                        function openCreatePartyModal() {
                            const form = document.querySelector('#createPartyModal form');
                            form.reset();
                            togglePartyPassword(form.querySelector('[name="is_private"]'), 'createPartyPassword');
                            document.getElementById('createPartyModal').classList.remove('hidden');
                            document.getElementById('createPartyModal').classList.add('flex');
                        }
                        function openEditPartyModal(button) {
                            document.getElementById('edit_party_id').value = button.dataset.id;
                            document.getElementById('edit_party_title').value = button.dataset.title;
                            document.getElementById('edit_party_theme').value = button.dataset.theme;
                            document.getElementById('edit_party_private').value = button.dataset.private;
                            document.getElementById('edit_party_live').value = button.dataset.live;
                            const password = document.getElementById('editPartyPassword');
                            password.value = '';
                            password.disabled = button.dataset.private !== '1';
                            document.getElementById('editPartyModal').classList.remove('hidden');
                            document.getElementById('editPartyModal').classList.add('flex');
                        }
                        function closePartyModal(id) {
                            const modal = document.getElementById(id);
                            modal.classList.add('hidden');
                            modal.classList.remove('flex');
                        }
                        function togglePartyPassword(select, inputId) {
                            const input = document.getElementById(inputId);
                            input.disabled = select.value !== '1';
                            if (input.disabled) input.value = '';
                        }
                    </script>
                    <script type="module">
                        const csrfToken = <?= json_encode($csrfToken) ?>;
                        const endpoint = 'admin-party-monitor.php';
                        const monitorModal = document.getElementById('partyMonitorModal');
                        const monitorStatus = document.getElementById('partyMonitorStatus');
                        const audioContainer = document.getElementById('partyMonitorAudio');
                        let monitorRoom = null;
                        let monitorId = null;
                        let monitorPartyId = null;
                        let heartbeatTimer = null;

                        async function requestMonitor(action, keepalive = false) {
                            const response = await fetch(endpoint, {
                                method: 'POST',
                                credentials: 'same-origin',
                                headers: { 'Content-Type': 'application/json' },
                                body: JSON.stringify({
                                    csrf_token: csrfToken,
                                    action,
                                    party_id: monitorPartyId,
                                    monitor_id: monitorId
                                }),
                                keepalive
                            });
                            const result = await response.json();
                            if (!response.ok || result.success !== true) {
                                throw new Error(result.message || 'Không thể cập nhật phiên nghe.');
                            }
                            return result.data || {};
                        }

                        window.startPartyMonitor = async (partyId, title) => {
                            if (monitorRoom) await window.stopPartyMonitor();
                            monitorPartyId = partyId;
                            monitorModal.classList.remove('hidden');
                            monitorModal.classList.add('flex');
                            monitorStatus.textContent = `Đang kết nối tới "${title}"...`;
                            audioContainer.replaceChildren();
                            try {
                                monitorStatus.textContent = 'Đang tải bộ kết nối âm thanh...';
                                const { Room, RoomEvent, Track } = await import('https://cdn.jsdelivr.net/npm/livekit-client@2.24.1/dist/livekit-client.esm.mjs');
                                monitorStatus.textContent = `Đang kết nối tới "${title}"...`;
                                const result = await requestMonitor('start');
                                monitorId = result.monitor_id;
                                const room = new Room();
                                monitorRoom = room;
                                const subscribeToAudioOnly = (participant) => {
                                    for (const publication of participant.trackPublications.values()) {
                                        publication.setSubscribed(publication.kind === Track.Kind.Audio);
                                    }
                                };
                                room.on(RoomEvent.ParticipantConnected, subscribeToAudioOnly);
                                room.on(RoomEvent.TrackPublished, (publication) => {
                                    publication.setSubscribed(publication.kind === Track.Kind.Audio);
                                });
                                room.on(RoomEvent.TrackSubscribed, (track) => {
                                    if (track.kind !== Track.Kind.Audio) return;
                                    const audio = track.attach();
                                    audio.autoplay = true;
                                    audio.controls = true;
                                    audio.volume = 1;
                                    audioContainer.appendChild(audio);
                                    monitorStatus.textContent = 'Đã nhận âm thanh từ phòng.';
                                    audio.play().catch(() => {
                                        monitorStatus.textContent = 'Đã kết nối. Bấm nút phát trên trình phát âm thanh để nghe.';
                                    });
                                });
                                room.on(RoomEvent.Disconnected, () => {
                                    monitorStatus.textContent = 'Mất kết nối tới phòng âm thanh.';
                                    if (monitorRoom === room) {
                                        monitorRoom = null;
                                        window.stopPartyMonitor();
                                    }
                                });
                                await new Promise((resolve) => window.setTimeout(resolve, 2200));
                                await room.connect(result.livekit_url, result.livekit_token, { autoSubscribe: false });
                                for (const participant of room.remoteParticipants.values()) {
                                    subscribeToAudioOnly(participant);
                                }
                                monitorStatus.textContent = `Đã kết nối tới "${title}". Thành viên đã được thông báo; không ghi âm.`;
                                heartbeatTimer = window.setInterval(() => {
                                    requestMonitor('heartbeat').catch((error) => {
                                        monitorStatus.textContent = error.message || 'Phiên admin đã hết hạn.';
                                        window.stopPartyMonitor();
                                    });
                                }, 10000);
                            } catch (error) {
                                monitorStatus.textContent = error.message || 'Không thể kết nối âm thanh.';
                                if (monitorId) {
                                    try { await requestMonitor('stop'); } catch (stopError) { console.error(stopError); }
                                }
                                if (monitorRoom) await monitorRoom.disconnect();
                                monitorRoom = null;
                                monitorId = null;
                                monitorPartyId = null;
                            }
                        };

                        window.stopPartyMonitor = async () => {
                            if (heartbeatTimer !== null) window.clearInterval(heartbeatTimer);
                            heartbeatTimer = null;
                            const activeRoom = monitorRoom;
                            monitorRoom = null;
                            if (activeRoom) {
                                await activeRoom.disconnect();
                            }
                            if (monitorId && monitorPartyId) {
                                try { await requestMonitor('stop'); } catch (error) { console.error(error); }
                            }
                            monitorId = null;
                            monitorPartyId = null;
                            audioContainer.replaceChildren();
                            monitorModal.classList.add('hidden');
                            monitorModal.classList.remove('flex');
                        };

                        window.addEventListener('pagehide', () => {
                            if (!monitorId || !monitorPartyId) return;
                            fetch(endpoint, {
                                method: 'POST',
                                credentials: 'same-origin',
                                headers: { 'Content-Type': 'application/json' },
                                body: JSON.stringify({
                                    csrf_token: csrfToken,
                                    action: 'stop',
                                    party_id: monitorPartyId,
                                    monitor_id: monitorId
                                }),
                                keepalive: true
                            });
                        });
                    </script>
                <?php elseif ($tab === 'wallet'): ?>
                    <!-- WALLET & TRANSACTIONS TAB -->
                    <?php
                    $walletSection = match ($_SERVER['REQUEST_METHOD'] === 'POST' ? ($_POST['action'] ?? '') : '') {
                        'save_configured_crypto_method' => 'methods',
                        'delete_transaction' => 'history',
                        'save_polygon_payment_settings', 'save_solana_payment_settings' => 'main',
                        default => adminQueryString('wallet_section', $configuredCryptoEdit ? 'methods' : 'main'),
                    };
                    if (!in_array($walletSection, ['main', 'methods', 'history'], true)) $walletSection = 'main';
                    ?>
                    <div class="space-y-8">
                        <nav class="flex flex-wrap gap-2 rounded-2xl border border-gray-200 bg-white p-2 shadow-sm" aria-label="Các mục tài chính">
                            <?php foreach ([
                                'main' => ['Main', 'fa-house'],
                                'methods' => ['Thêm phương thức thanh toán', 'fa-circle-plus'],
                                'history' => ['Lịch sử người dùng đã thanh toán', 'fa-clock-rotate-left'],
                            ] as $sectionKey => [$sectionLabel, $sectionIcon]): ?>
                                <a href="<?= htmlspecialchars('admin.php?' . http_build_query(['tab' => 'wallet', 'wallet_section' => $sectionKey])) ?>" class="inline-flex flex-1 items-center justify-center gap-2 rounded-xl px-4 py-3 text-sm font-semibold transition <?= $walletSection === $sectionKey ? 'bg-purple-600 text-white shadow-sm' : 'text-gray-600 hover:bg-gray-100 hover:text-gray-900' ?>">
                                    <i class="fa-solid <?= $sectionIcon ?>"></i><span><?= htmlspecialchars($sectionLabel) ?></span>
                                </a>
                            <?php endforeach; ?>
                        </nav>
                        <?php if ($walletSection === 'main'): ?>
                        <!-- Stats Grid -->
                        <div class="grid grid-cols-1 sm:grid-cols-3 gap-4 md:gap-6">
                            <div class="bg-white p-5 md:p-6 rounded-xl shadow-sm border border-gray-100 flex items-center justify-between">
                                <div>
                                    <p class="text-xs font-semibold text-gray-400 uppercase tracking-wider">Tổng Doanh Thu</p>
                                    <h3 class="text-xl md:text-2xl font-bold text-green-600 mt-1">$<?= number_format($stats['total_revenue'], 2) ?></h3>
                                </div>
                                <div class="p-3 bg-green-50 text-green-500 rounded-xl text-lg md:text-xl"><i class="fa-solid fa-dollar-sign"></i></div>
                            </div>
                            <div class="bg-white p-5 md:p-6 rounded-xl shadow-sm border border-gray-100 flex items-center justify-between">
                                <div>
                                    <p class="text-xs font-semibold text-gray-400 uppercase tracking-wider">Tổng Số Xu Đã Bán</p>
                                    <h3 class="text-xl md:text-2xl font-bold text-amber-500 mt-1"><?= number_format($stats['total_coins_sold']) ?> Coins</h3>
                                </div>
                                <div class="p-3 bg-amber-50 text-amber-500 rounded-xl text-lg md:text-xl"><i class="fa-solid fa-coins"></i></div>
                            </div>
                            <div class="bg-white p-5 md:p-6 rounded-xl shadow-sm border border-gray-100 flex items-center justify-between">
                                <div>
                                    <p class="text-xs font-semibold text-gray-400 uppercase tracking-wider">Giao Dịch Thành Công</p>
                                    <h3 class="text-xl md:text-2xl font-bold text-blue-600 mt-1"><?= number_format($stats['total_transactions']) ?></h3>
                                </div>
                                <div class="p-3 bg-blue-50 text-blue-500 rounded-xl text-lg md:text-xl"><i class="fa-solid fa-receipt"></i></div>
                            </div>
                        </div>
                        <?php endif; ?>

                        <?php if ($walletSection === 'methods'): ?>
                        <section class="bg-white rounded-2xl shadow-sm border border-gray-200 p-4 md:p-6 xl:p-7">
                            <div class="mb-5 flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between">
                                <div class="flex items-center gap-3">
                                    <span class="flex h-10 w-10 items-center justify-center rounded-xl bg-purple-50 text-purple-600"><i class="fa-solid fa-sliders"></i></span>
                                    <div><h3 class="text-base md:text-lg font-bold text-gray-900">Phương thức crypto tùy chỉnh</h3><p class="mt-1 text-xs text-gray-500">Tạo và quản lý mạng thanh toán crypto của bạn</p></div>
                                </div>
                                <?php if ($configuredCryptoEdit): ?>
                                    <span class="inline-flex w-fit items-center gap-2 rounded-full bg-blue-50 px-3 py-1.5 text-xs font-semibold text-blue-700"><i class="fa-solid fa-pen-to-square"></i> Đang chỉnh sửa</span>
                                <?php else: ?>
                                    <span class="inline-flex w-fit items-center gap-2 rounded-full bg-gray-100 px-3 py-1.5 text-xs font-semibold text-gray-600"><i class="fa-solid fa-circle-plus"></i> Thêm phương thức</span>
                                <?php endif; ?>
                            </div>
                            <div class="mb-5 rounded-xl border border-blue-100 bg-blue-50/70 px-4 py-3 text-xs leading-5 text-blue-900">
                                Thêm EVM native/token hoặc Solana native/SPL. Khi bật, hệ thống sẽ kiểm tra RPC, chain/cluster và thông tin token. Đơn đã tạo giữ nguyên cấu hình tại thời điểm tạo.
                            </div>
                            <form method="POST" id="configuredCryptoMethodForm" class="space-y-4" onsubmit="return confirm('Bật phương thức sẽ nhận tiền trên mạng đã chọn. Hãy xác nhận đây là mạng, token và địa chỉ ví chính xác. Tiếp tục?')">
                                <input type="hidden" name="tab" value="wallet">
                                <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                <input type="hidden" name="action" value="save_configured_crypto_method">

                                <div class="grid grid-cols-1 gap-3 2xl:grid-cols-2">
                                <details open class="group overflow-hidden rounded-xl border border-gray-200 bg-white shadow-sm transition hover:border-purple-200 hover:shadow-md">
                                    <summary class="flex cursor-pointer list-none items-center gap-3 bg-gray-50/80 px-4 py-3.5 transition hover:bg-purple-50/60" style="list-style:none">
                                        <span class="flex h-8 w-8 items-center justify-center rounded-lg bg-purple-100 text-sm font-bold text-purple-700">01</span>
                                        <span class="flex-1">
                                            <span class="block text-sm font-semibold text-gray-800">Thông tin phương thức</span>
                                            <span class="block text-xs text-gray-500">Định danh, tên hiển thị và trạng thái</span>
                                        </span>
                                        <i class="fa-solid fa-chevron-down text-xs text-gray-400 transition group-open:rotate-180"></i>
                                    </summary>
                                    <div class="grid grid-cols-1 gap-4 border-t border-gray-100 p-4 sm:grid-cols-2 xl:grid-cols-3">
                                        <label class="block text-xs font-medium text-gray-600">Method ID (cfg_...)
                                            <input name="id" required maxlength="64" pattern="cfg_[a-z0-9][a-z0-9_-]{1,59}" value="<?= htmlspecialchars((string)($configuredCryptoForm['id'] ?? '')) ?>" <?= $configuredCryptoEdit ? 'readonly' : '' ?> class="mt-1 block w-full rounded-lg border border-gray-300 px-3 py-2.5 text-sm focus:border-purple-500 focus:outline-none focus:ring-2 focus:ring-purple-100" placeholder="cfg_eth_usdc">
                                        </label>
                                        <label class="block text-xs font-medium text-gray-600">Tên hiển thị
                                            <input name="label" required maxlength="100" value="<?= htmlspecialchars((string)($configuredCryptoForm['label'] ?? '')) ?>" class="mt-1 block w-full rounded-lg border border-gray-300 px-3 py-2.5 text-sm focus:border-purple-500 focus:outline-none focus:ring-2 focus:ring-purple-100" placeholder="USDC - Ethereum">
                                        </label>
                                        <label class="block text-xs font-medium text-gray-600">Ticker tài sản
                                            <input name="asset" required maxlength="20" pattern="[A-Za-z0-9]{2,20}" value="<?= htmlspecialchars((string)($configuredCryptoForm['asset'] ?? '')) ?>" class="mt-1 block w-full rounded-lg border border-gray-300 px-3 py-2.5 text-sm focus:border-purple-500 focus:outline-none focus:ring-2 focus:ring-purple-100" placeholder="USDC">
                                        </label>
                                        <label class="block text-xs font-medium text-gray-600">Loại tài sản
                                            <select name="asset_type" class="mt-1 block w-full rounded-lg border border-gray-300 bg-white px-3 py-2.5 text-sm focus:border-purple-500 focus:outline-none focus:ring-2 focus:ring-purple-100">
                                                <?php foreach (['evm_native' => 'EVM native', 'evm_token' => 'EVM token', 'solana_native' => 'Solana native', 'solana_spl' => 'Solana SPL'] as $type => $typeLabel): ?>
                                                    <option value="<?= $type ?>" <?= ($configuredCryptoForm['asset_type'] ?? '') === $type ? 'selected' : '' ?>><?= $typeLabel ?></option>
                                                <?php endforeach; ?>
                                            </select>
                                        </label>
                                        <label class="block text-xs font-medium text-gray-600">Trạng thái
                                            <select name="enabled" class="mt-1 block w-full rounded-lg border border-gray-300 bg-white px-3 py-2.5 text-sm focus:border-purple-500 focus:outline-none focus:ring-2 focus:ring-purple-100">
                                                <option value="0" <?= (string)($configuredCryptoForm['enabled'] ?? '') === '0' ? 'selected' : '' ?>>Tắt</option>
                                                <option value="1" <?= (string)($configuredCryptoForm['enabled'] ?? '') === '1' ? 'selected' : '' ?>>Bật sau khi kiểm tra kết nối</option>
                                            </select>
                                        </label>
                                    </div>
                                </details>

                                <details class="group overflow-hidden rounded-xl border border-gray-200 bg-white shadow-sm transition hover:border-blue-200 hover:shadow-md">
                                    <summary class="flex cursor-pointer list-none items-center gap-3 bg-gray-50/80 px-4 py-3.5 transition hover:bg-blue-50/60" style="list-style:none">
                                        <span class="flex h-8 w-8 items-center justify-center rounded-lg bg-blue-100 text-sm font-bold text-blue-700">02</span>
                                        <span class="flex-1">
                                            <span class="block text-sm font-semibold text-gray-800">Mạng & kết nối RPC</span>
                                            <span class="block text-xs text-gray-500">Network key, chain/cluster và RPC HTTPS</span>
                                        </span>
                                        <i class="fa-solid fa-chevron-down text-xs text-gray-400 transition group-open:rotate-180"></i>
                                    </summary>
                                    <div class="grid grid-cols-1 gap-4 border-t border-gray-100 p-4 sm:grid-cols-2 xl:grid-cols-3">
                                        <label class="block text-xs font-medium text-gray-600">Network key
                                            <input name="network_key" required maxlength="48" pattern="[a-z0-9][a-z0-9_-]{1,47}" value="<?= htmlspecialchars((string)($configuredCryptoForm['network_key'] ?? '')) ?>" class="mt-1 block w-full rounded-lg border border-gray-300 px-3 py-2.5 text-sm focus:border-purple-500 focus:outline-none focus:ring-2 focus:ring-purple-100" placeholder="ethereum-mainnet">
                                        </label>
                                        <label class="block text-xs font-medium text-gray-600">Tên mạng
                                            <input name="network_name" required maxlength="80" value="<?= htmlspecialchars((string)($configuredCryptoForm['network_name'] ?? '')) ?>" class="mt-1 block w-full rounded-lg border border-gray-300 px-3 py-2.5 text-sm focus:border-purple-500 focus:outline-none focus:ring-2 focus:ring-purple-100" placeholder="Ethereum Mainnet">
                                        </label>
                                        <label class="block text-xs font-medium text-gray-600">Mạng
                                            <select name="is_testnet" class="mt-1 block w-full rounded-lg border border-gray-300 bg-white px-3 py-2.5 text-sm focus:border-purple-500 focus:outline-none focus:ring-2 focus:ring-purple-100">
                                                <option value="1" <?= (string)($configuredCryptoForm['is_testnet'] ?? '') === '1' ? 'selected' : '' ?>>Testnet</option>
                                                <option value="0" <?= (string)($configuredCryptoForm['is_testnet'] ?? '') === '0' ? 'selected' : '' ?>>Mainnet</option>
                                            </select>
                                        </label>
                                        <label class="block text-xs font-medium text-gray-600">EVM chain ID <span class="font-normal text-gray-400">(để trống với Solana)</span>
                                            <input type="number" min="1" name="chain_id" value="<?= htmlspecialchars((string)($configuredCryptoForm['chain_id'] ?? '')) ?>" class="mt-1 block w-full rounded-lg border border-gray-300 px-3 py-2.5 text-sm focus:border-purple-500 focus:outline-none focus:ring-2 focus:ring-purple-100">
                                        </label>
                                        <label class="block text-xs font-medium text-gray-600 sm:col-span-2">Solana genesis hash <span class="font-normal text-gray-400">(để trống với EVM)</span>
                                            <input name="genesis_hash" maxlength="64" value="<?= htmlspecialchars((string)($configuredCryptoForm['genesis_hash'] ?? '')) ?>" class="mt-1 block w-full rounded-lg border border-gray-300 px-3 py-2.5 text-sm focus:border-purple-500 focus:outline-none focus:ring-2 focus:ring-purple-100">
                                        </label>
                                        <label class="block text-xs font-medium text-gray-600 sm:col-span-2 xl:col-span-3">RPC URL HTTPS <span class="font-normal text-gray-400">(không dùng URL chứa API key/bí mật)</span>
                                            <input type="url" name="rpc_url" required maxlength="2048" value="<?= htmlspecialchars((string)($configuredCryptoForm['rpc_url'] ?? '')) ?>" class="mt-1 block w-full rounded-lg border border-gray-300 px-3 py-2.5 text-sm focus:border-purple-500 focus:outline-none focus:ring-2 focus:ring-purple-100" placeholder="https://...">
                                        </label>
                                    </div>
                                </details>

                                <details class="group overflow-hidden rounded-xl border border-gray-200 bg-white shadow-sm transition hover:border-green-200 hover:shadow-md">
                                    <summary class="flex cursor-pointer list-none items-center gap-3 bg-gray-50/80 px-4 py-3.5 transition hover:bg-green-50/60" style="list-style:none">
                                        <span class="flex h-8 w-8 items-center justify-center rounded-lg bg-green-100 text-sm font-bold text-green-700">03</span>
                                        <span class="flex-1">
                                            <span class="block text-sm font-semibold text-gray-800">Tài sản & ví nhận</span>
                                            <span class="block text-xs text-gray-500">Địa chỉ nhận, token contract/mint và decimals</span>
                                        </span>
                                        <i class="fa-solid fa-chevron-down text-xs text-gray-400 transition group-open:rotate-180"></i>
                                    </summary>
                                    <div class="grid grid-cols-1 gap-4 border-t border-gray-100 p-4 sm:grid-cols-2">
                                        <label class="block text-xs font-medium text-gray-600 sm:col-span-2">Địa chỉ ví nhận
                                            <input name="recipient_address" required maxlength="128" value="<?= htmlspecialchars((string)($configuredCryptoForm['recipient_address'] ?? '')) ?>" class="mt-1 block w-full rounded-lg border border-gray-300 px-3 py-2.5 text-sm focus:border-purple-500 focus:outline-none focus:ring-2 focus:ring-purple-100">
                                        </label>
                                        <label class="block text-xs font-medium text-gray-600">Token contract / SPL mint <span class="font-normal text-gray-400">(để trống với native)</span>
                                            <input name="token_address" maxlength="128" value="<?= htmlspecialchars((string)($configuredCryptoForm['token_address'] ?? '')) ?>" class="mt-1 block w-full rounded-lg border border-gray-300 px-3 py-2.5 text-sm focus:border-purple-500 focus:outline-none focus:ring-2 focus:ring-purple-100">
                                        </label>
                                        <label class="block text-xs font-medium text-gray-600">Decimals
                                            <input type="number" min="0" max="18" name="decimals" required value="<?= htmlspecialchars((string)($configuredCryptoForm['decimals'] ?? '18')) ?>" class="mt-1 block w-full rounded-lg border border-gray-300 px-3 py-2.5 text-sm focus:border-purple-500 focus:outline-none focus:ring-2 focus:ring-purple-100">
                                        </label>
                                    </div>
                                </details>

                                <details class="group overflow-hidden rounded-xl border border-gray-200 bg-white shadow-sm transition hover:border-amber-200 hover:shadow-md">
                                    <summary class="flex cursor-pointer list-none items-center gap-3 bg-gray-50/80 px-4 py-3.5 transition hover:bg-amber-50/60" style="list-style:none">
                                        <span class="flex h-8 w-8 items-center justify-center rounded-lg bg-amber-100 text-sm font-bold text-amber-700">04</span>
                                        <span class="flex-1">
                                            <span class="block text-sm font-semibold text-gray-800">Định giá & xác nhận giao dịch</span>
                                            <span class="block text-xs text-gray-500">Giá coin, số xác nhận và thời hạn đơn</span>
                                        </span>
                                        <i class="fa-solid fa-chevron-down text-xs text-gray-400 transition group-open:rotate-180"></i>
                                    </summary>
                                    <div class="grid grid-cols-1 gap-4 border-t border-gray-100 p-4 sm:grid-cols-2 xl:grid-cols-3">
                                        <label class="block text-xs font-medium text-gray-600">Định giá
                                            <select name="pricing_mode" class="mt-1 block w-full rounded-lg border border-gray-300 bg-white px-3 py-2.5 text-sm focus:border-purple-500 focus:outline-none focus:ring-2 focus:ring-purple-100">
                                                <option value="manual" <?= ($configuredCryptoForm['pricing_mode'] ?? '') === 'manual' ? 'selected' : '' ?>>Giá USD do admin đặt</option>
                                                <option value="market" <?= ($configuredCryptoForm['pricing_mode'] ?? '') === 'market' ? 'selected' : '' ?>>CoinGecko coin ID</option>
                                            </select>
                                        </label>
                                        <label class="block text-xs font-medium text-gray-600">CoinGecko ID
                                            <input name="market_coin_id" maxlength="80" value="<?= htmlspecialchars((string)($configuredCryptoForm['market_coin_id'] ?? '')) ?>" class="mt-1 block w-full rounded-lg border border-gray-300 px-3 py-2.5 text-sm focus:border-purple-500 focus:outline-none focus:ring-2 focus:ring-purple-100" placeholder="ethereum">
                                        </label>
                                        <label class="block text-xs font-medium text-gray-600">Giá USD / 1 coin <span class="font-normal text-gray-400">(manual)</span>
                                            <input type="number" min="0.000001" max="10000" step="0.000001" name="manual_price_usd" value="<?= htmlspecialchars((string)($configuredCryptoForm['manual_price_usd'] ?? '')) ?>" class="mt-1 block w-full rounded-lg border border-gray-300 px-3 py-2.5 text-sm focus:border-purple-500 focus:outline-none focus:ring-2 focus:ring-purple-100">
                                        </label>
                                        <label class="block text-xs font-medium text-gray-600">EVM confirmations <span class="font-normal text-gray-400">(Solana cố định 1)</span>
                                            <input type="number" min="1" max="100000" name="min_confirmations" required value="<?= htmlspecialchars((string)($configuredCryptoForm['min_confirmations'] ?? '1')) ?>" class="mt-1 block w-full rounded-lg border border-gray-300 px-3 py-2.5 text-sm focus:border-purple-500 focus:outline-none focus:ring-2 focus:ring-purple-100">
                                        </label>
                                        <label class="block text-xs font-medium text-gray-600">Thời hạn đơn <span class="font-normal text-gray-400">(phút)</span>
                                            <input type="number" min="5" max="10080" name="expires_minutes" required value="<?= htmlspecialchars((string)($configuredCryptoForm['expires_minutes'] ?? '1440')) ?>" class="mt-1 block w-full rounded-lg border border-gray-300 px-3 py-2.5 text-sm focus:border-purple-500 focus:outline-none focus:ring-2 focus:ring-purple-100">
                                        </label>
                                    </div>
                                </details>

                                </div>

                                <div class="flex flex-col gap-3 rounded-xl border border-gray-200 bg-gray-50 p-4 sm:flex-row sm:items-center">
                                    <button type="submit" class="inline-flex items-center gap-2 rounded-lg bg-purple-600 px-5 py-2.5 text-sm font-semibold text-white shadow-sm transition hover:bg-purple-700">
                                        <i class="fa-solid fa-floppy-disk"></i> Lưu / kiểm tra phương thức
                                    </button>
                                    <a href="admin.php?tab=wallet&amp;wallet_section=methods" class="rounded-lg border border-gray-200 bg-white px-5 py-2.5 text-sm font-semibold text-gray-600 transition hover:bg-gray-100">Thêm mới</a>
                                    <span class="text-xs leading-5 text-gray-500 sm:ml-auto sm:max-w-xs sm:text-right">Mở từng nhóm để chỉnh cấu hình. Khi bật, hệ thống sẽ kiểm tra kết nối trước khi lưu.</span>
                                </div>
                            </form>
                            <script>
                                (function () {
                                    const form = document.getElementById('configuredCryptoMethodForm');
                                    if (!form) return;
                                    form.addEventListener('invalid', function (event) {
                                        const group = event.target.closest('details');
                                        if (group) group.open = true;
                                    }, true);
                                })();
                            </script>


                            <div class="mt-7 overflow-hidden rounded-xl border border-gray-200">
                                <div class="border-b border-gray-100 bg-white px-4 py-3">
                                    <h4 class="text-sm font-bold text-gray-800">Phương thức đã cấu hình <span class="ml-1 rounded-full bg-gray-100 px-2 py-0.5 text-xs font-semibold text-gray-600"><?= count($configuredCryptoMethods) ?></span></h4>
                                </div>
                                <div class="overflow-x-auto">
                                <table class="w-full text-left min-w-[700px] text-sm">
                                    <thead class="bg-gray-50 text-[11px] uppercase tracking-wide text-gray-500">
                                        <tr><th class="p-3">Phương thức</th><th class="p-3">Mạng</th><th class="p-3">Loại</th><th class="p-3">Trạng thái</th><th class="p-3">Cấu hình</th></tr>
                                    </thead>
                                    <tbody class="divide-y">
                                        <?php foreach ($configuredCryptoMethods as $configuredMethod): ?>
                                            <tr class="transition hover:bg-gray-50/80">
                                                <td class="p-3 font-semibold text-gray-800"><?= htmlspecialchars($configuredMethod['label']) ?><div class="mt-1 text-xs font-normal text-gray-500"><?= htmlspecialchars($configuredMethod['asset']) ?> · <?= htmlspecialchars($configuredMethod['id']) ?></div></td>
                                                <td class="p-3"><?= htmlspecialchars($configuredMethod['network_name']) ?><?= (int)$configuredMethod['is_testnet'] === 1 ? ' (testnet)' : ' (mainnet)' ?></td>
                                                <td class="p-3"><?= htmlspecialchars($configuredMethod['asset_type']) ?></td>
                                                <td class="p-3"><span class="inline-flex rounded-full px-2.5 py-1 text-xs font-semibold <?= (int)$configuredMethod['enabled'] === 1 ? 'bg-emerald-50 text-emerald-700' : 'bg-gray-100 text-gray-600' ?>"><?= (int)$configuredMethod['enabled'] === 1 ? 'Đang bật' : 'Đã tắt' ?></span></td>
                                                <td class="p-3"><a class="inline-flex items-center gap-1 rounded-lg border border-blue-100 px-3 py-1.5 text-xs font-semibold text-blue-700 transition hover:bg-blue-50" href="<?= htmlspecialchars('admin.php?tab=wallet&wallet_section=methods&edit_crypto_method=' . rawurlencode($configuredMethod['id'])) ?>"><i class="fa-solid fa-pen"></i> Sửa</a></td>
                                            </tr>
                                        <?php endforeach; ?>
                                        <?php if (!$configuredCryptoMethods): ?><tr><td class="p-4 text-gray-500" colspan="5">Chưa có phương thức tùy chỉnh.</td></tr><?php endif; ?>
                                    </tbody>
                                </table>
                                </div>
                            </div>
                        </section>
                        <?php endif; ?>
                        <?php if ($walletSection === 'main'): ?>
                        <div class="grid grid-cols-1 xl:grid-cols-2 gap-6">
                            <section class="bg-white rounded-xl shadow-sm border border-gray-100 p-4 md:p-6">
                                <h3 class="text-base md:text-lg font-bold text-gray-800 mb-2 flex items-center gap-2">
                                    <i class="fa-solid fa-coins text-purple-600"></i> USDC - Polygon
                                </h3>
                                <p class="text-xs text-gray-500 mb-4">Địa chỉ nhận được lưu riêng theo từng mạng. Chỉ dùng RPC URL công khai; không nhập URL có API key hoặc thông tin bí mật.</p>
                                <form method="GET" class="mb-4">
                                    <input type="hidden" name="tab" value="wallet">
                                    <label class="block text-xs font-semibold text-gray-700 uppercase mb-1">Mạng đang cấu hình</label>
                                    <select name="polygon_network" onchange="this.form.submit()" class="w-full px-4 py-2 border rounded-lg text-sm">
                                        <option value="amoy" <?= $polygonAdminNetwork === 'amoy' ? 'selected' : '' ?>>Polygon Amoy (testnet)</option>
                                        <option value="mainnet" <?= $polygonAdminNetwork === 'mainnet' ? 'selected' : '' ?>>Polygon PoS (mainnet)</option>
                                    </select>
                                </form>
                                <?php if ($polygonAdminNetwork === 'mainnet'): ?>
                                    <div class="mb-4 p-3 bg-red-50 text-red-800 rounded-lg text-xs font-semibold">MAINNET: Giao dịch dùng tiền thật và thường không thể đảo ngược. Kiểm tra kỹ mạng, token, địa chỉ nhận và RPC trước khi bật.</div>
                                <?php else: ?>
                                    <div class="mb-4 p-3 bg-blue-50 text-blue-800 rounded-lg text-xs">Amoy chỉ dùng token thử nghiệm; không có giá trị tiền thật.</div>
                                <?php endif; ?>
                                <form method="POST" class="space-y-4" <?= $polygonAdminNetwork === 'mainnet' ? 'onsubmit="return confirm(\'Bạn đang cấu hình Polygon mainnet. Việc bật sẽ nhận tiền thật và giao dịch không thể hoàn tác. Tiếp tục?\')"' : '' ?>>
                                    <input type="hidden" name="tab" value="wallet">
                                    <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                    <input type="hidden" name="action" value="save_polygon_payment_settings">
                                    <input type="hidden" name="payment_network" value="<?= htmlspecialchars($polygonAdminNetwork) ?>">
                                    <div>
                                        <label class="block text-xs font-semibold text-gray-700 uppercase mb-1">RPC URL (HTTPS)</label>
                                        <input type="url" name="rpc_url" value="<?= htmlspecialchars((string)($polygonAdminSettings['rpc_url'] ?? '')) ?>" required class="w-full px-4 py-2 border rounded-lg text-sm" placeholder="https://...">
                                    </div>
                                    <div>
                                        <label class="block text-xs font-semibold text-gray-700 uppercase mb-1">Địa chỉ ví nhận USDC</label>
                                        <input type="text" name="recipient_address" value="<?= htmlspecialchars((string)($polygonAdminSettings['recipient_address'] ?? '')) ?>" required pattern="0x[a-fA-F0-9]{40}" class="w-full px-4 py-2 border rounded-lg text-sm" placeholder="0x...">
                                    </div>
                                    <div>
                                        <label class="block text-xs font-semibold text-gray-700 uppercase mb-1">Trạng thái</label>
                                        <select name="enabled" class="w-full px-4 py-2 border rounded-lg text-sm">
                                            <option value="0" <?= $polygonAdminSettings['enabled'] ? '' : 'selected' ?>>Tắt nhận nạp</option>
                                            <option value="1" <?= $polygonAdminSettings['enabled'] ? 'selected' : '' ?>>Bật nhận nạp</option>
                                        </select>
                                    </div>
                                    <button type="submit" class="px-6 py-2.5 bg-purple-600 text-white rounded-lg text-sm font-semibold hover:bg-purple-700">Lưu cấu hình Polygon</button>
                                </form>
                            </section>

                            <section class="bg-white rounded-xl shadow-sm border border-gray-100 p-4 md:p-6">
                                <h3 class="text-base md:text-lg font-bold text-gray-800 mb-2 flex items-center gap-2">
                                    <i class="fa-solid fa-wallet text-green-600"></i> SOL - Solana
                                </h3>
                                <p class="text-xs text-gray-500 mb-4">Chỉ SOL được cung cấp cho đơn nạp mới. Địa chỉ nhận được lưu riêng cho Devnet và Mainnet.</p>
                                <form method="GET" class="mb-4">
                                    <input type="hidden" name="tab" value="wallet">
                                    <label class="block text-xs font-semibold text-gray-700 uppercase mb-1">Mạng đang cấu hình</label>
                                    <select name="solana_network" onchange="this.form.submit()" class="w-full px-4 py-2 border rounded-lg text-sm">
                                        <option value="devnet" <?= $solanaAdminNetwork === 'devnet' ? 'selected' : '' ?>>Solana Devnet (testnet)</option>
                                        <option value="mainnet-beta" <?= $solanaAdminNetwork === 'mainnet-beta' ? 'selected' : '' ?>>Solana Mainnet</option>
                                    </select>
                                </form>
                                <?php if ($solanaAdminNetwork === 'mainnet-beta'): ?>
                                    <div class="mb-4 p-3 bg-red-50 text-red-800 rounded-lg text-xs font-semibold">MAINNET: Giao dịch dùng tiền thật và thường không thể đảo ngược. Kiểm tra kỹ mạng, ví nhận và RPC trước khi bật.</div>
                                <?php else: ?>
                                    <div class="mb-4 p-3 bg-blue-50 text-blue-800 rounded-lg text-xs">Devnet chỉ dùng SOL thử nghiệm; không có giá trị tiền thật.</div>
                                <?php endif; ?>
                                <form method="POST" class="space-y-4" <?= $solanaAdminNetwork === 'mainnet-beta' ? 'onsubmit="return confirm(\'Bạn đang cấu hình Solana mainnet. Việc bật sẽ nhận tiền thật và giao dịch không thể hoàn tác. Tiếp tục?\')"' : '' ?>>
                                    <input type="hidden" name="tab" value="wallet">
                                    <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                    <input type="hidden" name="action" value="save_solana_payment_settings">
                                    <input type="hidden" name="payment_network" value="<?= htmlspecialchars($solanaAdminNetwork) ?>">
                                    <div>
                                        <label class="block text-xs font-semibold text-gray-700 uppercase mb-1">RPC URL (HTTPS)</label>
                                        <input type="url" name="rpc_url" value="<?= htmlspecialchars((string)($solanaAdminSettings['rpc_url'] ?? '')) ?>" required class="w-full px-4 py-2 border rounded-lg text-sm" placeholder="https://...">
                                    </div>
                                    <div>
                                        <label class="block text-xs font-semibold text-gray-700 uppercase mb-1">Địa chỉ ví nhận SOL</label>
                                        <input type="text" name="recipient_address" value="<?= htmlspecialchars((string)($solanaAdminSettings['recipient_address'] ?? '')) ?>" required pattern="[1-9A-HJ-NP-Za-km-z]{32,44}" class="w-full px-4 py-2 border rounded-lg text-sm" placeholder="Base58...">
                                    </div>
                                    <div>
                                        <label class="block text-xs font-semibold text-gray-700 uppercase mb-1">Trạng thái</label>
                                        <select name="enabled" class="w-full px-4 py-2 border rounded-lg text-sm">
                                            <option value="0" <?= $solanaAdminSettings['enabled'] ? '' : 'selected' ?>>Tắt nhận nạp</option>
                                            <option value="1" <?= $solanaAdminSettings['enabled'] ? 'selected' : '' ?>>Bật nhận nạp</option>
                                        </select>
                                    </div>
                                    <button type="submit" class="px-6 py-2.5 bg-green-600 text-white rounded-lg text-sm font-semibold hover:bg-green-700">Lưu cấu hình Solana</button>
                                </form>
                            </section>
                        </div>
                        <p class="text-xs text-gray-500">PayPal checkout vẫn tắt. Các cấu hình RPC và địa chỉ ví chỉ áp dụng cho đơn hàng mới; đơn đang chờ vẫn được xác minh theo mạng và địa chỉ đã lưu khi tạo đơn.</p>
                        <?php endif; ?>

                        <?php if ($walletSection === 'history'): ?>
                        <!-- Transaction Logs Table -->
                        <div class="bg-white rounded-xl shadow-sm border border-gray-100 overflow-hidden">
                            <div class="p-4 md:p-6 border-b border-gray-100">
                                <h3 class="text-base md:text-lg font-bold text-gray-800">Lịch sử người dùng đã thanh toán</h3>
                                <p class="mt-1 text-sm text-gray-500">Theo dõi giao dịch thanh toán và nạp coin của người chơi.</p>
                                <form method="GET" class="mt-4 flex flex-wrap gap-2">
                                    <input type="hidden" name="tab" value="wallet">
                                    <input type="hidden" name="wallet_section" value="history">
                                    <input name="tx_search" value="<?= htmlspecialchars($txSearch) ?>" placeholder="Email hoặc tên người dùng" class="border rounded px-3 py-2 text-sm">
                                    <select name="tx_status" class="border rounded px-3 py-2 text-sm">
                                        <option value="">Mọi trạng thái</option>
                                        <?php foreach (['completed', 'pending', 'failed', 'sandbox_mock'] as $status): ?>
                                            <option value="<?= $status ?>" <?= $txStatus === $status ? 'selected' : '' ?>><?= htmlspecialchars($status) ?></option>
                                        <?php endforeach; ?>
                                    </select>
                                    <input type="date" name="tx_from" value="<?= htmlspecialchars($txDateFrom) ?>" class="border rounded px-3 py-2 text-sm">
                                    <input type="date" name="tx_to" value="<?= htmlspecialchars($txDateTo) ?>" class="border rounded px-3 py-2 text-sm">
                                    <button class="px-4 py-2 bg-gray-800 text-white rounded text-sm">Lọc</button>
                                </form>
                            </div>
                            <div class="overflow-x-auto">
                                <table class="w-full text-left border-collapse min-w-[700px]">
                                    <thead>
                                        <tr class="bg-gray-50 text-gray-600 text-xs uppercase font-semibold tracking-wider">
                                            <th class="py-3 px-4 md:px-6">ID Giao Dịch</th>
                                            <th class="py-3 px-6">Người Chơi</th>
                                            <th class="py-3 px-4 md:px-6">Số Tiền (USD)</th>
                                            <th class="py-3 px-4 md:px-6">Số Xu Nhận</th>
                                            <th class="py-3 px-4 md:px-6">Cổng Thanh Toán</th>
                                            <th class="py-3 px-4 md:px-6">Trạng Thái</th>
                                            <th class="py-3 px-4 md:px-6">Thời Gian</th>
                                            <th class="py-3 px-4 md:px-6 text-center">Thao Tác</th>
                                        </tr>
                                    </thead>
                                    <tbody class="divide-y divide-gray-200 text-sm">
                                        <?php if (empty($transactions)): ?>
                                            <tr><td colspan="8" class="py-6 text-center text-gray-400">Không có giao dịch nạp tiền nào.</td></tr>
                                        <?php else: foreach ($transactions as $tx): ?>
                                        <tr class="hover:bg-gray-50 transition">
                                            <td class="py-4 px-4 md:px-6 text-gray-500">#TX-<?= $tx['id'] ?></td>
                                            <td class="py-4 px-4 md:px-6 font-semibold text-gray-800">
                                                <?= htmlspecialchars($tx['full_name']) ?>
                                                <div class="text-xs text-gray-400 font-normal"><?= htmlspecialchars($tx['email']) ?></div>
                                            </td>
                                            <td class="py-4 px-4 md:px-6 font-bold text-green-600">$<?= number_format($tx['amount_usd'], 2) ?></td>
                                            <td class="py-4 px-4 md:px-6 font-bold text-amber-500">+<?= number_format($tx['coins']) ?> Coins</td>
                                            <td class="py-4 px-4 md:px-6 text-gray-700"><?= htmlspecialchars($tx['gateway']) ?></td>
                                            <td class="py-4 px-4 md:px-6"><span class="px-2.5 py-1 <?= $tx['status'] === 'completed' ? 'bg-green-100 text-green-800' : 'bg-yellow-100 text-yellow-800' ?> rounded-full text-xs font-semibold"><?= htmlspecialchars($tx['status']) ?></span></td>
                                            <td class="py-4 px-4 md:px-6 text-gray-500 text-xs"><?= $tx['created_at'] ?></td>
                                            <td class="py-4 px-4 md:px-6 text-center">
                                                <?php if (adminHasPermission($adminRole, 'finance')): ?>
                                                <form method="POST" onsubmit="return confirm('Xóa bản ghi giao dịch #TX-<?= (int)$tx['id'] ?> khỏi lịch sử? Số dư VPC không thay đổi, không có khoản hoàn tiền nào được thực hiện và chi tiết vẫn được ghi trong audit.');">
                                                    <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                                    <input type="hidden" name="action" value="delete_transaction">
                                                    <input type="hidden" name="transaction_id" value="<?= (int)$tx['id'] ?>">
                                                    <button type="submit" class="px-2.5 py-1.5 bg-gray-900 text-white rounded text-xs font-semibold hover:bg-black">Xóa</button>
                                                </form>
                                                <?php endif; ?>
                                            </td>
                                        </tr>
                                        <?php endforeach; endif; ?>
                                    </tbody>
                                </table>
                            </div>
                            <?php if ($totalTxPages > 1): ?>
                                <div class="p-4 border-t flex justify-between items-center text-sm">
                                    <span>Trang <?= $txPage ?> / <?= $totalTxPages ?> (<?= $totalTx ?> giao dịch)</span>
                                    <div class="flex gap-2">
                                        <?php if ($txPage > 1): ?>
                                            <a class="px-3 py-1 bg-gray-200 rounded" href="admin.php?<?= htmlspecialchars(http_build_query(['tab' => 'wallet', 'wallet_section' => 'history', 'tx_page' => $txPage - 1, 'tx_search' => $txSearch, 'tx_status' => $txStatus, 'tx_from' => $txDateFrom, 'tx_to' => $txDateTo])) ?>">Trước</a>
                                        <?php endif; ?>
                                        <?php if ($txPage < $totalTxPages): ?>
                                            <a class="px-3 py-1 bg-gray-200 rounded" href="admin.php?<?= htmlspecialchars(http_build_query(['tab' => 'wallet', 'wallet_section' => 'history', 'tx_page' => $txPage + 1, 'tx_search' => $txSearch, 'tx_status' => $txStatus, 'tx_from' => $txDateFrom, 'tx_to' => $txDateTo])) ?>">Sau</a>
                                        <?php endif; ?>
                                    </div>
                                </div>
                            <?php endif; ?>
                        </div>
                        <?php endif; ?>
                    </div>
                <?php elseif ($tab === 'ads'): ?>
                    <?php if ($adminRole === 'super_admin'): ?>
                    <?php
                        $adsSection = $_SERVER['REQUEST_METHOD'] === 'POST'
                            ? (string)($_POST['ads_section'] ?? 'config')
                            : (string)($_GET['ads_section'] ?? 'config');
                        $adsSection = $adsSection === 'units' ? 'units' : 'config';
                    ?>
                    <div class="mx-auto mb-6 flex max-w-6xl gap-2 rounded-2xl border border-gray-200 bg-white p-2 shadow-sm">
                        <a href="admin.php?tab=ads&ads_section=config" class="flex-1 rounded-xl px-4 py-3 text-center text-sm font-semibold <?= $adsSection === 'config' ? 'bg-red-500 text-white' : 'text-gray-600 hover:bg-gray-50' ?>">Cấu hình quảng cáo</a>
                        <a href="admin.php?tab=ads&ads_section=units" class="flex-1 rounded-xl px-4 py-3 text-center text-sm font-semibold <?= $adsSection === 'units' ? 'bg-red-500 text-white' : 'text-gray-600 hover:bg-gray-50' ?>">Danh sách quảng cáo</a>
                    </div>
                    <?php if ($adsSection === 'units'): ?>
                        <?php
                            $admobListRows = [];
                            $admobListFormats = ['banner' => 'Banner', 'native' => 'Native', 'interstitial' => 'Interstitial', 'rewarded' => 'Rewarded video', 'app_open' => 'App Open'];
                            foreach (['android' => 'Android', 'ios' => 'iOS'] as $platformKey => $platformName) {
                                foreach ($admobListFormats as $formatKey => $formatName) {
                                    $unitId = trim((string)$admobConfig[$platformKey . '_' . $formatKey . '_id']);
                                    if ($unitId === '') continue;
                                    $unitEnabled = (adminSettingValue($db, 'admob_' . $platformKey . '_' . $formatKey . '_enabled') ?? '1') === '1';
                                    $admobListRows[] = [
                                        'platform' => $platformKey,
                                        'platform_name' => $platformName,
                                        'format' => $formatKey,
                                        'format_name' => $formatName,
                                        'unit_id' => $unitId,
                                        'enabled' => $unitEnabled,
                                    ];
                                }
                            }
                        ?>
                        <section class="mx-auto max-w-6xl overflow-hidden rounded-2xl border border-gray-200 bg-white shadow-sm">
                            <div class="flex flex-wrap items-center justify-between gap-3 border-b border-gray-100 px-5 py-5 md:px-7">
                                <div>
                                    <h2 class="text-lg font-bold text-gray-900">Danh sách đơn vị quảng cáo</h2>
                                    <p class="mt-1 text-sm text-gray-500">Xem trạng thái, chỉnh sửa mã hoặc xóa cấu hình từng đơn vị.</p>
                                </div>
                                <a href="admin.php?tab=ads&ads_section=config" class="rounded-lg px-4 py-2 text-sm font-semibold text-white" style="background:#ef4444">+ Thêm quảng cáo</a>
                            </div>
                            <div class="px-5 pt-4 md:px-7">
                                <div class="rounded-xl px-4 py-3 text-sm <?= $admobConfig['enabled'] === '1' ? 'bg-emerald-50 text-emerald-800' : 'bg-amber-50 text-amber-800' ?>">
                                    <?= $admobConfig['enabled'] === '1' ? 'Quảng cáo toàn ứng dụng đang bật.' : 'Quảng cáo toàn ứng dụng đang tắt; trạng thái từng đơn vị vẫn được lưu.' ?>
                                    Chế độ: <strong><?= $admobConfig['test_mode'] === '1' ? 'Thử nghiệm' : 'Production' ?></strong>.
                                </div>
                            </div>
                            <div class="overflow-x-auto p-5 md:p-7">
                                <table class="min-w-full text-left text-sm">
                                    <thead><tr class="border-b bg-gray-50 text-xs uppercase text-gray-500"><th class="px-3 py-3">Định dạng</th><th class="px-3 py-3">Nền tảng</th><th class="px-3 py-3">Ad Unit ID</th><th class="px-3 py-3">Trạng thái</th><th class="px-3 py-3">Thao tác</th></tr></thead>
                                    <tbody>
                                    <?php if ($admobListRows === []): ?>
                                        <tr><td colspan="5" class="px-3 py-10 text-center text-gray-500">Chưa có đơn vị quảng cáo nào. Hãy thêm mã ở tab “Cấu hình quảng cáo”.</td></tr>
                                    <?php else: foreach ($admobListRows as $row): ?>
                                        <?php $isUnitActive = $row['enabled'] && $admobConfig['enabled'] === '1'; ?>
                                        <tr class="border-b last:border-0">
                                            <td class="px-3 py-4 font-semibold text-gray-900"><?= htmlspecialchars($row['format_name']) ?></td>
                                            <td class="px-3 py-4 text-gray-600"><?= htmlspecialchars($row['platform_name']) ?></td>
                                            <td class="max-w-xs break-all px-3 py-4 font-mono text-xs text-gray-600"><?= htmlspecialchars($row['unit_id']) ?></td>
                                            <td class="px-3 py-4"><span class="rounded-full px-3 py-1 text-xs font-semibold <?= $isUnitActive ? 'bg-emerald-100 text-emerald-800' : 'bg-gray-100 text-gray-600' ?>"><?= $isUnitActive ? 'Đang hoạt động' : ($row['enabled'] ? 'Tắt toàn hệ thống' : 'Đã tắt') ?></span></td>
                                            <td class="px-3 py-4"><div class="flex flex-wrap gap-2">
                                                <a href="admin.php?tab=ads&ads_section=config#admob-<?= htmlspecialchars($row['platform'] . '-' . $row['format']) ?>" class="rounded-lg border border-blue-200 px-3 py-2 text-xs font-semibold text-blue-700">Sửa</a>
                                                <form method="POST" class="inline">
                                                    <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>"><input type="hidden" name="tab" value="ads"><input type="hidden" name="ads_section" value="units"><input type="hidden" name="action" value="toggle_admob_unit"><input type="hidden" name="platform" value="<?= htmlspecialchars($row['platform']) ?>"><input type="hidden" name="format" value="<?= htmlspecialchars($row['format']) ?>"><input type="hidden" name="enabled" value="<?= $row['enabled'] ? '0' : '1' ?>">
                                                    <button type="submit" class="rounded-lg px-3 py-2 text-xs font-semibold text-white" style="background:<?= $row['enabled'] ? '#475569' : '#059669' ?>"><?= $row['enabled'] ? 'Tắt' : 'Bật' ?></button>
                                                </form>
                                                <form method="POST" class="inline" onsubmit="return confirm('Xóa mã đơn vị quảng cáo này khỏi cấu hình?')">
                                                    <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>"><input type="hidden" name="tab" value="ads"><input type="hidden" name="ads_section" value="units"><input type="hidden" name="action" value="delete_admob_unit"><input type="hidden" name="platform" value="<?= htmlspecialchars($row['platform']) ?>"><input type="hidden" name="format" value="<?= htmlspecialchars($row['format']) ?>">
                                                    <button type="submit" class="rounded-lg px-3 py-2 text-xs font-semibold text-white" style="background:#dc2626">Xóa</button>
                                                </form>
                                            </div></td>
                                        </tr>
                                    <?php endforeach; endif; ?>
                                    </tbody>
                                </table>
                            </div>
                        </section>
                    <?php else: ?>
                    <?php
                        $admobEnabledForView = $admobConfig['enabled'] === '1';
                        $admobTestModeForView = $admobConfig['test_mode'] === '1';
                        $admobConfiguredUnits = 0;
                        foreach (['android', 'ios'] as $platform) {
                            foreach (['banner', 'native', 'interstitial', 'rewarded', 'app_open'] as $format) {
                                if ($admobConfig[$platform . '_' . $format . '_id'] !== '') $admobConfiguredUnits++;
                            }
                        }
                        $admobInputClass = 'mt-1 block w-full rounded-xl border border-gray-300 bg-white px-3 py-2.5 text-sm text-gray-900 placeholder:text-gray-400 focus:border-pink-500 focus:outline-none focus:ring-2 focus:ring-pink-100';
                    ?>
                    <div class="mx-auto max-w-6xl space-y-6">
                        <section class="overflow-hidden rounded-2xl border border-pink-100 bg-white shadow-sm">
                            <div class="bg-gradient-to-r from-rose-50 to-pink-50 px-5 py-6 md:px-7">
                                <div class="flex items-start gap-4">
                                    <span class="flex h-12 w-12 shrink-0 items-center justify-center rounded-2xl bg-gradient-to-br from-rose-500 to-pink-500 text-white shadow-sm"><i class="fa-solid fa-rectangle-ad text-lg"></i></span>
                                    <div>
                                        <h2 class="text-lg font-bold text-gray-900">Cấu hình quảng cáo Google AdMob</h2>
                                        <p class="mt-1 max-w-3xl text-sm leading-6 text-gray-600">Quản lý App ID và Ad Unit ID cho Android/iOS. Không nhập mật khẩu Google, API key hay thông tin thanh toán vào đây.</p>
                                    </div>
                                </div>
                            </div>
                            <div class="grid gap-4 border-t border-gray-100 p-5 md:grid-cols-3 md:px-7">
                                <div class="rounded-xl bg-gray-50 p-4">
                                    <p class="text-xs font-semibold uppercase tracking-wide text-gray-500">Trạng thái</p>
                                    <p class="mt-2 flex items-center gap-2 text-sm font-bold <?= $admobEnabledForView ? 'text-emerald-700' : 'text-gray-700' ?>">
                                        <span class="h-2.5 w-2.5 rounded-full <?= $admobEnabledForView ? 'bg-emerald-500' : 'bg-gray-400' ?>"></span>
                                        <?= $admobEnabledForView ? 'Đang bật' : 'Đang tắt' ?>
                                    </p>
                                </div>
                                <div class="rounded-xl bg-gray-50 p-4">
                                    <p class="text-xs font-semibold uppercase tracking-wide text-gray-500">Chế độ phân phối</p>
                                    <p class="mt-2 text-sm font-bold <?= $admobTestModeForView ? 'text-amber-700' : 'text-gray-900' ?>"><?= $admobTestModeForView ? 'Quảng cáo thử nghiệm' : 'Quảng cáo thật' ?></p>
                                </div>
                                <div class="rounded-xl bg-gray-50 p-4">
                                    <p class="text-xs font-semibold uppercase tracking-wide text-gray-500">Ad Unit đã cấu hình</p>
                                    <p class="mt-2 text-sm font-bold text-gray-900"><?= $admobConfiguredUnits ?> / 10 vị trí</p>
                                </div>
                            </div>
                        </section>

                        <form method="POST" class="space-y-6">
                            <input type="hidden" name="tab" value="ads">
                            <input type="hidden" name="ads_section" value="config">
                            <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                            <input type="hidden" name="action" value="save_admob_config">

                            <section class="rounded-2xl border border-gray-200 bg-white p-5 shadow-sm md:p-7">
                                <div class="mb-5">
                                    <h3 class="font-bold text-gray-900">Thiết lập chung</h3>
                                    <p class="mt-1 text-sm text-gray-500">Tắt quảng cáo toàn app mà không cần xóa các ID đã cấu hình.</p>
                                </div>
                                <div class="grid gap-5 md:grid-cols-4">
                                    <label class="block text-sm font-semibold text-gray-700">Phân phối quảng cáo
                                        <select name="admob_enabled" class="<?= $admobInputClass ?>">
                                            <option value="0" <?= $admobConfig['enabled'] === '0' ? 'selected' : '' ?>>Tắt quảng cáo</option>
                                            <option value="1" <?= $admobConfig['enabled'] === '1' ? 'selected' : '' ?>>Bật quảng cáo</option>
                                        </select>
                                    </label>
                                    <label class="block text-sm font-semibold text-gray-700">Môi trường
                                        <select name="admob_test_mode" class="<?= $admobInputClass ?>">
                                            <option value="1" <?= $admobConfig['test_mode'] === '1' ? 'selected' : '' ?>>Thử nghiệm — dùng test ad unit</option>
                                            <option value="0" <?= $admobConfig['test_mode'] === '0' ? 'selected' : '' ?>>Production — dùng ID thật</option>
                                        </select>
                                    </label>
                                    <label class="block text-sm font-semibold text-gray-700">Coin thưởng khi xem video
                                        <input type="number" min="1" max="100000" name="admob_rewarded_coins" value="<?= htmlspecialchars($admobConfig['rewarded_coins']) ?>" class="<?= $admobInputClass ?>">
                                    </label>
                                    <label class="block text-sm font-semibold text-gray-700">Video thưởng tối đa / ngày
                                        <input type="number" min="0" max="1000" name="admob_rewarded_daily_limit" value="<?= htmlspecialchars($admobConfig['rewarded_daily_limit']) ?>" class="<?= $admobInputClass ?>">
                                        <span class="mt-1 block text-xs font-normal text-gray-500">Tính theo múi giờ trên thiết bị của người dùng; 0 = không giới hạn.</span>
                                    </label>
                                </div>
                                <div class="mt-5 rounded-xl border border-amber-200 bg-amber-50 p-4 text-sm leading-6 text-amber-900">
                                    Chỉ bật Production sau khi tài khoản AdMob được xác minh và đã thay toàn bộ test ID bằng ID thật. App ID phải được khai báo trong AndroidManifest.xml / iOS Info.plist và cần build lại ứng dụng.
                                </div>
                                <div class="mt-3 rounded-xl border border-blue-200 bg-blue-50 p-4 text-sm leading-6 text-blue-900">
                                    Để trả VPC thật: trong mỗi Rewarded Ad Unit trên AdMob, đặt Reward item là <strong>VPC</strong> và reward amount trùng với số coin ở trên; bật Server-side verification và đặt callback URL thành <code><?= htmlspecialchars(rtrim((string)($_SERVER['HTTP_HOST'] ?? ''), '/') . '/vamper_api/api/admob-reward-ssv.php') ?></code>. Chỉ chuyển sang Production sau khi callback đã được lưu trong AdMob.
                                </div>
                                <div class="mt-3 rounded-xl border border-rose-200 bg-rose-50 p-4 text-sm leading-6 text-rose-900">
                                    <strong>App Open:</strong> chỉ hiển thị trên Android/iOS cho người dùng thường còn phiên đăng nhập. Khi mở app, quảng cáo xuất hiện trên màn hình chờ; đóng quảng cáo hoặc khi quảng cáo không tải được thì app tiếp tục vào trang chính. Người chưa đăng nhập và quản trị viên sẽ bỏ qua quảng cáo này.
                                </div>
                            </section>

                            <?php foreach (['android' => 'Android', 'ios' => 'iOS'] as $platformKey => $platformLabel): ?>
                            <section class="rounded-2xl border border-gray-200 bg-white p-5 shadow-sm md:p-7">
                                <div class="mb-5 flex items-start justify-between gap-4">
                                    <div>
                                        <h3 class="font-bold text-gray-900"><?= $platformLabel ?></h3>
                                        <p class="mt-1 text-sm text-gray-500">Đơn vị quảng cáo tương ứng trong tài khoản AdMob.</p>
                                    </div>
                                    <span class="rounded-full bg-pink-50 px-3 py-1 text-xs font-bold text-pink-700">5 định dạng</span>
                                </div>
                                <label class="mb-5 block text-sm font-semibold text-gray-700">AdMob App ID
                                    <input type="text" name="<?= $platformKey ?>_app_id" value="<?= htmlspecialchars($admobConfig[$platformKey . '_app_id']) ?>" placeholder="ca-app-pub-XXXXXXXXXXXXXXXX~YYYYYYYYYY" autocomplete="off" class="<?= $admobInputClass ?>">
                                </label>
                                <div class="grid gap-4 sm:grid-cols-2">
                                    <?php foreach (['banner' => 'Banner', 'native' => 'Native', 'interstitial' => 'Interstitial', 'rewarded' => 'Rewarded video', 'app_open' => 'App Open'] as $formatKey => $formatLabel): ?>
                                    <label class="block text-sm font-semibold text-gray-700"><?= $formatLabel ?> Ad Unit ID
                                <input id="admob-<?= $platformKey ?>-<?= $formatKey ?>" type="text" name="<?= $platformKey ?>_<?= $formatKey ?>_id" value="<?= htmlspecialchars($admobConfig[$platformKey . '_' . $formatKey . '_id']) ?>" placeholder="ca-app-pub-XXXXXXXXXXXXXXXX/YYYYYYYYYY" autocomplete="off" class="<?= $admobInputClass ?>">
                                    </label>
                                    <?php endforeach; ?>
                                </div>
                            </section>
                            <?php endforeach; ?>

                            <div class="flex flex-col gap-3 rounded-2xl border border-gray-200 bg-white p-4 sm:flex-row sm:items-center sm:justify-between">
                                <p class="text-xs leading-5 text-gray-500">Các ID này là thông tin công khai của quảng cáo. Trang không lưu khóa bí mật hoặc thông tin thanh toán AdMob.</p>
                                <button type="submit" class="inline-flex shrink-0 items-center justify-center gap-2 rounded-xl px-5 py-3 text-sm font-bold text-white shadow-sm transition" style="background:linear-gradient(90deg,#f43f5e,#ec4899);color:#fff;border:0;min-height:44px"><i class="fa-solid fa-floppy-disk"></i> Lưu cấu hình AdMob</button>
                            </div>
                        </form>
                    </div>
                    <?php endif; ?>
                    <?php else: ?>
                        <div class="rounded-xl border border-red-200 bg-red-50 p-4 text-sm font-semibold text-red-700">Chỉ super admin được phép cấu hình AdMob.</div>
                    <?php endif; ?>
                <?php elseif ($tab === 'ai_moderation'): ?>
                    <div class="space-y-6">
                        <nav class="inline-flex max-w-full flex-wrap gap-1 rounded-xl border border-gray-200 bg-white p-1.5 shadow-sm" aria-label="Các chế độ kiểm duyệt">
                            <a href="admin.php?tab=ai_moderation&amp;ai_section=ai"
                               class="rounded-lg px-4 py-2.5 text-sm font-semibold transition <?= $aiSection === 'ai' ? 'bg-red-500 text-white shadow-sm' : 'text-gray-600 hover:bg-gray-100 hover:text-gray-900' ?>">
                                Kiểm duyệt AI
                            </a>
                            <a href="admin.php?tab=ai_moderation&amp;ai_section=manual"
                               class="rounded-lg px-4 py-2.5 text-sm font-semibold transition <?= $aiSection === 'manual' ? 'bg-red-500 text-white shadow-sm' : 'text-gray-600 hover:bg-gray-100 hover:text-gray-900' ?>">
                                Kiểm duyệt ngôn từ thủ công
                            </a>
                        </nav>
                        <?php if ($aiSection === 'ai'): ?>
                        <section class="bg-white rounded-xl shadow-sm border p-5">
                            <div class="mb-4">
                                <h2 class="text-lg font-bold text-gray-800">Cấu hình AI moderation</h2>
                                <p class="mt-1 text-sm text-gray-600">
                                    AI phân loại spam/scam, quấy rối/thù ghét, khỏa thân/tình dục, bạo lực và tự hại.
                                    Bài đăng và bình luận mới chờ AI sẽ chưa hiển thị công khai; điểm cao tự ẩn và gửi cảnh báo bình luận.
                                    AI không tự khóa tài khoản.
                                </p>
                            </div>
                            <div class="mb-5 rounded-lg <?= $aiEncryptionConfigured ? 'bg-green-50 text-green-800' : 'bg-amber-50 text-amber-900' ?> p-3 text-sm">
                                <?= $aiEncryptionConfigured
                                    ? 'Khóa mã hóa server đã sẵn sàng.'
                                    : 'Chưa cấu hình VAMPER_AI_ENCRYPTION_KEY; không thể lưu API key hoặc bật AI.' ?>
                            </div>
                            <form method="POST" class="grid grid-cols-1 md:grid-cols-2 gap-4">
                                <input type="hidden" name="tab" value="ai_moderation">
                                <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                <input type="hidden" name="action" value="save_ai_moderation_settings">
                                <input type="hidden" name="ai_model_profile_id" value="<?= (int)($editingAiModel['id'] ?? 0) ?: '' ?>">
                                <?php
                                $aiFormModel = $editingAiModel ?? $aiSettings;
                                $aiFormProvider = $_POST['ai_provider'] ?? $aiFormModel['provider'];
                                $aiFormKeyExists = !empty($aiFormModel['api_key_encrypted']);
                                ?>
                                <label class="text-sm font-medium">
                                    Provider
                                    <select name="ai_provider" class="mt-1 block w-full border rounded-lg px-3 py-2">
                                        <?php foreach ([
                                            'openai' => 'OpenAI',
                                            'gemini' => 'Google Gemini',
                                            'anthropic' => 'Anthropic Claude',
                                            'mistral' => 'Mistral AI',
                                            'deepseek' => 'DeepSeek',
                                            'groq' => 'Groq',
                                            'openai_compatible' => 'OpenAI-compatible / Custom',
                                        ] as $providerValue => $providerLabel): ?>
                                            <option value="<?= htmlspecialchars($providerValue) ?>" <?= $aiFormProvider === $providerValue ? 'selected' : '' ?>>
                                                <?= htmlspecialchars($providerLabel) ?>
                                            </option>
                                        <?php endforeach; ?>
                                    </select>
                                </label>
                                <label class="text-sm font-medium">
                                    Model ID
                                    <input name="ai_model" required maxlength="120"
                                           value="<?= htmlspecialchars($_POST['ai_model'] ?? $aiFormModel['model'] ?? '') ?>"
                                           placeholder="Model hỗ trợ ảnh nếu cần kiểm duyệt ảnh"
                                           class="mt-1 block w-full border rounded-lg px-3 py-2">
                                </label>
                                <label class="text-sm font-medium md:col-span-2">
                                    API endpoint (bắt buộc với Custom; provider native có endpoint mặc định)
                                    <input name="ai_endpoint" maxlength="2048"
                                           value="<?= htmlspecialchars($_POST['ai_endpoint'] ?? $aiFormModel['endpoint'] ?? '') ?>"
                                           placeholder="https://api.example.com/v1/chat/completions"
                                           class="mt-1 block w-full border rounded-lg px-3 py-2">
                                </label>
                                <label class="text-sm font-medium md:col-span-2">
                                    API key
                                    <input name="ai_api_key" type="password" maxlength="2000" autocomplete="new-password"
                                           placeholder="<?= $aiFormKeyExists ? 'Đã lưu key mã hóa; để trống để giữ nguyên' : 'Nhập API key' ?>"
                                           class="mt-1 block w-full border rounded-lg px-3 py-2">
                                </label>
                                <label class="text-sm font-medium">
                                    Ngưỡng đưa vào hàng đợi admin
                                    <input name="review_threshold" type="number" min="0" max="0.99" step="0.01" required
                                           value="<?= htmlspecialchars((string)($_POST['review_threshold'] ?? $aiSettings['review_threshold'])) ?>"
                                           class="mt-1 block w-full border rounded-lg px-3 py-2">
                                </label>
                                <label class="text-sm font-medium">
                                    Ngưỡng tự ẩn bài
                                    <input name="auto_hide_threshold" type="number" min="0.01" max="1" step="0.01" required
                                           value="<?= htmlspecialchars((string)($_POST['auto_hide_threshold'] ?? $aiSettings['auto_hide_threshold'])) ?>"
                                           class="mt-1 block w-full border rounded-lg px-3 py-2">
                                </label>
                                <label class="flex items-center gap-3 text-sm font-medium md:col-span-2">
                                    <select name="ai_enabled" class="border rounded-lg px-3 py-2">
                                        <option value="0" <?= !($aiSettings['enabled'] ?? false) && ($_POST['ai_enabled'] ?? '0') !== '1' ? 'selected' : '' ?>>Tắt AI</option>
                                        <option value="1" <?= ($aiSettings['enabled'] ?? false) || ($_POST['ai_enabled'] ?? '') === '1' ? 'selected' : '' ?>>Bật AI moderation</option>
                                    </select>
                                    Khi bật, bài đăng mới ở trạng thái chờ cho đến khi worker xử lý.
                                </label>
                                <div class="md:col-span-2 flex flex-wrap items-center justify-between gap-3 border-t pt-4">
                                    <p class="max-w-3xl text-xs text-gray-500">
                                        Khi bật, chữ và ảnh (tối đa 4 ảnh, 5 MB/ảnh) được gửi tới API provider đã chọn.
                                        Nội dung tố cáo và một số tín hiệu tài khoản/bài đăng gần đây cũng được gửi để phân loại.
                                        Chỉ chọn model hỗ trợ vision nếu muốn kiểm duyệt ảnh. API key được mã hóa AES-256-GCM;
                                        không lưu lại giá trị key dạng đọc được.
                                        <?= $editingAiModel ? 'Lưu sẽ cập nhật và chuyển sang model đang sửa.' : 'Lưu sẽ thêm model này vào danh sách và chuyển sang model đó.' ?>
                                    </p>
                                    <button class="rounded-lg bg-gray-900 px-4 py-2 text-sm font-semibold text-white">
                                        <?= $editingAiModel ? 'Cập nhật model' : 'Thêm model và lưu cấu hình' ?>
                                    </button>
                                </div>
                            </form>

                            <div class="mt-6 border-t pt-5">
                                <div class="mb-3 flex flex-wrap items-center justify-between gap-2">
                                    <div>
                                        <h3 class="font-semibold text-gray-800">Model AI đã lưu</h3>
                                        <p class="text-sm text-gray-600">Có thể chuyển model, sửa cấu hình hoặc xóa model không còn dùng.</p>
                                    </div>
                                    <?php if ($editingAiModel): ?>
                                        <a href="admin.php?tab=ai_moderation" class="text-sm font-semibold text-blue-700">Thêm model mới</a>
                                    <?php endif; ?>
                                </div>
                                <?php if (!$aiModels): ?>
                                    <p class="rounded-lg bg-gray-50 p-4 text-sm text-gray-500">Chưa có model nào được lưu.</p>
                                <?php else: ?>
                                    <div class="overflow-x-auto">
                                        <table class="w-full min-w-[720px] text-left text-sm">
                                            <thead class="bg-gray-50 text-xs uppercase text-gray-500">
                                                <tr>
                                                    <th class="p-3">Provider / Model</th>
                                                    <th class="p-3">Endpoint</th>
                                                    <th class="p-3">API key</th>
                                                    <th class="p-3">Trạng thái</th>
                                                    <th class="p-3">Thao tác</th>
                                                </tr>
                                            </thead>
                                            <tbody class="divide-y">
                                            <?php foreach ($aiModels as $savedModel):
                                                $isActiveModel = (int)($aiSettings['active_model_id'] ?? 0) === (int)$savedModel['id'];
                                            ?>
                                                <tr class="align-top">
                                                    <td class="p-3">
                                                        <div class="font-semibold"><?= htmlspecialchars($savedModel['provider']) ?></div>
                                                        <div class="text-gray-600"><?= htmlspecialchars($savedModel['model']) ?></div>
                                                    </td>
                                                    <td class="max-w-xs break-all p-3 text-xs text-gray-600">
                                                        <?= htmlspecialchars($savedModel['endpoint'] ?: 'Endpoint mặc định của provider') ?>
                                                    </td>
                                                    <td class="p-3"><?= !empty($savedModel['api_key_encrypted']) ? 'Đã lưu mã hóa' : 'Chưa có' ?></td>
                                                    <td class="p-3">
                                                        <?= $isActiveModel
                                                            ? '<span class="rounded-full bg-green-100 px-2 py-1 text-xs font-semibold text-green-800">Đang dùng</span>'
                                                            : '<span class="text-gray-500">Đã lưu</span>' ?>
                                                    </td>
                                                    <td class="p-3">
                                                        <div class="flex flex-wrap gap-2">
                                                            <?php if (!$isActiveModel): ?>
                                                                <form method="POST">
                                                                    <input type="hidden" name="tab" value="ai_moderation">
                                                                    <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                                                    <input type="hidden" name="action" value="activate_ai_moderation_model">
                                                                    <input type="hidden" name="ai_model_profile_id" value="<?= (int)$savedModel['id'] ?>">
                                                                    <button class="rounded bg-green-700 px-2.5 py-1.5 text-xs font-semibold text-white">Dùng model</button>
                                                                </form>
                                                            <?php endif; ?>
                                                            <a href="admin.php?tab=ai_moderation&amp;edit_ai_model=<?= (int)$savedModel['id'] ?>"
                                                               class="rounded bg-blue-700 px-2.5 py-1.5 text-xs font-semibold text-white">Sửa</a>
                                                            <form method="POST" onsubmit="return confirm('Xóa model AI này?');">
                                                                <input type="hidden" name="tab" value="ai_moderation">
                                                                <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                                                <input type="hidden" name="action" value="delete_ai_moderation_model">
                                                                <input type="hidden" name="ai_model_profile_id" value="<?= (int)$savedModel['id'] ?>">
                                                                <button class="rounded bg-red-700 px-2.5 py-1.5 text-xs font-semibold text-white">Xóa</button>
                                                            </form>
                                                        </div>
                                                    </td>
                                                </tr>
                                            <?php endforeach; ?>
                                            </tbody>
                                        </table>
                                    </div>
                                <?php endif; ?>
                            </div>
                        </section>

                        <section class="bg-white rounded-xl shadow-sm border p-5">
                            <h2 class="text-lg font-bold text-gray-800">Kiểm tra ảnh nhạy cảm bằng Ollama local</h2>
                            <p class="mt-1 text-sm text-gray-600">
                                Ảnh được gửi tới Ollama đang chạy trên chính máy chủ (loopback), không gửi tới OpenAI/Gemini.
                                Nếu bật mà Ollama/model không sẵn sàng hoặc kết quả không rõ, bài có ảnh sẽ bị từ chối an toàn.
                            </p>
                            <form method="POST" class="mt-4 grid grid-cols-1 gap-4 md:grid-cols-2">
                                <input type="hidden" name="tab" value="ai_moderation">
                                <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                <input type="hidden" name="action" value="save_local_vision_settings">
                                <label class="text-sm font-medium">
                                    Trạng thái nhận diện ảnh
                                    <select name="local_vision_enabled" class="mt-1 block w-full border rounded-lg px-3 py-2">
                                        <option value="0" <?= empty($aiSettings['local_vision_enabled']) ? 'selected' : '' ?>>Tắt</option>
                                        <option value="1" <?= !empty($aiSettings['local_vision_enabled']) ? 'selected' : '' ?>>Bật — từ chối ảnh nhạy cảm</option>
                                    </select>
                                </label>
                                <label class="text-sm font-medium">
                                    Tên model Ollama có hỗ trợ ảnh
                                    <input name="local_vision_model" maxlength="120"
                                           value="<?= htmlspecialchars($aiSettings['local_vision_model'] ?? '') ?>"
                                           placeholder="Ví dụ: qwen2.5vl:3b"
                                           class="mt-1 block w-full border rounded-lg px-3 py-2">
                                </label>
                                <div class="md:col-span-2 rounded-lg bg-amber-50 p-3 text-xs text-amber-900">
                                    Cài Ollama và model vision trên máy chủ API; mặc định backend gọi
                                    <code>http://127.0.0.1:11434</code>. Hãy để endpoint chỉ lắng nghe loopback, không mở Ollama ra Internet.
                                    Việc kiểm tra ảnh chạy đồng bộ lúc đăng/sửa bài và có thể mất thời gian.
                                </div>
                                <div class="md:col-span-2">
                                    <button class="rounded-lg bg-gray-900 px-4 py-2 text-sm font-semibold text-white">
                                        Lưu cấu hình ảnh local
                                    </button>
                                </div>
                            </form>
                        </section>

                        <?php else: ?>
                        <section class="bg-white rounded-xl shadow-sm border p-5">
                            <div class="mb-4">
                                <h2 class="text-lg font-bold text-gray-800">Từ khóa/cụm từ cấm toàn hệ thống</h2>
                                <p class="mt-1 text-sm text-gray-600">
                                    Áp dụng phía server cho bình luận và bài viết. Từ được so khớp không phân biệt hoa/thường,
                                    theo ranh giới từ/cụm từ để hạn chế chặn nhầm bên trong từ dài hơn.
                                </p>
                            </div>
                            <form method="POST" class="mb-4 flex flex-wrap gap-2">
                                <input type="hidden" name="tab" value="ai_moderation">
                                <input type="hidden" name="ai_section" value="manual">
                                <input type="hidden" name="ai_filter_page" value="<?= $contentFilterPage ?>">
                                <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                <input type="hidden" name="action" value="add_content_filter_term">
                                <input name="content_filter_term" required maxlength="120"
                                       placeholder="Nhập từ hoặc cụm từ cần cấm"
                                       class="min-w-[260px] flex-1 border rounded-lg px-3 py-2 text-sm">
                                <button class="rounded-lg bg-gray-900 px-4 py-2 text-sm font-semibold text-white">Thêm từ khóa</button>
                            </form>
                            <form method="POST" enctype="multipart/form-data" class="mb-5 rounded-lg border border-dashed p-4">
                                <input type="hidden" name="tab" value="ai_moderation">
                                <input type="hidden" name="ai_section" value="manual">
                                <input type="hidden" name="ai_filter_page" value="<?= $contentFilterPage ?>">
                                <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                <input type="hidden" name="action" value="import_content_filter_file">
                                <label class="block text-sm font-semibold text-gray-800" for="content-filter-file">
                                    Nhập danh sách từ tệp
                                </label>
                                <p class="mt-1 text-xs text-gray-600">
                                    Hỗ trợ TXT, Word DOCX và PDF có văn bản (không nhận PDF scan cần OCR).
                                    Mỗi dòng là một từ hoặc cụm từ;
                                    danh sách hiện có được giữ lại và mục trùng sẽ tự bỏ qua.
                                    Tối đa 10 MB, 20.000 dòng và 10.000 mục khác nhau.
                                </p>
                                <div class="mt-3 flex flex-wrap items-center gap-3">
                                    <input id="content-filter-file" name="content_filter_file" type="file"
                                           accept=".txt,.docx,.pdf" required
                                           class="block max-w-full text-sm text-gray-700">
                                    <button class="rounded-lg bg-blue-700 px-4 py-2 text-sm font-semibold text-white">
                                        Nhập từ tệp
                                    </button>
                                </div>
                            </form>
                            <?php if (!$contentFilterTerms): ?>
                                <p class="rounded-lg bg-gray-50 p-4 text-sm text-gray-500">Chưa có từ khóa toàn hệ thống.</p>
                            <?php else: ?>
                                <div class="max-h-[60vh] overflow-auto">
                                    <table class="w-full min-w-[420px] text-left text-sm">
                                        <thead class="bg-gray-50 text-xs uppercase text-gray-500">
                                            <tr><th class="p-3">Từ/cụm từ</th><th class="p-3">Ngày thêm</th><th class="p-3">Thao tác</th></tr>
                                        </thead>
                                        <tbody class="divide-y">
                                        <?php foreach ($contentFilterTerms as $filterTerm): ?>
                                            <tr>
                                                <td class="p-3 font-medium"><?= htmlspecialchars($filterTerm['term']) ?></td>
                                                <td class="p-3 text-gray-500"><?= htmlspecialchars($filterTerm['created_at']) ?></td>
                                                <td class="p-3">
                                                    <form method="POST" onsubmit="return confirm('Xóa từ khóa này khỏi danh sách cấm?');">
                                                        <input type="hidden" name="tab" value="ai_moderation">
                                                        <input type="hidden" name="ai_section" value="manual">
                                                        <input type="hidden" name="ai_filter_page" value="<?= $contentFilterPage ?>">
                                                        <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                                        <input type="hidden" name="action" value="delete_content_filter_term">
                                                        <input type="hidden" name="content_filter_term_id" value="<?= (int)$filterTerm['id'] ?>">
                                                        <button class="rounded bg-red-700 px-2.5 py-1.5 text-xs font-semibold text-white">Xóa</button>
                                                    </form>
                                                </td>
                                            </tr>
                                        <?php endforeach; ?>
                                        </tbody>
                                    </table>
                                </div>
                            <?php endif; ?>
                            <?php if ($contentFilterTotalPages > 1): ?>
                                <div class="mt-4 flex flex-wrap items-center justify-between gap-3 border-t pt-4">
                                    <p class="text-sm text-gray-600">
                                        Trang <?= $contentFilterPage ?> / <?= $contentFilterTotalPages ?>
                                        · <?= number_format($contentFilterTotal) ?> từ/cụm từ
                                    </p>
                                    <div class="flex gap-2">
                                        <?php if ($contentFilterPage > 1): ?>
                                            <a href="admin.php?tab=ai_moderation&amp;ai_section=manual&amp;ai_filter_page=<?= $contentFilterPage - 1 ?>"
                                               class="rounded-lg border px-3 py-2 text-sm font-medium hover:bg-gray-50">Trước</a>
                                        <?php endif; ?>
                                        <?php if ($contentFilterPage < $contentFilterTotalPages): ?>
                                            <a href="admin.php?tab=ai_moderation&amp;ai_section=manual&amp;ai_filter_page=<?= $contentFilterPage + 1 ?>"
                                               class="rounded-lg border px-3 py-2 text-sm font-medium hover:bg-gray-50">Tiếp</a>
                                        <?php endif; ?>
                                    </div>
                                </div>
                            <?php elseif ($contentFilterTotal > 0): ?>
                                <p class="mt-3 text-xs text-gray-500">
                                    <?= number_format($contentFilterTotal) ?> từ/cụm từ trong danh sách.
                                </p>
                            <?php endif; ?>
                        </section>

                        <?php endif; ?>
                        <?php if ($aiSection === 'ai'): ?>
                        <section class="bg-white rounded-xl shadow-sm border overflow-hidden">
                            <div class="border-b p-5">
                                <h2 class="text-lg font-bold text-gray-800">Hàng đợi và quyết định AI</h2>
                                <p class="mt-1 text-sm text-gray-600">
                                    Để chạy nền, cấu hình cron trên máy chủ: <code>php backend_api/api/process-ai-moderation.php 20</code>
                                    chạy định kỳ mỗi phút. AI phân loại bài đăng, bình luận và tố cáo; admin vẫn quyết định kết quả cuối cùng.
                                </p>
                            </div>
                            <div class="overflow-x-auto">
                                <table class="w-full min-w-[1000px] text-left text-sm">
                                    <thead class="bg-gray-50 text-xs uppercase text-gray-500">
                                        <tr>
                                            <th class="p-3">Đối tượng</th>
                                            <th class="p-3">Nội dung</th>
                                            <th class="p-3">Rủi ro / nhãn</th>
                                            <th class="p-3">AI / trạng thái</th>
                                            <th class="p-3">Xử lý admin</th>
                                        </tr>
                                    </thead>
                                    <tbody class="divide-y">
                                    <?php foreach ($aiJobs as $job):
                                        $isPostJob = $job['target_type'] === 'post';
                                        $isCommentJob = $job['target_type'] === 'comment';
                                        $jobLabel = $isPostJob ? 'Bài đăng' : ($isCommentJob ? 'Bình luận' : 'Tố cáo');
                                        $jobAuthor = $isPostJob
                                            ? (($job['post_author_name'] ?? 'Người dùng') . ' · ' . ($job['post_author_email'] ?? ''))
                                            : ($isCommentJob
                                                ? (($job['comment_author_name'] ?? 'Người dùng') . ' · ' . ($job['comment_author_email'] ?? ''))
                                                : (($job['report_target_name'] ?? 'Đối tượng') . ' · ' . ($job['report_target_email'] ?? '')));
                                        $jobText = $isPostJob
                                            ? (string)($job['post_content'] ?? 'Bài đăng không còn tồn tại.')
                                            : ($isCommentJob
                                                ? (string)($job['comment_text'] ?? 'Bình luận không còn tồn tại.')
                                                : ('Tố cáo: ' . ($job['report_reason'] ?? 'Đã xóa')
                                                    . ' — ' . ($job['report_description'] ?? ''))
                                            );
                                        $jobCategories = json_decode((string)($job['categories_json'] ?? '[]'), true);
                                    ?>
                                        <tr class="align-top">
                                            <td class="p-3">
                                                <span class="font-semibold"><?= htmlspecialchars($jobLabel) ?> #<?= (int)$job['target_id'] ?></span>
                                                <div class="text-xs text-gray-500">
                                                    <?= htmlspecialchars($jobAuthor) ?>
                                                </div>
                                            </td>
                                            <td class="max-w-lg whitespace-pre-wrap break-words p-3 text-xs">
                                                <?= htmlspecialchars(mb_substr($jobText, 0, 1000)) ?>
                                                <?php if ($isCommentJob && !empty($job['comment_post_content'])): ?>
                                                    <div class="mt-2 border-l-2 border-gray-300 pl-2 text-gray-600">
                                                        Bài đăng liên quan: <?= htmlspecialchars(mb_substr((string)$job['comment_post_content'], 0, 500)) ?>
                                                    </div>
                                                <?php endif; ?>
                                                <?php if (!$isPostJob && !empty($job['reported_post_content'])): ?>
                                                    <div class="mt-2 border-l-2 border-gray-300 pl-2 text-gray-600">
                                                        Bài bị tố cáo: <?= htmlspecialchars(mb_substr((string)$job['reported_post_content'], 0, 500)) ?>
                                                    </div>
                                                <?php endif; ?>
                                            </td>
                                            <td class="p-3">
                                                <div class="font-bold"><?= $job['risk_score'] === null ? '—' : number_format((float)$job['risk_score'] * 100, 1) . '%' ?></div>
                                                <div class="text-xs text-gray-500">
                                                    <?= htmlspecialchars(implode(', ', is_array($jobCategories) ? $jobCategories : [])) ?>
                                                </div>
                                                <div class="mt-1 max-w-xs text-xs text-gray-600"><?= htmlspecialchars($job['explanation'] ?? '') ?></div>
                                            </td>
                                            <td class="p-3">
                                                <?= htmlspecialchars($job['provider'] ? $job['provider'] . ' / ' . $job['model'] : 'Chưa chạy') ?>
                                                <div class="text-xs font-semibold"><?= htmlspecialchars($job['status']) ?></div>
                                                <?php if (!empty($job['last_error'])): ?>
                                                    <div class="mt-1 max-w-xs text-xs text-red-600"><?= htmlspecialchars($job['last_error']) ?></div>
                                                <?php endif; ?>
                                            </td>
                                            <td class="p-3">
                                                <div class="flex flex-wrap gap-2">
                                                <?php
                                                $canReviewResult = in_array($job['status'], ['queued', 'needs_review', 'auto_hidden', 'failed'], true);
                                                $decisions = $canReviewResult
                                                    ? ($isPostJob || $isCommentJob
                                                        ? ['approve' => 'Duyệt', 'hide' => 'Giữ ẩn']
                                                        : ['reviewed' => 'Đã xem tố cáo'])
                                                    : [];
                                                foreach ($decisions as $decision => $label):
                                                ?>
                                                    <form method="POST" onsubmit="return confirm('Xác nhận: <?= htmlspecialchars($label, ENT_QUOTES) ?>?<?= $job['status'] === 'queued' ? ' Mục này chưa được AI kiểm duyệt.' : '' ?>');">
                                                        <input type="hidden" name="tab" value="ai_moderation">
                                                        <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                                        <input type="hidden" name="action" value="review_ai_moderation">
                                                        <input type="hidden" name="job_id" value="<?= (int)$job['id'] ?>">
                                                        <input type="hidden" name="decision" value="<?= htmlspecialchars($decision) ?>">
                                                        <button class="rounded px-2.5 py-1.5 text-xs font-semibold text-white <?= $decision === 'approve' ? 'bg-green-600' : 'bg-gray-700' ?>">
                                                            <?= htmlspecialchars($label) ?>
                                                        </button>
                                                    </form>
                                                <?php endforeach; ?>
                                                <?php if ($job['status'] === 'failed'): ?>
                                                    <form method="POST">
                                                        <input type="hidden" name="tab" value="ai_moderation">
                                                        <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                                        <input type="hidden" name="action" value="review_ai_moderation">
                                                        <input type="hidden" name="job_id" value="<?= (int)$job['id'] ?>">
                                                        <input type="hidden" name="decision" value="retry">
                                                        <button class="rounded bg-blue-600 px-2.5 py-1.5 text-xs font-semibold text-white">
                                                            Chạy lại
                                                        </button>
                                                    </form>
                                                <?php endif; ?>
                                                </div>
                                            </td>
                                        </tr>
                                    <?php endforeach; ?>
                                    <?php if (!$aiJobs): ?>
                                        <tr><td colspan="5" class="p-6 text-center text-gray-500">Không có mục nào cần theo dõi.</td></tr>
                                    <?php endif; ?>
                                    </tbody>
                                </table>
                            </div>
                        </section>

                        <?php endif; ?>
                    </div>
                <?php elseif ($tab === 'settings'): ?>
                    <?php if ($adminRole === 'super_admin'): ?>
                    <div class="mx-auto max-w-5xl space-y-6">
                        <section class="overflow-hidden rounded-2xl border border-gray-200 bg-white shadow-sm">
                            <div class="border-b border-gray-100 bg-gray-50/70 px-5 py-5 md:px-7">
                                <div class="flex items-start gap-4">
                                    <span class="flex h-12 w-12 shrink-0 items-center justify-center rounded-2xl bg-sky-100 text-sky-700"><i class="fa-solid fa-server text-lg"></i></span>
                                    <div>
                                        <h2 class="text-lg font-bold text-gray-900">Cấu hình LiveKit</h2>
                                        <p class="mt-1 text-sm leading-6 text-gray-600">Chọn dùng cấu hình biến môi trường hiện có hoặc chuyển toàn bộ Party, chat voice và voice match sang máy chủ LiveKit tự quản.</p>
                                    </div>
                                </div>
                            </div>
                            <div class="p-5 md:p-7">
                                <div class="mb-6 flex items-center gap-3 rounded-xl bg-sky-50 px-4 py-3 text-sky-900">
                                    <i class="fa-solid fa-circle-info"></i>
                                    <p class="text-sm font-semibold">Nguồn đang chọn: <?= $liveKitSource === 'database' ? 'Máy chủ LiveKit tự quản' : 'Biến môi trường / LiveKit Cloud' ?>.</p>
                                </div>
                                <form method="POST" class="space-y-5">
                                    <input type="hidden" name="tab" value="settings">
                                    <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                    <input type="hidden" name="action" value="save_livekit_settings">
                                    <label class="block text-sm font-semibold text-gray-700">Nguồn cấu hình
                                        <select name="livekit_source" class="mt-2 block w-full rounded-xl border border-gray-300 bg-white px-4 py-3 text-sm font-normal focus:border-sky-500 focus:outline-none focus:ring-2 focus:ring-sky-100">
                                            <option value="environment" <?= $liveKitSource === 'environment' ? 'selected' : '' ?>>Biến môi trường / LiveKit Cloud hiện tại</option>
                                            <option value="database" <?= $liveKitSource === 'database' ? 'selected' : '' ?>>Máy chủ LiveKit tự quản</option>
                                        </select>
                                    </label>
                                    <div class="grid gap-5 md:grid-cols-2">
                                        <label class="block text-sm font-semibold text-gray-700">LiveKit WebSocket URL
                                            <input name="livekit_url" value="<?= htmlspecialchars($liveKitUrl) ?>" maxlength="500" class="mt-2 block w-full rounded-xl border border-gray-300 bg-white px-4 py-3 text-sm font-normal focus:border-sky-500 focus:outline-none focus:ring-2 focus:ring-sky-100" placeholder="wss://livekit.example.com">
                                            <span class="mt-1 block text-xs font-normal text-gray-500">Dùng ws:// hoặc wss://. Cổng HTTP LiveKit được suy ra từ host và port.</span>
                                        </label>
                                        <label class="block text-sm font-semibold text-gray-700">LiveKit API key
                                            <input name="livekit_api_key" value="<?= htmlspecialchars($liveKitApiKey) ?>" maxlength="255" class="mt-2 block w-full rounded-xl border border-gray-300 bg-white px-4 py-3 text-sm font-normal focus:border-sky-500 focus:outline-none focus:ring-2 focus:ring-sky-100" placeholder="API key">
                                        </label>
                                    </div>
                                    <label class="block text-sm font-semibold text-gray-700">LiveKit API secret
                                        <input type="password" name="livekit_api_secret" maxlength="255" autocomplete="new-password" class="mt-2 block w-full rounded-xl border border-gray-300 bg-white px-4 py-3 text-sm font-normal focus:border-sky-500 focus:outline-none focus:ring-2 focus:ring-sky-100" placeholder="<?= $liveKitSecretConfigured ? 'Đã cấu hình — để trống để giữ nguyên' : 'Nhập API secret' ?>">
                                        <span class="mt-1 block text-xs font-normal text-gray-500">Secret không được hiển thị lại. Khi chọn máy chủ tự quản, để trống nếu bạn muốn giữ secret đã lưu.</span>
                                    </label>
                                    <div class="flex flex-col gap-3 border-t border-gray-100 pt-5 sm:flex-row sm:items-center sm:justify-between">
                                        <p class="text-xs leading-5 text-gray-500">Khi lưu máy chủ tự quản, hệ thống sẽ gọi LiveKit ListRooms để kiểm tra API key/secret trước khi áp dụng.</p>
                                        <button type="submit" class="inline-flex shrink-0 items-center justify-center gap-2 rounded-xl bg-sky-700 px-5 py-3 text-sm font-semibold text-white transition hover:bg-sky-800"><i class="fa-solid fa-floppy-disk"></i> Lưu & kiểm tra LiveKit</button>
                                    </div>
                                </form>
                            </div>
                        </section>
                        <section class="overflow-hidden rounded-2xl border <?= $appMaintenanceEnabled ? 'border-amber-200' : 'border-gray-200' ?> bg-white shadow-sm">
                            <div class="border-b border-gray-100 bg-gray-50/70 px-5 py-5 md:px-7">
                                <div class="flex items-start gap-4">
                                    <span class="flex h-12 w-12 shrink-0 items-center justify-center rounded-2xl <?= $appMaintenanceEnabled ? 'bg-amber-100 text-amber-700' : 'bg-emerald-100 text-emerald-700' ?>"><i class="fa-solid <?= $appMaintenanceEnabled ? 'fa-screwdriver-wrench' : 'fa-server' ?> text-lg"></i></span>
                                    <div>
                                        <h2 class="text-lg font-bold text-gray-900">Bảo trì ứng dụng</h2>
                                        <p class="mt-1 text-sm leading-6 text-gray-600">Tạm khóa các thao tác trong app và hiển thị thông báo tiếng Anh trong khi bạn cập nhật ví hoặc bảo trì hệ thống.</p>
                                    </div>
                                </div>
                            </div>
                            <div class="p-5 md:p-7">
                                <div class="mb-6 flex items-center gap-3 rounded-xl <?= $appMaintenanceEnabled ? 'bg-amber-50 text-amber-900' : 'bg-emerald-50 text-emerald-900' ?> px-4 py-3">
                                    <i class="fa-solid <?= $appMaintenanceEnabled ? 'fa-triangle-exclamation' : 'fa-circle-check' ?>"></i>
                                    <p class="text-sm font-semibold"><?= $appMaintenanceEnabled ? 'Đang bảo trì — người dùng sẽ thấy màn hình thông báo.' : 'Đang hoạt động — người dùng có thể sử dụng ứng dụng.' ?></p>
                                </div>
                                <form id="appMaintenanceForm" method="POST" class="space-y-5">
                                    <input type="hidden" name="tab" value="settings">
                                    <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                    <input type="hidden" name="action" value="save_app_maintenance">
                                    <label class="flex cursor-pointer items-center justify-between gap-4 rounded-xl border border-gray-200 p-4 transition hover:border-amber-300">
                                        <span>
                                            <span class="block text-sm font-semibold text-gray-900">Chế độ bảo trì</span>
                                            <span class="mt-1 block text-xs text-gray-500">Chỉ super admin có thể bật hoặc tắt. Gạt công tắc để lưu trạng thái ngay.</span>
                                        </span>
                                            <span class="relative inline-flex shrink-0 items-center">
                                            <input type="hidden" name="maintenance_enabled" value="0">
                                            <input id="maintenanceEnabledToggle" type="checkbox" name="maintenance_enabled" value="1" <?= $appMaintenanceEnabled ? 'checked' : '' ?> class="peer sr-only">
                                            <span id="maintenanceToggleTrack" class="h-7 w-12 rounded-full transition peer-focus-visible:ring-4 peer-focus-visible:ring-emerald-100" style="background-color: <?= $appMaintenanceEnabled ? '#10b981' : '#d1d5db' ?>"></span>
                                            <span id="maintenanceToggleThumb" class="absolute left-1 h-5 w-5 rounded-full bg-white shadow transition" style="transform: <?= $appMaintenanceEnabled ? 'translateX(1.25rem)' : 'translateX(0)' ?>"></span>
                                        </span>
                                    </label>
                                    <label class="block text-sm font-semibold text-gray-700">Thông báo tiếng Anh cho người dùng
                                        <textarea name="maintenance_message" maxlength="500" rows="3" class="mt-2 block w-full rounded-xl border border-gray-300 bg-white px-4 py-3 text-sm font-normal leading-6 focus:border-amber-500 focus:outline-none focus:ring-2 focus:ring-amber-100" placeholder="We are performing scheduled maintenance. Please try again soon."><?= htmlspecialchars($appMaintenanceMessage) ?></textarea>
                                        <span class="mt-1 block text-xs font-normal text-gray-500">Tối đa 500 ký tự. Nếu để trống, app sẽ dùng thông báo bảo trì mặc định.</span>
                                    </label>
                                    <div class="flex flex-col gap-3 border-t border-gray-100 pt-5 sm:flex-row sm:items-center sm:justify-between">
                                        <p class="text-xs leading-5 text-gray-500">App kiểm tra trạng thái định kỳ và tự tải lại giao diện sau khi bảo trì kết thúc. Máy chủ cần tiếp tục chạy để gửi trạng thái.</p>
                                        <button type="submit" class="inline-flex shrink-0 items-center justify-center gap-2 rounded-xl <?= $appMaintenanceEnabled ? 'bg-amber-600 hover:bg-amber-700' : 'bg-gray-900 hover:bg-black' ?> px-5 py-3 text-sm font-semibold text-white transition"><i class="fa-solid fa-floppy-disk"></i> Lưu cài đặt</button>
                                    </div>
                                </form>
                            </div>
                        </section>
                    </div>
                    <?php endif; ?>
                <?php elseif ($tab === 'ledger'): ?>
                    <div class="bg-white rounded-xl shadow-sm border overflow-x-auto">
                        <div class="p-5 border-b">
                            <h2 class="font-bold text-lg">Sổ cái điều chỉnh VPC của quản trị viên</h2>
                            <p class="text-sm text-gray-500 mt-1">Các giao dịch cũ chưa được dựng lại vào sổ cái vì không có đủ lịch sử số dư đáng tin cậy.</p>
                        </div>
                        <table class="w-full text-left min-w-[900px]">
                            <thead class="bg-gray-50 text-xs uppercase text-gray-500"><tr>
                                <th class="p-3">Thời gian</th><th class="p-3">Người dùng</th><th class="p-3">Biến động</th>
                                <th class="p-3">Số dư trước/sau</th><th class="p-3">Lý do</th><th class="p-3">Admin</th>
                            </tr></thead>
                            <tbody class="divide-y">
                            <?php foreach ($ledgerEntries as $entry): ?>
                                <tr>
                                    <td class="p-3 text-xs"><?= htmlspecialchars($entry['created_at']) ?></td>
                                    <td class="p-3"><?= htmlspecialchars($entry['full_name'] ?? 'Deleted user') ?><div class="text-xs text-gray-500"><?= htmlspecialchars($entry['email'] ?? '') ?></div></td>
                                    <td class="p-3 font-bold <?= (int)$entry['amount_delta'] < 0 ? 'text-red-600' : 'text-green-600' ?>"><?= (int)$entry['amount_delta'] > 0 ? '+' : '' ?><?= number_format((int)$entry['amount_delta']) ?> VPC</td>
                                    <td class="p-3"><?= number_format((int)$entry['balance_before']) ?> → <?= number_format((int)$entry['balance_after']) ?></td>
                                    <td class="p-3"><?= htmlspecialchars($entry['reason']) ?></td>
                                    <td class="p-3"><?= htmlspecialchars($entry['admin_name'] ?? 'System') ?></td>
                                </tr>
                            <?php endforeach; ?>
                            <?php if (!$ledgerEntries): ?><tr><td class="p-5 text-gray-500" colspan="6">Chưa có điều chỉnh nào.</td></tr><?php endif; ?>
                            </tbody>
                        </table>
                    </div>
                <?php elseif ($tab === 'shop'): ?>
                    <div class="bg-white rounded-xl shadow-sm border overflow-x-auto">
                        <div class="p-5 border-b"><h2 class="font-bold text-lg">Catalog vật phẩm</h2><p class="text-sm text-gray-500">Tắt vật phẩm sẽ ẩn khỏi shop; đồ đã mua của người dùng không bị xóa.</p></div>
                        <form method="POST" class="p-5 border-b flex flex-wrap gap-3 items-end">
                            <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                            <input type="hidden" name="action" value="create_shop_item">
                            <label class="text-xs">Tên<input name="name" required maxlength="255" class="block border rounded px-2 py-2"></label>
                            <label class="text-xs">Loại<select name="type" class="block border rounded px-2 py-2"><option value="profile_frame">Khung</option><option value="avatar">Avatar</option></select></label>
                            <label class="text-xs">Mã khung hoặc HTTPS URL ảnh<input name="image_url" required maxlength="255" class="block border rounded px-2 py-2 min-w-64"></label>
                            <label class="text-xs">Giá VPC<input type="number" min="0" name="price_coins" value="100" required class="block border rounded px-2 py-2 w-28"></label>
                            <button class="px-4 py-2 rounded bg-red-500 text-white">Thêm vật phẩm</button>
                        </form>
                        <table class="w-full text-left min-w-[850px]">
                            <thead class="bg-gray-50 text-xs uppercase text-gray-500"><tr><th class="p-3">ID</th><th class="p-3">Tên</th><th class="p-3">Loại</th><th class="p-3">Giá VPC</th><th class="p-3">Trạng thái</th><th class="p-3">Lưu</th><th class="p-3">Thao tác</th></tr></thead>
                            <tbody class="divide-y">
                            <?php foreach ($shopItems as $item): ?>
                                <tr>
                                    <td class="p-3">#<?= (int)$item['id'] ?></td>
                                    <td class="p-3">
                                        <form id="shop-edit-<?= (int)$item['id'] ?>" method="POST">
                                            <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                            <input type="hidden" name="action" value="save_shop_item">
                                            <input type="hidden" name="item_id" value="<?= (int)$item['id'] ?>">
                                        </form>
                                        <input form="shop-edit-<?= (int)$item['id'] ?>" name="name" required maxlength="255" value="<?= htmlspecialchars($item['name']) ?>" class="border rounded px-2 py-1">
                                    </td>
                                    <td class="p-3"><?= htmlspecialchars($item['type']) ?></td>
                                    <td class="p-3"><input form="shop-edit-<?= (int)$item['id'] ?>" type="number" min="0" name="price_coins" value="<?= (int)$item['price_coins'] ?>" class="w-24 border rounded px-2 py-1"></td>
                                    <td class="p-3">
                                        <form id="shop-toggle-<?= (int)$item['id'] ?>" method="POST">
                                            <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                            <input type="hidden" name="action" value="toggle_shop_item">
                                            <input type="hidden" name="item_id" value="<?= (int)$item['id'] ?>">
                                            <button class="px-3 py-1 rounded text-xs text-white <?= $item['is_active'] ? 'bg-green-600' : 'bg-gray-500' ?>"><?= $item['is_active'] ? 'Đang bán' : 'Đã tắt' ?></button>
                                        </form>
                                    </td>
                                    <td class="p-3"><button form="shop-edit-<?= (int)$item['id'] ?>" class="px-3 py-1 rounded bg-blue-600 text-white text-xs">Lưu</button></td>
                                    <td class="p-3">
                                        <form method="POST" onsubmit="return confirm('Xóa vĩnh viễn vật phẩm #<?= (int)$item['id'] ?> khỏi catalog? Vật phẩm đã mua hoặc đang trang bị sẽ không thể xóa.');">
                                            <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                            <input type="hidden" name="action" value="delete_shop_item">
                                            <input type="hidden" name="item_id" value="<?= (int)$item['id'] ?>">
                                            <button type="submit" class="px-3 py-1 rounded bg-gray-900 text-white text-xs hover:bg-black">Xóa</button>
                                        </form>
                                    </td>
                                </tr>
                            <?php endforeach; ?>
                            </tbody>
                        </table>
                    </div>
                <?php elseif ($tab === 'devices'): ?>
                    <section class="bg-white rounded-xl shadow-sm border border-gray-100 p-5 mb-6">
                        <div class="mb-4">
                            <h2 class="font-bold text-lg text-gray-800">Giới hạn tài khoản theo thiết bị</h2>
                            <p class="text-sm text-gray-500 mt-1">
                                Mặc định đang tắt. ID được tạo riêng trong app; cài lại app hoặc xóa dữ liệu có thể tạo ID mới.
                            </p>
                        </div>
                        <form method="POST" class="flex flex-wrap items-end gap-4">
                            <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                            <input type="hidden" name="tab" value="devices">
                            <input type="hidden" name="action" value="save_device_policy">
                            <label class="text-sm">
                                <span class="block mb-1 font-medium">Áp dụng giới hạn</span>
                                <select name="enforcement_enabled" class="border rounded-lg px-3 py-2">
                                    <option value="0" <?= !$devicePolicy['enforcement_enabled'] ? 'selected' : '' ?>>Tắt, chỉ ghi nhận</option>
                                    <option value="1" <?= $devicePolicy['enforcement_enabled'] ? 'selected' : '' ?>>Bật giới hạn đăng ký</option>
                                </select>
                            </label>
                            <label class="text-sm">
                                <span class="block mb-1 font-medium">Tài khoản tối đa trên một thiết bị</span>
                                <input type="number" name="max_accounts" min="1" max="20" required
                                       value="<?= (int)$devicePolicy['max_accounts'] ?>"
                                       class="border rounded-lg px-3 py-2 w-32">
                            </label>
                            <button class="px-4 py-2 bg-gray-900 text-white rounded-lg">Lưu chính sách</button>
                        </form>
                        <p class="text-xs text-amber-700 mt-3">
                            Khi bật, tài khoản mới tạo bằng email hoặc đăng nhập xã hội sẽ bị từ chối nếu vượt ngưỡng.
                            Các tài khoản hiện có vẫn đăng nhập được bằng phiên bản app đã gửi ID thiết bị.
                        </p>
                    </section>

                    <section class="bg-white rounded-xl shadow-sm border border-gray-100 overflow-hidden">
                        <div class="p-5 border-b flex flex-wrap items-end justify-between gap-4">
                            <div>
                                <h2 class="font-bold text-lg text-gray-800">Thiết bị đã ghi nhận</h2>
                                <p class="text-sm text-gray-500">
                                    <?= $totalDevices === 0 ? 'Chưa có thiết bị.' : 'Tổng ' . number_format($totalDevices) . ' thiết bị · Trang ' . $devicePage . ' / ' . $totalDevicePages ?>
                                </p>
                            </div>
                            <form method="GET" class="flex flex-wrap gap-2">
                                <input type="hidden" name="tab" value="devices">
                                <input type="text" name="device_search" value="<?= htmlspecialchars($deviceSearch) ?>"
                                       placeholder="Tìm ID, tên hoặc email" class="border rounded-lg px-3 py-2 text-sm">
                                <button class="px-4 py-2 bg-gray-800 text-white rounded-lg text-sm">Tìm</button>
                                <?php if ($deviceSearch !== ''): ?>
                                    <a href="admin.php?tab=devices" class="px-3 py-2 bg-gray-200 text-gray-700 rounded-lg text-sm">Xóa lọc</a>
                                <?php endif; ?>
                            </form>
                        </div>
                        <div class="overflow-x-auto">
                            <table class="w-full text-left min-w-[900px]">
                                <thead class="bg-gray-50 text-xs uppercase text-gray-500">
                                    <tr>
                                        <th class="p-3">ID cài đặt</th>
                                        <th class="p-3">Tài khoản</th>
                                        <th class="p-3">Hoạt động gần nhất</th>
                                        <th class="p-3">Trạng thái</th>
                                        <th class="p-3">Thao tác</th>
                                    </tr>
                                </thead>
                                <tbody class="divide-y text-sm">
                                <?php foreach ($deviceRows as $device): ?>
                                    <tr>
                                        <td class="p-3 font-mono text-xs"><?= htmlspecialchars($device['device_id']) ?></td>
                                        <td class="p-3">
                                            <span class="font-semibold"><?= (int)$device['account_count'] ?> tài khoản</span>
                                            <div class="text-xs text-gray-500 max-w-md break-words">
                                                <?= htmlspecialchars($device['accounts'] ?: 'Chưa liên kết tài khoản') ?>
                                            </div>
                                        </td>
                                        <td class="p-3 text-xs text-gray-600">
                                            <?= htmlspecialchars($device['last_seen_at']) ?>
                                            <div class="text-gray-400">Đầu tiên: <?= htmlspecialchars($device['first_seen_at']) ?></div>
                                        </td>
                                        <td class="p-3">
                                            <?php if ((int)$device['is_blocked'] === 1): ?>
                                                <span class="px-2 py-1 bg-red-100 text-red-700 rounded-full text-xs font-semibold">Đã khóa</span>
                                                <div class="text-xs text-gray-500 mt-1"><?= htmlspecialchars($device['block_reason'] ?? '') ?></div>
                                            <?php else: ?>
                                                <span class="px-2 py-1 bg-green-100 text-green-700 rounded-full text-xs font-semibold">Hoạt động</span>
                                            <?php endif; ?>
                                        </td>
                                        <td class="p-3">
                                            <form method="POST" class="flex flex-wrap items-center gap-2"
                                                  onsubmit="return confirm('Xác nhận <?= (int)$device['is_blocked'] === 1 ? 'mở khóa' : 'khóa' ?> thiết bị này?');">
                                                <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                                <input type="hidden" name="tab" value="devices">
                                                <input type="hidden" name="action" value="set_device_status">
                                                <input type="hidden" name="device_id" value="<?= htmlspecialchars($device['device_id']) ?>">
                                                <input type="hidden" name="is_blocked" value="<?= (int)$device['is_blocked'] === 1 ? 0 : 1 ?>">
                                                <?php if ((int)$device['is_blocked'] !== 1): ?>
                                                    <input type="text" name="reason" required maxlength="500" placeholder="Lý do khóa"
                                                           class="border rounded px-2 py-1 text-xs w-36">
                                                <?php endif; ?>
                                                <button class="px-3 py-1.5 rounded text-xs font-semibold text-white <?= (int)$device['is_blocked'] === 1 ? 'bg-green-600' : 'bg-red-600' ?>">
                                                    <?= (int)$device['is_blocked'] === 1 ? 'Mở khóa' : 'Khóa thiết bị' ?>
                                                </button>
                                            </form>
                                        </td>
                                    </tr>
                                <?php endforeach; ?>
                                <?php if (!$deviceRows): ?>
                                    <tr><td colspan="5" class="p-6 text-center text-gray-500">Không tìm thấy thiết bị phù hợp.</td></tr>
                                <?php endif; ?>
                                </tbody>
                            </table>
                        </div>
                        <?php if ($totalDevicePages > 1): ?>
                            <div class="p-4 border-t flex justify-between items-center">
                                <span class="text-sm text-gray-500">Trang <?= $devicePage ?> / <?= $totalDevicePages ?></span>
                                <div class="flex gap-2">
                                    <?php if ($devicePage > 1): ?>
                                        <a href="admin.php?<?= htmlspecialchars(http_build_query([
                                            'tab' => 'devices',
                                            'device_search' => $deviceSearch,
                                            'device_page' => $devicePage - 1,
                                        ])) ?>" class="px-3 py-1.5 bg-gray-200 rounded text-sm">Trước</a>
                                    <?php endif; ?>
                                    <?php if ($devicePage < $totalDevicePages): ?>
                                        <a href="admin.php?<?= htmlspecialchars(http_build_query([
                                            'tab' => 'devices',
                                            'device_search' => $deviceSearch,
                                            'device_page' => $devicePage + 1,
                                        ])) ?>" class="px-3 py-1.5 bg-gray-200 rounded text-sm">Sau</a>
                                    <?php endif; ?>
                                </div>
                            </div>
                        <?php endif; ?>
                    </section>
                <?php elseif ($tab === 'admins'): ?>
                    <div class="bg-white rounded-xl shadow-sm border overflow-x-auto">
                        <div class="p-5 border-b"><h2 class="font-bold text-lg">Quản trị viên và vai trò</h2><p class="text-sm text-gray-500">Mỗi vai trò chỉ được phép truy cập các khu vực cần thiết.</p></div>
                        <table class="w-full text-left min-w-[700px]">
                            <thead class="bg-gray-50 text-xs uppercase text-gray-500"><tr><th class="p-3">Admin</th><th class="p-3">Vai trò</th><th class="p-3">Trạng thái</th><th class="p-3">Cập nhật quyền</th></tr></thead>
                            <tbody class="divide-y">
                            <?php foreach ($adminRows as $admin): ?>
                                <tr>
                                    <td class="p-3"><?= htmlspecialchars($admin['full_name']) ?><div class="text-xs text-gray-500"><?= htmlspecialchars($admin['email']) ?></div></td>
                                    <td class="p-3"><?= htmlspecialchars(str_replace('_', ' ', $admin['admin_role'])) ?></td>
                                    <td class="p-3"><?= $admin['is_active'] ? 'Hoạt động' : 'Đã khóa' ?></td>
                                    <td class="p-3">
                                        <?php if ((int)$admin['id'] !== (int)$_SESSION['admin_id']): ?>
                                            <form method="POST" class="flex gap-2">
                                                <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                                                <input type="hidden" name="action" value="set_admin_role">
                                                <input type="hidden" name="user_id" value="<?= (int)$admin['id'] ?>">
                                                <select name="admin_role" class="border rounded px-2 py-1">
                                                    <?php foreach (['super_admin', 'moderator', 'finance', 'support'] as $role): ?>
                                                        <option value="<?= $role ?>" <?= $role === $admin['admin_role'] ? 'selected' : '' ?>><?= htmlspecialchars(str_replace('_', ' ', $role)) ?></option>
                                                    <?php endforeach; ?>
                                                    <option value="remove">Thu hồi admin</option>
                                                </select>
                                                <button class="px-3 py-1 bg-blue-600 text-white rounded text-xs">Lưu</button>
                                            </form>
                                        <?php else: ?><span class="text-xs text-gray-500">Không thể tự đổi quyền</span><?php endif; ?>
                                    </td>
                                </tr>
                            <?php endforeach; ?>
                            </tbody>
                        </table>
                    </div>
                <?php elseif ($tab === 'audit'): ?>
                    <div class="bg-white rounded-xl shadow-sm border overflow-x-auto">
                        <div class="p-5 border-b"><h2 class="font-bold text-lg">Nhật ký hoạt động quản trị</h2><p class="text-sm text-gray-500">100 thao tác gần nhất.</p></div>
                        <table class="w-full text-left min-w-[800px]">
                            <thead class="bg-gray-50 text-xs uppercase text-gray-500"><tr><th class="p-3">Thời gian</th><th class="p-3">Admin</th><th class="p-3">Thao tác</th><th class="p-3">Đối tượng</th><th class="p-3">Chi tiết</th></tr></thead>
                            <tbody class="divide-y">
                            <?php foreach ($auditRows as $entry): ?>
                                <tr>
                                    <td class="p-3 text-xs"><?= htmlspecialchars($entry['created_at']) ?></td>
                                    <td class="p-3"><?= htmlspecialchars($entry['admin_name'] ?? 'Removed admin') ?></td>
                                    <td class="p-3"><?= htmlspecialchars($entry['action']) ?></td>
                                    <td class="p-3"><?= htmlspecialchars($entry['entity_type'] . ' #' . ($entry['entity_id'] ?? '-')) ?></td>
                                    <td class="p-3 text-xs"><?= htmlspecialchars($entry['details_json'] ?? '') ?></td>
                                </tr>
                            <?php endforeach; ?>
                            <?php if (!$auditRows): ?><tr><td colspan="5" class="p-5 text-gray-500">Chưa có nhật ký.</td></tr><?php endif; ?>
                            </tbody>
                        </table>
                    </div>
                <?php endif; ?>
            </main>
        </div>
    </div>

    <!-- ADD USER MODAL -->
    <div id="addUserModal" class="fixed inset-0 bg-black bg-opacity-50 hidden items-center justify-center z-50 px-4">
        <div class="bg-white rounded-xl shadow-2xl w-full max-w-md p-6">
            <div class="flex justify-between items-center mb-4 border-b pb-3">
                <h3 class="text-lg font-bold text-gray-800">Thêm Người Dùng Mới</h3>
                <button onclick="closeAddModal()" class="text-gray-400 hover:text-gray-600 text-xl font-bold">&times;</button>
            </div>
            <form method="POST" class="space-y-4">
                <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                <input type="hidden" name="action" value="create_user">
                <div>
                    <label class="block text-xs font-semibold text-gray-700 uppercase mb-1">Họ Tên</label>
                    <input type="text" name="full_name" required class="w-full px-3 py-2 border rounded-lg text-sm focus:ring-2 focus:ring-red-500 focus:outline-none">
                </div>
                <div>
                    <label class="block text-xs font-semibold text-gray-700 uppercase mb-1">Email</label>
                    <input type="email" name="email" required class="w-full px-3 py-2 border rounded-lg text-sm focus:ring-2 focus:ring-red-500 focus:outline-none">
                </div>
                <div>
                    <label class="block text-xs font-semibold text-gray-700 uppercase mb-1">Mật khẩu</label>
                    <input type="password" name="password" required class="w-full px-3 py-2 border rounded-lg text-sm focus:ring-2 focus:ring-red-500 focus:outline-none">
                </div>
                <div class="grid grid-cols-2 gap-4">
                    <div>
                        <label class="block text-xs font-semibold text-gray-700 uppercase mb-1">Vai Trò</label>
                        <select name="role" class="w-full px-3 py-2 border rounded-lg text-sm focus:ring-2 focus:ring-red-500 focus:outline-none">
                            <option value="user">User</option>
                            <?php if (adminHasPermission($adminRole, 'admins')): ?><option value="admin">Admin (support role)</option><?php endif; ?>
                        </select>
                    </div>
                    <div>
                        <label class="block text-xs font-semibold text-gray-700 uppercase mb-1">Giới Tính</label>
                        <select name="gender" class="w-full px-3 py-2 border rounded-lg text-sm focus:ring-2 focus:ring-red-500 focus:outline-none">
                            <option value="male">Male</option>
                            <option value="female">Female</option>
                            <option value="other">Other</option>
                        </select>
                    </div>
                </div>
                <div>
                    <label class="block text-xs font-semibold text-gray-700 uppercase mb-1">Số Xu Ban Đầu</label>
                    <input type="number" name="coins" value="10" class="w-full px-3 py-2 border rounded-lg text-sm focus:ring-2 focus:ring-red-500 focus:outline-none">
                </div>
                <div class="flex justify-end gap-2 pt-3 border-t">
                    <button type="button" onclick="closeAddModal()" class="px-4 py-2 bg-gray-200 text-gray-700 rounded-lg text-sm font-semibold hover:bg-gray-300">Hủy</button>
                    <button type="submit" class="px-4 py-2 bg-red-500 text-white rounded-lg text-sm font-semibold hover:bg-red-600">Thêm Mới</button>
                </div>
            </form>
        </div>
    </div>

    <!-- EDIT USER MODAL -->
    <div id="editUserModal" class="fixed inset-0 bg-black bg-opacity-50 hidden items-center justify-center z-50 px-4">
        <div class="bg-white rounded-xl shadow-2xl w-full max-w-md p-6">
            <div class="flex justify-between items-center mb-4 border-b pb-3">
                <h3 class="text-lg font-bold text-gray-800">Chỉnh Sửa Người Dùng</h3>
                <button onclick="closeEditModal()" class="text-gray-400 hover:text-gray-600 text-xl font-bold">&times;</button>
            </div>
            <form method="POST" class="space-y-4">
                <input type="hidden" name="csrf_token" value="<?= htmlspecialchars($csrfToken) ?>">
                <input type="hidden" name="action" value="edit_user">
                <input type="hidden" name="user_id" id="edit_user_id">
                <div>
                    <label class="block text-xs font-semibold text-gray-700 uppercase mb-1">Họ Tên</label>
                    <input type="text" name="full_name" id="edit_full_name" required class="w-full px-3 py-2 border rounded-lg text-sm focus:ring-2 focus:ring-red-500 focus:outline-none">
                </div>
                <div>
                    <label class="block text-xs font-semibold text-gray-700 uppercase mb-1">Email</label>
                    <input type="email" name="email" id="edit_email" required class="w-full px-3 py-2 border rounded-lg text-sm focus:ring-2 focus:ring-red-500 focus:outline-none">
                </div>
                <div>
                        <label class="block text-xs font-semibold text-gray-700 uppercase mb-1">Giới Tính</label>
                        <select name="gender" id="edit_gender" class="w-full px-3 py-2 border rounded-lg text-sm focus:ring-2 focus:ring-red-500 focus:outline-none">
                            <option value="male">Male</option>
                            <option value="female">Female</option>
                            <option value="other">Other</option>
                        </select>
                </div>
                <div class="flex justify-end gap-2 pt-3 border-t">
                    <button type="button" onclick="closeEditModal()" class="px-4 py-2 bg-gray-200 text-gray-700 rounded-lg text-sm font-semibold hover:bg-gray-300">Hủy thẻ chỉnh sửa</button>
                    <button type="submit" class="px-4 py-2 bg-yellow-500 text-white rounded-lg text-sm font-semibold hover:bg-yellow-600">Lưu Thay Đổi</button>
                </div>
            </form>
        </div>
    </div>

    <script>
        function toggleSidebar() {
            const sidebar = document.getElementById('sidebar');
            const backdrop = document.getElementById('sidebarBackdrop');
            sidebar.classList.toggle('-translate-x-full');
            backdrop.classList.toggle('hidden');
        }
        function openAddModal() {
            const modal = document.getElementById('addUserModal');
            modal.classList.remove('hidden');
            modal.style.display = 'flex';
        }
        function closeAddModal() {
            const modal = document.getElementById('addUserModal');
            modal.style.display = 'none';
            modal.classList.add('hidden');
        }
        function openEditModal(user) {
            document.getElementById('edit_user_id').value = user.id;
            document.getElementById('edit_full_name').value = user.full_name || '';
            document.getElementById('edit_email').value = user.email || '';
            document.getElementById('edit_gender').value = user.gender || 'other';

            const modal = document.getElementById('editUserModal');
            modal.classList.remove('hidden');
            modal.style.display = 'flex';
        }
        function closeEditModal() {
            const modal = document.getElementById('editUserModal');
            modal.style.display = 'none';
            modal.classList.add('hidden');
        }

        const appMaintenanceForm = document.getElementById('appMaintenanceForm');
        if (appMaintenanceForm) {
            const maintenanceToggle = appMaintenanceForm.querySelector(
                'input[type="checkbox"][name="maintenance_enabled"]'
            );
            if (maintenanceToggle) {
                const maintenanceTrack = document.getElementById('maintenanceToggleTrack');
                const maintenanceThumb = document.getElementById('maintenanceToggleThumb');
                const syncMaintenanceToggle = () => {
                    const enabled = maintenanceToggle.checked;
                    if (maintenanceTrack) {
                        maintenanceTrack.style.backgroundColor = enabled ? '#10b981' : '#d1d5db';
                    }
                    if (maintenanceThumb) {
                        maintenanceThumb.style.transform = enabled ? 'translateX(1.25rem)' : 'translateX(0)';
                    }
                };

                syncMaintenanceToggle();
                maintenanceToggle.addEventListener('change', () => {
                    syncMaintenanceToggle();
                    if (maintenanceToggle.checked && !confirm(
                        'Bật bảo trì sẽ tạm dừng thao tác trong app cho tất cả người dùng. Tiếp tục?'
                    )) {
                        maintenanceToggle.checked = false;
                        syncMaintenanceToggle();
                        return;
                    }
                    appMaintenanceForm.requestSubmit();
                });
            }
        }
    </script>
<?php endif; ?>

</body>
</html>
