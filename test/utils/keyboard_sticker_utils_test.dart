import 'package:flutter_test/flutter_test.dart';
import 'package:vamper/utils/keyboard_sticker_utils.dart';

void main() {
  test('recognizes image formats supported for keyboard stickers', () {
    expect(keyboardStickerExtensionForMimeType('image/gif'), 'gif');
    expect(keyboardStickerExtensionForMimeType('image/jpeg'), 'jpg');
    expect(keyboardStickerExtensionForMimeType('image/png'), 'png');
    expect(keyboardStickerExtensionForMimeType('image/webp'), 'webp');
    expect(keyboardStickerExtensionForMimeType('image/heic'), isNull);
  });

  test('normalizes MIME parameters and applies format-specific limits', () {
    expect(
      keyboardStickerExtensionForMimeType('IMAGE/JPEG; charset=binary'),
      'jpg',
    );
    expect(
      keyboardStickerMaxBytesForMimeType('image/gif'),
      keyboardStickerGifMaxBytes,
    );
    expect(
      keyboardStickerMaxBytesForMimeType('image/png'),
      keyboardStickerImageMaxBytes,
    );
  });
}
