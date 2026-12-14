import 'package:flutter_test/flutter_test.dart';
import 'package:vamper/models/party_video_link.dart';
import 'package:vamper/widgets/party_video_player_document.dart';

void main() {
  test('Spotify linked music uses the official embed controller', () {
    const spotifyUri = 'spotify:track:4iV5W9uYEdYUVa79Axb7Rh';
    final document = buildPartyVideoPlayerDocument(
      provider: PartyVideoProvider.spotify,
      videoId: spotifyUri,
      appOrigin: 'https://vamper.xyz',
      showControls: true,
    );

    expect(document, contains('https://open.spotify.com/embed/iframe-api/v1'));
    expect(document, contains("uri: '$spotifyUri'"));
    expect(document, contains("player.addListener('playback_started'"));
  });
}
