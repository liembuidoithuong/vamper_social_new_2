import 'dart:typed_data';

const keyboardStickerImageMimeTypes = <String>[
  // Some keyboard providers advertise a generic image MIME type for GIFs and
  // stickers. Keep the concrete types too so Flutter can validate callbacks.
  'image/*',
  'image/gif',
  'image/jpeg',
  'image/png',
  'image/webp',
];

const keyboardStickerImageMaxBytes = 5 * 1024 * 1024;
const keyboardStickerGifMaxBytes = 10 * 1024 * 1024;

String? keyboardStickerMimeType(String mimeType, Uint8List bytes) {
  final normalized = mimeType.split(';').first.trim().toLowerCase();
  if (normalized != 'image/*' && normalized.startsWith('image/')) {
    return keyboardStickerExtensionForMimeType(normalized) == null
        ? null
        : normalized;
  }

  if (bytes.length >= 6 &&
      (String.fromCharCodes(bytes.take(6)) == 'GIF87a' ||
          String.fromCharCodes(bytes.take(6)) == 'GIF89a')) {
    return 'image/gif';
  }
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4e &&
      bytes[3] == 0x47) {
    return 'image/png';
  }
  if (bytes.length >= 3 &&
      bytes[0] == 0xff &&
      bytes[1] == 0xd8 &&
      bytes[2] == 0xff) {
    return 'image/jpeg';
  }
  if (bytes.length >= 12 &&
      String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
      String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
    return 'image/webp';
  }
  return null;
}

String? keyboardStickerExtensionForMimeType(String mimeType) {
  return switch (mimeType.split(';').first.trim().toLowerCase()) {
    'image/gif' => 'gif',
    'image/jpeg' => 'jpg',
    'image/png' => 'png',
    'image/webp' => 'webp',
    _ => null,
  };
}

int keyboardStickerMaxBytesForMimeType(String mimeType) {
  return mimeType.split(';').first.trim().toLowerCase() == 'image/gif'
      ? keyboardStickerGifMaxBytes
      : keyboardStickerImageMaxBytes;
}
