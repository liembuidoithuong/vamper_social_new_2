import '../models/party_video_link.dart';

String buildPartyVideoPlayerDocument({
  required PartyVideoProvider provider,
  required String videoId,
  required String appOrigin,
  required bool showControls,
}) {
  final embedUrl = switch (provider) {
    PartyVideoProvider.youtube => 'https://www.youtube.com/embed/$videoId',
    PartyVideoProvider.tiktok =>
      'https://www.tiktok.com/player/v1/$videoId?controls=${showControls ? 1 : 0}&music_info=1',
    PartyVideoProvider.spotify => '',
  };
  final providerName = provider.name;
  final providerOrigin = switch (provider) {
    PartyVideoProvider.youtube => 'https://www.youtube.com',
    PartyVideoProvider.tiktok => 'https://www.tiktok.com',
    PartyVideoProvider.spotify => 'https://open.spotify.com',
  };
  final providerPlayer = switch (provider) {
    PartyVideoProvider.youtube => '''
let player;
function onYouTubeIframeAPIReady() {
  player = new YT.Player('player', {
    videoId: '$videoId',
    playerVars: {
      playsinline: 1,
      controls: ${showControls ? 1 : 0},
      enablejsapi: 1,
      origin: '$appOrigin',
      autoplay: 0
    },
    events: {
      onReady: () => sendEvent({state: 'ready'}),
      onStateChange: (event) => {
        const states = {-1: 'ready', 0: 'ended', 1: 'playing', 2: 'paused', 3: 'buffering'};
        sendEvent({state: states[event.data] || 'buffering'});
      },
      onAutoplayBlocked: () => sendEvent({state: 'blocked'}),
      onError: (event) => sendEvent({state: 'error', code: event.data})
    }
  });
}
setInterval(() => {
  if (player && player.getPlayerState && player.getPlayerState() === 1) {
    sendEvent({state: 'time', position: player.getCurrentTime()});
  }
}, 1000);
function control(command, position) {
  if (!player || !player.playVideo) return;
  if (command === 'play') player.playVideo();
  if (command === 'pause') player.pauseVideo();
  if (command === 'seek') player.seekTo(position, true);
}
const script = document.createElement('script');
script.src = 'https://www.youtube.com/iframe_api';
document.head.appendChild(script);
''',
    PartyVideoProvider.tiktok => '''
const playerFrame = document.getElementById('player');
function control(command, position) {
  const type = command === 'seek' ? 'seekTo' : command;
  const message = {type: type, 'x-tiktok-player': true};
  if (type === 'seekTo') message.value = position;
  playerFrame.contentWindow.postMessage(message, '$providerOrigin');
}
window.addEventListener('message', (event) => {
  if (event.origin !== '$providerOrigin' || event.source !== playerFrame.contentWindow) return;
  const data = event.data;
  if (!data || data['x-tiktok-player'] !== true) return;
  if (data.type === 'onPlayerReady') sendEvent({state: 'ready'});
  if (data.type === 'onStateChange') {
    const states = {0: 'ended', 1: 'playing', 2: 'paused', 3: 'buffering', '-1': 'ready'};
    sendEvent({state: states[data.value] || 'buffering'});
  }
  if (data.type === 'onCurrentTime') {
    sendEvent({state: 'time', position: data.value && data.value.currentTime});
  }
  if (data.type === 'onPlayerError') {
    const code = data.value && data.value.errorCode;
    sendEvent({state: code === 3002 ? 'blocked' : 'error', code: code});
  }
});
''',
    PartyVideoProvider.spotify => '''
let player;
function onSpotifyIframeApiReady(IFrameAPI) {
  IFrameAPI.createController(document.getElementById('player'), {
    uri: '$videoId',
    width: '100%',
    height: 220
  }, (controller) => {
    player = controller;
    player.addListener('ready', () => sendEvent({state: 'ready'}));
    player.addListener('playback_started', () => sendEvent({state: 'playing'}));
    player.addListener('playback_update', (event) => {
      const data = event.data || {};
      const state = data.isBuffering
        ? 'buffering'
        : data.isPaused
          ? 'paused'
          : 'playing';
      sendEvent({
        state: state,
        position: Number.isFinite(data.position) ? data.position / 1000 : 0
      });
    });
  });
}
function control(command) {
  if (!player) return;
  if (command === 'play') player.play();
  if (command === 'pause') player.pause();
}
const script = document.createElement('script');
script.src = 'https://open.spotify.com/embed/iframe-api/v1';
document.head.appendChild(script);
''',
  };

  return '''
<!doctype html>
<html>
<head>
  <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1">
  <meta name="referrer" content="strict-origin-when-cross-origin">
  <style>
    html, body, #player { width: 100%; height: 100%; margin: 0; background: #000; overflow: hidden; }
    iframe { width: 100%; height: 100%; border: 0; }
  </style>
</head>
<body>
  ${provider == PartyVideoProvider.tiktok ? '<iframe id="player" src="$embedUrl" allow="autoplay; encrypted-media; fullscreen; picture-in-picture" allowfullscreen title="TikTok video player"></iframe>' : '<div id="player"></div>'}
  <script>
    const provider = '$providerName';
    function sendEvent(event) {
      const payload = JSON.stringify({source: 'vamper-party-video', provider: provider, videoId: '$videoId', ...event});
      if (window.PartyVideoEvent) {
        window.PartyVideoEvent.postMessage(payload);
      }
      if (window.parent !== window) window.parent.postMessage(payload, '*');
    }
    window.partyVideoControl = control;
    window.addEventListener('message', (event) => {
      if (event.source !== window.parent || typeof event.data !== 'string') return;
      try {
        const command = JSON.parse(event.data);
        if (command.source === 'vamper-party-control') {
          control(command.command, command.positionMs == null ? 0 : command.positionMs / 1000);
        }
      } catch (_) {}
    });
    $providerPlayer
  </script>
</body>
</html>
''';
}
