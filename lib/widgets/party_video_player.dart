import 'package:flutter/widgets.dart';

import '../models/party_video_link.dart';
import 'party_video_player_controller.dart';
import 'party_video_player_native.dart'
    if (dart.library.html) 'party_video_player_web.dart' as implementation;

export 'party_video_player_controller.dart';

class PartyVideoPlayer extends StatelessWidget {
  const PartyVideoPlayer({
    required this.provider,
    required this.videoId,
    required this.status,
    required this.positionMs,
    required this.updatedAtMs,
    required this.serverNowMs,
    required this.showControls,
    required this.controller,
    required this.onEvent,
    super.key,
  });

  final PartyVideoProvider provider;
  final String videoId;
  final String status;
  final int positionMs;
  final int updatedAtMs;
  final int serverNowMs;
  final bool showControls;
  final PartyVideoPlayerController controller;
  final PartyVideoPlayerEvent onEvent;

  @override
  Widget build(BuildContext context) => implementation.PartyVideoPlayerView(
    provider: provider,
    videoId: videoId,
    status: status,
    positionMs: positionMs,
    updatedAtMs: updatedAtMs,
    serverNowMs: serverNowMs,
    showControls: showControls,
    controller: controller,
    onEvent: onEvent,
  );
}
