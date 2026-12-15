import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:animate_do/animate_do.dart';
import '../../app/theme/app_colors.dart';
import '../../controllers/auth_controller.dart';
import '../../controllers/feed_controller.dart';
import '../../core/constants/api_constants.dart';
import '../../models/conversation_model.dart';
import '../../models/post_model.dart';
import '../../models/profile_appearance.dart';
import '../../models/user_model.dart';
import '../../widgets/post_card.dart';
import '../../widgets/profile_effect_overlay.dart';
import '../../widgets/public_user_id_label.dart';
import '../../widgets/user_avatar_with_frame.dart';
import '../chat/chat_screen.dart';

class ProfilePreviewScreen extends StatefulWidget {
  final String userId;

  const ProfilePreviewScreen({super.key, required this.userId});

  @override
  State<ProfilePreviewScreen> createState() => _ProfilePreviewScreenState();
}

class _ProfilePreviewScreenState extends State<ProfilePreviewScreen> {
  final AuthController _authController = Get.find<AuthController>();
  final FeedController _feedController = Get.find<FeedController>();

  final Rx<UserModel?> _viewedUser = Rx<UserModel?>(null);
  final RxList<PostModel> _userPosts = <PostModel>[].obs;
  final RxBool _isLocalLoading = true.obs;
  final RxBool _isFollowing = false.obs;
  final RxString _profileLoadError = ''.obs;

  @override
  void initState() {
    super.initState();
    _loadProfileData();
  }

  Future<void> _loadProfileData() async {
    _isLocalLoading.value = true;
    _profileLoadError.value = '';
    try {
      final profile = await _authController.fetchUserProfile(widget.userId);
      if (profile == null) {
        _profileLoadError.value =
            'Unable to load this profile. Please try again.';
        return;
      }
      _viewedUser.value = profile;

      if (profile.canViewProfileDetails) {
        final posts = await _feedController.fetchUserPosts(profile.id);
        _userPosts.assignAll(posts);
      } else {
        _userPosts.clear();
      }

      if (profile.id != _authController.currentUser.value?.id) {
        _isFollowing.value = await _authController.isFollowing(profile.id);
      }
    } catch (error) {
      final message = error.toString().toLowerCase();
      if (message.contains('private')) {
        _profileLoadError.value = 'Only mutual followers can view your profile';
      } else if (message.contains('blocking')) {
        _profileLoadError.value =
            'This profile is unavailable because one account has blocked the other.';
      } else {
        _profileLoadError.value =
            'Unable to load this profile. Please try again.';
      }
    } finally {
      _isLocalLoading.value = false;
    }
  }

  Future<void> _handleFollowToggle() async {
    final userId = _viewedUser.value?.id;
    if (userId == null) return;
    final success = await _authController.toggleFollow(userId);
    if (success) {
      _isFollowing.value = !_isFollowing.value;
      if (_viewedUser.value?.isPrivateProfile == true) {
        await _loadProfileData();
      }
    }
  }

