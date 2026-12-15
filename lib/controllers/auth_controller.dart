import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:image_picker/image_picker.dart';
import 'package:dio/dio.dart' as dio;
import '../app/theme/app_colors.dart';
import '../core/constants/api_constants.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../services/api_service.dart';
import '../widgets/authenticated_network_image.dart';
import '../screens/onboarding/complete_profile_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

class AuthController extends GetxController {
  final AuthService _authService = AuthService();
  final ApiService apiService =
      ApiService(); // Changed from private _apiService

  // Observable variables
  final Rx<UserModel?> currentUser = Rx<UserModel?>(null);
  final RxBool isLoading = false.obs;
  final RxBool isLoggedIn = false.obs;
  final RxString errorMessage = ''.obs;
  final RxString debugOtpCode = ''.obs;
  final RxList<Map<String, dynamic>> userPhotos = <Map<String, dynamic>>[].obs;

  Future<void> updateCachedUser(UserModel user) async {
    currentUser.value = user;
    await _authService.updateStoredUserData(user);
  }

  @override
  void onInit() {
    print('🔄 AuthController onInit starting...');
    super.onInit();
    checkLoginStatus();
    print('🔄 AuthController onInit finished');
  }

  // Check if user is logged in
  Future<void> checkLoginStatus() async {
    try {
      print('🔍 Checking login status...');
      isLoggedIn.value = await _authService.isLoggedIn();
      print('🔐 Logged in: ${isLoggedIn.value}');
      if (isLoggedIn.value) {
        final storedUser = await _authService.getUserData();
        currentUser.value = storedUser;
        if (storedUser != null && storedUser.publicUserId == null) {
          try {
            final profile = await fetchUserProfile(storedUser.id);
            final publicUserId = profile?.publicUserId;
            if (publicUserId != null) {
              await updateCachedUser(
                storedUser.copyWith(publicUserId: publicUserId),
              );
            }
          } catch (error) {
            debugPrint('Could not refresh the account ID: $error');
          }
        }
        print('👤 User: ${currentUser.value?.fullName}');
      }
    } catch (e) {
      print('🚨 Error in checkLoginStatus: $e');
    }
  }

