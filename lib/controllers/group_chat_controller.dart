import 'dart:async';

import 'package:cross_file/cross_file.dart';
import 'package:dio/dio.dart' as dio;
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import '../core/constants/api_constants.dart';
import '../models/chat_theme.dart';
import '../models/group_chat_model.dart';
import '../services/api_service.dart';
import 'auth_controller.dart';

class GroupChatController extends GetxController {
  final ApiService _apiService = ApiService();
  final AuthController _authController = Get.find<AuthController>();

  final RxList<GroupChatModel> groups = <GroupChatModel>[].obs;
  final RxList<GroupMessageModel> messages = <GroupMessageModel>[].obs;
  final RxList<Map<String, dynamic>> members = <Map<String, dynamic>>[].obs;
  final RxList<Map<String, dynamic>> joinRequests =
      <Map<String, dynamic>>[].obs;
  final RxBool isLoading = false.obs;
  final RxBool isSending = false.obs;
  final RxString activeThemeId = 'classic'.obs;

  int get currentUserId =>
      int.tryParse(_authController.currentUser.value?.id ?? '') ?? 0;

  Timer? _pollTimer;
  int _activeGroupId = 0;
  int _lastMessageId = 0;
  int? _lastChangedAfterSeconds;

  @override
  void onInit() {
    super.onInit();
    fetchGroups();
  }

  @override
  void onClose() {
    stopPolling();
    super.onClose();
  }

  Future<void> fetchGroups() async {
    isLoading.value = true;
    try {
      final response = await _apiService.post(
        ApiConstants.groupChat,
        data: {'action': 'list'},
      );
      if (response.data['success'] == true) {
        groups.value = (response.data['data'] as List? ?? const [])
            .map(
              (item) => GroupChatModel.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList();
      }
    } catch (error) {
      Get.snackbar(
        'Unable to load groups',
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
        duration: const Duration(seconds: 8),
      );
    } finally {
      isLoading.value = false;
    }
  }

  Future<GroupChatModel?> createGroup({
    required String title,
    String? description,
  }) async {
    try {
      final response = await _apiService.post(
        ApiConstants.groupChat,
        data: {
          'action': 'create',
          'title': title,
          'description': description ?? '',
          'visibility': 'private',
        },
      );
      if (response.data['success'] != true) {
        throw StateError(
          response.data['message']?.toString() ??
              'The server did not create the group.',
        );
      }

      final group = GroupChatModel.fromJson(
        Map<String, dynamic>.from(response.data['data'] as Map),
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        groups.insert(0, group);
      });
      return group;
    } catch (error) {
      Get.snackbar(
        'Unable to create group',
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
        duration: const Duration(seconds: 8),
      );
      return null;
    }
  }

  Future<Map<String, dynamic>?> getGroup(int groupId) async {
    final response = await _apiService.post(
      ApiConstants.groupChat,
      data: {'action': 'get', 'group_id': groupId},
    );
    if (response.data['success'] != true) return null;
    return Map<String, dynamic>.from(response.data['data'] as Map);
  }

  Future<bool> updateGroupInfo({
    required int groupId,
    required String title,
    required String description,
  }) async {
    try {
      final response = await _apiService.post(
        ApiConstants.groupChat,
        data: {
          'action': 'update',
          'group_id': groupId,
          'title': title.trim(),
          'description': description.trim(),
        },
      );
      if (response.data['success'] != true) {
        throw StateError(
          response.data['message']?.toString() ??
              'The server did not update the group.',
        );
      }
      await fetchGroups();
      return true;
    } catch (error) {
      Get.snackbar(
        'Unable to edit group',
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
        duration: const Duration(seconds: 8),
      );
      return false;
    }
  }

  Future<String?> updateGroupPhoto({
    required int groupId,
    required XFile imageFile,
  }) async {
    try {
      final bytes = await imageFile.readAsBytes();
      if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
        throw StateError('Choose an image smaller than 5 MB.');
      }
      final response = await _apiService.post(
        ApiConstants.groupChat,
        data: dio.FormData.fromMap({
          'action': 'update_photo',
          'group_id': groupId,
          'photo': dio.MultipartFile.fromBytes(bytes, filename: imageFile.name),
        }),
      );
      if (response.data['success'] != true) {
        throw StateError(
          response.data['message']?.toString() ??
              'Could not update group photo.',
        );
      }
      await fetchGroups();
      return response.data['photo_url']?.toString();
    } catch (error) {
      Get.snackbar(
        'Unable to update group photo',
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
      return null;
    }
  }

