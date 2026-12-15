class ChatSticker {
  const ChatSticker({
    required this.id,
    required this.emoji,
    required this.label,
  });

  final String id;
  final String emoji;
  final String label;
}

const vamperChatStickers = <ChatSticker>[
  ChatSticker(id: 'love_heart', emoji: '💖', label: 'Love'),
  ChatSticker(id: 'heart_eyes', emoji: '😍', label: 'Adore'),
  ChatSticker(id: 'hug', emoji: '🤗', label: 'Hug'),
  ChatSticker(id: 'kiss', emoji: '💋', label: 'Kiss'),
  ChatSticker(id: 'rose', emoji: '🌹', label: 'Rose'),
  ChatSticker(id: 'celebration', emoji: '🎉', label: 'Celebrate'),
  ChatSticker(id: 'sparkle', emoji: '✨', label: 'Sparkle'),
  ChatSticker(id: 'unicorn', emoji: '🦄', label: 'Unicorn'),
  ChatSticker(id: 'crown', emoji: '👑', label: 'Crown'),
  ChatSticker(id: 'fire', emoji: '🔥', label: 'Fire'),
  ChatSticker(id: 'teddy_bear', emoji: '🧸', label: 'Teddy bear'),
  ChatSticker(id: 'laugh', emoji: '😂', label: 'Laugh'),
  ChatSticker(id: 'wow', emoji: '🤩', label: 'Wow'),
  ChatSticker(id: 'thumbs_up', emoji: '👍', label: 'Great'),
  ChatSticker(id: 'please', emoji: '🙏', label: 'Please'),
  ChatSticker(id: 'cool', emoji: '😎', label: 'Cool'),
  ChatSticker(id: 'sleepy', emoji: '😴', label: 'Sleepy'),
  ChatSticker(id: 'cat_love', emoji: '😻', label: 'Cat love'),
];

String chatStickerEmoji(String? stickerId) {
  for (final sticker in vamperChatStickers) {
    if (sticker.id == stickerId) return sticker.emoji;
  }
  return '✨';
}
