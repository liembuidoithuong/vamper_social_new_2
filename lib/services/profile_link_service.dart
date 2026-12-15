import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import '../controllers/auth_controller.dart';
import '../screens/profile/profile_preview_screen.dart';

class ProfileLinkService {
  final AppLinks _appLinks = AppLinks();
  StreamSubscription<Uri>? _subscription;
  Uri? _pendingLink;
  bool _homeIsVisible = false;

  void initialize() {
    _subscription = _appLinks.uriLinkStream.listen(
      _receiveLink,
      onError: (Object error) {
        debugPrint('Unable to receive Vamper profile link: $error');
      },
    );
  }

  void activate() {
    _homeIsVisible = true;
    final link = _pendingLink;
    _pendingLink = null;
    if (link != null) _openProfile(link);
  }

  void deactivate() {
    _homeIsVisible = false;
  }

  void _receiveLink(Uri uri) {
    if (ProfileLink.userIdFromUri(uri) == null) return;
    if (!_homeIsVisible ||
        Get.find<AuthController>().currentUser.value == null) {
      _pendingLink = uri;
      return;
    }
    _openProfile(uri);
  }

  void _openProfile(Uri uri) {
    final userId = ProfileLink.userIdFromUri(uri);
    if (userId == null) return;
    Get.to(() => ProfilePreviewScreen(userId: userId));
  }

  Future<void> dispose() async {
    await _subscription?.cancel();
  }
}

class ProfileLink {
  const ProfileLink._();

  static Uri forUser(String userId) =>
      Uri(scheme: 'vamper', host: 'profile', pathSegments: [userId]);

  static Uri forPublicUserId(String publicUserId) => Uri(
    scheme: 'vamper',
    host: 'profile',
    pathSegments: ['id', publicUserId],
  );

  static String? userIdFromUri(Uri uri) {
    if (uri.scheme != 'vamper' || uri.host != 'profile') {
      return null;
    }
    if (uri.pathSegments.length == 1) {
      final userId = uri.pathSegments.single;
      return RegExp(r'^\d+$').hasMatch(userId) ? userId : null;
    }
    if (uri.pathSegments.length == 2 &&
        uri.pathSegments.first == 'id' &&
        RegExp(r'^\d{7}$').hasMatch(uri.pathSegments.last)) {
      return 'public:${uri.pathSegments.last}';
    }
    return null;
  }
}
