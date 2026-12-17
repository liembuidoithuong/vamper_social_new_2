import 'package:flutter_test/flutter_test.dart';
import 'package:vamper/widgets/group_inline_video_document.dart';

void main() {
  test('inline group video embeds a safe source with native controls', () {
    final document = buildGroupInlineVideoDocument(
      'https://media.example/video.mp4?token=abc&quality=720p',
    );

    expect(
      document,
      contains(
        'src="https://media.example/video.mp4?token=abc&amp;quality=720p"',
      ),
    );
    expect(document, contains('controls playsinline preload="metadata"'));
    expect(document, contains('video.currentTime = Math.min(0.1'));
  });
}
