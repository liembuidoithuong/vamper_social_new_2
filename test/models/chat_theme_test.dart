import 'package:flutter_test/flutter_test.dart';
import 'package:vamper/models/chat_theme.dart';
import 'package:vamper/models/conversation_model.dart';

void main() {
  test('chat themes have unique stable IDs and an unknown ID falls back', () {
    final themeIds = chatThemeOptions.map((theme) => theme.id).toSet();

    expect(themeIds.length, chatThemeOptions.length);
    expect(
      themeIds,
      containsAll([
        'classic',
        'ocean',
        'sunset',
        'love',
        'midnight',
        'forest',
        'lavender',
      ]),
    );
    expect(chatThemeForId('unknown').id, 'classic');
  });

  test('conversation reads a shared theme and defaults older responses', () {
    final Map<String, dynamic> baseConversation = {
      'conversation_id': 12,
      'partner_id': 34,
      'partner_name': 'Alex',
      'partner_gender': 'other',
      'partner_age': 25,
      'partner_verified': false,
      'last_message': 'Hello',
      'unread_count': 0,
    };

    expect(
      ConversationModel.fromJson({
        ...baseConversation,
        'chat_theme_id': 'ocean',
      }).chatThemeId,
      'ocean',
    );
    expect(
      ConversationModel.fromJson(baseConversation).chatThemeId,
      'classic',
    );
  });
}
