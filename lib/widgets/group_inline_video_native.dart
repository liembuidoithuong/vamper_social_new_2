import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'group_inline_video_document.dart';

class GroupInlineVideoView extends StatefulWidget {
  const GroupInlineVideoView({required this.url, super.key});

  final String url;

  @override
  State<GroupInlineVideoView> createState() => _GroupInlineVideoViewState();
}

class _GroupInlineVideoViewState extends State<GroupInlineVideoView> {
  late final WebViewController _controller;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF101418))
      ..setNavigationDelegate(
        NavigationDelegate(
          onWebResourceError: (error) {
            if (error.isForMainFrame != true || !mounted) return;
            setState(() => _hasError = true);
          },
        ),
      );
    unawaited(_loadVideo());
  }

  @override
  void didUpdateWidget(covariant GroupInlineVideoView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _hasError = false;
      unawaited(_loadVideo());
    }
  }

  Future<void> _loadVideo() async {
    final uri = Uri.tryParse(widget.url);
    if (uri == null ||
        !uri.hasScheme ||
        !{'http', 'https'}.contains(uri.scheme)) {
      setState(() => _hasError = true);
      return;
    }
    try {
      await _controller.loadHtmlString(
        buildGroupInlineVideoDocument(uri.toString()),
        baseUrl: '${uri.scheme}://${uri.authority}/',
      );
    } catch (error) {
      debugPrint('Unable to load group video: $error');
      if (mounted) setState(() => _hasError = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError || !Platform.isAndroid && !Platform.isIOS) {
      return _VideoFallback(onRetry: _hasError ? _loadVideo : null);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(13),
      child: WebViewWidget(controller: _controller),
    );
  }
}

class _VideoFallback extends StatelessWidget {
  const _VideoFallback({this.onRetry});

  final Future<void> Function()? onRetry;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF101418),
      child: Center(
        child: IconButton(
          tooltip: 'Retry loading video',
          onPressed: onRetry == null ? null : () => unawaited(onRetry!()),
          icon: const Icon(
            Icons.play_circle_outline,
            color: Colors.white,
            size: 52,
          ),
        ),
      ),
    );
  }
}
