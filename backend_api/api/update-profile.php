<?php
require_once '../config/cors.php';
require_once '../config/database.php';
require_once __DIR__ . '/libs/ApiAuth.php';
require_once __DIR__ . '/libs/UserProfileMedia.php';
require_once __DIR__ . '/libs/ProfileExtras.php';

$database = new Database();
$db = $database->getConnection();
$authenticatedUserId = authenticateApiUser($db);
ensureUserProfileMediaSchema($db);
ensurePublicUserIdentitySchema($db);
ensureUserProfileDetailsSchema($db);

// Get posted data
$data = json_decode(file_get_contents("php://input"));

if (!is_object($data)) {
    http_response_code(400);
    echo json_encode([
        "success" => false,
        "message" => "Invalid request payload."
    ]);
    exit();
}

$userId = isset($data->user_id) ? (int)$data->user_id : $authenticatedUserId;
if ($userId <= 0) {
    http_response_code(400);
    echo json_encode(["success" => false, "message" => "User ID is required."]);
    exit();
}
if ($userId !== $authenticatedUserId) {
    http_response_code(403);
    echo json_encode(["success" => false, "message" => "You are not allowed to update this profile."]);
    exit();
}

try {
    $fields = [];
    $params = [];

    if (isset($data->full_name)) {
        $fields[] = "full_name = :full_name";
        $params[":full_name"] = trim($data->full_name);
    }
    if (isset($data->phone)) {
        $fields[] = "phone = :phone";
        $params[":phone"] = trim($data->phone);
    }
    if (isset($data->gender)) {
        $fields[] = "gender = :gender";
        $params[":gender"] = $data->gender;
    }
    if (isset($data->date_of_birth)) {
        $fields[] = "date_of_birth = :date_of_birth";
        $params[":date_of_birth"] = $data->date_of_birth;
    }
    if (isset($data->bio)) {
        $fields[] = "bio = :bio";
        $params[":bio"] = trim($data->bio);
    }
    if (isset($data->location)) {
        $fields[] = "location = :location";
        $params[":location"] = trim($data->location);
    }
    if (isset($data->latitude)) {
        $fields[] = "latitude = :latitude";
        $params[":latitude"] = $data->latitude;
    }
    if (isset($data->longitude)) {
        $fields[] = "longitude = :longitude";
        $params[":longitude"] = $data->longitude;
    }

    $detailKeys = [
        'education',
        'height_cm',
        'marital_status',
        'interests',
        'show_education',
        'show_height',
        'show_marital_status',
        'show_interests',
        'profile_theme',
        'profile_effect',
    ];
    $submittedKeys = array_keys(get_object_vars($data));
    $updatesDetails = count(array_intersect($detailKeys, $submittedKeys)) > 0;
    if (empty($fields) && !$updatesDetails) {
        http_response_code(400);
        echo json_encode([
            "success" => false,
            "message" => "No fields to update."
        ]);
        exit();
    }

    $db->beginTransaction();
    if ($fields !== []) {
        $query = "UPDATE users SET " . implode(", ", $fields) . ", updated_at = NOW() WHERE id = :id";
        $params[":id"] = $userId;
        $db->prepare($query)->execute($params);
    }

    if ($updatesDetails) {
        $details = getUserProfileDetails($db, $userId);
        $textFields = [
            'education' => 160,
            'marital_status' => 32,
            'interests' => 500,
        ];
        foreach ($textFields as $field => $maxLength) {
            if (!property_exists($data, $field)) {
                continue;
            }
            $value = $data->$field;
            if ($value !== null && !is_string($value)) {
                throw new InvalidArgumentException("$field must be text or null.");
            }
            $value = $value === null ? '' : trim($value);
            if (profileFieldLength($value) > $maxLength) {
                throw new InvalidArgumentException("$field is too long.");
            }
            $details[$field] = $value === '' ? null : $value;
        }

        if (property_exists($data, 'height_cm')) {
            $height = $data->height_cm;
            if ($height === null || $height === '') {
                $details['height_cm'] = null;
            } elseif (
                filter_var($height, FILTER_VALIDATE_INT) === false
                || (int)$height < 100
                || (int)$height > 250
            ) {
                throw new InvalidArgumentException('Height must be between 100 and 250 cm.');
            } else {
                $details['height_cm'] = (int)$height;
            }
        }

        $validMaritalStatuses = [
            'single',
            'in_relationship',
            'married',
            'divorced',
            'widowed',
            'other',
        ];
        if (
            $details['marital_status'] !== null
            && !in_array($details['marital_status'], $validMaritalStatuses, true)
        ) {
            throw new InvalidArgumentException('Choose a valid marital status.');
        }

        $validProfileThemes = [
            'classic',
            'rainbow',
            'christmas',
            'valentine',
            'halloween',
            'lunar_new_year',
            'ocean',
            'spring',
        ];
        if (property_exists($data, 'profile_theme')) {
            if (
                !is_string($data->profile_theme)
                || !in_array($data->profile_theme, $validProfileThemes, true)
            ) {
                throw new InvalidArgumentException('Choose a valid profile theme.');
            }
            $details['profile_theme'] = $data->profile_theme;
        }

        $validProfileEffects = [
            'none',
            'sparkles',
            'snowfall',
            'hearts',
            'falling_leaves',
            'confetti',
        ];
        if (property_exists($data, 'profile_effect')) {
            if (
                !is_string($data->profile_effect)
                || !in_array($data->profile_effect, $validProfileEffects, true)
            ) {
                throw new InvalidArgumentException('Choose a valid profile effect.');
            }
            $details['profile_effect'] = $data->profile_effect;
        }

        $visibilityFields = [
            'show_education',
            'show_height',
            'show_marital_status',
            'show_interests',
        ];
        foreach ($visibilityFields as $field) {
            if (!property_exists($data, $field)) {
                continue;
            }
            $value = $data->$field;
            if (!is_bool($value) && !in_array($value, [0, 1, '0', '1'], true)) {
                throw new InvalidArgumentException('Visibility settings must be boolean.');
            }
            $details[$field] = filter_var(
                $value,
                FILTER_VALIDATE_BOOLEAN,
                FILTER_NULL_ON_FAILURE
            ) ? 1 : 0;
        }

        $db->prepare(
            'INSERT INTO user_profile_details
                (user_id, education, height_cm, marital_status, interests,
                 show_education, show_height, show_marital_status, show_interests,
                 profile_theme, profile_effect)
             VALUES
                (:user_id, :education, :height_cm, :marital_status, :interests,
                 :show_education, :show_height, :show_marital_status, :show_interests,
                 :profile_theme, :profile_effect)
             ON DUPLICATE KEY UPDATE
                education = VALUES(education),
                height_cm = VALUES(height_cm),
                marital_status = VALUES(marital_status),
                interests = VALUES(interests),
                show_education = VALUES(show_education),
                show_height = VALUES(show_height),
                show_marital_status = VALUES(show_marital_status),
                show_interests = VALUES(show_interests),
                profile_theme = VALUES(profile_theme),
                profile_effect = VALUES(profile_effect)'
        )->execute([
            ':user_id' => $userId,
            ':education' => $details['education'],
            ':height_cm' => $details['height_cm'],
            ':marital_status' => $details['marital_status'],
            ':interests' => $details['interests'],
            ':show_education' => (int)$details['show_education'],
            ':show_height' => (int)$details['show_height'],
            ':show_marital_status' => (int)$details['show_marital_status'],
            ':show_interests' => (int)$details['show_interests'],
            ':profile_theme' => $details['profile_theme'],
            ':profile_effect' => $details['profile_effect'],
        ]);
    }

    $db->commit();
    $stmt_user = $db->prepare(
        'SELECT id, public_user_id, full_name, email, phone, gender, date_of_birth,
                bio, profile_photo, cover_photo, location, latitude, longitude,
                is_verified, coins, created_at, updated_at
         FROM users WHERE id = :id LIMIT 1'
    );
    $stmt_user->execute([':id' => $userId]);
    $user = $stmt_user->fetch(PDO::FETCH_ASSOC);
    $user = array_merge($user ?: [], getUserProfileDetails($db, $userId));

    http_response_code(200);
    echo json_encode([
        "success" => true,
        "message" => "Profile updated successfully!",
        "data" => ["user" => $user]
    ]);
} catch (InvalidArgumentException $error) {
    if ($db->inTransaction()) {
        $db->rollBack();
    }
    http_response_code(400);
    echo json_encode(["success" => false, "message" => $error->getMessage()]);
} catch (PDOException $e) {
    if ($db->inTransaction()) {
        $db->rollBack();
    }
    error_log('Profile update failed: ' . $e->getMessage());
    http_response_code(500);
    echo json_encode([
        "success" => false,
        "message" => "Unable to update profile. Please try again."
    ]);
} catch (Throwable $error) {
    if ($db->inTransaction()) {
        $db->rollBack();
    }
    error_log('Profile update failed: ' . $error->getMessage());
    http_response_code(500);
    echo json_encode([
        "success" => false,
        "message" => "Unable to update profile. Please try again."
    ]);
}
?>
