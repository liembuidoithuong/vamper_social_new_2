enum PartyVideoProvider { youtube, tiktok, spotify }

class PartyVideoLink {
  const PartyVideoLink({
    required this.provider,
    required this.videoId,
  });

  final PartyVideoProvider provider;
  final String videoId;

  String get providerName => switch (provider) {
    PartyVideoProvider.youtube => 'youtube',
    PartyVideoProvider.tiktok => 'tiktok',
    PartyVideoProvider.spotify => 'spotify',
  };

  static PartyVideoLink? parse(String value) {
    final trimmed = value.trim();
    final spotifyUriMatch = RegExp(
      r'^spotify:(track|album|playlist):([A-Za-z0-9]{22})$',
    ).firstMatch(trimmed);
    if (spotifyUriMatch != null) {
      return PartyVideoLink(
        provider: PartyVideoProvider.spotify,
        videoId: 'spotify:${spotifyUriMatch[1]}:${spotifyUriMatch[2]}',
      );
    }

    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort) {
      return null;
    }

    final host = uri.host.toLowerCase();
    if (host == 'open.spotify.com') {
      final pathSegments = uri.pathSegments;
      var index = 0;
      if (pathSegments.isNotEmpty &&
          RegExp(r'^intl-[a-z]{2}$').hasMatch(pathSegments.first)) {
        index++;
      }
      if (pathSegments.length > index && pathSegments[index] == 'embed') {
        index++;
      }
      if (pathSegments.length != index + 2) return null;
      final type = pathSegments[index];
      final id = pathSegments[index + 1];
      if (!const {'track', 'album', 'playlist'}.contains(type) ||
          !RegExp(r'^[A-Za-z0-9]{22}$').hasMatch(id)) {
        return null;
      }
      return PartyVideoLink(
        provider: PartyVideoProvider.spotify,
        videoId: 'spotify:$type:$id',
      );
    }

    if (const {
      'youtube.com',
      'www.youtube.com',
      'm.youtube.com',
      'music.youtube.com',
      'youtu.be',
    }.contains(host)) {
      final pathSegments = uri.pathSegments;
      final videoId = host == 'youtu.be'
          ? (pathSegments.isEmpty ? null : pathSegments.first)
          : uri.path == '/watch'
          ? uri.queryParameters['v']
          : pathSegments.length >= 2 &&
                const {'embed', 'shorts', 'live'}.contains(pathSegments.first)
          ? pathSegments[1]
          : null;
      if (videoId == null || !RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(videoId)) {
        return null;
      }
      return PartyVideoLink(
        provider: PartyVideoProvider.youtube,
        videoId: videoId,
      );
    }

    if (host == 'tiktok.com' || host.endsWith('.tiktok.com')) {
      final pathSegments = uri.pathSegments;
      final videoSegmentIndex = pathSegments.indexOf('video');
      final videoId = pathSegments.length >= 3 &&
              pathSegments.first.startsWith('@') &&
              videoSegmentIndex == 1
          ? pathSegments[2]
          : pathSegments.length >= 3 &&
                pathSegments[0] == 'player' &&
                pathSegments[1] == 'v1'
          ? pathSegments[2]
          : null;
      if (videoId == null || !RegExp(r'^\d{15,20}$').hasMatch(videoId)) {
        return null;
      }
      return PartyVideoLink(
        provider: PartyVideoProvider.tiktok,
        videoId: videoId,
      );
    }

    return null;
  }
}
