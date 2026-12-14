import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'dart:ui_web' as ui;

import 'package:flutter/material.dart';

import '../models/party_video_link.dart';
import 'party_video_player_controller.dart';
import 'party_video_player_document.dart';

int _nextPartyPlayerViewId = 0;

class PartyVideoPlayerView extends StatefulWidget {
  const PartyVideoPlayerView({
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
  State<PartyVideoPlayerView> createState() => _PartyVideoPlayerViewState();
}

class _PartyVideoPlayerViewState extends State<PartyVideoPlayerView> {
  late final String _viewType;
  late final html.IFrameElement _iframe;
  StreamSubscription<html.MessageEvent>? _messageSubscription;
  String? _lastCommandedStatus;

  @override
  void initState() {
    super.initState();
    _viewType = 'vamper-party-video-${_nextPartyPlayerViewId++}';
    _iframe = html.IFrameElement()
      ..srcdoc = buildPartyVideoPlayerDocument(
        provider: widget.provider,
        videoId: widget.videoId,
        appOrigin: html.window.location.origin,
        showControls: widget.showControls,
      )
      ..allow = 'autoplay; encrypted-media; fullscreen; picture-in-picture'
      ..allowFullscreen = true
      ..style.border = '0'
      ..style.width = '100%'
      ..style.height = '100%';
    ui.platformViewRegistry.registerViewFactory(_viewType, (viewId) => _iframe);
    widget.controller.bind(_sendCommand);
    _messageSubscription = html.window.onMessage.listen(_receiveEvent);
  }

  @override
  void didUpdateWidget(covariant PartyVideoPlayerView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.bind(null);
      widget.controller.bind(_sendCommand);
    }
    _syncFromPartyStatus();
  }

  @override
  void dispose() {
    widget.controller.bind(null);
    unawaited(_messageSubscription?.cancel());
    super.dispose();
  }

  void _receiveEvent(html.MessageEvent event) {
    if (event.source != _iframe.contentWindow || event.data is! String) return;
    try {
      final message = jsonDecode(event.data as String);
      if (message is! Map ||
          message['source'] != 'vamper-party-video' ||
          message['provider'] != widget.provider.name ||
          message['videoId'] != widget.videoId) {
        return;
      }
      final state = message['state']?.toString();
      if (state == null ||
          !const {
            'ready',
            'playing',
            'paused',
            'ended',
            'buffering',
            'blocked',
            'error',
            'time',
          }.contains(state)) {
        return;
      }
      final seconds = double.tryParse(message['position']?.toString() ?? '');
      final positionMs = seconds == null || !seconds.isFinite
          ? widget.controller.positionMs
          : (seconds * 1000).round().clamp(0, 604800000).toInt();
      widget.controller.update(state: state, positionMs: positionMs);
      widget.onEvent(
        state: state,
        positionMs: positionMs,
        errorCode: int.tryParse(message['code']?.toString() ?? ''),
      );
      if (state == 'ready') _syncFromPartyStatus(force: true);
    } on FormatException {
      return;
    }
  }

  void _sendCommand(String command, int? positionMs) {
    _iframe.contentWindow?.postMessage(
      jsonEncode({
        'source': 'vamper-party-control',
        'command': command,
        'positionMs': positionMs,
      }),
      '*',
    );
  }

  void _syncFromPartyStatus({bool force = false}) {
    if (!widget.controller.isReady) return;
    final elapsedMs = widget.status == 'playing'
        ? (widget.serverNowMs - widget.updatedAtMs).clamp(0, 604800000)
        : 0;
    final targetPositionMs = widget.positionMs + elapsedMs;
    if (force || _lastCommandedStatus != widget.status) {
      _lastCommandedStatus = widget.status;
      if (widget.status == 'playing') {
        widget.controller.play();
      } else {
        widget.controller.pause();
      }
    } else if (widget.provider != PartyVideoProvider.spotify &&
        widget.status == 'playing' &&
        !widget.controller.isPlaying &&
        !widget.controller.isAutoplayBlocked) {
      widget.controller.play();
    }
    if (widget.provider != PartyVideoProvider.spotify &&
        (widget.controller.positionMs - targetPositionMs).abs() > 3000) {
      widget.controller.seekTo(targetPositionMs);
    }
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: HtmlElementView(viewType: _viewType),
  );
}
