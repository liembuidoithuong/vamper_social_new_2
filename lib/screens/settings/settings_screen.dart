import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/theme/app_colors.dart';
import '../../controllers/auth_controller.dart';
import '../../core/constants/api_constants.dart';
import '../../l10n/app_localization.dart';
import '../profile/edit_profile_screen.dart';
import 'blocked_users_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final AuthController _authController = Get.find<AuthController>();

  bool _pushNotifications = true;
  bool _matchNotifications = true;
  bool _partyNotifications = true;
  bool _privateProfile = false;
  bool _showOnlineStatus = true;
  bool _darkMode = false;
  bool _allowMessages = true;
  bool _showProfileInSearch = true;
  late String _languageCode;

  @override
  void initState() {
    super.initState();
    _languageCode = AppLocale.codeFromLocale(Get.locale);
    _loadSettings();
  }

  String get _languageName => switch (_languageCode) {
    'vi' => 'Tiếng Việt',
    'zh' => '简体中文',
    'fr' => 'Français',
    _ => 'English',
  };

  void _showLanguagePicker() {
    const languages = [
      ('en', 'English'),
      ('vi', 'Tiếng Việt'),
      ('zh', '简体中文'),
      ('fr', 'Français'),
    ];

    Get.dialog<void>(
      AlertDialog(
        title: Text('Choose language'.tr),
        contentPadding: const EdgeInsets.symmetric(vertical: 8),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: languages.map((language) {
            return ListTile(
              title: Text(language.$2),
              trailing: _languageCode == language.$1
                  ? const Icon(Icons.check, color: AppColors.primary)
                  : null,
              onTap: () => _confirmLanguageChange(language.$1),
            );
          }).toList(),
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(),
            child: Text('Cancel'.tr),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmLanguageChange(String code) async {
    Get.back();
    if (code == _languageCode) return;

    final confirmed = await Get.dialog<bool>(
      AlertDialog(
        title: Text('Apply language?'.tr),
        content: Text(
          'The selected language will be applied immediately to supported screens.'
              .tr,
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(result: false),
            child: Text('Cancel'.tr),
          ),
          FilledButton(
            onPressed: () => Get.back(result: true),
            child: Text('Apply'.tr),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await AppLocale.save(code);
      Get.updateLocale(AppLocale.fromCode(code));
      if (mounted) setState(() => _languageCode = code);
      Get.snackbar(
        'Language updated'.tr,
        _languageName,
        snackPosition: SnackPosition.BOTTOM,
      );
    } catch (error) {
      Get.snackbar(
        'Could not update language'.tr,
        error.toString(),
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  Map<String, bool> _buildSettingsPayload() {
    return {
      'settings_push_notifications': _pushNotifications,
      'settings_match_notifications': _matchNotifications,
      'settings_party_notifications': _partyNotifications,
      'settings_private_profile': _privateProfile,
      'settings_show_online_status': _showOnlineStatus,
      'settings_allow_messages': _allowMessages,
      'settings_show_in_search': _showProfileInSearch,
      'settings_dark_mode': _darkMode,
    };
  }

  Future<void> _syncSettingsToBackend() async {
    final userId = _authController.currentUser.value?.id;
    if (userId == null || userId.isEmpty) {
      return;
    }

    try {
      await _authController.apiService.post(
        ApiConstants.updateUserSettings,
        data: {
          'user_id': userId,
          'settings': _buildSettingsPayload(),
        },
      );
    } catch (e) {
      print('Settings sync failed: $e');
    }
  }

  Future<void> _loadSettingsFromBackend() async {
    final userId = _authController.currentUser.value?.id;
    if (userId == null || userId.isEmpty) {
      return;
    }

    try {
      final response = await _authController.apiService.get(
        ApiConstants.getUserSettings,
        params: {'user_id': userId},
      );
      final data = response.data['data'];
      if (data is Map) {
        final map = Map<String, dynamic>.from(data);
        setState(() {
          _pushNotifications = map['settings_push_notifications'] == true;
          _matchNotifications = map['settings_match_notifications'] == true;
          _partyNotifications = map['settings_party_notifications'] == true;
          _privateProfile = map['settings_private_profile'] == true;
          _showOnlineStatus = map['settings_show_online_status'] == true;
          _allowMessages = map['settings_allow_messages'] == true;
          _showProfileInSearch = map['settings_show_in_search'] == true;
          _darkMode = map['settings_dark_mode'] == true;
        });
      }
    } catch (e) {
      print('Unable to load remote settings: $e');
    }
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _pushNotifications = prefs.getBool('settings_push_notifications') ?? true;
      _matchNotifications = prefs.getBool('settings_match_notifications') ?? true;
      _partyNotifications = prefs.getBool('settings_party_notifications') ?? true;
      _privateProfile = prefs.getBool('settings_private_profile') ?? false;
      _showOnlineStatus = prefs.getBool('settings_show_online_status') ?? true;
      _allowMessages = prefs.getBool('settings_allow_messages') ?? true;
      _showProfileInSearch = prefs.getBool('settings_show_in_search') ?? true;
      _darkMode = prefs.getBool('settings_dark_mode') ?? false;
    });

    if (_darkMode) {
      Get.changeThemeMode(ThemeMode.dark);
    } else {
      Get.changeThemeMode(ThemeMode.light);
    }

    await _loadSettingsFromBackend();
  }

  Future<void> _saveToggle(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    final settings = _buildSettingsPayload();
    settings[key] = value;
    await prefs.setBool(key, value);
    await prefs.setString(ApiConstants.keyUserSettings, jsonEncode(settings));
    await _syncSettingsToBackend();
  }

  void _showChangePasswordDialog() {
    final currentPasswordController = TextEditingController();
    final newPasswordController = TextEditingController();
    final confirmPasswordController = TextEditingController();

    Get.dialog(
      AlertDialog(
        title: Text('Change password'.tr),
        content: SizedBox(
          width: 320,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: currentPasswordController,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: 'Current password'.tr,
                    prefixIcon: Icon(Icons.lock_outline),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: newPasswordController,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: 'New password'.tr,
                    prefixIcon: Icon(Icons.password_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: confirmPasswordController,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: 'Confirm password'.tr,
                    prefixIcon: Icon(Icons.check_circle_outline),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(),
            child: Text('Cancel'.tr),
          ),
          TextButton(
            onPressed: () async {
              final cur = currentPasswordController.text.trim();
              final newPass = newPasswordController.text.trim();
              final confirm = confirmPasswordController.text.trim();

              if (newPass.isEmpty || confirm.isEmpty || cur.isEmpty) {
                Get.snackbar(
                  'Missing information'.tr,
                  'Please complete all password fields.'.tr,
                  snackPosition: SnackPosition.BOTTOM,
                );
                return;
              }

              if (newPass != confirm) {
                Get.snackbar(
                  'Password mismatch'.tr,
                  'New password and confirm password must match.'.tr,
                  snackPosition: SnackPosition.BOTTOM,
                );
                return;
              }

              try {
                final userId = _authController.currentUser.value?.id;
                if (userId == null || userId.isEmpty) {
                  throw Exception('User session is not available.');
                }

                final response = await _authController.apiService.post(
                  ApiConstants.changePassword,
                  data: {
                    'user_id': userId,
                    'current_password': cur,
                    'new_password': newPass,
                  },
                );

                if (response.data['success'] == true) {
                  Get.back();
                  Get.snackbar(
                    'Password updated'.tr,
                    response.data['message'] ?? 'Password has been changed.'.tr,
                    snackPosition: SnackPosition.BOTTOM,
                  );
                  return;
                }

                throw response.data['message'] ?? 'Password update failed';
              } catch (e) {
                Get.snackbar(
                  'Password update failed'.tr,
                  e.toString(),
                  snackPosition: SnackPosition.BOTTOM,
                );
              }
            },
            child: Text('Save'.tr),
          ),
        ],
      ),
    );
  }

  void _showInfoDialog(String title, String message) {
    Get.dialog(
      AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Get.back(),
            child: Text('OK'.tr),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: AppColors.textPrimary),
          onPressed: () => Get.back(),
        ),
        title: Text(
          'Settings'.tr,
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _SettingsSection(
            title: 'Account'.tr,
            items: [
              _SettingsTile(
                icon: Icons.person_outline,
                title: 'Edit profile'.tr,
                subtitle: 'Name, bio, interests, photo'.tr,
                onTap: () => Get.to(() => const EditProfileScreen()),
              ),
              _SettingsTile(
                icon: Icons.lock_outline,
                title: 'Change password'.tr,
                subtitle: 'Update your login password'.tr,
                onTap: _showChangePasswordDialog,
              ),
              _SettingsTile(
                icon: Icons.block_outlined,
                title: 'Blocked users'.tr,
                subtitle: 'Manage your block list'.tr,
                onTap: () => Get.to(() => const BlockedUsersScreen()),
              ),
            ],
          ),
          _SettingsSection(
            title: 'Privacy'.tr,
            items: [
              _SettingsSwitchTile(
                icon: Icons.visibility_off_outlined,
                title: 'Private profile'.tr,
                subtitle: 'Only approved people can view your profile'.tr,
                value: _privateProfile,
                onChanged: (value) {
                  setState(() => _privateProfile = value);
                  _saveToggle('settings_private_profile', value);
                },
              ),
              _SettingsSwitchTile(
                icon: Icons.online_prediction,
                title: 'Show online status'.tr,
                subtitle: 'Let others see when you are active'.tr,
                value: _showOnlineStatus,
                onChanged: (value) {
                  setState(() => _showOnlineStatus = value);
                  _saveToggle('settings_show_online_status', value);
                },
              ),
              _SettingsSwitchTile(
                icon: Icons.search_outlined,
                title: 'Show in search results'.tr,
                subtitle: 'Allow others to discover your profile'.tr,
                value: _showProfileInSearch,
                onChanged: (value) {
                  setState(() => _showProfileInSearch = value);
                  _saveToggle('settings_show_in_search', value);
                },
              ),
              _SettingsSwitchTile(
                icon: Icons.chat_bubble_outline,
                title: 'Allow direct messages'.tr,
                subtitle: 'Let users message you without match'.tr,
                value: _allowMessages,
                onChanged: (value) {
                  setState(() => _allowMessages = value);
                  _saveToggle('settings_allow_messages', value);
                },
              ),
            ],
          ),
          _SettingsSection(
            title: 'Notifications'.tr,
            items: [
              _SettingsSwitchTile(
                icon: Icons.notifications_none,
                title: 'Push notifications'.tr,
                subtitle: 'Alerts for likes, messages and party updates'.tr,
                value: _pushNotifications,
                onChanged: (value) {
                  setState(() => _pushNotifications = value);
                  _saveToggle('settings_push_notifications', value);
                },
              ),
              _SettingsSwitchTile(
                icon: Icons.favorite_border,
                title: 'Match alerts'.tr,
                subtitle: 'New likes, matches and reactions'.tr,
                value: _matchNotifications,
                onChanged: (value) {
                  setState(() => _matchNotifications = value);
                  _saveToggle('settings_match_notifications', value);
                },
              ),
              _SettingsSwitchTile(
                icon: Icons.celebration_outlined,
                title: 'Party reminders'.tr,
                subtitle: 'Upcoming party and event notifications'.tr,
                value: _partyNotifications,
                onChanged: (value) {
                  setState(() => _partyNotifications = value);
                  _saveToggle('settings_party_notifications', value);
                },
              ),
            ],
          ),
          _SettingsSection(
            title: 'Security'.tr,
            items: [
              _SettingsTile(
                icon: Icons.shield_outlined,
                title: 'Two-factor authentication'.tr,
                subtitle: 'Add an extra layer of security'.tr,
                onTap: () => _showInfoDialog(
                  'Two-factor authentication'.tr,
                  'This feature will be enabled in the next security update.'.tr,
                ),
              ),
              _SettingsTile(
                icon: Icons.devices_other_outlined,
                title: 'Active sessions'.tr,
                subtitle: 'Review devices logged into your account'.tr,
                onTap: () => _showInfoDialog(
                  'Active sessions'.tr,
                  'You can review and disconnect devices from a future update.'.tr,
                ),
              ),
            ],
          ),
          _SettingsSection(
            title: 'App'.tr,
            items: [
              _SettingsSwitchTile(
                icon: Icons.dark_mode_outlined,
                title: 'Dark mode'.tr,
                subtitle: 'Use dark theme for low-light browsing'.tr,
                value: _darkMode,
                onChanged: (value) async {
                  setState(() => _darkMode = value);
                  await _saveToggle('settings_dark_mode', value);
                  Get.changeThemeMode(value ? ThemeMode.dark : ThemeMode.light);
                },
              ),
              _SettingsTile(
                icon: Icons.language_outlined,
                title: 'Language'.tr,
                subtitle: _languageName,
                onTap: _showLanguagePicker,
              ),
              _SettingsTile(
                icon: Icons.delete_outline,
                title: 'Clear cache'.tr,
                subtitle: 'Remove temporary app data'.tr,
                onTap: () async {
                  final prefs = await SharedPreferences.getInstance();
                  final keysToClear = [
                    'settings_push_notifications',
                    'settings_match_notifications',
                    'settings_party_notifications',
                    'settings_private_profile',
                    'settings_show_online_status',
                    'settings_allow_messages',
                    'settings_show_in_search',
                    'settings_dark_mode',
                  ];

                  for (final key in keysToClear) {
                    await prefs.remove(key);
                  }

                  await prefs.remove(ApiConstants.keyUserSettings);
                  await _loadSettings();
                  Get.snackbar(
                    'Cache cleared'.tr,
                    'Temporary local settings have been reset without affecting your login session.'
                        .tr,
                    snackPosition: SnackPosition.BOTTOM,
                  );
                },
              ),
            ],
          ),
          _SettingsSection(
            title: 'Support'.tr,
            items: [
              _SettingsTile(
                icon: Icons.help_outline,
                title: 'Help center'.tr,
                subtitle: 'Guides and troubleshooting'.tr,
                onTap: () => _showInfoDialog(
                  'Help center'.tr,
                  'Support articles will be added soon.'.tr,
                ),
              ),
              _SettingsTile(
                icon: Icons.feedback_outlined,
                title: 'Send feedback'.tr,
                subtitle: 'Share ideas or report issues'.tr,
                onTap: () => _showInfoDialog(
                  'Send feedback'.tr,
                  'Feedback form will be available in the next release.'.tr,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}

class _SettingsSection extends StatelessWidget {
  final String title;
  final List<Widget> items;

  const _SettingsSection({
    required this.title,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 8, bottom: 8),
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: AppColors.textSecondary,
                letterSpacing: 0.5,
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(children: items),
          ),
        ],
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: AppColors.primary, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_forward_ios,
                size: 16,
                color: AppColors.textLight,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsSwitchTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SettingsSwitchTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: AppColors.primary, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            activeColor: AppColors.primary,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class PrivacySettingsScreen extends StatefulWidget {
  const PrivacySettingsScreen({super.key});

  @override
  State<PrivacySettingsScreen> createState() => _PrivacySettingsScreenState();
}

class _PrivacySettingsScreenState extends State<PrivacySettingsScreen> {
  bool _privateProfile = false;
  bool _showOnline = true;
  bool _allowMessages = true;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _privateProfile = prefs.getBool('settings_private_profile') ?? false;
      _showOnline = prefs.getBool('settings_show_online_status') ?? true;
      _allowMessages = prefs.getBool('settings_allow_messages') ?? true;
    });
  }

  Future<void> _save(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text('Privacy settings'.tr),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios),
          onPressed: () => Get.back(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _SettingsSwitchTile(
            icon: Icons.visibility_off_outlined,
            title: 'Private profile'.tr,
            subtitle: 'Only approved people can view your profile'.tr,
            value: _privateProfile,
            onChanged: (value) {
              setState(() => _privateProfile = value);
              _save('settings_private_profile', value);
            },
          ),
          _SettingsSwitchTile(
            icon: Icons.online_prediction,
            title: 'Online status'.tr,
            subtitle: 'Let others see when you are active'.tr,
            value: _showOnline,
            onChanged: (value) {
              setState(() => _showOnline = value);
              _save('settings_show_online_status', value);
            },
          ),
          _SettingsSwitchTile(
            icon: Icons.chat_bubble_outline,
            title: 'Direct messages'.tr,
            subtitle: 'Allow users to message you directly'.tr,
            value: _allowMessages,
            onChanged: (value) {
              setState(() => _allowMessages = value);
              _save('settings_allow_messages', value);
            },
          ),
          const SizedBox(height: 12),
          _SettingsTile(
            icon: Icons.block_outlined,
            title: 'Blocked users'.tr,
            subtitle: 'Review and remove people on your block list'.tr,
            onTap: () => Get.to(() => const BlockedUsersScreen()),
          ),
        ],
      ),
    );
  }
}