  Future<bool> deleteGroup(int groupId) async {
    try {
      final response = await _apiService.post(
        ApiConstants.groupChat,
        data: {'action': 'delete', 'group_id': groupId},
      );
      if (response.data['success'] != true) {
        throw StateError(
          response.data['message']?.toString() ??
              'The server did not delete the group.',
        );
      }
      groups.removeWhere((group) => group.id == groupId);
      if (_activeGroupId == groupId) stopPolling();
      return true;
    } catch (error) {
      Get.snackbar(
        'Unable to delete group',
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
        duration: const Duration(seconds: 8),
      );
      return false;
    }
  }

  Future<void> fetchMembers(int groupId) async {
    final response = await _apiService.post(
      ApiConstants.groupChat,
      data: {'action': 'members', 'group_id': groupId},
    );
    if (response.data['success'] == true) {
      members.value = (response.data['data'] as List? ?? const [])
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
    }
  }

  Future<void> fetchJoinRequests(int groupId) async {
    final response = await _apiService.post(
      ApiConstants.groupChat,
      data: {'action': 'join_requests', 'group_id': groupId},
    );
    if (response.data['success'] == true) {
      joinRequests.value = (response.data['data'] as List? ?? const [])
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
    } else {
      joinRequests.clear();
    }
  }

  Future<bool> reviewJoinRequest({
    required int groupId,
    required int targetUserId,
    required String decision,
  }) async {
    try {
      final response = await _apiService.post(
        ApiConstants.groupChat,
        data: {
          'action': 'review_join_request',
          'group_id': groupId,
          'target_user_id': targetUserId,
          'decision': decision,
        },
      );
      if (response.data['success'] != true) {
        throw StateError(
          response.data['message']?.toString() ??
              'Could not review the join request.',
        );
      }
      await fetchJoinRequests(groupId);
      await fetchMembers(groupId);
      await fetchGroups();
      return true;
    } catch (error) {
      Get.snackbar(
        'Unable to review request',
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
      return false;
    }
  }

  void startPolling(int groupId, {String initialThemeId = 'classic'}) {
    stopPolling();
    _activeGroupId = groupId;
    _lastMessageId = 0;
    _lastChangedAfterSeconds = null;
    activeThemeId.value = chatThemeForId(initialThemeId).id;
    messages.clear();
    fetchMessages(groupId);
    fetchMembers(groupId);
    _pollTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => fetchMessages(groupId, silent: true),
    );
  }

  void stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<void> fetchMessages(int groupId, {bool silent = false}) async {
    try {
      if (!silent) isLoading.value = true;
      final response = await _apiService.post(
        ApiConstants.groupChat,
        data: {
          'action': 'sync',
          'group_id': groupId,
          'after_message_id': _lastMessageId,
          if (_lastChangedAfterSeconds != null)
            'changed_after': _lastChangedAfterSeconds,
        },
      );
      if (response.data['success'] == true) {
        final serverTime =
            int.tryParse(response.data['server_time']?.toString() ?? '') ??
            DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
        final nextChangedAfterSeconds = serverTime - 2;
        if (_lastChangedAfterSeconds == null ||
            nextChangedAfterSeconds > _lastChangedAfterSeconds!) {
          _lastChangedAfterSeconds = nextChangedAfterSeconds;
        }
        final themeId = response.data['chat_theme_id']?.toString();
        if (themeId != null) {
          activeThemeId.value = chatThemeForId(themeId).id;
        }
        final items = (response.data['data'] as List? ?? const []);
        for (final item in items) {
          final message = GroupMessageModel.fromJson(
            Map<String, dynamic>.from(item as Map),
          );
          if (message.id > _lastMessageId) _lastMessageId = message.id;
          final index = messages.indexWhere(
            (element) => element.id == message.id,
          );
          if (index >= 0) {
            messages[index] = message;
          } else {
            messages.add(message);
          }
        }
        if (messages.isNotEmpty) {
          await markRead(groupId, messages.last.id);
        }
      }
    } catch (error) {
      if (!silent) {
        Get.snackbar(
          'Unable to load messages',
          error.toString().replaceFirst('Bad state: ', ''),
          snackPosition: SnackPosition.BOTTOM,
        );
      }
    } finally {
      if (!silent) isLoading.value = false;
    }
  }

