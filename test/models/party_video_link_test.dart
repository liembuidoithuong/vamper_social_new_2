import 'package:flutter_test/flutter_test.dart';
import 'package:vamper/models/party_video_link.dart';

void main() {
  group('PartyVideoLink.parse', () {
    test('accepts supported YouTube video URL forms', () {
      for (final url in [
        'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=30',
        'https://youtu.be/dQw4w9WgXcQ',
        'https://m.youtube.com/shorts/dQw4w9WgXcQ',
      ]) {
        expect(
          PartyVideoLink.parse(url)?.videoId,
          'dQw4w9WgXcQ',
          reason: url,
        );
      }
    });

    test('accepts canonical TikTok video URL', () {
      final link = PartyVideoLink.parse(
        'https://www.tiktok.com/@creator/video/1234567890123456789?is_from_webapp=1',
      );

      expect(link?.provider, PartyVideoProvider.tiktok);
      expect(link?.videoId, '1234567890123456789');
    });

    test('accepts Spotify track, album, playlist, and URI links', () {
      const trackId = '4iV5W9uYEdYUVa79Axb7Rh';
      for (final entry in {
        'https://open.spotify.com/track/$trackId?si=abc':
            'spotify:track:$trackId',
        'https://open.spotify.com/intl-us/embed/album/$trackId':
            'spotify:album:$trackId',
        'https://open.spotify.com/playlist/37i9dQZF1DXcBWIGoYBM5M':
            'spotify:playlist:37i9dQZF1DXcBWIGoYBM5M',
        'spotify:track:$trackId': 'spotify:track:$trackId',
      }.entries) {
        final link = PartyVideoLink.parse(entry.key);
        expect(link?.provider, PartyVideoProvider.spotify, reason: entry.key);
        expect(link?.videoId, entry.value, reason: entry.key);
      }

      final album = PartyVideoLink.parse(
        'https://open.spotify.com/album/$trackId',
      );
      expect(album?.videoId, 'spotify:album:$trackId');
    });

    test('rejects unsupported hosts and malformed links', () {
      expect(
        PartyVideoLink.parse('https://example.com/watch?v=dQw4w9WgXcQ'),
        isNull,
      );
      expect(
        PartyVideoLink.parse('https://youtube.com/watch?v=not-a-video'),
        isNull,
      );
      expect(PartyVideoLink.parse('http://youtu.be/dQw4w9WgXcQ'), isNull);
      expect(
        PartyVideoLink.parse(
          'https://open.spotify.com.evil.com/track/4iV5W9uYEdYUVa79Axb7Rh',
        ),
        isNull,
      );
    });
  });
}
