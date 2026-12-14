typedef PartyVideoPlayerEvent = void Function({
  required String state,
  required int positionMs,
  int? errorCode,
});

typedef PartyVideoPlayerCommand = void Function(
  String command,
  int? positionMs,
);

class PartyVideoPlayerController {
  PartyVideoPlayerCommand? _sendCommand;
  String? _pendingCommand;
  int? _pendingPositionMs;
  bool isReady = false;
  bool isPlaying = false;
  bool isAutoplayBlocked = false;
  int positionMs = 0;

  void play() {
    isAutoplayBlocked = false;
    _command('play', null);
  }

  void pause() => _command('pause', null);

  void seekTo(int positionMs) => _command('seek', positionMs);

  void bind(PartyVideoPlayerCommand? sendCommand) {
    _sendCommand = sendCommand;
    if (sendCommand == null) {
      isReady = false;
      isPlaying = false;
      isAutoplayBlocked = false;
      positionMs = 0;
      _pendingCommand = null;
      _pendingPositionMs = null;
    } else if (isReady) {
      _flushPendingCommand();
    }
  }

  void _command(String command, int? positionMs) {
    if (!isReady || _sendCommand == null) {
      _pendingCommand = command;
      _pendingPositionMs = positionMs;
      return;
    }
    _sendCommand!(command, positionMs);
  }

  void _flushPendingCommand() {
    final command = _pendingCommand;
    if (command == null || _sendCommand == null) return;
    _pendingCommand = null;
    final positionMs = _pendingPositionMs;
    _pendingPositionMs = null;
    _sendCommand!(command, positionMs);
  }

  void update({
    required String state,
    int? positionMs,
  }) {
    if (state == 'ready') isReady = true;
    if (state == 'playing') {
      isPlaying = true;
      isAutoplayBlocked = false;
    }
    if (state == 'paused' || state == 'ended' || state == 'blocked') {
      isPlaying = false;
    }
    if (state == 'blocked') isAutoplayBlocked = true;
    if (positionMs != null) this.positionMs = positionMs;
    if (state == 'ready') _flushPendingCommand();
  }
}
