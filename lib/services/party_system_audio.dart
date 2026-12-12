import 'package:flutter/services.dart';

class PartySystemAudio {
  static const MethodChannel _channel =
      MethodChannel('vamper/system_audio');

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
