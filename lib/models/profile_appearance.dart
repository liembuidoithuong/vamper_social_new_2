import 'package:flutter/material.dart';

class ProfileThemeChoice {
  const ProfileThemeChoice({
    required this.id,
    required this.label,
    required this.accentColor,
    required this.overlayColors,
  });

  final String id;
  final String label;
  final Color accentColor;
  final List<Color> overlayColors;
}

class ProfileEffectChoice {
  const ProfileEffectChoice({required this.id, required this.label});

  final String id;
  final String label;
}

const profileThemeChoices = <ProfileThemeChoice>[
  ProfileThemeChoice(
    id: 'classic',
    label: 'Classic',
    accentColor: Color(0xFF5C6BC0),
    overlayColors: [Color(0x225C6BC0), Color(0x88311B92)],
  ),
  ProfileThemeChoice(
    id: 'rainbow',
    label: 'Rainbow',
    accentColor: Color(0xFF9C27B0),
    overlayColors: [
      Color(0x66F44336),
      Color(0x55FF9800),
      Color(0x664CAF50),
      Color(0x665E35B1),
    ],
  ),
  ProfileThemeChoice(
    id: 'christmas',
    label: 'Christmas',
    accentColor: Color(0xFF00897B),
    overlayColors: [Color(0x6643A047), Color(0xAA7F0000)],
  ),
  ProfileThemeChoice(
    id: 'valentine',
    label: 'Valentine',
    accentColor: Color(0xFFE91E63),
    overlayColors: [Color(0x66F06292), Color(0xAA880E4F)],
  ),
  ProfileThemeChoice(
    id: 'halloween',
    label: 'Halloween',
    accentColor: Color(0xFFFF6D00),
    overlayColors: [Color(0x665E35B1), Color(0xAAE65100)],
  ),
  ProfileThemeChoice(
    id: 'lunar_new_year',
    label: 'Lunar New Year',
    accentColor: Color(0xFFD32F2F),
    overlayColors: [Color(0x66D32F2F), Color(0xAABF6B00)],
  ),
  ProfileThemeChoice(
    id: 'ocean',
    label: 'Ocean',
    accentColor: Color(0xFF0288D1),
    overlayColors: [Color(0x6626C6DA), Color(0xAA01579B)],
  ),
  ProfileThemeChoice(
    id: 'spring',
    label: 'Spring',
    accentColor: Color(0xFF43A047),
    overlayColors: [Color(0x6666BB6A), Color(0xAA1B5E20)],
  ),
];

const profileEffectChoices = <ProfileEffectChoice>[
  ProfileEffectChoice(id: 'none', label: 'None'),
  ProfileEffectChoice(id: 'sparkles', label: 'Sparkles'),
  ProfileEffectChoice(id: 'snowfall', label: 'Snowfall'),
  ProfileEffectChoice(id: 'hearts', label: 'Hearts'),
  ProfileEffectChoice(id: 'falling_leaves', label: 'Falling leaves'),
  ProfileEffectChoice(id: 'confetti', label: 'Confetti'),
];

ProfileThemeChoice profileThemeForId(String? id) {
  for (final theme in profileThemeChoices) {
    if (theme.id == id) return theme;
  }
  return profileThemeChoices.first;
}

ProfileEffectChoice profileEffectForId(String? id) {
  for (final effect in profileEffectChoices) {
    if (effect.id == id) return effect;
  }
  return profileEffectChoices.first;
}
