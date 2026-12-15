const keyboardStickerImageMimeTypes = <String>[
  'image/gif',
  'image/jpeg',
  'image/png',
  'image/webp',
];

const keyboardStickerImageMaxBytes = 5 * 1024 * 1024;
const keyboardStickerGifMaxBytes = 10 * 1024 * 1024;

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
