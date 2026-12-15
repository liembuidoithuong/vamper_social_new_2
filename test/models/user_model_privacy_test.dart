import 'package:flutter_test/flutter_test.dart';
import 'package:vamper/models/user_model.dart';

void main() {
  test('private profile response preserves public header and access flags', () {
    final user = UserModel.fromJson({
      'id': 42,
      'public_user_id': '7654321',
      'full_name': 'Private user',
      'profile_photo': 'uploads/profile.jpg',
      'cover_photo': 'uploads/cover.jpg',
      'active_profile_frame_code': 'frames/frame.png',
      'is_private_profile': true,
      'can_view_profile_details': false,
      'is_verified': true,
      'is_active': true,
      'created_at': '2026-01-01',
      'profile_theme': 'christmas',
      'profile_effect': 'snowfall',
    });

    expect(user.coverPhoto, 'uploads/cover.jpg');
    expect(user.publicUserId, '7654321');
    expect(user.activeProfileFrameCode, 'frames/frame.png');
    expect(user.isPrivateProfile, isTrue);
    expect(user.canViewProfileDetails, isFalse);
    expect(user.profileTheme, 'christmas');
    expect(user.profileEffect, 'snowfall');
    expect(user.bio, isNull);
    expect(user.dateOfBirth, isNull);
  });

  test(
    'parses optional profile details and their individual visibility flags',
    () {
      final user = UserModel.fromJson({
        'id': 43,
        'public_user_id': '1234567',
        'full_name': 'Public user',
        'education': 'University',
        'height_cm': 172,
        'marital_status': 'single',
        'interests': 'Music, travel',
        'show_education': 1,
        'show_height': 0,
        'show_marital_status': true,
        'show_interests': false,
        'is_verified': false,
        'is_active': true,
        'created_at': '2026-01-01',
      });

      expect(user.publicUserId, '1234567');
      expect(user.education, 'University');
      expect(user.heightCm, 172);
      expect(user.maritalStatus, 'single');
      expect(user.interests, 'Music, travel');
      expect(user.showEducation, isTrue);
      expect(user.showHeight, isFalse);
      expect(user.showMaritalStatus, isTrue);
      expect(user.showInterests, isFalse);
    },
  );

  test('legacy profile responses retain the existing full-profile behavior', () {
    final user = UserModel.fromJson({
      'id': 42,
      'full_name': 'Public user',
      'is_verified': false,
      'is_active': true,
      'created_at': '2026-01-01',
    });

    expect(user.isPrivateProfile, isFalse);
    expect(user.canViewProfileDetails, isTrue);
    expect(user.profileTheme, 'classic');
    expect(user.profileEffect, 'none');
  });
}
