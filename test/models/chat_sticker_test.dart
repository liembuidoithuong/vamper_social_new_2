import 'package:flutter_test/flutter_test.dart';
import 'package:vamper/models/chat_sticker.dart';

void main() {
  test('Vamper stickers have unique message IDs and renderable emoji', () {
    final stickerIds = vamperChatStickers.map((sticker) => sticker.id).toList();

    expect(stickerIds.toSet().length, stickerIds.length);
    expect(
      vamperChatStickers.every((sticker) => sticker.emoji.isNotEmpty),
      isTrue,
    );
    expect(chatStickerEmoji('love_heart'), '💖');
  });

  test('unknown sticker IDs use the safe fallback', () {
    expect(chatStickerEmoji('unknown'), '✨');
  });
}
