import 'package:flutter_test/flutter_test.dart';
import 'package:vamper/services/profile_link_service.dart';

void main() {
  test('profile links round-trip numeric account IDs', () {
    final link = ProfileLink.forUser('12345');

    expect(link.toString(), 'vamper://profile/12345');
    expect(ProfileLink.userIdFromUri(link), '12345');
  });

  test('profile links round-trip seven-digit public account IDs', () {
    final link = ProfileLink.forPublicUserId('7654321');

    expect(link.toString(), 'vamper://profile/id/7654321');
    expect(ProfileLink.userIdFromUri(link), 'public:7654321');
  });

  test('profile links reject other schemes and malformed account IDs', () {
    expect(
      ProfileLink.userIdFromUri(Uri.parse('https://example.com/profile/123')),
      isNull,
    );
    expect(
      ProfileLink.userIdFromUri(Uri.parse('vamper://profile/not-an-id')),
      isNull,
    );
    expect(
      ProfileLink.userIdFromUri(Uri.parse('vamper://profile/123/extra')),
      isNull,
    );
  });
}
