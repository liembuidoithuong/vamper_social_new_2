import 'package:flutter/services.dart';
// ignore: implementation_imports
import 'package:flutter_webrtc/src/native/media_stream_impl.dart';
import 'package:livekit_client/livekit_client.dart';

class PartySystemAudio {
  static const MethodChannel _channel =
      MethodChannel('vamper/system_audio');

  static Future<LocalAudioTrack> start() async {
    final result = await _channel.invokeMapMethod<String, dynamic>('start');
    final streamId = result?['stream_id']?.toString();
    final trackId = result?['track_id']?.toString();
    if (streamId == null ||
        streamId.isEmpty ||
        trackId == null ||
        trackId.isEmpty) {
      throw StateError('The system audio track was not created.');
    }

    final stream = MediaStreamNative(streamId, 'local')
      ..setMediaTracks(
        [
          {
            'id': trackId,
            'label': trackId,
            'kind': 'audio',
            'enabled': true,
            'settings': <String, dynamic>{},
          },
        ],
        const [],
      );
    final track = stream.getAudioTracks().first;
    // ignore: invalid_use_of_internal_member
    return LocalAudioTrack(
      TrackSource.screenShareAudio,
      stream,
      track,
      const AudioCaptureOptions(),
    );
  }

  static Future<void> stop() async {
    await _channel.invokeMethod<void>('stop');
  }

  static Future<void> startForeground() async {
    await _channel.invokeMethod<void>('startForeground');
  }

  static Future<void> stopForeground() async {
    await _channel.invokeMethod<void>('stopForeground');
  }
}