  // Register
  Future<bool> register({
    required String fullName,
    required String email,
    required String password,
  }) async {
    try {
      isLoading.value = true;
      errorMessage.value = '';

      final response = await _authService.register(
        fullName: fullName,
        email: email,
        password: password,
      );

      if (response['success'] == true) {
        currentUser.value = UserModel.fromJson(response['data']['user']);
        isLoggedIn.value = true;

        // Lưu debug OTP code (dev mode only - backend trả response.data.debug.otp_code)
        if (response['data'] != null &&
            response['data']['debug'] != null &&
            response['data']['debug']['otp_code'] != null) {
          debugOtpCode.value = response['data']['debug']['otp_code'].toString();
        }

        Get.snackbar(
          'Success',
          response['message'] ?? 'Registration successful!',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: AppColors.success,
          colorText: Colors.white,
        );

        return true;
      } else {
        errorMessage.value = response['message'] ?? 'Registration failed';
        Get.snackbar(
          'Error',
          errorMessage.value,
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: AppColors.error,
          colorText: Colors.white,
        );
        return false;
      }
    } catch (e) {
      errorMessage.value = e.toString();
      Get.snackbar(
        'Error',
        e.toString(),
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: AppColors.error,
        colorText: Colors.white,
      );
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  // Login
  Future<bool> login({required String email, required String password}) async {
    try {
      isLoading.value = true;
      errorMessage.value = '';

      final response = await _authService.login(
        email: email,
        password: password,
      );

      if (response['success'] == true) {
        var loginResponse = response;
        if (response['requires_two_factor'] == true) {
          final verified = await _verifyTwoFactorLogin(
            response['challenge_id']?.toString() ?? '',
          );
          if (verified == null) return false;
          loginResponse = verified;
        }
        final userData = UserModel.fromJson(loginResponse['data']['user']);

        // 🛡️ ROLE-BASED HANDOVER LOGIC
        if (userData.role == 'admin') {
          if (kIsWeb) {
            // Business as usual on Web
            currentUser.value = userData;
            isLoggedIn.value = true;
            Get.offAllNamed('/dashboard');
          } else {
            // 📲 HANDOVER ON MOBILE: Force open system browser
            isLoading.value = false; // Stop loading spinner

            final Uri adminUrl = Uri.parse(ApiConstants.webAdminUrl);
            if (await canLaunchUrl(adminUrl)) {
              await launchUrl(adminUrl, mode: LaunchMode.externalApplication);

              Get.snackbar(
                'Admin Detected',
                'Redirecting you to the Secure Web Portal...',
                snackPosition: SnackPosition.BOTTOM,
                backgroundColor: Colors.blue,
                colorText: Colors.white,
                duration: const Duration(seconds: 5),
              );
            } else {
              Get.snackbar(
                'Error',
                'Could not open browser. Please visit the portal URL manually.',
              );
            }
            return false; // Prevent login on mobile app
          }
        } else {
          // Normal User Login
          currentUser.value = userData;
          isLoggedIn.value = true;
          Get.offAllNamed('/home');
        }

        Get.snackbar(
          'Success',
          response['message'] ?? 'Login successful!',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: AppColors.success,
          colorText: Colors.white,
        );

        return true;
      } else {
        errorMessage.value = response['message'] ?? 'Login failed';
        Get.snackbar(
          'Error',
          errorMessage.value,
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: AppColors.error,
          colorText: Colors.white,
        );
        return false;
      }
    } catch (e) {
      errorMessage.value = e.toString();
      Get.snackbar(
        'Error',
        e.toString(),
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: AppColors.error,
        colorText: Colors.white,
      );
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  Future<Map<String, dynamic>?> _verifyTwoFactorLogin(
    String challengeId,
  ) async {
    if (challengeId.isEmpty) {
      errorMessage.value = 'The sign-in challenge is invalid.'.tr;
      return null;
    }

    final codeController = TextEditingController();
    try {
      while (true) {
        final code = await Get.dialog<String>(
          AlertDialog(
            title: Text('Authenticator verification'.tr),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Enter the six-digit code from your authenticator app.'.tr),
                const SizedBox(height: 12),
                TextField(
                  controller: codeController,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: 'Authenticator code'.tr,
                    counterText: '',
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Get.back(),
                child: Text('Cancel'.tr),
              ),
              FilledButton(
                onPressed: () => Get.back(result: codeController.text.trim()),
                child: Text('Verify'.tr),
              ),
            ],
          ),
          barrierDismissible: false,
        );
        if (code == null) return null;
        try {
          return await _authService.verifyTwoFactorLogin(
            challengeId: challengeId,
            code: code,
          );
        } catch (error) {
          final message = error.toString();
          Get.snackbar(
            'Authenticator verification failed'.tr,
            message,
            snackPosition: SnackPosition.BOTTOM,
            backgroundColor: AppColors.error,
            colorText: Colors.white,
          );
          if (message.toLowerCase().contains('challenge expired')) return null;
          codeController.clear();
        }
      }
    } finally {
      codeController.dispose();
    }
  }

  // Native Google Account Selector Login
  Future<bool> loginWithGoogle() async {
    try {
      isLoading.value = true;
      errorMessage.value = '';

      final GoogleSignIn googleSignIn = kIsWeb
          ? GoogleSignIn(
              clientId:
                  '752772790267-mndhdtnv9ok555qemvci2cg8cm650b7g.apps.googleusercontent.com',
              scopes: ['email', 'profile'],
            )
          : GoogleSignIn(scopes: ['email', 'profile']);

      final GoogleSignInAccount? googleUser = await googleSignIn.signIn();

      if (googleUser == null) {
        isLoading.value = false;
        return false; // User canceled selector
      }

      return await loginWithSocial(
        provider: 'google',
        email: googleUser.email,
        fullName: googleUser.displayName ?? 'Google User',
        photoUrl: googleUser.photoUrl,
        socialId: googleUser.id,
      );
    } catch (e) {
      print('Google Native Sign-In Exception: $e');
      isLoading.value = false;

      // Show Google Account Selection Dialog fallback for smooth testing
      return await _showGoogleAccountPickerDialog();
    } finally {
      isLoading.value = false;
    }
  }

  Future<bool> _showGoogleAccountPickerDialog() async {
    final TextEditingController emailController = TextEditingController();
    final TextEditingController nameController = TextEditingController(
      text: 'Google User',
    );

    final bool? result = await Get.dialog<bool>(
      AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(
              Icons.account_circle_rounded,
              color: AppColors.primary,
              size: 28,
            ),
            SizedBox(width: 8),
            Text('Google Sign-In'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Select or enter your Gmail address to sign in with Google:',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: emailController,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                labelText: 'Google Email / Gmail',
                hintText: 'example@gmail.com',
                prefixIcon: const Icon(Icons.email_outlined),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: nameController,
              decoration: InputDecoration(
                labelText: 'Full Name',
                prefixIcon: const Icon(Icons.person_outline),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(result: false),
            child: const Text(
              'Cancel',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () {
              final email = emailController.text.trim();
              if (email.isEmpty || !email.contains('@')) {
                Get.snackbar(
                  'Invalid Email',
                  'Please enter a valid Gmail address',
                  snackPosition: SnackPosition.BOTTOM,
                );
                return;
              }
              Get.back(result: true);
            },
            child: const Text('Continue'),
          ),
        ],
      ),
    );

    if (result == true && emailController.text.trim().isNotEmpty) {
      return await loginWithSocial(
        provider: 'google',
        email: emailController.text.trim(),
        fullName: nameController.text.trim().isNotEmpty
            ? nameController.text.trim()
            : 'Google User',
      );
    }
    return false;
  }

  // Social Login (Google / Facebook)
  Future<bool> loginWithSocial({
    required String provider,
    String? email,
    String? fullName,
    String? photoUrl,
    String? socialId,
  }) async {
    try {
      isLoading.value = true;
      errorMessage.value = '';

      final targetEmail = (email != null && email.trim().isNotEmpty)
          ? email.trim().toLowerCase()
          : '${provider}_user_${DateTime.now().millisecondsSinceEpoch % 100000}@gmail.com';
      final targetName = (fullName != null && fullName.trim().isNotEmpty)
          ? fullName.trim()
          : '${provider.capitalizeFirst} User';

      final response = await apiService.post(
        ApiConstants.socialLogin,
        data: {
          'provider': provider,
          'email': targetEmail,
          'full_name': targetName,
          'social_id':
              socialId ?? 'social_${DateTime.now().millisecondsSinceEpoch}',
          'device_id': await _authService.getDeviceId(),
          'photo_url': ?photoUrl,
        },
      );

      if (response.data['success'] == true) {
        var loginResponse = Map<String, dynamic>.from(response.data as Map);
        if (loginResponse['requires_two_factor'] == true) {
          final verified = await _verifyTwoFactorLogin(
            loginResponse['challenge_id']?.toString() ?? '',
          );
          if (verified == null) return false;
          loginResponse = verified;
        }
        final userData = UserModel.fromJson(loginResponse['data']['user']);
        await _authService.saveAuthData(
          loginResponse['data']['token'],
          userData.toJson(),
        );
        currentUser.value = userData;
        isLoggedIn.value = true;

        final bool isNewUser = response.data['is_new_user'] == true;

        Get.snackbar(
          'Welcome to Vamper! 🎉',
          isNewUser
              ? 'Please complete your profile to get started!'
              : 'Signed in via ${provider.capitalizeFirst}',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: AppColors.success,
          colorText: Colors.white,
        );

        if (isNewUser) {
          Get.offAll(
            () => CompleteProfileScreen(
              userId: userData.id,
              fullName: userData.fullName,
            ),
          );
        } else {
          Get.offAllNamed('/home');
        }
        return true;
      } else {
        errorMessage.value = response.data['message'] ?? 'Social login failed';
        Get.snackbar(
          'Social Login Error',
          errorMessage.value,
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: AppColors.error,
          colorText: Colors.white,
        );
        return false;
      }
    } catch (e) {
      errorMessage.value = e.toString();
      Get.snackbar(
        'Error',
        'Social sign-in failed: $e',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: AppColors.error,
        colorText: Colors.white,
      );
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  // Update Profile
  Future<bool> updateProfile({
    String? fullName,
    String? phone,
    String? gender,
    String? dateOfBirth,
    String? bio,
    String? location,
    double? latitude,
    double? longitude,
    String? education,
    int? heightCm,
    String? maritalStatus,
    String? interests,
    bool showEducation = false,
    bool showHeight = false,
    bool showMaritalStatus = false,
    bool showInterests = false,
    String profileTheme = 'classic',
    String profileEffect = 'none',
    bool updateProfileDetails = false,
  }) async {
    if (currentUser.value == null) return false;

    try {
      isLoading.value = true;
      errorMessage.value = '';

      final response = await _authService.updateProfile(
        userId: currentUser.value!.id,
        fullName: fullName,
        phone: phone,
        gender: gender,
        dateOfBirth: dateOfBirth,
        bio: bio,
        location: location,
        latitude: latitude,
        longitude: longitude,
        education: education,
        heightCm: heightCm,
        maritalStatus: maritalStatus,
        interests: interests,
        showEducation: showEducation,
        showHeight: showHeight,
        showMaritalStatus: showMaritalStatus,
        showInterests: showInterests,
        profileTheme: profileTheme,
        profileEffect: profileEffect,
        updateProfileDetails: updateProfileDetails,
      );

      if (response['success'] == true) {
        // Update local user observable
        currentUser.value = UserModel.fromJson(response['data']['user']);

        Get.snackbar(
          'Success',
          'Profile updated successfully!',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: AppColors.success,
          colorText: Colors.white,
        );
        return true;
      } else {
        throw response['message'] ?? 'Update failed';
      }
    } catch (e) {
      errorMessage.value = e.toString();
      Get.snackbar(
        'Error',
        errorMessage.value,
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: AppColors.error,
        colorText: Colors.white,
      );
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  // Recharge Coins
  Future<bool> rechargeCoins(int coinsToAdd) async {
    final user = currentUser.value;
    if (user == null) return false;

    try {
      isLoading.value = true;
      final response = await apiService.post(
        '${ApiConstants.baseUrl}/recharge-coins.php',
        data: {'user_id': user.id, 'coins': coinsToAdd},
      );

      if (response.data['success'] == true) {
        currentUser.value = UserModel.fromJson(response.data['data']['user']);
        Get.snackbar(
          'Recharge Successful! 🎉',
          response.data['message'] ?? 'Coins added successfully!',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: AppColors.success,
          colorText: Colors.white,
        );
        return true;
      }
      return false;
    } catch (e) {
      print('Error recharging coins: $e');
      Get.snackbar(
        'Error',
        'Failed to recharge coins. Please try again.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: AppColors.error,
        colorText: Colors.white,
      );
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  // Pick and Upload Photo
  Future<bool> pickAndUploadPhoto() =>
      _pickAndUploadProfileImage(photoType: 'profile');

  Future<bool> pickAndUploadCoverPhoto() =>
      _pickAndUploadProfileImage(photoType: 'cover');

  Future<bool> _pickAndUploadProfileImage({required String photoType}) async {
    if (currentUser.value == null) return false;

    try {
      final ImagePicker picker = ImagePicker();
      final XFile? image = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: photoType == 'cover' ? 1600 : 1024,
        maxHeight: photoType == 'cover' ? 900 : 1024,
        imageQuality: 85,
      );

      if (image == null) return false;

      isLoading.value = true;
      errorMessage.value = '';

      final bytes = await image.readAsBytes();

      final response = await _authService.uploadProfilePhoto(
        userId: currentUser.value!.id,
        imagePath: image.path,
        fileName: image.name,
        imageBytes: bytes.toList(),
        photoType: photoType,
      );

      if (response['success'] == true) {
        final responseData = response['data'];
        final photoUrl = responseData is Map
            ? responseData['photo_url']?.toString()
            : null;
        if (photoType == 'cover') {
          final savedUser = responseData is Map
              ? responseData['user']
              : null;
          final savedCoverPhoto = savedUser is Map
              ? savedUser['cover_photo']?.toString()
              : null;
          if (responseData is! Map ||
              responseData['photo_type'] != 'cover' ||
              photoUrl == null ||
              savedCoverPhoto != photoUrl) {
            throw 'The server did not confirm saving the cover photo. Update the profile API, then try again.';
          }
        } else if (photoUrl == null) {
          throw response['message'] ?? 'Upload failed';
        }

        final current = currentUser.value!;
        currentUser.value = photoType == 'cover'
            ? current.copyWith(coverPhoto: photoUrl)
            : current.copyWith(profilePhoto: photoUrl);

        final message = photoType == 'cover'
            ? 'Cover photo updated!'.tr
            : 'Profile photo updated!'.tr;
        Get.snackbar(
          'Success',
          message,
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: AppColors.success,
          colorText: Colors.white,
        );
        return true;
      } else {
        throw response['message'] ?? 'Upload failed';
      }
    } catch (e) {
      errorMessage.value = e.toString().tr;
      Get.snackbar(
        'Error',
        errorMessage.value,
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: AppColors.error,
        colorText: Colors.white,
      );
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  // Upload Photo for Onboarding Grid -> Publishes as a Public Moment (Post)
  Future<bool> uploadOnboardingPhoto(int index) async {
    if (currentUser.value == null) return false;

    try {
      final ImagePicker picker = ImagePicker();
      final XFile? image = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );

      if (image == null) return false;

      isLoading.value = true;

      final bytes = await image.readAsBytes();

      final formData = dio.FormData.fromMap({
        'user_id': currentUser.value!.id,
        'content': '', // Optional / empty content
        'status': 1, // Public moment
        'images[]': dio.MultipartFile.fromBytes(
          bytes.toList(),
          filename: image.name,
        ),
      });

      final response = await apiService.post(
        ApiConstants.createPost,
        data: formData,
      );

      if (response.data['success'] == true) {
        final postData = response.data['data'];
        String photoUrl = '';
        if (postData != null &&
            postData['images'] != null &&
            (postData['images'] as List).isNotEmpty) {
          photoUrl = postData['images'][0]['photo_url'] ?? '';
        } else if (postData != null && postData['image_url'] != null) {
          photoUrl = postData['image_url'];
        }

        final newPhoto = {'sort_order': index, 'url': photoUrl};

        // Remove existing photo at this index if any
        userPhotos.removeWhere((p) => (p['sort_order'] ?? 0) == index);
        userPhotos.add(newPhoto);
        userPhotos.sort(
          (a, b) => ((a['sort_order'] ?? 0) as int).compareTo(
            (b['sort_order'] ?? 0) as int,
          ),
        );

        // If it was the first photo, update profile_photo in currentUser
        if (index == 0 && photoUrl.isNotEmpty) {
          currentUser.value = UserModel.fromJson({
            ...currentUser.value!.toJson(),
            'profile_photo': photoUrl,
          });
        }

        return true;
      } else {
        throw response.data['message'] ?? 'Upload failed';
      }
    } catch (e) {
      errorMessage.value = e.toString();
      Get.snackbar(
        'Error',
        'Failed to upload photo: $e',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: AppColors.error,
        colorText: Colors.white,
      );
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  Future<Map<String, dynamic>> createCryptoOrder(
    int coins, {
    required String paymentMethod,
  }) async {
    if (paymentMethod.startsWith('cfg_')) {
      final response = await apiService.post(
        ApiConstants.createConfiguredCryptoOrder,
        data: {'coins': coins, 'method_id': paymentMethod},
      );
      if (response.data['success'] != true) {
        throw StateError(
          response.data['message']?.toString() ??
              'Unable to start a crypto payment.',
        );
      }
      return Map<String, dynamic>.from(response.data['data'] as Map);
    }
    final asset = switch (paymentMethod) {
      'solana_sol' => 'SOL',
      'solana_usdc' => 'USDC',
      'solana_usdt' => 'USDT',
      'polygon_usdc' => 'USDC',
      _ => throw StateError('Unsupported crypto payment method.'),
    };
    final isSolana = paymentMethod.startsWith('solana_');
    final response = await apiService.post(
      isSolana
          ? ApiConstants.createSolanaOrder
          : ApiConstants.createCryptoOrder,
      data: isSolana ? {'coins': coins, 'asset': asset} : {'coins': coins},
    );
    if (response.data['success'] != true) {
      throw StateError(
        response.data['message']?.toString() ??
            'Unable to start a crypto payment.',
      );
    }
    return Map<String, dynamic>.from(response.data['data'] as Map);
  }

  Future<Map<String, dynamic>> verifyCryptoPayment(
    String checkoutId,
    String transactionHash, {
    bool isSolana = false,
    bool isConfiguredCrypto = false,
  }) async {
    final user = currentUser.value;
    if (user == null) {
      throw StateError('Sign in before verifying a crypto payment.');
    }

    try {
      isLoading.value = true;
      final response = await apiService.post(
        isConfiguredCrypto
            ? ApiConstants.verifyConfiguredCryptoPayment
            : isSolana
            ? ApiConstants.verifySolanaPayment
            : ApiConstants.verifyCryptoPayment,
        data: isConfiguredCrypto
            ? {
                'checkout_id': checkoutId,
                'transaction_reference': transactionHash,
              }
            : isSolana
            ? {
                'checkout_id': checkoutId,
                'transaction_signature': transactionHash,
              }
            : {'checkout_id': checkoutId, 'transaction_hash': transactionHash},
      );

      if (response.data['success'] != true) {
        throw StateError(
          response.data['message']?.toString() ??
              'The server could not verify this crypto payment.',
        );
      }

      final result = Map<String, dynamic>.from(response.data['data'] as Map);
      result['message'] = response.data['message']?.toString();
      if (result['status'] == 'completed') {
        final balance = int.tryParse(result['balance']?.toString() ?? '');
        if (balance == null) {
          throw StateError(
            'Payment was verified but no coin balance was returned.',
          );
        }
        try {
          await updateCachedUser(user.copyWith(coins: balance));
        } catch (error) {
          result['balance_cache_warning'] = true;
          debugPrint(
            'Unable to persist the verified crypto balance locally: $error',
          );
        }
      }
      return result;
    } catch (e) {
      debugPrint('Crypto payment verification failed: $e');
      rethrow;
    } finally {
      isLoading.value = false;
    }
  }

  // Follow/Unfollow Logic
  Future<bool> toggleFollow(String targetUserId) async {
    final currentUserId = currentUser.value?.id;
    if (currentUserId == null) return false;

    try {
      final response = await apiService.post(
        '${ApiConstants.baseUrl}/toggle-follow.php',
        data: {'follower_id': currentUserId, 'followed_id': targetUserId},
      );
      return response.data['success'] == true;
    } catch (e) {
      print('Error toggling follow: $e');
      return false;
    }
  }

  Future<bool> isFollowing(String targetUserId) async {
    final currentUserId = currentUser.value?.id;
    if (currentUserId == null) return false;

    try {
      final response = await apiService.get(
        '${ApiConstants.baseUrl}/check-follow.php',
        params: {'follower_id': currentUserId, 'followed_id': targetUserId},
      );
      return response.data['is_following'] == true;
    } catch (e) {
      return false;
    }
  }

  // Fetch Public Profile of any user
  Future<UserModel?> fetchUserProfile(String userId) async {
    final myId = currentUser.value?.id;
    try {
      final response = await _authService.getUserProfile(
        userId,
        viewerId: myId,
      );
      if (response['success'] == true) {
        return UserModel.fromJson(response['data']);
      }
      return null;
    } catch (e) {
      print('Error fetching user profile: $e');
      rethrow;
    }
  }

  // Fetch Photos for a specific user and return them
  Future<List<Map<String, dynamic>>> getOtherUserPhotos(String userId) async {
    try {
      final response = await _authService.getUserPhotos(userId);
      if (response['success'] == true) {
        final List<dynamic> data = response['data'];
        return data
            .map(
              (p) => {
                'id': p['id'],
                'url': p['photo_url'],
                'is_profile': int.tryParse(p['is_profile'].toString()) ?? 0,
                'sort_order': int.tryParse(p['sort_order'].toString()) ?? 0,
              },
            )
            .toList();
      }
      return [];
    } catch (e) {
      print('Error fetching other user photos: $e');
      return [];
    }
  }

  // Fetch User Photos from Server
  Future<void> fetchUserPhotos() async {
    if (currentUser.value == null) return;

    try {
      final response = await _authService.getUserPhotos(currentUser.value!.id);
      if (response['success'] == true) {
        final List<dynamic> photosData = response['data'];
        userPhotos.assignAll(
          photosData
              .map(
                (p) => {
                  'id': p['id'],
                  'url': p['photo_url'],
                  'is_profile': int.tryParse(p['is_profile'].toString()) ?? 0,
                  'sort_order': int.tryParse(p['sort_order'].toString()) ?? 0,
                },
              )
              .toList(),
        );
      }
    } catch (e) {
      // Silently fail or log for dev
    }
  }

  // Robust Image URL Helper
  String? getFullImageUrl(String? relativePath) {
    if (relativePath == null || relativePath.isEmpty) return null;

    // Normalize path
    String cleanPath = relativePath.replaceAll('\\', '/').trim();
    if (cleanPath.startsWith('http://') || cleanPath.startsWith('https://')) {
      return cleanPath;
    }
    if (cleanPath.startsWith('/')) cleanPath = cleanPath.substring(1);

    // In Laravel, images in 'public/uploads' are served directly
    // Base URL: http://localhost/vamper_api/public/api
    // We want: http://localhost/vamper_api/public/uploads/...
    String base = ApiConstants.baseUrl.replaceAll('/api', '');
    if (!base.endsWith('/')) base = '$base/';

    final fullUrl = '$base$cleanPath';
    return fullUrl;
  }

  // Fullscreen Image Viewer
  void showImageDetail(String imageUrl) {
    Get.dialog(
      GestureDetector(
        onTap: () => Get.back(),
        child: Container(
          color: Colors.black.withValues(alpha: 0.9),
          child: Stack(
            children: [
              Center(
                child: InteractiveViewer(
                  minScale: 0.5,
                  maxScale: 4.0,
                  child: AuthenticatedNetworkImage(
                    url: imageUrl,
                    fit: BoxFit.contain,
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress == null) return child;
                      return const Center(
                        child: CircularProgressIndicator(color: Colors.white),
                      );
                    },
                    errorBuilder: (context, error, stackTrace) => const Icon(
                      Icons.broken_image,
                      color: Colors.white,
                      size: 100,
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 40,
                right: 20,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.5),
                    shape: BoxShape.circle,
                  ),
                  child: IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Get.back(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      useSafeArea: false,
    );
  }

  // Logout
  Future<void> logout() async {
    try {
      await apiService.post(
        ApiConstants.chatPresence,
        data: {'action': 'offline'},
      );
    } catch (error) {
      debugPrint('Unable to mark chat presence offline during logout: $error');
    }

    await _authService.logout();
    currentUser.value = null;
    isLoggedIn.value = false;
    Get.snackbar(
      'Success',
      'Logged out successfully',
      snackPosition: SnackPosition.BOTTOM,
      backgroundColor: AppColors.success,
      colorText: Colors.white,
    );
  }
}
