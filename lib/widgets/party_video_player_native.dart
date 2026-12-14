import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/constants/api_constants.dart';
import '../models/party_video_link.dart';
import 'party_video_player_controller.dart';
import 'party_video_player_document.dart';

const _youtubeAppOrigin = 'https://com.example.vamper';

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
  late final WebViewController _webViewController;
  late final Future<void> _webViewReady;
  String? _lastCommandedStatus;

  @override
  void initState() {
    super.initState();
    widget.controller.bind(_sendCommand);
    final appOrigin = widget.provider == PartyVideoProvider.youtube
        ? _youtubeAppOrigin
        : Uri.parse(ApiConstants.baseUrl).origin;
    _webViewController = WebViewController();
    _webViewReady = _configureWebView(
      buildPartyVideoPlayerDocument(
        provider: widget.provider,
        videoId: widget.videoId,
        appOrigin: appOrigin,
        showControls: widget.showControls,
      ),
      appOrigin,
    );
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
    super.dispose();
  }

  void _receiveEvent(String message) {
    final decoded = jsonDecode(message);
    if (decoded is! Map) return;
    final event = decoded;
    final provider = event['provider']?.toString();
    final videoId = event['videoId']?.toString();
    final state = event['state']?.toString();
    if (provider != widget.provider.name ||
        videoId != widget.videoId ||
        state == null ||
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
    final positionSeconds = double.tryParse(event['position']?.toString() ?? '');
    final positionMs = positionSeconds == null || !positionSeconds.isFinite
        ? widget.controller.positionMs
        : (positionSeconds * 1000).round().clamp(0, 604800000).toInt();
    widget.controller.update(state: state, positionMs: positionMs);
    widget.onEvent(
      state: state,
      positionMs: positionMs,
      errorCode: int.tryParse(event['code']?.toString() ?? ''),
    );
    if (state == 'ready') _syncFromPartyStatus(force: true);
  }

  void _sendCommand(String command, int? positionMs) {
    final commandJson = jsonEncode(command);
    final positionSeconds = (positionMs ?? 0) / 1000;
    unawaited(
      _webViewController.runJavaScript(
        'window.partyVideoControl($commandJson, $positionSeconds);',
      ).catchError((Object error) {
        debugPrint('Unable to control Party video playback: $error');
      }),
    );
  }

  Future<void> _configureWebView(String document, String appOrigin) async {
    await _webViewController.setJavaScriptMode(JavaScriptMode.unrestricted);
    await _webViewController.addJavaScriptChannel(
      'PartyVideoEvent',
      onMessageReceived: (message) {
        try {
          _receiveEvent(message.message);
        } on FormatException catch (error) {
          debugPrint('Invalid Party video player event: $error');
        }
      },
    );
    await _webViewController.setNavigationDelegate(
      NavigationDelegate(
        onPageFinished: (_) => _syncFromPartyStatus(force: true),
      ),
    );
    await _webViewController.loadHtmlString(document, baseUrl: appOrigin);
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
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: FutureBuilder<void>(
        future: _webViewReady,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Text(
                widget.provider == PartyVideoProvider.spotify
                    ? 'Unable to play Party music'.tr
                    : 'Unable to play linked media'.tr,
              ),
            );
          }
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          return WebViewWidget(controller: _webViewController);
        },
      ),
    );
  }
}
