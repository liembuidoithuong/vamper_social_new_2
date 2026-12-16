class GroupChatModel {
  final int id;
  final int ownerId;
  final String title;
  final String? description;
  final String? photoUrl;
  final String type;
  final String visibility;
  final String chatThemeId;
  final String? inviteToken;
  final int memberCount;
  final int unreadCount;
  final String? lastMessagePreview;
  final DateTime updatedAt;
  final String role;

  const GroupChatModel({
    required this.id,
    required this.ownerId,
    required this.title,
    this.description,
    this.photoUrl,
    required this.type,
    required this.visibility,
    this.chatThemeId = 'classic',
    this.inviteToken,
    this.memberCount = 0,
    this.unreadCount = 0,
    this.lastMessagePreview,
    required this.updatedAt,
    this.role = 'member',
  });

  factory GroupChatModel.fromJson(Map<String, dynamic> json) {
    return GroupChatModel(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      ownerId: int.tryParse(json['owner_id']?.toString() ?? '') ?? 0,
      title: json['title']?.toString() ?? 'Group',
      description: json['description']?.toString(),
      photoUrl: json['photo_url']?.toString(),
      type: json['type']?.toString() ?? 'private',
      visibility: json['visibility']?.toString() ?? 'private',
      chatThemeId: json['chat_theme_id']?.toString() ?? 'classic',
      inviteToken: json['invite_token']?.toString(),
      memberCount: int.tryParse(json['member_count']?.toString() ?? '') ?? 0,
      unreadCount: int.tryParse(json['unread_count']?.toString() ?? '') ?? 0,
      lastMessagePreview: json['last_message_preview']?.toString(),
      updatedAt: DateTime.tryParse(
            json['last_message_at']?.toString() ??
                json['updated_at']?.toString() ??
                '',
          ) ??
          DateTime.now(),
      role: json['role']?.toString() ?? 'member',
    );
  }
}

class GroupMessageModel {
  final int id;
  final int groupId;
  final int? senderId;
  final String? senderName;
  final String? senderPhoto;
  final String messageType;
  final String? content;
  final String? mediaUrl;
  final String? mediaName;
  final String? mediaMimeType;
  final int? mediaSize;
  final int? replyToMessageId;
  final bool isEdited;
  final bool isDeleted;
  final bool isPinned;
  final int reactionCount;
  final DateTime createdAt;

  const GroupMessageModel({
    required this.id,
    required this.groupId,
    this.senderId,
    this.senderName,
    this.senderPhoto,
    required this.messageType,
    this.content,
    this.mediaUrl,
    this.mediaName,
    this.mediaMimeType,
    this.mediaSize,
    this.replyToMessageId,
    this.isEdited = false,
    this.isDeleted = false,
    this.isPinned = false,
    this.reactionCount = 0,
    required this.createdAt,
  });

  factory GroupMessageModel.fromJson(Map<String, dynamic> json) {
    return GroupMessageModel(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      groupId: int.tryParse(json['group_id']?.toString() ?? '') ?? 0,
      senderId: int.tryParse(json['sender_id']?.toString() ?? ''),
      senderName: json['full_name']?.toString(),
      senderPhoto: json['profile_photo']?.toString(),
      messageType: json['message_type']?.toString() ?? 'text',
      content: json['content']?.toString(),
      mediaUrl: json['media_url']?.toString(),
      mediaName: json['media_name']?.toString(),
      mediaMimeType: json['media_mime_type']?.toString(),
      mediaSize: int.tryParse(json['media_size']?.toString() ?? ''),
      replyToMessageId: int.tryParse(
        json['reply_to_message_id']?.toString() ?? '',
      ),
      isEdited:
          json['is_edited'] == true ||
          json['is_edited']?.toString() == '1',
      isDeleted:
          json['is_deleted'] == true ||
          json['is_deleted']?.toString() == '1',
      isPinned:
          json['is_pinned'] == true ||
          json['is_pinned']?.toString() == '1',
      reactionCount:
          int.tryParse(json['reaction_count']?.toString() ?? '') ?? 0,
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}
