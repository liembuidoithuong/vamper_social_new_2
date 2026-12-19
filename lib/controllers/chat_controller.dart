import 'dart:async';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:dio/dio.dart' as dio;
import 'package:image_picker/image_picker.dart';
import '../core/constants/api_constants.dart';
import '../models/chat_theme.dart';
import '../models/conversation_model.dart';
import '../models/gift_model.dart';
import '../models/message_model.dart';
import '../services/api_service.dart';
import 'auth_controller.dart';

class ChatController extends GetxController {
  final ApiService _apiService = ApiService();
  final AuthController _authController = Get.find<AuthController>();

  final RxList<ConversationModel> conversations = <ConversationModel>[].obs;
  final RxList<MessageModel> messages = <MessageModel>[].obs;
  final RxBool isLoadingConversations = false.obs;
  final RxBool isLoadingMessages = false.obs;
  final RxBool isSending = false.obs;
  final RxBool isUpdatingChatTheme = false.obs;
  final RxString activeChatThemeId = 'classic'.obs;

  Timer? _pollingTimer;
  Timer? _notificationTimer;
  Timer? _conversationTimer;
  int? _activeConversationId;
  String? _activePartnerId;
  final Map<String, String> _pendingGiftRequestIds = {};
  final Set<int> _announcedGiftMessageIds = {};
  bool _isSendingGift = false;
  bool _isFetchingConversations = false;
  bool _hasMessageBaseline = false;
  void Function(MessageModel gift)? onNewReceivedGift;

  bool get hasUnreadMessages => conversations.any((c) => c.unreadCount > 0);

  Future<List<GiftModel>> fetchGifts() async {
    final response = await _apiService.get(ApiConstants.getGifts);
    if (response.data['success'] != true) {
      throw StateError(
        response.data['message']?.toString() ?? 'Unable to load gifts.',
      );
    }
    final data = response.data['data'] as List? ?? const [];
    return data
        .map(
          (gift) => GiftModel.fromJson(Map<String, dynamic>.from(gift as Map)),
        )
        .toList();
  }

  Future<MessageModel?> sendGift({
    required int conversationId,
    required String partnerId,
    required GiftModel gift,
  }) async {
    final userId = _authController.currentUser.value?.id;
    if (userId == null || _isSendingGift) return null;

    final requestKey = '$conversationId:$partnerId:${gift.id}';
    final requestId = _pendingGiftRequestIds.putIfAbsent(
      requestKey,
      GiftModel.createRequestId,
    );
    try {
      _isSendingGift = true;
      isSending.value = true;
      final response = await _apiService.post(
        ApiConstants.sendGift,
        data: {
          'context_type': 'chat',
          'context_id': conversationId,
          'receiver_id': int.tryParse(partnerId),
          'gift_id': gift.id,
          'request_id': requestId,
        },
      );
      if (response.data['success'] != true) {
        throw StateError(
          response.data['message']?.toString() ?? 'Unable to send this gift.',
        );
      }
      _pendingGiftRequestIds.remove(requestKey);

      final data = Map<String, dynamic>.from(response.data['data'] as Map);
      final sentMessage = MessageModel.fromJson(
        Map<String, dynamic>.from(data),
      );
      messages.add(sentMessage);
      final remainingCoins = int.tryParse(data['remaining_coins'].toString());
      final currentUser = _authController.currentUser.value;
      if (remainingCoins != null && currentUser != null) {
        await _authController.updateCachedUser(
          currentUser.copyWith(coins: remainingCoins),
        );
      }
      fetchConversations();
      return sentMessage;
    } catch (error) {
      Get.snackbar(
        'Unable to send gift',
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
      return null;
    } finally {
      _isSendingGift = false;
      isSending.value = false;
    }
  }

  @override
  void onInit() {
    super.onInit();
    fetchConversations();
    startNotificationPolling();
    _conversationTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => fetchConversations(),
    );
  }

  @override
  void onClose() {
    _stopPolling();
    _notificationTimer?.cancel();
    _conversationTimer?.cancel();
    super.onClose();
  }

