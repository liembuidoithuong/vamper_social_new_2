import 'package:flutter/widgets.dart';

import 'group_inline_video_native.dart'
    if (dart.library.html) 'group_inline_video_web.dart' as implementation;

class GroupInlineVideo extends StatelessWidget {
  const GroupInlineVideo({required this.url, super.key});

  final String url;

  @override
  Widget build(BuildContext context) => implementation.GroupInlineVideoView(
    url: url,
  );
}