  Future<bool> sendMessage({
    required int groupId,
    required String content,
    String messageType = 'text',
    int? replyToMessageId,
  }) async {
    final trimmedContent = content.trim();
    if (trimmedContent.isEmpty && messageType == 'text') return false;
    return _sendMessagePayload(groupId, {
      'action': 'send_message',
      'group_id': groupId,
      'content': trimmedContent,
      'message_type': messageType,
      'reply_to_message_id': replyToMessageId,
    });
  }

  Future<bool> sendGifMessage({
    required int groupId,
    required XFile gifFile,
  }) async {
    try {
      final bytes = await gifFile.readAsBytes();
      if (bytes.length > 10 * 1024 * 1024) {
        throw StateError('GIF files must be 10 MB or smaller.');
      }
      if (bytes.isEmpty) {
        throw StateError('The selected GIF could not be read.');
      }

      final formData = dio.FormData.fromMap({
        'action': 'send_message',
        'group_id': groupId,
        'message_type': 'gif',
        'content': '🎞️ [GIF]',
        // Use the same generic attachment field as the rest of group uploads;
        // the endpoint routes this to its GIF validator from message_type.
        'media': dio.MultipartFile.fromBytes(
          bytes,
          filename: gifFile.name.trim().isNotEmpty
              ? gifFile.name
              : 'vamper_${DateTime.now().millisecondsSinceEpoch}.gif',
        ),
      });
      return _sendMessagePayload(groupId, formData);
    } catch (error) {
      Get.snackbar(
        'Unable to send GIF',
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
      return false;
    }
  }

  Future<bool> sendMediaMessage({
    required int groupId,
    required XFile mediaFile,
    required String messageType,
  }) async {
    const maxSizeBytes = 10 * 1024 * 1024;
    if (!const {'image', 'video', 'file'}.contains(messageType)) {
      throw ArgumentError.value(messageType, 'messageType');
    }

    try {
      final bytes = await mediaFile.readAsBytes();
      if (bytes.isEmpty) {
        throw StateError('The selected file could not be read.');
      }
      if (bytes.length > maxSizeBytes) {
        throw StateError('Files must be 10 MB or smaller.');
      }

      final content = switch (messageType) {
        'image' => '📷 [Photo]',
        'video' => '🎬 [Video]',
        _ => '📎 ${mediaFile.name}',
      };
      final formData = dio.FormData.fromMap({
        'action': 'send_message',
        'group_id': groupId,
        'message_type': messageType,
        'content': content,
        'media': dio.MultipartFile.fromBytes(bytes, filename: mediaFile.name),
      });
      return _sendMessagePayload(groupId, formData);
    } catch (error) {
      Get.snackbar(
        'Unable to send ${messageType == 'file' ? 'file' : messageType}',
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
      return false;
    }
  }

  Future<bool> sendStickerImageMessage({
    required int groupId,
    required XFile stickerFile,
  }) async {
    try {
      final bytes = await stickerFile.readAsBytes();
      if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
        throw StateError('Sticker images must be 5 MB or smaller.');
      }
      final formData = dio.FormData.fromMap({
        'action': 'send_message',
        'group_id': groupId,
        'message_type': 'sticker',
        'content': '',
        'sticker': dio.MultipartFile.fromBytes(
          bytes,
          filename: stickerFile.name,
        ),
      });
      return _sendMessagePayload(groupId, formData);
    } catch (error) {
      Get.snackbar(
        'Unable to send sticker',
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
      return false;
    }
  }

  Future<bool> _sendMessagePayload(int groupId, dynamic payload) async {
    isSending.value = true;
    try {
      final response = await _apiService.post(
        ApiConstants.groupChat,
        data: payload,
      );
      if (response.data['success'] == true) {
        await fetchMessages(groupId);
        await fetchGroups();
        return true;
      }
      Get.snackbar(
        'Unable to send',
        response.data['message']?.toString() ?? 'Group message failed.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return false;
    } catch (error) {
      final responseData = error is dio.DioException
          ? error.response?.data
          : null;
      final responseMessage = responseData is Map
          ? responseData['message']?.toString()
          : null;
      Get.snackbar(
        'Unable to send',
        responseMessage ?? error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
      return false;
    } finally {
      isSending.value = false;
    }
  }

  Future<bool> updateGroupTheme(int groupId, String themeId) async {
    final validatedThemeId = chatThemeForId(themeId).id;
    final previousThemeId = activeThemeId.value;
    activeThemeId.value = validatedThemeId;
    try {
      final response = await _apiService.post(
        ApiConstants.groupChat,
        data: {
          'action': 'set_theme',
          'group_id': groupId,
          'chat_theme_id': validatedThemeId,
        },
      );
      if (response.data['success'] != true) {
        throw StateError(
          response.data['message']?.toString() ??
              'Unable to update the group theme.',
        );
      }
      await fetchGroups();
      return true;
    } catch (error) {
      activeThemeId.value = previousThemeId;
      Get.snackbar(
        'Unable to change theme',
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
      return false;
    }
  }

  Future<bool> markRead(int groupId, int messageId) async {
    final response = await _apiService.post(
      ApiConstants.groupChat,
      data: {
        'action': 'mark_read',
        'group_id': groupId,
        'message_id': messageId,
      },
    );
    return response.data['success'] == true;
  }

  Future<void> react({
    required int groupId,
    required int messageId,
    required String reaction,
  }) async {
    await _apiService.post(
      ApiConstants.groupChat,
      data: {
        'action': 'react',
        'group_id': groupId,
        'message_id': messageId,
        'reaction': reaction,
      },
    );
  }

  Future<bool> editMessage({
    required int groupId,
    required int messageId,
    required String content,
  }) async {
    final response = await _apiService.post(
      ApiConstants.groupChat,
      data: {
        'action': 'edit_message',
        'group_id': groupId,
        'message_id': messageId,
        'content': content,
      },
    );
    if (response.data['success'] == true) {
      await fetchMessages(groupId);
      await fetchGroups();
      return true;
    }
    return false;
  }

  Future<bool> deleteMessage({
    required int groupId,
    required int messageId,
  }) async {
    final response = await _apiService.post(
      ApiConstants.groupChat,
      data: {
        'action': 'delete_message',
        'group_id': groupId,
        'message_id': messageId,
      },
    );
    if (response.data['success'] == true) {
      await fetchMessages(groupId);
      await fetchGroups();
      return true;
    }
    return false;
  }

  Future<bool> recallMessage({
    required int groupId,
    required int messageId,
  }) async {
    try {
      final response = await _apiService.post(
        ApiConstants.groupChat,
        data: {
          'action': 'recall_message',
          'group_id': groupId,
          'message_id': messageId,
        },
      );
      if (response.data['success'] != true) {
        throw StateError(
          response.data['message']?.toString() ??
              'The server did not recall this message.',
        );
      }
      await fetchMessages(groupId);
      await fetchGroups();
      return true;
    } catch (error) {
      final responseData = error is dio.DioException
          ? error.response?.data
          : null;
      final responseMessage = responseData is Map
          ? responseData['message']?.toString()
          : null;
      Get.snackbar(
        'Unable to recall message',
        responseMessage ?? error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
      return false;
    }
  }

  Future<bool> pinMessage({
    required int groupId,
    required int messageId,
  }) async {
    final response = await _apiService.post(
      ApiConstants.groupChat,
      data: {
        'action': 'pin_message',
        'group_id': groupId,
        'message_id': messageId,
      },
    );
    return response.data['success'] == true;
  }

  Future<bool> leaveGroup(int groupId, {bool preventReinvite = false}) async {
    try {
      final response = await _apiService.post(
        ApiConstants.groupChat,
        data: {
          'action': 'leave',
          'group_id': groupId,
          'prevent_reinvite': preventReinvite,
        },
      );
      if (response.data['success'] != true) {
        throw StateError(
          response.data['message']?.toString() ??
              'The server did not remove you from the group.',
        );
      }
      stopPolling();
      await fetchGroups();
      return true;
    } catch (error) {
      Get.snackbar(
        'Unable to leave group',
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
        duration: const Duration(seconds: 8),
      );
      return false;
    }
  }

  Future<bool> addMember(int groupId, int targetUserId) async {
    try {
      final response = await _apiService.post(
        ApiConstants.groupChat,
        data: {
          'action': 'add_member',
          'group_id': groupId,
          'target_user_id': targetUserId,
        },
      );
      if (response.data['success'] == true) {
        await fetchMembers(groupId);
        await fetchGroups();
        return true;
      }
      throw StateError(
        response.data['message']?.toString() ??
            'The server did not add this member.',
      );
    } catch (error) {
      final responseData = error is dio.DioException
          ? error.response?.data
          : null;
      final responseMessage = responseData is Map
          ? responseData['message']?.toString()
          : null;
      Get.snackbar(
        'Unable to add member',
        responseMessage ??
            error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
        duration: const Duration(seconds: 8),
      );
      return false;
    }
  }

  Future<bool> muteMember(int groupId, int targetUserId, int durationSeconds) {
    return _submitMemberAction(
      groupId: groupId,
      targetUserId: targetUserId,
      action: 'mute_member',
      durationSeconds: durationSeconds,
      failureTitle: 'Unable to mute member',
    );
  }

  Future<bool> unmuteMember(int groupId, int targetUserId) {
    return _submitMemberAction(
      groupId: groupId,
      targetUserId: targetUserId,
      action: 'unmute_member',
      failureTitle: 'Unable to unmute member',
    );
  }

  Future<bool> kickMember(int groupId, int targetUserId) {
    return _submitMemberAction(
      groupId: groupId,
      targetUserId: targetUserId,
      action: 'kick_member',
      failureTitle: 'Unable to remove member',
    );
  }

  Future<bool> _submitMemberAction({
    required int groupId,
    required int targetUserId,
    required String action,
    required String failureTitle,
    int? durationSeconds,
  }) async {
    try {
      final response = await _apiService.post(
        ApiConstants.groupChat,
        data: {
          'action': action,
          'group_id': groupId,
          'target_user_id': targetUserId,
          if (durationSeconds != null) 'duration_seconds': durationSeconds,
        },
      );
      if (response.data['success'] != true) {
        throw StateError(
          response.data['message']?.toString() ??
              'The server rejected this member action.',
        );
      }
      await fetchMembers(groupId);
      return true;
    } catch (error) {
      Get.snackbar(
        failureTitle,
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
        duration: const Duration(seconds: 8),
      );
      return false;
    }
  }

  Future<Map<String, dynamic>?> joinWithInvite(String inviteToken) async {
    if (inviteToken.isEmpty) return null;
    try {
      final response = await _apiService.post(
        ApiConstants.groupChat,
        data: {'action': 'join', 'invite_token': inviteToken},
      );
      if (response.data['success'] == true) {
        await fetchGroups();
        return Map<String, dynamic>.from(response.data as Map);
      }
      Get.snackbar(
        'Unable to join',
        response.data['message']?.toString() ?? 'Invite is invalid.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return null;
    } catch (error) {
      final responseData = error is dio.DioException
          ? error.response?.data
          : null;
      final responseMessage = responseData is Map
          ? responseData['message']?.toString()
          : null;
      Get.snackbar(
        'Unable to join',
        responseMessage ?? error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
        duration: const Duration(seconds: 8),
      );
      return null;
    }
  }

  Future<bool> setRole(int groupId, int targetUserId, String role) async {
    final response = await _apiService.post(
      ApiConstants.groupChat,
      data: {
        'action': 'set_role',
        'group_id': groupId,
        'target_user_id': targetUserId,
        'role': role,
      },
    );
    if (response.data['success'] == true) {
      await fetchMembers(groupId);
      return true;
    }
    return false;
  }

  Future<bool> removeMember(int groupId, int targetUserId) async {
    final response = await _apiService.post(
      ApiConstants.groupChat,
      data: {
        'action': 'remove_member',
        'group_id': groupId,
        'target_user_id': targetUserId,
      },
    );
    if (response.data['success'] == true) {
      await fetchMembers(groupId);
      return true;
    }
    return false;
  }
}