  void startNotificationPolling() {
    _notificationTimer?.cancel();
    checkNotifications();
    _notificationTimer = Timer.periodic(const Duration(seconds: 10), (timer) {
      checkNotifications();
    });
  }

  Future<void> checkNotifications() async {
    final userId = _authController.currentUser.value?.id;
    if (userId == null) return;

    try {
      final response = await _apiService.get(
        '${ApiConstants.baseUrl}/get-notifications.php',
        params: {'user_id': userId},
      );

      if (response.data['success'] == true) {
        final List data = response.data['data'] ?? [];
        final latestAccountStatusIndex = data.indexWhere(
          (notification) =>
              notification['type'] == 'account_locked' ||
              notification['type'] == 'account_unlocked',
        );
        for (var index = 0; index < data.length; index++) {
          final notif = data[index];
          final type = notif['type']?.toString();
          final isAccountWarning = type == 'account_warning';
          final isAccountLocked = type == 'account_locked';
          final isAccountUnlocked = type == 'account_unlocked';
          final isCommentReview = type == 'comment_moderation_review';
          final isCommentApproved = type == 'comment_moderation_approved';
          final isPartyNotification = type?.startsWith('party') ?? false;
          if ((isAccountLocked || isAccountUnlocked)
              && index != latestAccountStatusIndex) {
            continue;
          }
          if (!['follow', 'gift'].contains(type)
              && !isAccountWarning
              && !isAccountLocked
              && !isAccountUnlocked
              && !isCommentReview
              && !isCommentApproved
              && !isPartyNotification) {
            continue;
          }

          Get.snackbar(
            notif['title']?.toString() ?? 'Notification',
            notif['body']?.toString() ?? 'You have a new update!',
            snackPosition: SnackPosition.TOP,
            backgroundColor: isAccountLocked
                ? Colors.red.shade800
                : isAccountWarning
                ? Colors.orange.shade800
                : isCommentReview
                ? Colors.orange.shade800
                : isAccountUnlocked
                ? Colors.green.shade700
                : isCommentApproved
                ? Colors.green.shade700
                : Colors.pink,
            colorText: Colors.white,
            duration: isAccountWarning
                    || isAccountLocked
                    || isAccountUnlocked
                    || isCommentReview
                    || isCommentApproved
                ? const Duration(seconds: 9)
                : const Duration(seconds: 4),
          );
        }
        if (data.isNotEmpty) {
          fetchConversations();
        }
      }
    } catch (e) {
      print('Error checking notifications: $e');
    }
  }

  Future<void> fetchConversations() async {
    final userId = _authController.currentUser.value?.id;
    if (userId == null || _isFetchingConversations) return;

    try {
      _isFetchingConversations = true;
      isLoadingConversations.value = true;
      final response = await _apiService.get(ApiConstants.getConversations);

      if (response.data['success'] == true) {
        final List data = response.data['data'] ?? [];
        conversations.value = data
            .map((c) => ConversationModel.fromJson(c))
            .toList();
      }
    } catch (e) {
      print('Error fetching conversations: $e');
    } finally {
      _isFetchingConversations = false;
      isLoadingConversations.value = false;
    }
  }

  Future<void> fetchMessages(
    int conversationId, {
    String? partnerId,
    bool isSilent = false,
  }) async {
    final userId = _authController.currentUser.value?.id;
    if (userId == null) return;

    try {
      if (!isSilent) isLoadingMessages.value = true;

      final Map<String, dynamic> params = {};
      if (conversationId > 0) {
        params['conversation_id'] = conversationId;
      }
      if (partnerId != null) {
        params['partner_id'] = partnerId;
      }

      final response = await _apiService.get(
        ApiConstants.getMessages,
        params: params,
      );

      if (response.data['success'] == true) {
        if (response.data['conversation_id'] != null) {
          final realCid = int.parse(
            response.data['conversation_id'].toString(),
          );
          if (_activePartnerId == null ||
              partnerId == null ||
              _activePartnerId == partnerId) {
            _activeConversationId = realCid;
            final themeId = response.data['chat_theme_id']?.toString();
            if (themeId != null) {
              activeChatThemeId.value = chatThemeForId(themeId).id;
            }
          }
        }
        final List data = response.data['data'] ?? [];
        final fetchedMessages = data
            .map((message) => MessageModel.fromJson(message))
            .toList();
        if (isSilent && _hasMessageBaseline) {
          final knownMessageIds = messages.map((message) => message.id).toSet();
          for (final message in fetchedMessages) {
            if (message.messageType == 'gift' &&
                message.receiverId == userId.toString() &&
                !knownMessageIds.contains(message.id) &&
                _announcedGiftMessageIds.add(message.id)) {
              onNewReceivedGift?.call(message);
            }
          }
        }
        _hasMessageBaseline = true;
        messages.value = fetchedMessages;
      }
    } catch (e) {
      print('Error fetching messages: $e');
      if (!isSilent) messages.clear();
    } finally {
      if (!isSilent) isLoadingMessages.value = false;
    }
  }