  void _blockUser() async {
    final myId = _authController.currentUser.value?.id;
    if (myId == null) return;

    Get.dialog(
      AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Block User 🚫'),
        content: Text(
          'Are you sure you want to block ${_viewedUser.value?.fullName ?? 'this user'}? They will be permanently blocked from viewing your profile and joining your party rooms.',
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Get.back();
              try {
                final response = await _authController.apiService.post(
                  '${ApiConstants.baseUrl}/block-user.php',
                  data: {
                    'blocker_id': myId,
                    'blocked_id': _viewedUser.value?.id ?? widget.userId,
                    'action': 'block',
                  },
                );
                if (response.data['success'] == true) {
                  Get.back(); // return to previous screen
                  Get.snackbar(
                    'Blocked',
                    'User has been permanently blocked',
                    snackPosition: SnackPosition.BOTTOM,
                  );
                }
              } catch (e) {
                print('Error blocking user: $e');
              }
            },
            child: const Text('Block'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Obx(() {
      if (_isLocalLoading.value) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }

      final user = _viewedUser.value;
      if (user == null) {
        final isPrivate =
            _profileLoadError.value ==
            'Only mutual followers can view your profile';
        return Scaffold(
          appBar: AppBar(
            title: Text(
              (isPrivate ? 'Private profile' : 'Profile Unavailable').tr,
            ),
          ),
          body: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.lock_outline,
                  size: 80,
                  color: AppColors.textLight,
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Text(
                    _profileLoadError.value.tr,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 16,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextButton.icon(
                  onPressed: _loadProfileData,
                  icon: const Icon(Icons.refresh),
                  label: Text('Try again'.tr),
                ),
              ],
            ),
          ),
        );
      }

      final bool isSelf = user.id == _authController.currentUser.value?.id;
      final appearance = profileThemeForId(user.profileTheme);

      return Scaffold(
        backgroundColor: Colors.white,
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: Container(
            margin: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.3),
              shape: BoxShape.circle,
            ),
            child: IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.white),
              onPressed: () => Get.back(),
            ),
          ),
          actions: [
            if (!isSelf)
              Container(
                margin: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.3),
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  icon: const Icon(Icons.block, color: Colors.redAccent),
                   tooltip: 'Block User',
                  onPressed: _blockUser,
                ),
              ),
          ],
        ),
        body: Stack(
          children: [
            SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (user.canViewProfileDetails) ...[
                  Stack(
                    children: [
                      GestureDetector(
                        onTap: () {
                          final photoUrl = _authController.getFullImageUrl(
                            user.profilePhoto,
                          );
                          if (photoUrl != null) {
                            _authController.showImageDetail(photoUrl);
                          }
                        },
                        child: Hero(
                          tag: 'profile_photo_${user.id}',
                          child: Container(
                            height: size.height * 0.6,
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: AppColors.border.withValues(alpha: 0.1),
                            ),
                            child: Builder(
                              builder: (context) {
                                final photoUrl = _authController
                                    .getFullImageUrl(user.profilePhoto);
                                if (photoUrl != null) {
                                  return Image.network(
                                    photoUrl,
                                    fit: BoxFit.cover,
                                    loadingBuilder:
                                        (context, child, loadingProgress) {
                                          if (loadingProgress == null) {
                                            return child;
                                          }
                                          return const Center(
                                            child: CircularProgressIndicator(),
                                          );
                                        },
                                    errorBuilder:
                                        (context, error, stackTrace) =>
                                            _buildPlaceholderIcon(),
                                  );
                                }
                                return _buildPlaceholderIcon();
                              },
                            ),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: appearance.overlayColors,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.1),
                                Colors.black.withValues(alpha: 0.8),
                              ],
                              stops: const [0.6, 0.8, 1.0],
                            ),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: ProfileEffectOverlay(
                          effectId: user.profileEffect,
                        ),
                      ),
                      Positioned(
                        bottom: 30,
                        left: 20,
                        right: 20,
                        child: FadeInUp(
                          duration: const Duration(milliseconds: 600),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      UserAvatarWithFrame(
                                        photoUrl: user.profilePhoto,
                                        frameCode:
                                            user.activeProfileFrameCode,
                                        size: 56,
                                      ),
                                      if (user.publicUserId != null) ...[
                                        const SizedBox(height: 4),
                                        PublicUserIdLabel(
                                          userId: user.publicUserId!,
                                          color: Colors.white70,
                                          fontSize: 10,
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    user.fullName,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 32,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  if (user.age != null) ...[
                                    const SizedBox(width: 8),
                                    Text(
                                      '${user.age}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 28,
                                        fontWeight: FontWeight.w400,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(width: 8),
                                  if (user.isVerified)
                                    const Icon(
                                      Icons.verified,
                                      color: AppColors.info,
                                      size: 24,
                                    ),
                                ],
                              ),
                              if (user.location != null &&
                                  user.location!.isNotEmpty)
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.location_on,
                                      color: Colors.white70,
                                      size: 16,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      user.location!,
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'About Me',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: appearance.accentColor,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          (user.bio != null && user.bio!.isNotEmpty)
                              ? user.bio!
                              : "This user hasn't added a bio yet.",
                          style: const TextStyle(
                            fontSize: 16,
                            color: AppColors.textSecondary,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 32),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Basics',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: appearance.accentColor,
                          ),
                        ),
                        const SizedBox(height: 16),
                        _buildInfoRow(
                          Icons.person_outline,
                          'Gender',
                          user.gender?.capitalizeFirst ?? 'Not specified',
                          accentColor: appearance.accentColor,
                        ),
                        _buildInfoRow(
                          Icons.cake_outlined,
                          'Birthday',
                          user.dateOfBirth ?? 'Not specified',
                          accentColor: appearance.accentColor,
                        ),
                        _buildOptionalProfileDetails(
                          user,
                          appearance.accentColor,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 32),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Text(
                          'Moments',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: appearance.accentColor,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (_userPosts.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: _buildEmptyPlaceholder(
                            'No moments shared yet.',
                          ),
                        )
                      else
                        ListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: _userPosts.length,
                          itemBuilder: (context, index) =>
                              PostCard(post: _userPosts[index]),
                        ),
                    ],
                  ),
                  const SizedBox(height: 120),
                  ] else
                    _buildPrivateProfileContent(user),
                ],
              ),
            ),
            if (!isSelf)
              Positioned(
                bottom: 30,
                left: 20,
                right: 20,
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: _handleFollowToggle,
                        child: Container(
                          height: 56,
                          decoration: BoxDecoration(
                            color: _isFollowing.value
                                ? Colors.white
                                : AppColors.primary,
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(
                              color: AppColors.primary,
                              width: 2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.primary.withValues(alpha: 0.2),
                                blurRadius: 15,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: Center(
                            child: Text(
                              _isFollowing.value ? 'Following' : 'Follow',
                              style: TextStyle(
                                color: _isFollowing.value
                                    ? AppColors.primary
                                    : Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Container(
                      height: 56,
                      width: 56,
                      decoration: BoxDecoration(
                        gradient: AppColors.primaryGradient,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.3),
                            blurRadius: 15,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: IconButton(
                        icon: const Icon(
                          Icons.chat_bubble_outline,
                          color: Colors.white,
                        ),
                        onPressed: () {
                          final conversation = ConversationModel(
                            conversationId: 0,
                            partnerId: user.id,
                            partnerName: user.fullName,
                            partnerPhoto: user.profilePhoto,
                            partnerGender: user.gender ?? 'other',
                            partnerAge: user.age ?? 20,
                            partnerVerified: user.isVerified,
                            lastMessage: 'Say hi 👋',
                            unreadCount: 0,
                            updatedAt: DateTime.now(),
                          );
                          Get.to(() => ChatScreen(conversation: conversation));
                        },
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    });
  }

  Widget _buildPrivateProfileContent(UserModel user) {
    final coverUrl = _authController.getFullImageUrl(user.coverPhoto);
    final appearance = profileThemeForId(user.profileTheme);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              height: 230,
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: appearance.overlayColors),
              ),
              child: coverUrl == null
                  ? const Center(
                      child: Icon(
                        Icons.photo_outlined,
                        color: Colors.white70,
                        size: 48,
                      ),
                    )
                  : Image.network(
                      coverUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => const Center(
                        child: Icon(
                          Icons.photo_outlined,
                          color: Colors.white70,
                          size: 48,
                        ),
                      ),
                    ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: appearance.overlayColors,
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.12),
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.22),
                    ],
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: ProfileEffectOverlay(effectId: user.profileEffect),
            ),
            Positioned(
              left: 20,
              bottom: -42,
              child: UserAvatarWithFrame(
                photoUrl: user.profilePhoto,
                frameCode: user.activeProfileFrameCode,
                size: 88,
              ),
            ),
            if (user.publicUserId != null)
              Positioned(
                left: 20,
                bottom: -63,
                child: PublicUserIdLabel(
                  userId: user.publicUserId!,
                  color: AppColors.textSecondary,
                  fontSize: 12,
                ),
              ),
          ],
        ),
        const SizedBox(height: 76),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  user.fullName,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (user.isVerified)
                const Icon(Icons.verified, color: AppColors.info, size: 22),
            ],
          ),
        ),
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(20, 24, 20, 0),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: appearance.accentColor.withValues(alpha: 0.08),
            border: Border.all(
              color: appearance.accentColor.withValues(alpha: 0.2),
            ),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            children: [
              const Icon(
                Icons.lock_outline,
                color: AppColors.textSecondary,
                size: 32,
              ),
              const SizedBox(height: 12),
              Text(
                'Private profile'.tr,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Only mutual followers can see profile details and posts.'.tr,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 120),
      ],
    );
  }

  Widget _buildOptionalProfileDetails(UserModel user, Color accentColor) {
    final details = <Widget>[];
    if ((user.education ?? '').trim().isNotEmpty) {
      details.add(
        _buildInfoRow(
          Icons.school_outlined,
          'Education'.tr,
          user.education!,
          accentColor: accentColor,
        ),
      );
    }
    if (user.heightCm != null) {
      details.add(
        _buildInfoRow(
          Icons.height,
          'Height'.tr,
          '${user.heightCm} cm',
          accentColor: accentColor,
        ),
      );
    }
    if ((user.maritalStatus ?? '').trim().isNotEmpty) {
      const labels = {
        'single': 'Single',
        'in_relationship': 'In a relationship',
        'married': 'Married',
        'divorced': 'Divorced',
        'widowed': 'Widowed',
        'other': 'Other',
      };
      final status = user.maritalStatus!;
      details.add(
        _buildInfoRow(
          Icons.favorite_outline,
          'Marital status'.tr,
          (labels[status] ?? status).tr,
          accentColor: accentColor,
        ),
      );
    }
    if ((user.interests ?? '').trim().isNotEmpty) {
      details.add(
        _buildInfoRow(
          Icons.interests_outlined,
          'Interests'.tr,
          user.interests!,
          accentColor: accentColor,
        ),
      );
    }
    if (details.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        Text(
          'More about me'.tr,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: accentColor,
          ),
        ),
        const SizedBox(height: 12),
        ...details,
      ],
    );
  }

  Widget _buildEmptyPlaceholder(String msg) {
    return Container(
      padding: const EdgeInsets.all(32),
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.border.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.layers_clear_outlined,
            color: AppColors.textLight,
            size: 40,
          ),
          const SizedBox(height: 12),
          Text(msg, style: const TextStyle(color: AppColors.textSecondary)),
        ],
      ),
    );
  }

  Widget _buildPlaceholderIcon() {
    return Center(
      child: Icon(
        Icons.person,
        size: 100,
        color: AppColors.textLight.withValues(alpha: 0.5),
      ),
    );
  }

  Widget _buildInfoRow(
    IconData icon,
    String label,
    String value, {
    Color accentColor = AppColors.primary,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Icon(icon, color: accentColor, size: 22),
          const SizedBox(width: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: AppColors.textLight,
                  fontSize: 12,
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
