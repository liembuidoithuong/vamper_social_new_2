import 'package:flutter_test/flutter_test.dart';
import 'package:vamper/models/user_model.dart';

void main() {
  test('private profile response preserves public header and access flags', () {
    final user = UserModel.fromJson({
      'id': 42,
      'full_name': 'Private user',
      'profile_photo': 'uploads/profile.jpg',
      'cover_photo': 'uploads/cover.jpg',
      'active_profile_frame_code': 'frames/frame.png',
      'is_private_profile': true,
      'can_view_profile_details': false,
      'is_verified': true,
      'is_active': true,
      'created_at': '2026-01-01',
    });

    expect(user.coverPhoto, 'uploads/cover.jpg');
    expect(user.activeProfileFrameCode, 'frames/frame.png');
    expect(user.isPrivateProfile, isTrue);
    expect(user.canViewProfileDetails, isFalse);
    expect(user.bio, isNull);
    expect(user.dateOfBirth, isNull);
  });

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
  });
}
