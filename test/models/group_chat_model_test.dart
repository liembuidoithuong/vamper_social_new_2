import 'package:flutter_test/flutter_test.dart';
import 'package:vamper/models/group_chat_model.dart';

void main() {
  test('group theme loads from API and older groups default to classic', () {
    final Map<String, dynamic> group = {
      'id': 7,
      'owner_id': 3,
      'title': 'Friends',
      'type': 'private',
      'visibility': 'private',
      'updated_at': '2026-01-01 10:00:00',
    };

    expect(
      GroupChatModel.fromJson({...group, 'chat_theme_id': 'ocean'}).chatThemeId,
      'ocean',
    );
    expect(GroupChatModel.fromJson(group).chatThemeId, 'classic');
  });

  test('group messages retain GIF media and sticker IDs', () {
    final gif = GroupMessageModel.fromJson({
      'id': 12,
      'group_id': 7,
      'sender_id': 3,
      'message_type': 'gif',
      'content': '🎞️ [GIF]',
      'media_url': 'uploads/messages/group.gif',
      'created_at': '2026-01-01 10:00:00',
    });
    final sticker = GroupMessageModel.fromJson({
      'id': 13,
      'group_id': 7,
      'sender_id': 3,
      'message_type': 'sticker',
      'content': 'love_heart',
      'created_at': '2026-01-01 10:01:00',
    });
    final video = GroupMessageModel.fromJson({
      'id': 14,
      'group_id': 7,
      'sender_id': 3,
      'message_type': 'video',
      'content': '🎬 [Video]',
      'media_url': 'uploads/videos/group_clip.mp4',
      'media_name': 'clip.mp4',
      'media_mime_type': 'video/mp4',
      'media_size': 2048,
      'created_at': '2026-01-01 10:02:00',
    });
    final document = GroupMessageModel.fromJson({
      'id': 15,
      'group_id': 7,
      'sender_id': 3,
      'message_type': 'file',
      'content': '📎 notes.pdf',
      'media_url': 'uploads/files/group_notes.pdf',
      'media_name': 'notes.pdf',
      'media_mime_type': 'application/pdf',
      'media_size': 4096,
      'created_at': '2026-01-01 10:03:00',
    });
    final recalled = GroupMessageModel.fromJson({
      'id': 16,
      'group_id': 7,
      'sender_id': 3,
      'message_type': 'recalled',
      'content': '[Message recalled]',
      'created_at': '2026-01-01 10:04:00',
    });

    expect(gif.messageType, 'gif');
    expect(gif.mediaUrl, 'uploads/messages/group.gif');
    expect(sticker.messageType, 'sticker');
    expect(sticker.content, 'love_heart');
    expect(video.messageType, 'video');
    expect(video.mediaName, 'clip.mp4');
    expect(video.mediaMimeType, 'video/mp4');
    expect(video.mediaSize, 2048);
    expect(document.messageType, 'file');
    expect(document.mediaName, 'notes.pdf');
    expect(document.mediaSize, 4096);
    expect(recalled.messageType, 'recalled');
    expect(recalled.content, '[Message recalled]');
  });
}
