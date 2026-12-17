import 'dart:convert';

String buildGroupInlineVideoDocument(String videoUrl) {
  final source = const HtmlEscape(HtmlEscapeMode.attribute).convert(videoUrl);
  return '''
<!doctype html>
<html>
<head>
<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1">
<style>
* { box-sizing: border-box; }
html, body { width: 100%; height: 100%; margin: 0; background: #101418; overflow: hidden; }
video { display: block; width: 100%; height: 100%; background: #101418; object-fit: contain; }
</style>
</head>
<body>
<video controls playsinline preload="metadata" src="$source"></video>
<script>
const video = document.querySelector('video');
video.addEventListener('loadedmetadata', () => {
  if (video.duration > 0) video.currentTime = Math.min(0.1, video.duration / 2);
});
video.addEventListener('seeked', () => video.pause(), { once: true });
</script>
</body>
</html>
''';
}