  void startPollingMessages(
    int conversationId, {
    String? partnerId,
    String initialThemeId = 'classic',
    void Function(MessageModel gift)? onNewReceivedGift,
  }) {
    _stopPolling();
    _activeConversationId = conversationId > 0 ? conversationId : null;
    _activePartnerId = partnerId;
    activeChatThemeId.value = chatThemeForId(initialThemeId).id;
    _hasMessageBaseline = false;
    _announcedGiftMessageIds.clear();
    this.onNewReceivedGift = onNewReceivedGift;
    _pollingTimer = Timer.periodic(const Duration(seconds: 3), (timer) {
      fetchMessages(
        _activeConversationId ?? 0,
        partnerId: partnerId,
        isSilent: true,
      );
    });
  }

  void _stopPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
    _activeConversationId = null;
    _activePartnerId = null;
  }

  Future<bool> updateConversationTheme(String themeId) async {
    if (!chatThemeOptions.any((theme) => theme.id == themeId)) {
      throw ArgumentError.value(themeId, 'themeId', 'Unknown chat theme');
    }

    final conversationId = _activeConversationId;
    if (conversationId == null || conversationId <= 0) {
      Get.snackbar(
        'Unable to change theme'.tr,
        'Wait for the conversation to finish loading, then try again.'.tr,
        snackPosition: SnackPosition.BOTTOM,
      );
      return false;
    }

    final previousThemeId = activeChatThemeId.value;
    isUpdatingChatTheme.value = true;
    activeChatThemeId.value = themeId;
    try {
      final response = await _apiService.post(
        ApiConstants.updateConversationTheme,
        data: {
          'conversation_id': conversationId,
          'chat_theme_id': themeId,
        },
      );
      if (response.data['success'] != true) {
        throw StateError(
          response.data['message']?.toString() ??
              'Unable to update this conversation theme.',
        );
      }

      final savedThemeId = response.data['chat_theme_id']?.toString();
      activeChatThemeId.value = chatThemeForId(savedThemeId ?? themeId).id;
      fetchConversations();
      return true;
    } catch (error) {
      if (_activeConversationId == conversationId) {
        activeChatThemeId.value = previousThemeId;
      }
      Get.snackbar(
        'Unable to change theme'.tr,
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
      return false;
    } finally {
      isUpdatingChatTheme.value = false;
    }
  }

  Future<bool> sendTextMessage({
    required int conversationId,
    required String partnerId,
    required String text,
    String? replyTo,
  }) async {
    final userId = _authController.currentUser.value?.id;
    if (userId == null || text.trim().isEmpty) return false;

    try {
      isSending.value = true;
      final response = await _apiService.post(
        ApiConstants.sendMessage,
        data: {
          'conversation_id': conversationId,
          'sender_id': userId,
          'receiver_id': partnerId,
          'content': text.trim(),
          'reply_to': ?replyTo,
        },
      );

      if (response.data['success'] == true) {
        final newMsg = MessageModel.fromJson(response.data['data']);
        messages.add(newMsg);
        fetchConversations(); // refresh inbox snippet
        return true;
      }
      Get.snackbar(
        'Error',
        response.data['message'] ?? 'Failed to send message',
        snackPosition: SnackPosition.BOTTOM,
      );
      return false;
    } catch (e) {
      print('Error sending message: $e');
      Get.snackbar(
        'Error',
        'Network or server error while sending message',
        snackPosition: SnackPosition.BOTTOM,
      );
      return false;
    } finally {
      isSending.value = false;
    }
  }

  Future<bool> sendStickerMessage({
    required int conversationId,
    required String partnerId,
    required String stickerId,
    String? replyTo,
  }) async {
    final userId = _authController.currentUser.value?.id;
    if (userId == null) return false;

    try {
      isSending.value = true;
      final response = await _apiService.post(
        ApiConstants.sendMessage,
        data: {
          'conversation_id': conversationId,
          'sender_id': userId,
          'receiver_id': partnerId,
          'message_type': 'sticker',
          'content': stickerId,
          'reply_to': ?replyTo,
        },
      );
      if (response.data['success'] != true) {
        throw StateError(
          response.data['message']?.toString() ?? 'Unable to send this sticker.',
        );
      }

      final message = MessageModel.fromJson(
        Map<String, dynamic>.from(response.data['data'] as Map),
      );
      messages.add(message);
      fetchConversations();
      return true;
    } catch (error) {
      Get.snackbar(
        'Unable to send sticker'.tr,
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
      return false;
    } finally {
      isSending.value = false;
    }
  }

  Future<bool> sendGifMessage({
    required int conversationId,
    required String partnerId,
    required XFile gifFile,
    String? replyTo,
  }) async {
    final userId = _authController.currentUser.value?.id;
    if (userId == null) return false;

    try {
      isSending.value = true;
      final bytes = await gifFile.readAsBytes();
      debugPrint('GIF bytes=${bytes.length} name=${gifFile.name}');
      Get.snackbar(
        'Debug',
        'GIF bytes=${bytes.length}',
        snackPosition: SnackPosition.TOP,
        duration: const Duration(seconds: 4),
      );
      if (bytes.isEmpty) return false;
      if (bytes.length > 10 * 1024 * 1024) {
        throw StateError('GIF files must be 10 MB or smaller.'.tr);
      }

      final gifFilename = gifFile.name.trim().isNotEmpty
          ? gifFile.name
          : 'vamper_${DateTime.now().millisecondsSinceEpoch}.gif';
      final formData = dio.FormData.fromMap({
        'conversation_id': conversationId,
        'sender_id': userId,
        'receiver_id': partnerId,
        'message_type': 'gif',
        'content': '🎞️ [GIF]',
        'reply_to': ?replyTo,
        'gif': dio.MultipartFile.fromBytes(
          bytes,
          filename: gifFilename,
        ),
      });
      final response = await _apiService.post(
        ApiConstants.sendMessage,
        data: formData,
      );
      if (response.data['success'] != true) {
        throw StateError(
          response.data['message']?.toString() ?? 'Unable to send this GIF.',
        );
      }

      final message = MessageModel.fromJson(
        Map<String, dynamic>.from(response.data['data'] as Map),
      );
      messages.add(message);
      fetchConversations();
      return true;
    } catch (error) {
      Get.snackbar(
        'Unable to send GIF'.tr,
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
      return false;
    } finally {
      isSending.value = false;
    }
  }

  Future<bool> sendImageMessage({
    required int conversationId,
    required String partnerId,
    required XFile imageFile,
    String? replyTo,
  }) async {
    final userId = _authController.currentUser.value?.id;
    if (userId == null) return false;

    try {
      isSending.value = true;
      final bytes = await imageFile.readAsBytes();
      debugPrint('IMAGE bytes=${bytes.length} name=${imageFile.name}');
      Get.snackbar(
        'Debug',
        'IMAGE bytes=${bytes.length}',
        snackPosition: SnackPosition.TOP,
        duration: const Duration(seconds: 4),
      );
      if (bytes.isEmpty) return false;

      final imageFilename = imageFile.name.trim().isNotEmpty
          ? imageFile.name
          : 'vamper_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final formData = dio.FormData.fromMap({
        'conversation_id': conversationId,
        'sender_id': userId,
        'receiver_id': partnerId,
        'message_type': 'image',
        'content': '📷 [Photo]',
        'reply_to': ?replyTo,
        'image': dio.MultipartFile.fromBytes(
          bytes.toList(),
          filename: imageFilename,
        ),
      });

      final response = await _apiService.post(
        ApiConstants.sendMessage,
        data: formData,
      );

      if (response.data['success'] == true) {
        final newMsg = MessageModel.fromJson(response.data['data']);
        messages.add(newMsg);
        fetchConversations(); // refresh inbox snippet
        return true;
      }
      throw StateError(
        response.data['message']?.toString() ??
            'Unable to send this image. Please try again.',
      );
    } catch (e) {
      Get.snackbar(
        'Unable to send image'.tr,
        e.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
      return false;
    } finally {
      isSending.value = false;
    }
  }

  Future<bool> sendVideoMessage({
    required int conversationId,
    required String partnerId,
    required XFile videoFile,
    String? replyTo,
  }) async {
    final userId = _authController.currentUser.value?.id;
    if (userId == null) return false;

    try {
      isSending.value = true;
      final bytes = await videoFile.readAsBytes();

      if (bytes.length > 15 * 1024 * 1024) {
        Get.snackbar(
          'Video too large',
          'Max video size is 15MB',
          snackPosition: SnackPosition.BOTTOM,
        );
        return false;
      }

      final formData = dio.FormData.fromMap({
        'conversation_id': conversationId,
        'sender_id': userId,
        'receiver_id': partnerId,
        'content': '🎬 [Video]',
        'reply_to': ?replyTo,
        'video': dio.MultipartFile.fromBytes(
          bytes.toList(),
          filename: videoFile.name,
        ),
      });

      final response = await _apiService.post(
        ApiConstants.sendMessage,
        data: formData,
      );

      if (response.data['success'] == true) {
        final newMsg = MessageModel.fromJson(response.data['data']);
        messages.add(newMsg);
        fetchConversations();
        return true;
      }
      return false;
    } catch (e) {
      print('Error sending video message: $e');
      return false;
    } finally {
      isSending.value = false;
    }
  }

  Future<bool> recallMessage(int messageId) async {
    final userId = _authController.currentUser.value?.id;
    if (userId == null) return false;

    try {
      final response = await _apiService.post(
        '${ApiConstants.baseUrl}/recall-message.php',
        data: {'message_id': messageId, 'user_id': userId},
      );

      if (response.data['success'] == true) {
        final index = messages.indexWhere((m) => m.id == messageId);
        if (index != -1) {
          final old = messages[index];
          messages[index] = MessageModel(
            id: old.id,
            conversationId: old.conversationId,
            senderId: old.senderId,
            receiverId: old.receiverId,
            messageType: 'recalled',
            content: '[Message recalled]',
            mediaUrl: null,
            replyTo: old.replyTo,
            isRead: old.isRead,
            createdAt: old.createdAt,
          );
        }
        fetchConversations();
        return true;
      }
      return false;
    } catch (e) {
      print('Error recalling message: $e');
      return false;
    }
  }

  Future<bool> reactToMessage(int messageId, String? reaction) async {
    final userId = _authController.currentUser.value?.id;
    if (userId == null) return false;

    try {
      final response = await _apiService.post(
        '${ApiConstants.baseUrl}/react-message.php',
        data: {
          'message_id': messageId,
          'user_id': userId,
          'reaction': reaction,
        },
      );

      if (response.data['success'] == true) {
        final index = messages.indexWhere((m) => m.id == messageId);
        if (index != -1) {
          final old = messages[index];
          messages[index] = MessageModel(
            id: old.id,
            conversationId: old.conversationId,
            senderId: old.senderId,
            receiverId: old.receiverId,
            messageType: old.messageType,
            content: old.content,
            mediaUrl: old.mediaUrl,
            replyTo: old.replyTo,
            reaction: reaction,
            gift: old.gift,
            alreadyProcessed: old.alreadyProcessed,
            isRead: old.isRead,
            createdAt: old.createdAt,
          );
        }
        return true;
      }
      return false;
    } catch (e) {
      print('Error reacting to message: $e');
      return false;
    }
  }
}
