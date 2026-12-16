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

    expect(gif.messageType, 'gif');
    expect(gif.mediaUrl, 'uploads/messages/group.gif');
    expect(sticker.messageType, 'sticker');
    expect(sticker.content, 'love_heart');
  });
}
