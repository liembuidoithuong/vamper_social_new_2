import 'package:flutter/material.dart';

class ChatThemeOption {
  const ChatThemeOption({
    required this.id,
    required this.label,
    required this.backgroundColor,
    required this.sentBubbleColor,
    required this.receivedBubbleColor,
    required this.textColor,
    required this.accentColor,
    required this.composerColor,
    required this.headerColor,
    required this.headerTextColor,
    required this.secondaryTextColor,
  });

  final String id;
  final String label;
  final Color backgroundColor;
  final Color sentBubbleColor;
  final Color receivedBubbleColor;
  final Color textColor;
  final Color accentColor;
  final Color composerColor;
  final Color headerColor;
  final Color headerTextColor;
  final Color secondaryTextColor;
}

const chatThemeOptions = <ChatThemeOption>[
  ChatThemeOption(
    id: 'classic',
    label: 'Classic',
    backgroundColor: Color(0xFFF4F6F9),
    sentBubbleColor: Color(0xFFFF3366),
    receivedBubbleColor: Colors.white,
    textColor: Color(0xFF202124),
    accentColor: Color(0xFFFF3366),
    composerColor: Colors.white,
    headerColor: Colors.white,
    headerTextColor: Color(0xFF202124),
    secondaryTextColor: Color(0xFF8A8D91),
  ),
  ChatThemeOption(
    id: 'ocean',
    label: 'Ocean',
    backgroundColor: Color(0xFFEAF6FA),
    sentBubbleColor: Color(0xFF0787B8),
    receivedBubbleColor: Colors.white,
    textColor: Color(0xFF173B4A),
    accentColor: Color(0xFF0787B8),
    composerColor: Colors.white,
    headerColor: Color(0xFFF7FCFE),
    headerTextColor: Color(0xFF173B4A),
    secondaryTextColor: Color(0xFF688895),
  ),
  ChatThemeOption(
    id: 'sunset',
    label: 'Sunset',
    backgroundColor: Color(0xFFFFF1E9),
    sentBubbleColor: Color(0xFFE86A45),
    receivedBubbleColor: Colors.white,
    textColor: Color(0xFF4A3028),
    accentColor: Color(0xFFE86A45),
    composerColor: Colors.white,
    headerColor: Color(0xFFFFFAF7),
    headerTextColor: Color(0xFF4A3028),
    secondaryTextColor: Color(0xFF96766B),
  ),
  ChatThemeOption(
    id: 'love',
    label: 'Love',
    backgroundColor: Color(0xFFFFF0F5),
    sentBubbleColor: Color(0xFFE64980),
    receivedBubbleColor: Colors.white,
    textColor: Color(0xFF492536),
    accentColor: Color(0xFFE64980),
    composerColor: Colors.white,
    headerColor: Color(0xFFFFF8FA),
    headerTextColor: Color(0xFF492536),
    secondaryTextColor: Color(0xFF9A7184),
  ),
  ChatThemeOption(
    id: 'midnight',
    label: 'Midnight',
    backgroundColor: Color(0xFF181824),
    sentBubbleColor: Color(0xFF7655D9),
    receivedBubbleColor: Color(0xFF30303F),
    textColor: Color(0xFFF5F3FF),
    accentColor: Color(0xFFB7A2FF),
    composerColor: Color(0xFF242432),
    headerColor: Color(0xFF222230),
    headerTextColor: Color(0xFFF5F3FF),
    secondaryTextColor: Color(0xFFB4B1C4),
  ),
  ChatThemeOption(
    id: 'forest',
    label: 'Forest',
    backgroundColor: Color(0xFFEDF6EE),
    sentBubbleColor: Color(0xFF388E52),
    receivedBubbleColor: Colors.white,
    textColor: Color(0xFF263B2B),
    accentColor: Color(0xFF388E52),
    composerColor: Colors.white,
    headerColor: Color(0xFFF8FCF8),
    headerTextColor: Color(0xFF263B2B),
    secondaryTextColor: Color(0xFF718875),
  ),
  ChatThemeOption(
    id: 'lavender',
    label: 'Lavender',
    backgroundColor: Color(0xFFF2EEFA),
    sentBubbleColor: Color(0xFF7956A8),
    receivedBubbleColor: Colors.white,
    textColor: Color(0xFF382C49),
    accentColor: Color(0xFF7956A8),
    composerColor: Colors.white,
    headerColor: Color(0xFFFAF8FE),
    headerTextColor: Color(0xFF382C49),
    secondaryTextColor: Color(0xFF837494),
  ),
];

ChatThemeOption chatThemeForId(String? id) {
  for (final theme in chatThemeOptions) {
    if (theme.id == id) return theme;
  }
  return chatThemeOptions.first;
}
