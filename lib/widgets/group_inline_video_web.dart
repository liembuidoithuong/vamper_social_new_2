import 'dart:html' as html;
import 'dart:ui_web' as ui;

import 'package:flutter/material.dart';

import 'group_inline_video_document.dart';

int _nextGroupVideoViewId = 0;

class GroupInlineVideoView extends StatefulWidget {
  const GroupInlineVideoView({required this.url, super.key});

  final String url;

  @override
  State<GroupInlineVideoView> createState() => _GroupInlineVideoViewState();
}

class _GroupInlineVideoViewState extends State<GroupInlineVideoView> {
  late String _viewType;
  late html.IFrameElement _iframe;

  @override
  void initState() {
    super.initState();
    _registerVideoView();
  }

  @override
  void didUpdateWidget(covariant GroupInlineVideoView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) _registerVideoView();
  }

  void _registerVideoView() {
    _viewType = 'vamper-group-video-${_nextGroupVideoViewId++}';
    _iframe = html.IFrameElement()
      ..srcdoc = buildGroupInlineVideoDocument(widget.url)
      ..allow = 'autoplay; fullscreen; picture-in-picture'
      ..allowFullscreen = true
      ..style.border = '0'
      ..style.width = '100%'
      ..style.height = '100%';
    ui.platformViewRegistry.registerViewFactory(
      _viewType,
      (viewId) => _iframe,
    );
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(13),
    child: HtmlElementView(viewType: _viewType),
  );
}
