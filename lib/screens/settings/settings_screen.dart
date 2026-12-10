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
  bool _twoFactorEnabled = false;
  bool _loadingTwoFactor = false;
  late String _languageCode;

  @override
  void initState() {
    super.initState();
    _languageCode = AppLocale.codeFromLocale(Get.locale);
    _loadSettings();
    _loadTwoFactorStatus();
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

  Future<void> _loadSettingsFromBackend() async {
    try {
      final response = await _authController.apiService.get(
        ApiConstants.getUserSettings,
      );
      if (response.data is! Map || response.data['success'] != true) {
        throw StateError(
          response.data is Map
              ? response.data['message']?.toString() ?? 'Unable to load settings.'
              : 'Unable to load settings.',
        );
      }
      final data = response.data['data'];
      if (data is Map && mounted) {
        final map = Map<String, dynamic>.from(data);
        final prefs = await SharedPreferences.getInstance();
        setState(() {
          _pushNotifications = map['settings_push_notifications'] != false;
          _matchNotifications = map['settings_match_notifications'] != false;
          _partyNotifications = map['settings_party_notifications'] != false;
          _privateProfile = map['settings_private_profile'] == true;
          _showOnlineStatus = map['settings_show_online_status'] != false;
          _allowMessages = map['settings_allow_messages'] != false;
          _showProfileInSearch = map['settings_show_in_search'] != false;
          _darkMode = map['settings_dark_mode'] == true;
        });
        for (final entry in _buildSettingsPayload().entries) {
          await prefs.setBool(entry.key, entry.value);
        }
        await prefs.setString(
          ApiConstants.keyUserSettings,
          jsonEncode(_buildSettingsPayload()),
        );
        Get.changeThemeMode(_darkMode ? ThemeMode.dark : ThemeMode.light);
      }
    } catch (e) {
      if (mounted) {
        Get.snackbar(
          'Could not load settings'.tr,
          e.toString(),
          snackPosition: SnackPosition.BOTTOM,
        );
      }
    }
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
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

  bool _settingValue(String key) => switch (key) {
    'settings_push_notifications' => _pushNotifications,
    'settings_match_notifications' => _matchNotifications,
    'settings_party_notifications' => _partyNotifications,
    'settings_private_profile' => _privateProfile,
    'settings_show_online_status' => _showOnlineStatus,
    'settings_allow_messages' => _allowMessages,
    'settings_show_in_search' => _showProfileInSearch,
    'settings_dark_mode' => _darkMode,
    _ => throw ArgumentError.value(key, 'key', 'Unknown setting'),
  };

  void _assignSetting(String key, bool value) {
    switch (key) {
      case 'settings_push_notifications':
        _pushNotifications = value;
        break;
      case 'settings_match_notifications':
        _matchNotifications = value;
        break;
      case 'settings_party_notifications':
        _partyNotifications = value;
        break;
      case 'settings_private_profile':
        _privateProfile = value;
        break;
      case 'settings_show_online_status':
        _showOnlineStatus = value;
        break;
      case 'settings_allow_messages':
        _allowMessages = value;
        break;
      case 'settings_show_in_search':
        _showProfileInSearch = value;
        break;
      case 'settings_dark_mode':
        _darkMode = value;
        break;
      default:
        throw ArgumentError.value(key, 'key', 'Unknown setting');
    }
  }

  Future<void> _saveToggle(String key, bool value) async {
    final previousValue = _settingValue(key);
    setState(() => _assignSetting(key, value));
    try {
      final response = await _authController.apiService.post(
        ApiConstants.updateUserSettings,
        data: {'settings': {key: value}},
      );
      if (response.data is! Map || response.data['success'] != true) {
        throw StateError(
          response.data is Map
              ? response.data['message']?.toString() ?? 'Unable to save setting.'
              : 'Unable to save setting.',
        );
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, value);
      final settings = _buildSettingsPayload();
      await prefs.setString(ApiConstants.keyUserSettings, jsonEncode(settings));
      if (key == 'settings_dark_mode') {
        Get.changeThemeMode(value ? ThemeMode.dark : ThemeMode.light);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _assignSetting(key, previousValue));
      }
      Get.snackbar(
        'Could not save setting'.tr,
        error.toString(),
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  Future<void> _loadTwoFactorStatus() async {
    setState(() => _loadingTwoFactor = true);
    try {
      final response = await _authController.apiService.get(
        ApiConstants.twoFactor,
      );
      if (response.data is! Map || response.data['success'] != true) {
        throw StateError(
          response.data is Map
              ? response.data['message']?.toString() ?? 'Unable to load status.'
              : 'Unable to load status.',
        );
      }
      if (mounted) {
        setState(
          () => _twoFactorEnabled = response.data['data']?['enabled'] == true,
        );
      }
    } catch (error) {
      if (mounted) {
        Get.snackbar(
          'Could not load security status'.tr,
          error.toString(),
          snackPosition: SnackPosition.BOTTOM,
        );
      }
    } finally {
      if (mounted) setState(() => _loadingTwoFactor = false);
    }
  }

  Future<void> _manageTwoFactor() async {
    if (_loadingTwoFactor) return;
    try {
      if (_twoFactorEnabled) {
        final code = await _askForAuthenticatorCode(
          title: 'Turn off two-factor authentication'.tr,
        );
        if (code == null) return;
        final response = await _authController.apiService.post(
          ApiConstants.twoFactor,
          data: {'action': 'disable', 'code': code},
        );
        if (response.data is! Map || response.data['success'] != true) {
          throw StateError(
            response.data is Map
                ? response.data['message']?.toString() ?? 'Could not disable 2FA.'
                : 'Could not disable 2FA.',
          );
        }
        if (!mounted) return;
        setState(() => _twoFactorEnabled = false);
        Get.snackbar(
          'Security updated'.tr,
          'Two-factor authentication disabled.'.tr,
        );
        return;
      }

      final setup = await _authController.apiService.post(
        ApiConstants.twoFactor,
        data: {'action': 'begin_setup'},
      );
      if (setup.data is! Map || setup.data['success'] != true) {
        throw StateError(
          setup.data is Map
              ? setup.data['message']?.toString() ?? 'Could not start setup.'
              : 'Could not start setup.',
        );
      }
      final secret = setup.data['data']?['secret']?.toString();
      if (secret == null || secret.isEmpty) {
        throw StateError('The server did not return an authenticator secret.');
      }
      final code = await _askForAuthenticatorCode(
        title: 'Set up authenticator app'.tr,
        secret: secret,
      );
      if (code == null) return;
      final response = await _authController.apiService.post(
        ApiConstants.twoFactor,
        data: {'action': 'enable', 'code': code},
      );
      if (response.data is! Map || response.data['success'] != true) {
        throw StateError(
          response.data is Map
              ? response.data['message']?.toString() ?? 'Could not enable 2FA.'
              : 'Could not enable 2FA.',
        );
      }
      if (!mounted) return;
      setState(() => _twoFactorEnabled = true);
      Get.snackbar(
        'Security updated'.tr,
        'Two-factor authentication enabled.'.tr,
      );
    } catch (error) {
      if (mounted) {
        Get.snackbar(
          'Security update failed'.tr,
          error.toString(),
          snackPosition: SnackPosition.BOTTOM,
        );
      }
    }
  }

  Future<String?> _askForAuthenticatorCode({
    required String title,
    String? secret,
  }) async {
    final codeController = TextEditingController();
    try {
      return await Get.dialog<String>(
        AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (secret != null) ...[
                  Text('Add this key to your authenticator app:'.tr),
                  const SizedBox(height: 8),
                  SelectableText(
                    secret,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                ],
                Text('Enter the current six-digit authenticator code.'.tr),
                const SizedBox(height: 8),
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
    } finally {
      codeController.dispose();
    }
  }

  void _showActiveSessions() {
    Get.to(() => const ActiveSessionsScreen());
  }

  Future<void> _clearImageCache() async {
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    Get.snackbar(
      'Image cache cleared'.tr,
      'Temporary in-memory image data was cleared. Your settings and sign-in were kept.'
          .tr,
      snackPosition: SnackPosition.BOTTOM,
    );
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
                subtitle:
                    'Only mutual followers can view your profile'.tr,
                value: _privateProfile,
                onChanged: (value) =>
                    _saveToggle('settings_private_profile', value),
              ),
              _SettingsSwitchTile(
                icon: Icons.online_prediction,
                title: 'Show online status'.tr,
                subtitle: 'Let others see when you are active'.tr,
                value: _showOnlineStatus,
                onChanged: (value) =>
                    _saveToggle('settings_show_online_status', value),
              ),
              _SettingsSwitchTile(
                icon: Icons.search_outlined,
                title: 'Show in search results'.tr,
                subtitle: 'Allow others to discover your profile'.tr,
                value: _showProfileInSearch,
                onChanged: (value) =>
                    _saveToggle('settings_show_in_search', value),
              ),
              _SettingsSwitchTile(
                icon: Icons.chat_bubble_outline,
                title: 'Allow direct messages'.tr,
                subtitle: 'Let users message you without match'.tr,
                value: _allowMessages,
                onChanged: (value) =>
                    _saveToggle('settings_allow_messages', value),
              ),
            ],
          ),
          _SettingsSection(
            title: 'Notifications'.tr,
            items: [
              _SettingsSwitchTile(
                icon: Icons.notifications_none,
                title: 'In-app notifications'.tr,
                subtitle: 'Alerts appear while the app is open'.tr,
                value: _pushNotifications,
                onChanged: (value) =>
                    _saveToggle('settings_push_notifications', value),
              ),
              _SettingsSwitchTile(
                icon: Icons.favorite_border,
                title: 'Follower alerts'.tr,
                subtitle: 'When someone follows your profile'.tr,
                value: _matchNotifications,
                onChanged: (value) =>
                    _saveToggle('settings_match_notifications', value),
              ),
              _SettingsSwitchTile(
                icon: Icons.celebration_outlined,
                title: 'Party alerts'.tr,
                subtitle: 'Gifts and updates from Party rooms'.tr,
                value: _partyNotifications,
                onChanged: (value) =>
                    _saveToggle('settings_party_notifications', value),
              ),
            ],
          ),
          _SettingsSection(
            title: 'Security'.tr,
            items: [
              _SettingsTile(
                icon: Icons.shield_outlined,
                title: 'Two-factor authentication'.tr,
                subtitle: _loadingTwoFactor
                    ? 'Checking status'.tr
                    : _twoFactorEnabled
                    ? 'Enabled'.tr
                    : 'Disabled'.tr,
                onTap: _manageTwoFactor,
              ),
              _SettingsTile(
                icon: Icons.devices_other_outlined,
                title: 'Active sessions'.tr,
                subtitle: 'Manage devices logged into your account'.tr,
                onTap: _showActiveSessions,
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
                onChanged: (value) => _saveToggle('settings_dark_mode', value),
              ),
              _SettingsTile(
                icon: Icons.language_outlined,
                title: 'Language'.tr,
                subtitle: _languageName,
                onTap: _showLanguagePicker,
              ),
              _SettingsTile(
                icon: Icons.delete_outline,
                title: 'Clear image cache'.tr,
                subtitle: 'Free temporary in-memory image data'.tr,
                onTap: _clearImageCache,
              ),
            ],
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}

class ActiveSessionsScreen extends StatefulWidget {
  const ActiveSessionsScreen({super.key});

  @override
  State<ActiveSessionsScreen> createState() => _ActiveSessionsScreenState();
}

class _ActiveSessionsScreenState extends State<ActiveSessionsScreen> {
  final AuthController _authController = Get.find<AuthController>();
  List<Map<String, dynamic>> _sessions = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadSessions();
  }

  Future<void> _loadSessions() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await _authController.apiService.get(
        ApiConstants.manageSessions,
      );
      if (response.data is! Map || response.data['success'] != true) {
        throw StateError(
          response.data is Map
              ? response.data['message']?.toString() ?? 'Unable to load sessions.'
              : 'Unable to load sessions.',
        );
      }
      final data = response.data['data'];
      if (data is! List) throw StateError('The server returned invalid sessions.');
      if (mounted) {
        setState(() {
          _sessions = data
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList();
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _revokeSession(Map<String, dynamic> session) async {
    final confirmed = await Get.dialog<bool>(
      AlertDialog(
        title: Text('Sign out this device?'.tr),
        content: Text('This device will need to sign in again.'.tr),
        actions: [
          TextButton(
            onPressed: () => Get.back(result: false),
            child: Text('Cancel'.tr),
          ),
          FilledButton(
            onPressed: () => Get.back(result: true),
            child: Text('Sign out'.tr),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final response = await _authController.apiService.post(
        ApiConstants.manageSessions,
        data: {
          'action': 'revoke',
          'session_id': session['session_id'],
        },
      );
      if (response.data is! Map || response.data['success'] != true) {
        throw StateError(
          response.data is Map
              ? response.data['message']?.toString() ?? 'Unable to sign out session.'
              : 'Unable to sign out session.',
        );
      }
      await _loadSessions();
    } catch (error) {
      Get.snackbar(
        'Could not sign out device'.tr,
        error.toString(),
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  Future<void> _revokeOtherSessions() async {
    final confirmed = await Get.dialog<bool>(
      AlertDialog(
        title: Text('Sign out other devices?'.tr),
        content: Text('This keeps the current device signed in.'.tr),
        actions: [
          TextButton(
            onPressed: () => Get.back(result: false),
            child: Text('Cancel'.tr),
          ),
          FilledButton(
            onPressed: () => Get.back(result: true),
            child: Text('Sign out others'.tr),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final response = await _authController.apiService.post(
        ApiConstants.manageSessions,
        data: {'action': 'revoke_others'},
      );
      if (response.data is! Map || response.data['success'] != true) {
        throw StateError(
          response.data is Map
              ? response.data['message']?.toString() ?? 'Unable to sign out devices.'
              : 'Unable to sign out devices.',
        );
      }
      await _loadSessions();
      Get.snackbar(
        'Sessions updated'.tr,
        response.data['message']?.toString() ?? 'Other sessions signed out.'.tr,
      );
    } catch (error) {
      Get.snackbar(
        'Could not sign out devices'.tr,
        error.toString(),
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  String _sessionSubtitle(Map<String, dynamic> session) {
    final deviceId = session['device_id']?.toString();
    final createdAt = DateTime.tryParse(session['created_at']?.toString() ?? '');
    final device = deviceId == null || deviceId.isEmpty
        ? 'Unknown device'.tr
        : 'Device'.tr +
              ' • ${deviceId.substring(0, deviceId.length < 8 ? deviceId.length : 8)}';
    final date = createdAt == null
        ? ''
        : createdAt.toLocal().toString().substring(0, 16);
    return date.isEmpty ? device : '$device • $date';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text('Active sessions'.tr),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios),
          onPressed: () => Get.back(),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _loadSessions,
                      child: Text('Try again'.tr),
                    ),
                  ],
                ),
              ),
            )
          : _sessions.isEmpty
          ? Center(child: Text('No active sessions'.tr))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_sessions.any((session) => session['is_current'] != true))
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _revokeOtherSessions,
                      child: Text('Sign out other devices'.tr),
                    ),
                  ),
                ..._sessions.map((session) {
                  final isCurrent = session['is_current'] == true;
                  return Card(
                    child: ListTile(
                      leading: Icon(
                        isCurrent ? Icons.phone_iphone : Icons.devices,
                        color: AppColors.primary,
                      ),
                      title: Text(
                        isCurrent ? 'This device'.tr : 'Signed-in device'.tr,
                      ),
                      subtitle: Text(_sessionSubtitle(session)),
                      trailing: isCurrent
                          ? Text('Current'.tr)
                          : IconButton(
                              tooltip: 'Sign out'.tr,
                              icon: const Icon(Icons.logout),
                              onPressed: () => _revokeSession(session),
                            ),
                    ),
                  );
                }),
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
