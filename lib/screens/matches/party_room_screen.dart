import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:just_audio/just_audio.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:share_plus/share_plus.dart';
import '../../controllers/auth_controller.dart';
import '../../core/constants/api_constants.dart';
import '../../models/gift_model.dart';
import '../../models/party_video_link.dart';
import '../../services/party_music_upload_service.dart';
import '../../services/party_system_audio.dart';
import '../../widgets/party_video_player.dart';
import '../../widgets/user_avatar_with_frame.dart';
import 'create_party_screen.dart';
import '../wallet/coin_shop_screen.dart';

enum _ScreenShareState { idle, starting, sharing, stopping }

class PartyRoomScreen extends StatefulWidget {
  final Map<String, dynamic> party;
  final String? accessPassword;

  const PartyRoomScreen({super.key, required this.party, this.accessPassword});

  @override
  State<PartyRoomScreen> createState() => _PartyRoomScreenState();
}

class _PartyRoomScreenState extends State<PartyRoomScreen> {
  final AuthController _authController = Get.find<AuthController>();
  final TextEditingController _msgController = TextEditingController();
  final AudioPlayer _musicPlayer = AudioPlayer(
    handleAudioSessionActivation: false,
  );
  final List<Map<String, dynamic>> _messages = [];
  final List<Map<String, dynamic>> _participants = [];
  StreamSubscription<PlayerState>? _musicStateSubscription;
  List<String> _activeAdminMonitors = [];

  // 10 Seats State (Seat 0 = Host, Seats 1-9 = Participants)
  late List<Map<String, dynamic>?> _seats;
  int get _viewerCount => _participants.isEmpty ? 1 : _participants.length;

  bool _isMuted = true;
  _ScreenShareState _screenShareState = _ScreenShareState.idle;
  bool get _isScreenSharing =>
      _screenShareState == _ScreenShareState.sharing;
  bool get _isScreenShareBusy =>
      _screenShareState == _ScreenShareState.starting ||
      _screenShareState == _ScreenShareState.stopping;
  bool _canShareScreen = false;
  bool _isMicLocked = false;
  String? _playingEffect;
  String? _musicTrackName;
  String? _partyMusicTrackName;
  String? _musicAssetId;
  String? _partyMusicAssetId;
  String? _loadedMusicAssetId;
  String? _partyMusicStreamUrl;
  PartyVideoProvider? _partyMusicProvider;
  String? _partyMusicVideoId;
  int _partyMusicPositionMs = 0;
  int _partyMusicUpdatedAtMs = 0;
  final PartyVideoPlayerController _partyVideoController =
      PartyVideoPlayerController();
  String _partyMusicStatus = 'stopped';
  String? _musicLoadErrorAssetId;
  int _serverClockOffsetMs = 0;
  bool _musicPlaybackBlocked = false;
  bool _isApplyingMusicSync = false;
  bool _isPickingMusic = false;
  bool _isUploadingPartyMusic = false;
  double _partyMusicUploadProgress = 0;
  CancelToken? _partyMusicUploadCancelToken;
  int _lastPartyVideoPositionPublishMs = 0;
  String? _lastPartyVideoErrorKey;
  final Map<String, String> _seatEffects = {};
  final Map<String, int> _seatEffectVersions = {};
  bool _isCohost = false;
  bool _isJoining = true;
  bool _roomConnected = false;
  bool _hasJoinedParty = false;
  bool _isHandRaised = false;
  bool _isLeaving = false;
  bool _isSyncing = false;
  bool _isSendingGift = false;
  final Map<String, String> _pendingGiftRequestIds = {};
  String? _roomStatus;
  int _lastMessageId = 0;
  int _lastEventId = 0;
  Room? _room;
  EventsListener<RoomEvent>? _roomListener;
  Timer? _syncTimer;
  bool _isDeletingParty = false;

  @override
  void initState() {
    super.initState();
    _musicStateSubscription = _musicPlayer.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed) {
        if (isHost) {
          unawaited(_stopPartyMusic());
        }
      }
      _refreshRoomView();
    });

    // Initialize 10 seats
    _seats = List.filled(10, null);

    final currentUserId = _authController.currentUser.value?.id.toString();
    final hostId = widget.party['host_id']?.toString();
    final hostPhoto =
        (currentUserId != null && hostId != null && currentUserId == hostId)
        ? _authController.currentUser.value?.profilePhoto
        : widget.party['host_photo'];

    // Seat 0 is always Host
    _seats[0] = {
      'id': widget.party['host_id'],
      'name': widget.party['host_name'] ?? 'Host',
      'photo': hostPhoto,
      'frameCode': currentUserId == hostId
          ? _authController.currentUser.value?.activeProfileFrameCode
          : widget.party['host_profile_frame_code'],
      'isHost': true,
      'isMuted': false,
    };

    unawaited(_joinParty());
    _messages.add({
      'user': 'System',
      'text':
          'Welcome to ${widget.party['title']}! Tap any empty seat (+) to join the conversation 🎉',
      'isSystem': true,
    });
  }

  @override
  void dispose() {
    _partyMusicUploadCancelToken?.cancel('Party room closed');
    _msgController.dispose();
    unawaited(_cleanupParty());
    super.dispose();
  }

  Future<void> _cleanupParty() async {
    await _disconnectParty();
    await _musicStateSubscription?.cancel();
    await _musicPlayer.dispose();
  }

  bool get isHost {
    final userId = _authController.currentUser.value?.id.toString();
    final hostId = widget.party['host_id']?.toString();
    return userId != null && hostId != null && userId == hostId;
  }

  bool get _canModerate => isHost || _isCohost;

  List<Color> get _partyBackgroundColors {
    return [const Color(0xFF0F0F1A), const Color(0xFF16162B)];
  }

  int? get userSeatIndex {
    final userId = _authController.currentUser.value?.id.toString();
    if (userId == null) return null;
    for (int i = 0; i < _seats.length; i++) {
      if (_seats[i] != null && _seats[i]!['id'].toString() == userId) {
        return i;
      }
    }
    return null;
  }

  bool get isUserSeated => userSeatIndex != null;

  Future<Map<String, dynamic>> _partyAction(
    String action, {
    Map<String, dynamic> payload = const {},
  }) async {
    final response = await _authController.apiService.post(
      '${ApiConstants.baseUrl}/party-room.php',
      data: {'party_id': widget.party['id'], 'action': action, ...payload},
    );
    if (response.data is! Map) {
      throw StateError('The party service returned an invalid response.');
    }
    final body = Map<String, dynamic>.from(response.data as Map);
    if (body['success'] != true) {
      throw StateError(body['message']?.toString() ?? 'Party request failed.');
    }
    return body;
  }

  Future<void> _joinParty() async {
    try {
      final response = await _partyAction(
        'join',
        payload: {'password': widget.accessPassword},
      );
      _hasJoinedParty = true;
      _canShareScreen = response['can_share_screen'] == true;
      _isMicLocked = response['is_mic_locked'] == true;
      if (!mounted || _isLeaving) {
        await _partyAction('leave');
        _hasJoinedParty = false;
        return;
      }
      final liveKitUrl = response['livekit_url']?.toString();
      final liveKitToken = response['livekit_token']?.toString();

      if (liveKitUrl != null &&
          liveKitUrl.isNotEmpty &&
          liveKitToken != null &&
          liveKitToken.isNotEmpty) {
        await _connectLiveKit(liveKitUrl, liveKitToken);
      } else {
        _roomStatus =
            response['message']?.toString() ??
            'Voice and screen sharing need LiveKit credentials on the server.';
        if (mounted) {
          Get.snackbar(
            'Voice and screen share unavailable',
            _roomStatus!,
            snackPosition: SnackPosition.BOTTOM,
            duration: const Duration(seconds: 6),
          );
        }
      }

      _syncTimer = Timer.periodic(
        const Duration(seconds: 2),
        (_) => unawaited(_syncParty()),
      );
      await _syncParty();
    } catch (error) {
      debugPrint('Unable to join party: $error');
      if (mounted) {
        final errorMessage = error.toString().replaceFirst('Bad state: ', '');
        final details = errorMessage.toLowerCase().contains('network error')
            ? '$errorMessage. Check the API connection and deploy party-room.php to the configured server.'
            : errorMessage;
        Get.snackbar(
          'Unable to join party',
          details,
          snackPosition: SnackPosition.BOTTOM,
        );
        await Future<void>.delayed(const Duration(milliseconds: 1500));
        if (mounted) Get.back();
      }
    } finally {
      if (mounted) setState(() => _isJoining = false);
    }
  }

  void _refreshRoomView() {
    if (mounted) setState(() {});
  }

  void _setScreenShareState(_ScreenShareState state) {
    if (mounted) {
      setState(() => _screenShareState = state);
    } else {
      _screenShareState = state;
    }
  }

  Future<void> _connectLiveKit(String url, String token) async {
    final oldRoom = _room;
    _room = null;
    _roomConnected = false;
    _roomListener?.dispose();
    _roomListener = null;
    if (oldRoom != null) {
      try {
        await oldRoom.disconnect();
      } finally {
        await oldRoom.dispose();
      }
    }

    final room = Room();
    _room = room;
    _roomListener = room.createListener()
      ..on<ParticipantConnectedEvent>((_) => _refreshRoomView())
      ..on<ParticipantDisconnectedEvent>((_) => _refreshRoomView())
      ..on<TrackSubscribedEvent>((_) => _refreshRoomView())
      ..on<TrackUnsubscribedEvent>((_) => _refreshRoomView())
      ..on<LocalTrackPublishedEvent>((_) => _refreshRoomView())
      ..on<TrackMutedEvent>((_) => _refreshRoomView())
      ..on<TrackUnmutedEvent>((_) => _refreshRoomView())
      ..on<LocalTrackUnpublishedEvent>((event) {
        if (event.publication.source == TrackSource.screenShareVideo) {
          unawaited(_handleScreenShareEnded());
        } else {
          _refreshRoomView();
        }
      })
      ..on<RoomReconnectedEvent>((_) {
        _roomConnected = true;
        _roomStatus = null;
        _refreshRoomView();
      })
      ..on<RoomDisconnectedEvent>((_) {
        _roomConnected = false;
        _roomStatus = 'Disconnected from party voice and screen sharing.';
        _refreshRoomView();
      });
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      await AudioManager.instance.setSpeakerOutputPreferred(true);
    }
    await room.connect(url, token);
    _roomConnected = true;
    _roomStatus = null;
    if (!_isMuted && !_isMicLocked) {
      await room.localParticipant?.setMicrophoneEnabled(true);
    }
    if (mounted) setState(() {});
  }

  Future<void> _refreshMediaToken() async {
    try {
      final response = await _partyAction('refresh_token');
      final url = response['livekit_url']?.toString();
      final token = response['livekit_token']?.toString();
      if (url == null || url.isEmpty || token == null || token.isEmpty) {
        throw StateError('The party service did not return a LiveKit token.');
      }
      _canShareScreen = response['can_share_screen'] == true;
      _isMicLocked = response['is_mic_locked'] == true;
      if (response['can_publish'] != true || _isMicLocked) {
        _isMuted = true;
      }
      await _connectLiveKit(url, token);
    } catch (error) {
      debugPrint('Unable to refresh LiveKit token: $error');
      Get.snackbar(
        'Unable to update voice access',
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  Future<void> _syncParty() async {
    if (!_hasJoinedParty || _isLeaving || _isSyncing) return;
    _isSyncing = true;
    try {
      final response = await _partyAction(
        'sync',
        payload: {
          'after_message_id': _lastMessageId,
          'after_event_id': _lastEventId,
        },
      );
      final data = Map<String, dynamic>.from(response['data'] as Map);
      final participants = (data['participants'] as List? ?? const [])
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
      final adminMonitors = (data['admin_monitors'] as List? ?? const [])
          .map((name) => name.toString())
          .where((name) => name.isNotEmpty)
          .toList();
      final updatedSeats = List<Map<String, dynamic>?>.filled(10, null);
      for (final participant in participants) {
        final seatIndex = int.tryParse(
          participant['seat_index']?.toString() ?? '',
        );
        if (seatIndex == null ||
            seatIndex < 0 ||
            seatIndex >= updatedSeats.length) {
          continue;
        }
        final identity = participant['user_id'].toString();
        final liveParticipant = _room?.remoteParticipants[identity];
        updatedSeats[seatIndex] = {
          'id': participant['user_id'],
          'name': participant['full_name'] ?? 'Participant',
          'photo': participant['profile_photo'],
          'frameCode': participant['active_profile_frame_code'],
          'isHost':
              int.tryParse(participant['user_id'].toString()) ==
              int.tryParse(widget.party['host_id'].toString()),
          'isMuted':
              identity == _authController.currentUser.value?.id.toString()
              ? _isMuted
              : (liveParticipant?.isMuted ?? true),
          'isHandRaised':
              participant['is_hand_raised'] == 1 ||
              participant['is_hand_raised'] == '1',
          'isCohost':
              participant['is_cohost'] == 1 || participant['is_cohost'] == '1',
          'isMicLocked':
              participant['is_mic_locked'] == true ||
              participant['is_mic_locked'] == 1 ||
              participant['is_mic_locked'] == '1',
        };
      }

      final self = Map<String, dynamic>.from(data['self'] as Map);
      final isRaised =
          self['is_hand_raised'] == true ||
          self['is_hand_raised'] == 1 ||
          self['is_hand_raised'] == '1';
      final isCohost =
          self['is_cohost'] == true ||
          self['is_cohost'] == 1 ||
          self['is_cohost'] == '1';
      final canShareScreen =
          self['can_share_screen'] == true ||
          self['can_share_screen'] == 1 ||
          self['can_share_screen'] == '1';
      final isMicLocked =
          self['is_mic_locked'] == true ||
          self['is_mic_locked'] == 1 ||
          self['is_mic_locked'] == '1';
      final screenSharePermissionChanged =
          canShareScreen != _canShareScreen;
      final micPermissionChanged = isMicLocked != _isMicLocked;
      final permissionsChanged =
          screenSharePermissionChanged || micPermissionChanged;
      final newMessages = (data['messages'] as List? ?? const [])
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
      final newEvents = (data['events'] as List? ?? const [])
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
      final musicStatus = data['music_status'] is Map
          ? Map<String, dynamic>.from(data['music_status'] as Map)
          : null;
      final rawMusicState = musicStatus?['status']?.toString();
      final syncedMusicState =
          const {'playing', 'paused', 'stopped'}.contains(rawMusicState)
          ? rawMusicState!
          : 'stopped';
      final syncedMusicName = musicStatus?['track_name']?.toString();
      final syncedMusicAssetId = musicStatus?['asset_id']?.toString();
      final syncedMusicUrl = musicStatus?['stream_url']?.toString();
      final syncedMusicProvider = switch (musicStatus?['provider']) {
        'youtube' => PartyVideoProvider.youtube,
        'tiktok' => PartyVideoProvider.tiktok,
        'spotify' => PartyVideoProvider.spotify,
        _ => null,
      };
      final syncedMusicVideoId = musicStatus?['media_id']?.toString();
      final syncedMusicPositionMs =
          int.tryParse(musicStatus?['position_ms']?.toString() ?? '') ?? 0;
      final syncedMusicUpdatedAtMs =
          int.tryParse(musicStatus?['updated_at_ms']?.toString() ?? '') ?? 0;
      final serverTimeMs = int.tryParse(data['server_time_ms']?.toString() ?? '');

      if (!mounted) return;
      setState(() {
        _participants
          ..clear()
          ..addAll(participants);
        _activeAdminMonitors = adminMonitors;
        _seats = updatedSeats;
        _isCohost = isCohost;
        _isHandRaised = isRaised;
        _canShareScreen = canShareScreen;
        _isMicLocked = isMicLocked;
        _partyMusicStatus = syncedMusicState;
        _partyMusicTrackName = syncedMusicState == 'stopped' ||
                syncedMusicName?.isNotEmpty != true
            ? null
            : syncedMusicName;
        _partyMusicAssetId =
            syncedMusicState == 'stopped' ? null : syncedMusicAssetId;
        _partyMusicStreamUrl =
            syncedMusicState == 'stopped' ? null : syncedMusicUrl;
        _partyMusicProvider =
            syncedMusicState == 'stopped' ? null : syncedMusicProvider;
        _partyMusicVideoId =
            syncedMusicState == 'stopped' ? null : syncedMusicVideoId;
        _partyMusicPositionMs = syncedMusicPositionMs;
        _partyMusicUpdatedAtMs = syncedMusicUpdatedAtMs;
        if (isHost) {
          _musicTrackName = _partyMusicTrackName;
          _musicAssetId = _partyMusicAssetId;
        }
        if (serverTimeMs != null) {
          _serverClockOffsetMs =
              serverTimeMs - DateTime.now().millisecondsSinceEpoch;
        }
        for (final message in newMessages) {
          final id = int.tryParse(message['id'].toString()) ?? 0;
          if (id > _lastMessageId) {
            _lastMessageId = id;
            _messages.add({
              'user': message['full_name'] ?? 'Participant',
              'text': message['message'] ?? '',
              'isSystem': false,
            });
          }
        }
        if (_messages.length > 100) {
          _messages.removeRange(0, _messages.length - 100);
        }
        for (final event in newEvents) {
          final id = int.tryParse(event['id'].toString()) ?? 0;
          if (id > _lastEventId) {
            _lastEventId = id;
            if (event['event_type'] == 'reaction') {
              _playingEffect = '${event['payload']} ${event['full_name'] ?? ''}'
                  .trim();
              Future<void>.delayed(const Duration(seconds: 2), () {
                if (mounted) setState(() => _playingEffect = null);
              });
            } else if (event['event_type'] == 'effect' &&
                event['target_user_id'] != null) {
              final targetId = event['target_user_id'].toString();
              final version = (_seatEffectVersions[targetId] ?? 0) + 1;
              _seatEffectVersions[targetId] = version;
              _seatEffects[targetId] = event['payload'].toString();
              Future<void>.delayed(const Duration(seconds: 2), () {
                if (mounted && _seatEffectVersions[targetId] == version) {
                  setState(() => _seatEffects.remove(targetId));
                }
              });
            } else if (event['event_type'] == 'gift') {
              try {
                final payload = Map<String, dynamic>.from(
                  jsonDecode(event['payload'].toString()) as Map,
                );
                final senderName = event['full_name']?.toString() ?? 'Someone';
                final receiverName =
                    event['target_name']?.toString() ?? 'a participant';
                final giftName = payload['name']?.toString() ?? 'a gift';
                final emoji = payload['emoji']?.toString() ?? '🎁';
                _messages.add({
                  'user': senderName,
                  'text': '$senderName sent $emoji $giftName to $receiverName',
                  'isGift': true,
                  'emoji': emoji,
                  'giftName': giftName,
                  'targetName': receiverName,
                });
                _playingEffect =
                    '$emoji $senderName sent a gift to $receiverName';
                Future<void>.delayed(const Duration(seconds: 3), () {
                  if (mounted) setState(() => _playingEffect = null);
                });
              } on FormatException catch (error) {
                debugPrint('Invalid Party gift event payload: $error');
              } on TypeError catch (error) {
                debugPrint('Invalid Party gift event shape: $error');
              }
            }
          }
        }
      });
      await _syncPartyMusic(musicStatus, syncedMusicState);
      if (permissionsChanged) {
        if (isMicLocked && !_isMuted) {
          try {
            await _room?.localParticipant?.setMicrophoneEnabled(false);
          } catch (error) {
            debugPrint('Unable to apply microphone lock immediately: $error');
          }
          _isMuted = true;
        }
        if (screenSharePermissionChanged &&
            !canShareScreen &&
            _screenShareState != _ScreenShareState.idle) {
          try {
            await _room?.localParticipant?.setScreenShareEnabled(false);
          } catch (error) {
            debugPrint(
              'Unable to stop screen sharing after access change: $error',
            );
          }
          await _stopSystemAudioTrack();
          await _stopScreenShareForegroundService();
          _screenShareState = _ScreenShareState.idle;
        }
        unawaited(_refreshMediaToken());
        if (mounted) setState(() {});
      }
    } catch (error) {
      if (error is DioException &&
          (error.response?.statusCode == 403 ||
              error.response?.statusCode == 404) &&
          mounted) {
        await _disconnectParty();
        if (mounted) {
          Get.back();
          Get.snackbar(
            'Party ended',
            'You are no longer a member of this party.',
            snackPosition: SnackPosition.BOTTOM,
          );
        }
      } else {
        debugPrint('Party sync failed: $error');
      }
    } finally {
      _isSyncing = false;
    }
  }

  Future<void> _disconnectParty({bool notifyServer = true}) async {
    if (_isLeaving) return;
    _isLeaving = true;
    _syncTimer?.cancel();
    _syncTimer = null;
    if (_musicAssetId != null ||
        _partyMusicAssetId != null ||
        _partyMusicVideoId != null) {
      await _stopPartyMusic(publish: notifyServer);
    }
    await _stopSystemAudioTrack();
    final room = _room;
    _room = null;
    _roomListener?.dispose();
    _roomListener = null;
    if (room != null) {
      try {
        await room.disconnect();
      } catch (error) {
        debugPrint('Unable to disconnect from LiveKit: $error');
      }
      try {
        await room.dispose();
      } catch (error) {
        debugPrint('Unable to dispose LiveKit room: $error');
      }
    }
    await _stopScreenShareForegroundService();
    _screenShareState = _ScreenShareState.idle;
    _roomConnected = false;
    if (_hasJoinedParty && notifyServer) {
      try {
        await _partyAction('leave');
      } catch (error) {
        debugPrint('Unable to leave party membership: $error');
      }
    }
    _hasJoinedParty = false;
  }

  Future<void> _leaveParty() async {
    await _disconnectParty();
    if (mounted) Get.back();
  }

  Future<void> _editParty() async {
    final updatedParty = await Get.to<Map<String, dynamic>>(
      () =>
          CreatePartyScreen(editParty: Map<String, dynamic>.from(widget.party)),
    );
    if (updatedParty != null && mounted) {
      widget.party.addAll(updatedParty);
      setState(() {});
    }
  }

  void _deleteParty() {
    if (_isDeletingParty) return;

    Get.dialog(
      AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('End & Delete Party?'),
        content: const Text(
          'This will close the party room for all participants.',
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Get.back();
              if (!mounted) return;

              setState(() => _isDeletingParty = true);
              Get.dialog(
                PopScope(
                  canPop: false,
                  child: AlertDialog(
                    content: Row(
                      children: [
                        const CircularProgressIndicator(),
                        const SizedBox(width: 20),
                        Expanded(child: Text('Deleting party room...')),
                      ],
                    ),
                  ),
                ),
                barrierDismissible: false,
              );
              try {
                final response = await _authController.apiService.post(
                  '${ApiConstants.baseUrl}/delete-party.php',
                  data: {'party_id': widget.party['id']},
                );

                final success =
                    response.data is Map && response.data['success'] == true;
                if (!mounted) return;

                if (success) {
                  Get.back();
                  Get.snackbar(
                    'Party Deleted',
                    'The room was removed for all participants.',
                    snackPosition: SnackPosition.BOTTOM,
                    backgroundColor: Colors.red.shade600,
                    colorText: Colors.white,
                    duration: const Duration(seconds: 2),
                  );
                  unawaited(_disconnectParty(notifyServer: false));
                  Get.back(result: true);
                } else {
                  final message = response.data is Map
                      ? (response.data['message']?.toString() ??
                            'Unable to delete the party room.')
                      : 'Unable to delete the party room.';
                  throw StateError(message);
                }
              } catch (error) {
                debugPrint('Error deleting party: $error');
                if (!mounted) return;
                if (Get.isDialogOpen ?? false) Get.back();
                Get.snackbar(
                  'Unable to delete party',
                  error.toString().replaceFirst('Bad state: ', ''),
                  snackPosition: SnackPosition.BOTTOM,
                );
              } finally {
                if (mounted) setState(() => _isDeletingParty = false);
              }
            },
            child: _isDeletingParty
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('End & Delete'),
          ),
        ],
      ),
    );
  }

  Future<void> _takeSeat(int seatIndex) async {
    if (_isScreenShareBusy) {
      Get.snackbar(
        'Please wait',
        'Screen sharing is still starting or stopping.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }
    try {
      if (_isScreenSharing) {
        await _toggleScreenShare();
      }
      await _partyAction('take_seat', payload: {'seat_index': seatIndex});
      await _refreshMediaToken();
      await _syncParty();
    } catch (error) {
      Get.snackbar(
        'Seat unavailable',
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
      await _syncParty();
    }
  }

  Future<void> _leaveSeat() async {
    final currentIndex = userSeatIndex;
    if (currentIndex == null || currentIndex == 0) return;
    if (_isScreenShareBusy) {
      Get.snackbar(
        'Please wait',
        'Screen sharing is still starting or stopping.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }
    try {
      if (_isScreenSharing) {
        await _toggleScreenShare();
      }
      if (!_isMuted) {
        await _room?.localParticipant?.setMicrophoneEnabled(false);
        _isMuted = true;
      }
      await _partyAction('leave_seat');
      await _refreshMediaToken();
      await _syncParty();
    } catch (error) {
      Get.snackbar(
        'Unable to leave seat',
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  Future<void> _toggleMicrophone() async {
    if (_isMicLocked) {
      Get.snackbar(
        'Microphone locked',
        'The host has locked your microphone.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }
    if (!isUserSeated) {
      Get.snackbar(
        'Take a seat first',
        'Choose an empty seat to speak in the party.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }
    if (!_roomConnected) {
      Get.snackbar(
        'Voice unavailable',
        _roomStatus ?? 'Connect to LiveKit before enabling your microphone.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }
    try {
      final enable = _isMuted;
      await _room?.localParticipant?.setMicrophoneEnabled(enable);
      if (mounted) setState(() => _isMuted = !enable);
    } catch (error) {
      debugPrint('Unable to change microphone state: $error');
      Get.snackbar(
        'Microphone error',
        error.toString(),
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  Future<void> _muteParticipant(String targetId) async {
    try {
      await _partyAction(
        'set_mic_lock',
        payload: {'target_user_id': int.tryParse(targetId), 'locked': true},
      );
      Get.snackbar(
        'Microphone locked',
        'The participant microphone was locked.',
      );
      await _syncParty();
    } catch (error) {
      Get.snackbar(
        'Unable to mute participant',
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  Future<void> _setMicrophoneLock(String targetId, bool locked) async {
    try {
      await _partyAction(
        'set_mic_lock',
        payload: {'target_user_id': int.tryParse(targetId), 'locked': locked},
      );
      Get.snackbar(
        locked ? 'Microphone locked' : 'Microphone unlocked',
        locked
            ? 'The participant cannot turn their microphone on.'
            : 'The participant can turn their microphone on again.',
      );
      await _syncParty();
    } catch (error) {
      Get.snackbar(
        'Unable to change microphone access',
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  Future<void> _removeParticipant(String targetId) async {
    try {
      await _partyAction(
        'remove_participant',
        payload: {'target_user_id': int.tryParse(targetId)},
      );
      Get.snackbar(
        'Participant removed',
        'The participant was removed from the room.',
      );
      await _syncParty();
    } catch (error) {
      Get.snackbar(
        'Unable to remove participant',
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  Future<void> _setCohost(String targetId, bool isCohost) async {
    try {
      await _partyAction(
        'set_cohost',
        payload: {
          'target_user_id': int.tryParse(targetId),
          'is_cohost': isCohost,
        },
      );
      await _syncParty();
    } catch (error) {
      Get.snackbar(
        'Unable to update co-host',
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  void _blockUserInParty(String targetId, String targetName) async {
    final myId = _authController.currentUser.value?.id;
    if (myId == null) return;

    try {
      final response = await _authController.apiService.post(
        '${ApiConstants.baseUrl}/block-user.php',
        data: {'blocker_id': myId, 'blocked_id': targetId, 'action': 'block'},
      );

      if (response.data['success'] == true) {
        Get.snackbar(
          'Blocked',
          '$targetName has been permanently blocked',
          snackPosition: SnackPosition.BOTTOM,
        );
      }
    } catch (e) {
      print('Error blocking user in party: $e');
    }
  }

  void _handleSeatTap(int index) {
    if (index == 0 && !isHost && _seats[index] == null) {
      Get.snackbar(
        'Host seat',
        'The first seat is reserved for the party host.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }
    final seatData = _seats[index];

    if (seatData == null) {
      // Empty seat -> Take seat
      _takeSeat(index);
    } else {
      final isMe =
          seatData['id'].toString() ==
          _authController.currentUser.value?.id.toString();

      Get.bottomSheet(
        Container(
          color: Colors.white,
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${seatData['name']} (Chair ${index + 1})',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              if (isMe && !isHost && index != 0)
                ListTile(
                  leading: const Icon(Icons.exit_to_app, color: Colors.orange),
                  title: const Text('Leave Chair'),
                  onTap: () {
                    Get.back();
                    unawaited(_leaveSeat());
                  },
                ),
              if (isMe)
                ListTile(
                  leading: Icon(
                    _isMicLocked
                        ? Icons.mic_off
                        : (_isMuted ? Icons.mic : Icons.mic_off),
                    color: _isMicLocked ? Colors.red : Colors.blue,
                  ),
                  title: Text(
                    _isMicLocked
                        ? 'Microphone locked by host'
                        : (_isMuted ? 'Unmute Mic' : 'Mute Mic'),
                  ),
                  onTap: () {
                    Get.back();
                    unawaited(_toggleMicrophone());
                  },
                ),
              if (!isMe) ...[
                ListTile(
                  leading: const Icon(Icons.card_giftcard, color: Colors.pink),
                  title: const Text('Send a gift'),
                  onTap: () {
                    Get.back();
                    unawaited(
                      _showPartyGiftPicker(
                        seatData['id'].toString(),
                        seatData['name'].toString(),
                      ),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.block, color: Colors.redAccent),
                  title: const Text('Block User 🚫'),
                  onTap: () {
                    Get.back();
                    _blockUserInParty(
                      seatData['id'].toString(),
                      seatData['name'].toString(),
                    );
                  },
                ),
                ..._targetEffectActions(seatData['id'].toString()),
              ],
              if (!isMe && _canModerate) ...[
                if (seatData['isMicLocked'] == true)
                  ListTile(
                    leading: const Icon(Icons.mic, color: Colors.green),
                    title: const Text('Unlock microphone'),
                    onTap: () {
                      Get.back();
                      unawaited(
                        _setMicrophoneLock(seatData['id'].toString(), false),
                      );
                    },
                  )
                else
                  ListTile(
                    leading: const Icon(
                      Icons.mic_off,
                      color: Colors.deepOrange,
                    ),
                    title: const Text('Lock microphone'),
                    onTap: () {
                      Get.back();
                      unawaited(_muteParticipant(seatData['id'].toString()));
                    },
                  ),
                if (isHost)
                  ListTile(
                    leading: Icon(
                      seatData['isCohost'] == true
                          ? Icons.remove_moderator
                          : Icons.shield,
                      color: Colors.blue,
                    ),
                    title: Text(
                      seatData['isCohost'] == true
                          ? 'Remove co-host'
                          : 'Make co-host',
                    ),
                    onTap: () {
                      Get.back();
                      unawaited(
                        _setCohost(
                          seatData['id'].toString(),
                          seatData['isCohost'] != true,
                        ),
                      );
                    },
                  ),
                ListTile(
                  leading: const Icon(Icons.person_remove, color: Colors.red),
                  title: const Text('Remove from Party'),
                  onTap: () {
                    Get.back();
                    unawaited(_removeParticipant(seatData['id'].toString()));
                  },
                ),
              ],
            ],
          ),
        ),
      );
    }
  }

  List<Widget> _targetEffectActions(String targetId) {
    const effects = [
      ('❤️', 'Send a heart'),
      ('💩', 'Throw a poop'),
      ('🔫', 'Water-gun splash'),
      ('🐶', 'Playful dog effect'),
      ('🦁', 'Lion roar'),
      ('🥁', 'Drum sound effect'),
    ];
    return effects
        .map(
          (effect) => ListTile(
            leading: Text(effect.$1, style: const TextStyle(fontSize: 20)),
            title: Text(effect.$2),
            onTap: () {
              Get.back();
              unawaited(_sendTargetedEffect(effect.$1, targetId));
            },
          ),
        )
        .toList();
  }

  void _showParticipantActions(Map<String, dynamic> participant) {
    final targetId = participant['user_id'].toString();
    final isSelf =
        targetId == _authController.currentUser.value?.id.toString();
    final isMicLocked =
        participant['is_mic_locked'] == true ||
        participant['is_mic_locked'] == 1 ||
        participant['is_mic_locked'] == '1';

    Get.bottomSheet(
      SafeArea(
        child: Container(
          color: Colors.white,
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                participant['full_name']?.toString() ?? 'Participant',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (!isSelf)
                ListTile(
                  leading: const Icon(
                    Icons.card_giftcard,
                    color: Colors.pink,
                  ),
                  title: const Text('Send a gift'),
                  onTap: () {
                    Get.back();
                    unawaited(
                      _showPartyGiftPicker(
                        targetId,
                        participant['full_name']?.toString() ??
                            'Participant',
                      ),
                    );
                  },
                ),
              if (this.isHost)
                ListTile(
                  leading: Icon(
                    isMicLocked ? Icons.mic : Icons.mic_off,
                    color: isMicLocked ? Colors.green : Colors.deepOrange,
                  ),
                  title: Text(
                    isMicLocked ? 'Unlock microphone' : 'Lock microphone',
                  ),
                  onTap: () {
                    Get.back();
                    unawaited(_setMicrophoneLock(targetId, !isMicLocked));
                  },
                ),
            ],
          ),
        ),
      ),
      isScrollControlled: true,
    );
  }

  Future<void> _showPartyGiftPicker(String targetId, String targetName) async {
    try {
      final response = await _authController.apiService.get(
        ApiConstants.getGifts,
      );
      if (response.data['success'] != true) {
        throw StateError(
          response.data['message']?.toString() ?? 'Unable to load gifts.',
        );
      }
      final gifts = (response.data['data'] as List? ?? const [])
          .map(
            (item) =>
                GiftModel.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList();
      if (!mounted) return;
      final coins = _authController.currentUser.value?.coins ?? 0;
      Get.bottomSheet(
        SafeArea(
          child: Container(
            height: MediaQuery.of(context).size.height * 0.58,
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              children: [
                Text(
                  'Send a gift to $targetName',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text('Your balance: 🪙 $coins'),
                const SizedBox(height: 12),
                Expanded(
                  child: GridView.builder(
                    itemCount: gifts.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          childAspectRatio: 1.7,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                        ),
                    itemBuilder: (context, index) {
                      final gift = gifts[index];
                      return InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () {
                          Get.back();
                          unawaited(
                            _confirmAndSendPartyGift(
                              gift,
                              targetId,
                              targetName,
                              coins,
                            ),
                          );
                        },
                        child: Ink(
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF1F6),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                gift.emoji,
                                style: const TextStyle(fontSize: 30),
                              ),
                              Text(
                                gift.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text('🪙 ${gift.priceCoins}'),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        isScrollControlled: true,
      );
    } catch (error) {
      Get.snackbar(
        'Gifts unavailable',
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  Future<void> _confirmAndSendPartyGift(
    GiftModel gift,
    String targetId,
    String targetName,
    int currentCoins,
  ) async {
    if (currentCoins < gift.priceCoins) {
      final openCoinShop = await Get.dialog<bool>(
        AlertDialog(
          title: const Text('Not enough coins'),
          content: Text(
            'You need ${gift.priceCoins} coins to send this gift. Your balance is $currentCoins.',
          ),
          actions: [
            TextButton(
              onPressed: () => Get.back(result: false),
              child: const Text('Not now'),
            ),
            FilledButton(
              onPressed: () => Get.back(result: true),
              child: const Text('Get coins'),
            ),
          ],
        ),
      );
      if (openCoinShop == true) Get.to(() => const CoinShopScreen());
      return;
    }
    final confirmed = await Get.dialog<bool>(
      AlertDialog(
        title: const Text('Confirm gift'),
        content: Text(
          'Send ${gift.emoji} ${gift.name} to $targetName for ${gift.priceCoins} coins?',
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(result: false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Get.back(result: true),
            child: const Text('Send gift'),
          ),
        ],
      ),
    );
    if (confirmed != true || _isSendingGift) return;

    final requestKey = '${widget.party['id']}:$targetId:${gift.id}';
    final requestId = _pendingGiftRequestIds.putIfAbsent(
      requestKey,
      GiftModel.createRequestId,
    );
    setState(() => _isSendingGift = true);
    try {
      final response = await _partyAction(
        'send_gift',
        payload: {
          'target_user_id': int.tryParse(targetId),
          'gift_id': gift.id,
          'request_id': requestId,
        },
      );
      final data = Map<String, dynamic>.from(response['data'] as Map);
      final remainingCoins = int.tryParse(data['remaining_coins'].toString());
      final currentUser = _authController.currentUser.value;
      if (remainingCoins != null && currentUser != null) {
        await _authController.updateCachedUser(
          currentUser.copyWith(coins: remainingCoins),
        );
      }
      _pendingGiftRequestIds.remove(requestKey);
      Get.snackbar(
        'Gift sent',
        '${gift.emoji} ${gift.name} sent to $targetName!',
        snackPosition: SnackPosition.BOTTOM,
      );
      await _syncParty();
    } catch (error) {
      Get.snackbar(
        'Unable to send gift',
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
    } finally {
      if (mounted) setState(() => _isSendingGift = false);
    }
  }

  Future<void> _sendMessage() async {
    final text = _msgController.text.trim();
    if (text.isEmpty || text.length > 500) return;
    try {
      await _partyAction('send_message', payload: {'message': text});
      _msgController.clear();
      await _syncParty();
    } catch (error) {
      Get.snackbar(
        'Unable to send message',
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  Future<void> _sendReaction(String reaction) async {
    try {
      await _partyAction('react', payload: {'reaction': reaction});
    } catch (error) {
      Get.snackbar(
        'Unable to send reaction',
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  Future<void> _sendTargetedEffect(String effect, String targetId) async {
    try {
      await _partyAction(
        'send_effect',
        payload: {'effect': effect, 'target_user_id': int.tryParse(targetId)},
      );
    } catch (error) {
      Get.snackbar(
        'Unable to send effect',
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  Future<void> _toggleRaisedHand() async {
    final raised = !_isHandRaised;
    try {
      await _partyAction('raise_hand', payload: {'raised': raised});
      if (mounted) setState(() => _isHandRaised = raised);
      await _syncParty();
    } catch (error) {
      Get.snackbar(
        'Unable to raise hand',
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  Future<void> _inviteParticipants() async {
    await Share.share(
      'Join "${widget.party['title']}" in Vamper. Party ID: ${widget.party['id']}',
      subject: 'Vamper Party invitation',
    );
  }

  Future<void> _selectAndPlayPartyMusic() async {
    if (!isHost || _isPickingMusic) return;
    if (mounted) setState(() => _isPickingMusic = true);
    var isLoadingUploadedTrack = false;
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['mp3', 'mp4', 'm4a', 'aac', 'wav'],
        allowMultiple: false,
        withData: false,
        withReadStream: kIsWeb,
      );
      if (picked == null || picked.files.isEmpty) return;
      final file = picked.files.single;
      if (file.size > PartyMusicUploadService.maxFileSize) {
        throw StateError('Choose an audio file up to 10 GB.'.tr);
      }
      if (mounted) {
        setState(() {
          _isUploadingPartyMusic = true;
          _partyMusicUploadProgress = 0;
        });
      }
      final cancelToken = CancelToken();
      _partyMusicUploadCancelToken = cancelToken;
      final partyId = int.tryParse(widget.party['id'].toString());
      if (partyId == null || partyId < 1) {
        throw StateError('The music upload response was incomplete.'.tr);
      }
      final upload = await PartyMusicUploadService(
        _authController.apiService.dio,
      ).upload(
        partyId: partyId,
        file: file,
        cancelToken: cancelToken,
        onProgress: (progress) {
          if (!mounted) return;
          final boundedProgress = progress.clamp(0, 1).toDouble();
          if ((_partyMusicUploadProgress * 100).floor() !=
              (boundedProgress * 100).floor()) {
            setState(() => _partyMusicUploadProgress = boundedProgress);
          }
        },
      );
      if (!mounted || cancelToken.isCancelled) return;
      final assetId = upload.assetId;
      final trackName = upload.trackName.trim();
      final streamUrl = Uri.parse(ApiConstants.baseUrl)
          .resolve(upload.streamUrl)
          .toString();

      isLoadingUploadedTrack = true;
      await _musicPlayer.setUrl(streamUrl);
      _loadedMusicAssetId = assetId;
      _musicLoadErrorAssetId = null;
      _musicPlaybackBlocked = false;
      _partyMusicStreamUrl = streamUrl;
      unawaited(_playPartyMusicInBackground());
      await _publishPartyMusicStatus(
        'playing',
        trackName: trackName,
        assetId: assetId,
        positionMs: _musicPlayer.position.inMilliseconds,
      );
    } catch (error) {
      final cancelled =
          error is DioException && CancelToken.isCancel(error);
      final responseData = error is DioException ? error.response?.data : null;
      final responseMessage = responseData is Map
          ? responseData['message']?.toString()
          : null;
      if (!cancelled && isLoadingUploadedTrack) {
        try {
          await _musicPlayer.stop();
        } catch (stopError) {
          debugPrint('Unable to stop failed Party music playback: $stopError');
        }
      }
      if (mounted && !cancelled) {
        Get.snackbar(
          'Unable to play music'.tr,
          responseMessage?.isNotEmpty == true
              ? responseMessage!
              : error.toString().replaceFirst('Bad state: ', ''),
          snackPosition: SnackPosition.BOTTOM,
          duration: const Duration(seconds: 6),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isPickingMusic = false;
          _isUploadingPartyMusic = false;
          _partyMusicUploadProgress = 0;
          _partyMusicUploadCancelToken = null;
        });
      }
    }
  }

  void _cancelPartyMusicUpload() {
    _partyMusicUploadCancelToken?.cancel('Cancelled by the Party host');
  }

  Future<void> _addPartyVideoLink() async {
    if (!isHost || _isPickingMusic) return;
    final linkController = TextEditingController();
    try {
      final value = await Get.dialog<String>(
        AlertDialog(
          title: Text('Add a music link'.tr),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: linkController,
                keyboardType: TextInputType.url,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: 'Paste a Spotify, YouTube, or TikTok link'.tr,
                ),
                onSubmitted: (value) => Get.back(result: value.trim()),
              ),
              const SizedBox(height: 12),
              Text(
                'Links use official provider players. Each device may need a tap to start playback.'
                    .tr,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Get.back(),
              child: Text('Cancel'.tr),
            ),
            FilledButton(
              onPressed: () => Get.back(result: linkController.text.trim()),
              child: Text('Play Music'.tr),
            ),
          ],
        ),
      );
      if (value == null || value.isEmpty) return;
      final link = PartyVideoLink.parse(value);
      if (link == null) {
        Get.snackbar(
          'Unsupported music link'.tr,
          'Paste a Spotify, YouTube, or TikTok link.'.tr,
          snackPosition: SnackPosition.BOTTOM,
        );
        return;
      }

      if (mounted) setState(() => _isPickingMusic = true);
      await _musicPlayer.stop();
      _loadedMusicAssetId = null;
      _musicPlaybackBlocked = false;
      _musicLoadErrorAssetId = null;
      final providerLabel = switch (link.provider) {
        PartyVideoProvider.youtube => 'YouTube',
        PartyVideoProvider.tiktok => 'TikTok',
        PartyVideoProvider.spotify => 'Spotify',
      };
      await _publishPartyMusicStatus(
        'playing',
        trackName: '$providerLabel · ${link.videoId}',
        videoProvider: link.provider,
        videoId: link.videoId,
        positionMs: 0,
      );
    } catch (error) {
      if (mounted) {
        Get.snackbar(
          'Unable to play linked media'.tr,
          error.toString().replaceFirst('Bad state: ', ''),
          snackPosition: SnackPosition.BOTTOM,
        );
      }
    } finally {
      linkController.dispose();
      if (mounted) setState(() => _isPickingMusic = false);
    }
  }

  Future<void> _syncPartyMusic(
    Map<String, dynamic>? musicStatus,
    String status,
  ) async {
    if (_isApplyingMusicSync) return;
    _isApplyingMusicSync = true;
    try {
      if (status == 'stopped') {
        if (_loadedMusicAssetId != null) {
          await _musicPlayer.stop();
          _loadedMusicAssetId = null;
        }
        _partyVideoController.pause();
        _musicPlaybackBlocked = false;
        _musicLoadErrorAssetId = null;
        return;
      }

      final provider = switch (musicStatus?['provider']) {
        'youtube' => PartyVideoProvider.youtube,
        'tiktok' => PartyVideoProvider.tiktok,
        'spotify' => PartyVideoProvider.spotify,
        _ => null,
      };
      final videoId = musicStatus?['media_id']?.toString();
      final isValidMediaId = switch (provider) {
        PartyVideoProvider.youtube =>
          videoId != null && RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(videoId),
        PartyVideoProvider.tiktok =>
          videoId != null && RegExp(r'^\d{15,20}$').hasMatch(videoId),
        PartyVideoProvider.spotify =>
          videoId != null &&
              RegExp(
                r'^spotify:(track|album|playlist):[A-Za-z0-9]{22}$',
              ).hasMatch(videoId),
        null => false,
      };
      if (provider != null && videoId != null && isValidMediaId) {
        if (_loadedMusicAssetId != null || _musicPlayer.playing) {
          await _musicPlayer.stop();
          _loadedMusicAssetId = null;
        }
        _musicPlaybackBlocked = false;
        _musicLoadErrorAssetId = null;
        return;
      }

      final assetId = musicStatus?['asset_id']?.toString();
      final streamUrl = musicStatus?['stream_url']?.toString();
      if (assetId == null ||
          assetId.isEmpty ||
          streamUrl == null ||
          streamUrl.isEmpty) {
        return;
      }

      final positionMs =
          int.tryParse(musicStatus?['position_ms']?.toString() ?? '') ?? 0;
      final updatedAtMs =
          int.tryParse(musicStatus?['updated_at_ms']?.toString() ?? '') ?? 0;
      final serverNowMs =
          DateTime.now().millisecondsSinceEpoch + _serverClockOffsetMs;
      final elapsedMs = status == 'playing' && updatedAtMs > 0
          ? (serverNowMs - updatedAtMs).clamp(0, 604800000).toInt()
          : 0;
      final targetPosition = Duration(
        milliseconds: positionMs + elapsedMs,
      );
      final isNewTrack = assetId != _loadedMusicAssetId;

      if (isNewTrack) {
        await _musicPlayer.setUrl(
          streamUrl,
          initialPosition: targetPosition,
        );
        _loadedMusicAssetId = assetId;
        _musicLoadErrorAssetId = null;
        _musicPlaybackBlocked = false;
      }

      if (_musicPlaybackBlocked) return;
      if (status == 'playing') {
        if (_musicPlayer.processingState == ProcessingState.completed) return;
        if (!_musicPlayer.playing) {
          await _musicPlayer.seek(targetPosition);
          unawaited(_playPartyMusicInBackground());
        } else if (!isHost &&
            (_musicPlayer.position.inMilliseconds -
                        targetPosition.inMilliseconds)
                    .abs() >
                2500) {
          await _musicPlayer.seek(targetPosition);
        }
      } else {
        if (_musicPlayer.playing) await _musicPlayer.pause();
        if ((_musicPlayer.position.inMilliseconds -
                    positionMs)
                .abs() >
            1000) {
          await _musicPlayer.seek(Duration(milliseconds: positionMs));
        }
      }
    } catch (error) {
      final assetId = musicStatus?['asset_id']?.toString();
      if (assetId != null && _musicLoadErrorAssetId != assetId) {
        _musicLoadErrorAssetId = assetId;
        _musicPlaybackBlocked = true;
        debugPrint('Unable to play synchronized Party music: $error');
        if (mounted) {
          Get.snackbar(
            'Unable to play Party music'.tr,
            error.toString().replaceFirst('Bad state: ', ''),
            snackPosition: SnackPosition.BOTTOM,
          );
        }
      }
    } finally {
      _isApplyingMusicSync = false;
    }
  }

  Future<void> _publishPartyMusicStatus(
    String status, {
    String? trackName,
    String? assetId,
    PartyVideoProvider? videoProvider,
    String? videoId,
    int? positionMs,
  }) async {
    final name = trackName ?? _musicTrackName ?? '';
    final currentAssetId = videoProvider == null
        ? assetId ?? _musicAssetId
        : null;
    final currentPositionMs =
        positionMs ??
        (videoProvider == null
            ? _musicPlayer.position.inMilliseconds
            : _partyVideoController.positionMs);
    await _partyAction(
      'music_status',
      payload: {
        'status': status,
        'track_name': name,
        'asset_id': status == 'stopped' ? null : currentAssetId,
        'provider': status == 'stopped' ? null : videoProvider?.name,
        'media_id': status == 'stopped' ? null : videoId,
        'position_ms': status == 'stopped' ? 0 : currentPositionMs,
      },
    );
    if (!mounted) return;
    setState(() {
      _partyMusicStatus = status;
      _partyMusicTrackName = status == 'stopped' ? null : name;
      _musicTrackName = status == 'stopped' ? null : name;
      _partyMusicAssetId = status == 'stopped' ? null : currentAssetId;
      _musicAssetId = status == 'stopped' ? null : currentAssetId;
      if (status == 'stopped') {
        _partyMusicStreamUrl = null;
        _partyMusicProvider = null;
        _partyMusicVideoId = null;
        _partyMusicPositionMs = 0;
        _partyMusicUpdatedAtMs = 0;
      } else {
        _partyMusicProvider = videoProvider;
        _partyMusicVideoId = videoId;
        _partyMusicPositionMs = currentPositionMs;
        _partyMusicUpdatedAtMs =
            DateTime.now().millisecondsSinceEpoch + _serverClockOffsetMs;
      }
    });
  }

  Future<void> _togglePartyMusicPlayback() async {
    if (!isHost ||
        _musicTrackName == null ||
        (_musicAssetId == null && _partyMusicVideoId == null)) {
      return;
    }
    final previousStatus = _partyMusicStatus;
    try {
      final isLinkedMedia =
          _partyMusicProvider != null && _partyMusicVideoId != null;
      final isPlaying = isLinkedMedia
          ? _partyVideoController.isPlaying
          : _musicPlayer.playing;
      final positionMs = isLinkedMedia
          ? _partyVideoController.positionMs
          : _musicPlayer.position.inMilliseconds;
      final nextStatus = isPlaying ? 'paused' : 'playing';
      if (mounted) setState(() => _partyMusicStatus = nextStatus);
      if (isPlaying) {
        if (isLinkedMedia) {
          _partyVideoController.pause();
        } else {
          await _musicPlayer.pause();
        }
        await _publishPartyMusicStatus(
          'paused',
          videoProvider: _partyMusicProvider,
          videoId: _partyMusicVideoId,
          positionMs: positionMs,
        );
      } else {
        if (isLinkedMedia) {
          _partyVideoController.play();
        } else {
          _musicLoadErrorAssetId = null;
          _musicPlaybackBlocked = false;
          unawaited(_playPartyMusicInBackground());
        }
        await _publishPartyMusicStatus(
          'playing',
          videoProvider: _partyMusicProvider,
          videoId: _partyMusicVideoId,
          positionMs: positionMs,
        );
      }
    } catch (error) {
      if (mounted) setState(() => _partyMusicStatus = previousStatus);
      Get.snackbar(
        'Unable to control music'.tr,
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  Future<void> _stopPartyMusic({bool publish = true}) async {
    if (_loadedMusicAssetId == null &&
        _musicAssetId == null &&
        _partyMusicAssetId == null &&
        _partyMusicVideoId == null) {
      return;
    }
    Object? localStopError;
    Object? publishError;
    try {
      await _musicPlayer.stop();
    } catch (error) {
      localStopError = error;
      debugPrint('Unable to stop local Party music playback: $error');
    }
    _partyVideoController.pause();
    if (publish && isHost && _hasJoinedParty) {
      try {
        await _publishPartyMusicStatus('stopped');
      } catch (error) {
        publishError = error;
        debugPrint('Unable to publish Party music stop: $error');
      }
    }
    _loadedMusicAssetId = null;
    _musicPlaybackBlocked = false;
    _musicLoadErrorAssetId = null;
    if (mounted) {
      setState(() {
        _musicTrackName = null;
        _partyMusicTrackName = null;
        _musicAssetId = null;
        _partyMusicAssetId = null;
        _partyMusicStreamUrl = null;
        _partyMusicProvider = null;
        _partyMusicVideoId = null;
        _partyMusicPositionMs = 0;
        _partyMusicUpdatedAtMs = 0;
        _partyMusicStatus = 'stopped';
      });
      if (localStopError != null) {
        Get.snackbar(
          'Unable to stop music'.tr,
          localStopError.toString(),
          snackPosition: SnackPosition.BOTTOM,
        );
      }
      if (publishError != null) {
        Get.snackbar(
          'Music stopped locally'.tr,
          '${'Could not notify everyone in the Party that music stopped.'.tr} '
              '$publishError',
          snackPosition: SnackPosition.BOTTOM,
        );
      }
    }
  }

  Future<void> _enablePartyMusicPlayback() async {
    if (_partyMusicProvider != null && _partyMusicVideoId != null) {
      _partyVideoController.play();
      return;
    }
    _musicLoadErrorAssetId = null;
    _musicPlaybackBlocked = false;
    unawaited(_playPartyMusicInBackground());
  }

  void _handlePartyVideoPlayerEvent({
    required String state,
    required int positionMs,
    int? errorCode,
  }) {
    final provider = _partyMusicProvider;
    final videoId = _partyMusicVideoId;
    if (provider == null || videoId == null) return;
    _partyMusicPositionMs = positionMs;

    if (state == 'blocked') {
      _refreshRoomView();
      return;
    }

    if (state == 'error') {
      final errorKey = '${provider.name}:$videoId:$errorCode';
      if (_lastPartyVideoErrorKey != errorKey) {
        _lastPartyVideoErrorKey = errorKey;
        final errorDetails = provider == PartyVideoProvider.youtube &&
                errorCode != null
            ? '\n${'YouTube player error code: @code'.trParams({
                'code': '$errorCode',
              })}'
            : '';
        Get.snackbar(
          provider == PartyVideoProvider.spotify
              ? 'Unable to play Party music'.tr
              : 'Unable to play linked media'.tr,
          provider == PartyVideoProvider.spotify
              ? 'Spotify could not load this link. Check that it is available and embeddable.'
                    .tr
              : 'The video platform could not play this link. Check that it is public and embeddable.'
                    .tr +
                  errorDetails,
          snackPosition: SnackPosition.BOTTOM,
        );
      }
      return;
    }

    if (state == 'ended') {
      if (isHost) unawaited(_stopPartyMusic());
      return;
    }

    if (state == 'ready' || state == 'playing' || state == 'paused') {
      _refreshRoomView();
    }

    if (!isHost || !_hasJoinedParty) return;
    final desiredStatus = state == 'playing'
        ? 'playing'
        : state == 'paused'
        ? 'paused'
        : null;
    if (desiredStatus != null && desiredStatus != _partyMusicStatus) {
      unawaited(
        _publishPartyMusicStatus(
          desiredStatus,
          videoProvider: provider,
          videoId: videoId,
          positionMs: positionMs,
        ),
      );
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    if (state == 'time' && now - _lastPartyVideoPositionPublishMs >= 10000) {
      _lastPartyVideoPositionPublishMs = now;
      unawaited(
        _publishPartyMusicStatus(
          _partyMusicStatus,
          videoProvider: provider,
          videoId: videoId,
          positionMs: positionMs,
        ),
      );
    }
  }

  Future<void> _playPartyMusicInBackground() async {
    try {
      await _musicPlayer.play();
    } catch (error) {
      final assetId = _loadedMusicAssetId;
      if (assetId == null || _musicLoadErrorAssetId == assetId) return;
      _musicLoadErrorAssetId = assetId;
      _musicPlaybackBlocked = true;
      debugPrint('Unable to play Party music: $error');
      if (mounted) {
        Get.snackbar(
          'Unable to play Party music'.tr,
          error.toString().replaceFirst('Bad state: ', ''),
          snackPosition: SnackPosition.BOTTOM,
        );
      }
    }
  }

  Future<void> _handleScreenShareEnded() async {
    if (_screenShareState == _ScreenShareState.idle) return;
    _setScreenShareState(_ScreenShareState.idle);
    await _stopSystemAudioTrack();
    await _stopScreenShareForegroundService();
  }

  Future<void> _toggleScreenShare({
    bool fullScreenOnly = false,
  }) async {
    if (!_canShareScreen) {
      Get.snackbar(
        'Host approval required',
        'The host must allow screen sharing before this control is available.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }
    if (!isUserSeated) {
      Get.snackbar(
        'Take a speaker seat',
        'Only speakers can share their screen in this party.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }
    if (!_roomConnected) {
      Get.snackbar(
        'Screen share unavailable',
        _roomStatus ?? 'Connect to LiveKit before sharing your screen.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }
    if (_isScreenShareBusy) {
      Get.snackbar(
        'Please wait',
        'Screen sharing is still starting or stopping.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }
    var shareEnabled = false;
    try {
      shareEnabled = !_isScreenSharing;
      _screenShareState = shareEnabled
          ? _ScreenShareState.starting
          : _ScreenShareState.stopping;
      if (shareEnabled &&
          !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android) {
        final capturePermissionGranted =
            await PartySystemAudio.requestCapturePermission(
          fullScreenOnly: fullScreenOnly,
        );
        if (!capturePermissionGranted) {
          throw StateError('Screen capture permission was not granted.');
        }
        await _startScreenShareForegroundService();
      }
      await _room?.localParticipant?.setScreenShareEnabled(
        shareEnabled,
        captureScreenAudio: false,
      );
      if (!shareEnabled) {
        await _stopSystemAudioTrack();
        if (!kIsWeb &&
            defaultTargetPlatform == TargetPlatform.android) {
          await _stopScreenShareForegroundService();
        }
      }
      if (_screenShareState ==
          (shareEnabled
              ? _ScreenShareState.starting
              : _ScreenShareState.stopping)) {
        _setScreenShareState(
          shareEnabled
              ? _ScreenShareState.sharing
              : _ScreenShareState.idle,
        );
      }
    } catch (error) {
      if (!kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android) {
        await _stopSystemAudioTrack();
        await _stopScreenShareForegroundService();
      }
      _setScreenShareState(_ScreenShareState.idle);
      debugPrint('Unable to change screen sharing state: $error');
      Get.snackbar(
        'Unable to share screen',
        error.toString(),
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  Future<void> _stopSystemAudioTrack() async {
    try {
      await PartySystemAudio.stop();
    } catch (error) {
      debugPrint('Unable to stop system audio capture: $error');
    }
  }

  Future<void> _startScreenShareForegroundService() async {
    await PartySystemAudio.startForeground();
  }

  Future<void> _stopScreenShareForegroundService() async {
    try {
      await PartySystemAudio.stopForeground();
    } catch (error) {
      debugPrint('Unable to stop the screen-share service: $error');
    }
  }

  void _showOnlineParticipants() {
    Get.bottomSheet(
      Container(
        color: Colors.white,
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Online in Room (${_participants.length})',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Get.back(),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 250,
              child: ListView.builder(
                itemCount: _participants.length,
                itemBuilder: (context, index) {
                  final participant = _participants[index];
                  final seatIndex = int.tryParse(
                    participant['seat_index']?.toString() ?? '',
                  );
                  final isHost =
                      participant['user_id'].toString() ==
                      widget.party['host_id'].toString();
                  final isCohost =
                      participant['is_cohost'] == 1 ||
                      participant['is_cohost'] == '1';
                  final isHandRaised =
                      participant['is_hand_raised'] == 1 ||
                      participant['is_hand_raised'] == '1';
                  return ListTile(
                    leading: UserAvatarWithFrame(
                      photoUrl: participant['profile_photo']?.toString(),
                      frameCode: participant['active_profile_frame_code']
                          ?.toString(),
                      size: 44,
                    ),
                    title: Text(
                      participant['full_name']?.toString() ?? 'Participant',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      '${isHandRaised ? '✋ Hand raised · ' : ''}${isHost
                          ? 'Host'
                          : isCohost
                          ? 'Co-host'
                          : seatIndex == null
                          ? 'Listener'
                          : 'Speaker seat ${seatIndex + 1}'}',
                    ),
                    trailing: Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        color: Colors.green,
                        shape: BoxShape.circle,
                      ),
                    ),
                    onTap:
                        participant['user_id'].toString() ==
                            _authController.currentUser.value?.id.toString()
                        ? null
                        : () => _showParticipantActions(participant),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final partyColors = _partyBackgroundColors;
    final isCompactLayout = MediaQuery.of(context).size.height < 800;
    final seatAvatarSize = isCompactLayout ? 44.0 : 50.0;
    final isPartyVideoPlaying = _partyMusicProvider != null
        ? _partyVideoController.isPlaying
        : _musicPlayer.playing;
    final musicStatusLabel = _partyMusicStatus == 'playing'
        ? (isPartyVideoPlaying ? 'Now playing' : 'Tap to hear Party music')
        : 'Music paused';

    return Scaffold(
      backgroundColor: partyColors.first,
      appBar: AppBar(
        backgroundColor: partyColors.first.withValues(alpha: 0.95),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: Colors.white70),
          onPressed: _leaveParty,
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.party['title'],
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              'Host: ${widget.party['host_name']} • Theme: ${widget.party['theme']}',
              style: const TextStyle(color: Colors.white54, fontSize: 11),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.person_add_alt_1, color: Colors.white70),
            tooltip: 'Invite to party',
            onPressed: _inviteParticipants,
          ),
          if (isHost)
            IconButton(
              icon: const Icon(Icons.edit_outlined, color: Colors.white70),
              tooltip: 'Edit Party',
              onPressed: _editParty,
            ),
          if (isHost)
            IconButton(
              icon: const Icon(Icons.delete_forever, color: Colors.redAccent),
              tooltip: 'Delete Party',
              onPressed: _deleteParty,
            ),
          // Real-time Eye Viewer Count Badge
          Center(
            child: InkWell(
              onTap: _showOnlineParticipants,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.remove_red_eye_rounded,
                      color: Colors.amber,
                      size: 14,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '$_viewerCount',
                      style: const TextStyle(
                        color: Colors.amber,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Center(
            child: Container(
              margin: const EdgeInsets.only(right: 16),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.pink.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: const [
                  Icon(Icons.fiber_manual_record, color: Colors.red, size: 12),
                  SizedBox(width: 4),
                  Text(
                    'LIVE',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: partyColors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Column(
          children: [
            if (_isJoining)
              const LinearProgressIndicator(
                minHeight: 2,
                color: Colors.pinkAccent,
                backgroundColor: Colors.transparent,
              ),
            if (_roomStatus != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  vertical: 8,
                  horizontal: 16,
                ),
                color: Colors.deepOrange.shade900,
                child: Text(
                  _roomStatus!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
            if (_activeAdminMonitors.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  vertical: 8,
                  horizontal: 16,
                ),
                color: Colors.amber.shade900,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.hearing, color: Colors.white, size: 18),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Quản trị viên ${_activeAdminMonitors.join(', ')} đang nghe trực tiếp âm thanh phòng. Không ghi âm.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (!_roomConnected && !_isJoining && _roomStatus == null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                color: Colors.deepOrange.shade900,
                child: const Text(
                  'Connecting to party media…',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),

            // 10-SEAT GRID LAYOUT (2 rows of 5 seats)
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: 16,
                vertical: isCompactLayout ? 8 : 16,
              ),
              color: partyColors.first.withValues(alpha: 0.72),
              child: GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: 10,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 5,
                  mainAxisSpacing: 14,
                  crossAxisSpacing: 10,
                  childAspectRatio: isCompactLayout ? 0.85 : 0.75,
                ),
                itemBuilder: (context, index) {
                  final seat = _seats[index];
                  final isOccupied = seat != null;
                  final isReservedHostSeat = index == 0 && !isHost;
                  return InkWell(
                    onTap: () => _handleSeatTap(index),
                    borderRadius: BorderRadius.circular(16),
                    child: Column(
                      children: [
                        Stack(
                          alignment: Alignment.center,
                          clipBehavior: Clip.none,
                          children: [
                            isOccupied
                                ? UserAvatarWithFrame(
                                    photoUrl: seat['photo'],
                                    frameCode: seat['frameCode']?.toString(),
                                    size: seatAvatarSize,
                                  )
                                : Container(
                                    width: seatAvatarSize,
                                    height: seatAvatarSize,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.white.withValues(
                                        alpha: 0.05,
                                      ),
                                      border: Border.all(
                                        color: Colors.white30,
                                        width: 1,
                                      ),
                                    ),
                                    child: Icon(
                                      isReservedHostSeat
                                          ? Icons.lock_outline
                                          : Icons.add,
                                      color: Colors.white54,
                                      size: 22,
                                    ),
                                  ),
                            if (isOccupied)
                              Positioned(
                                right: 0,
                                bottom: 0,
                                child: Container(
                                  padding: const EdgeInsets.all(2),
                                  decoration: const BoxDecoration(
                                    color: Colors.black87,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    seat['isMuted'] == true
                                        ? Icons.mic_off
                                        : Icons.mic,
                                    size: 10,
                                    color: seat['isMuted'] == true
                                        ? Colors.red
                                        : Colors.green,
                                  ),
                                ),
                              ),
                            if (seat?['isHandRaised'] == true)
                              const Positioned(
                                top: 0,
                                right: 0,
                                child: Icon(
                                  Icons.pan_tool,
                                  color: Colors.amber,
                                  size: 15,
                                ),
                              ),
                            if (isOccupied &&
                                _seatEffects.containsKey(seat['id'].toString()))
                              Positioned(
                                top: -10,
                                child: Text(
                                  _seatEffects[seat['id'].toString()]!,
                                  style: const TextStyle(fontSize: 28),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          isOccupied
                              ? seat['name']
                              : (isReservedHostSeat
                                    ? 'Host seat'
                                    : 'Seat ${index + 1}'),
                          style: TextStyle(
                            color: isOccupied ? Colors.white : Colors.white38,
                            fontSize: 10,
                            fontWeight: isOccupied
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),

            // Effect Pop banner if triggered
            if (_playingEffect != null)
              Container(
                margin: const EdgeInsets.symmetric(vertical: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.amber,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _playingEffect!,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: Colors.black,
                  ),
                ),
              ),

              if (_partyMusicProvider != null && _partyMusicVideoId != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: SizedBox(
                  width: double.infinity,
                  height: 220,
                  child: PartyVideoPlayer(
                    key: ValueKey(
                      '${_partyMusicProvider!.name}:$_partyMusicVideoId',
                    ),
                    provider: _partyMusicProvider!,
                    videoId: _partyMusicVideoId!,
                    status: _partyMusicStatus,
                    positionMs: _partyMusicPositionMs,
                    updatedAtMs: _partyMusicUpdatedAtMs,
                    serverNowMs:
                        DateTime.now().millisecondsSinceEpoch +
                        _serverClockOffsetMs,
                    showControls: true,
                    controller: _partyVideoController,
                    onEvent: _handlePartyVideoPlayerEvent,
                  ),
                ),
              ),

              if (_partyMusicTrackName != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    vertical: 9,
                    horizontal: 16,
                  ),
                  color: Colors.deepPurple.withValues(alpha: 0.75),
                  child: Row(
                    children: [
                      Icon(
                        _partyMusicStatus == 'playing'
                            ? Icons.music_note
                            : Icons.pause_circle_outline,
                        color: Colors.white,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${musicStatusLabel.tr}: $_partyMusicTrackName',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (!isHost &&
                          _partyMusicStatus == 'playing' &&
                          !isPartyVideoPlaying)
                        IconButton(
                          tooltip: 'Tap to hear Party music'.tr,
                          onPressed: _enablePartyMusicPlayback,
                          icon: const Icon(
                            Icons.play_arrow,
                            color: Colors.white,
                          ),
                        ),
                    ],
                  ),
                ),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
              color: partyColors.last.withValues(alpha: 0.68),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isHost)
                      _buildToolButton(
                        Icons.library_music,
                        _isUploadingPartyMusic
                            ? 'Uploading ${(_partyMusicUploadProgress * 100).round()}%'
                            : _isPickingMusic
                            ? 'Choosing…'.tr
                            : 'Play Music'.tr,
                        Colors.deepPurpleAccent,
                        _selectAndPlayPartyMusic,
                      ),
                    if (isHost && _isUploadingPartyMusic)
                      _buildToolButton(
                        Icons.cancel,
                        'Cancel upload'.tr,
                        Colors.redAccent,
                        _cancelPartyMusicUpload,
                      ),
                    if (isHost)
                      _buildToolButton(
                        Icons.link,
                        'Music link'.tr,
                        Colors.purpleAccent,
                        _addPartyVideoLink,
                      ),
                    if (isHost &&
                        _musicTrackName != null) ...[
                      _buildToolButton(
                        isPartyVideoPlaying
                            ? Icons.pause
                            : Icons.play_arrow,
                        isPartyVideoPlaying
                            ? 'Pause'.tr
                            : 'Resume'.tr,
                        Colors.deepPurpleAccent,
                        _togglePartyMusicPlayback,
                      ),
                      _buildToolButton(
                        Icons.stop,
                        'Stop Music'.tr,
                        Colors.redAccent,
                        _stopPartyMusic,
                      ),
                    ],
                    if (!isHost)
                      _buildToolButton(
                        Icons.card_giftcard,
                        'Gift Host',
                        Colors.pinkAccent,
                        () {
                          final hostId = widget.party['host_id']?.toString();
                          if (hostId == null || hostId.isEmpty) {
                            Get.snackbar(
                              'Unable to send gift',
                              'The party host is unavailable.',
                              snackPosition: SnackPosition.BOTTOM,
                            );
                            return;
                          }
                          _showPartyGiftPicker(
                            hostId,
                            widget.party['host_name']?.toString() ?? 'Host',
                          );
                        },
                      ),
                    _buildToolButton(
                      Icons.celebration,
                      'Applause',
                      Colors.amber,
                      () => _sendReaction('👏'),
                    ),
                    _buildToolButton(
                      Icons.sentiment_very_satisfied,
                      'Laugh',
                      Colors.orange,
                      () => _sendReaction('😂'),
                    ),
                    _buildToolButton(
                      Icons.local_fire_department,
                      'Cheer',
                      Colors.red,
                      () => _sendReaction('🎉'),
                    ),
                    _buildToolButton(
                      _isHandRaised ? Icons.pan_tool : Icons.pan_tool_outlined,
                      _isHandRaised ? 'Lower hand' : 'Raise hand',
                      Colors.amber,
                      _toggleRaisedHand,
                    ),
                  ],
                ),
              ),
            ),

            // Chat & Participant Messages
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: _messages.length,
                itemBuilder: (context, index) {
                  final msg = _messages[index];
                  final isSystem = msg['isSystem'] == true;
                  if (isSystem) {
                    return Container(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        msg['text'],
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                        ),
                      ),
                    );
                  }
                  if (msg['isGift'] == true) {
                    return Container(
                      margin: const EdgeInsets.symmetric(vertical: 6),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.pinkAccent.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.pinkAccent.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          TweenAnimationBuilder<double>(
                            key: ValueKey(msg['text']),
                            tween: Tween(begin: 0.6, end: 1),
                            duration: const Duration(milliseconds: 500),
                            curve: Curves.elasticOut,
                            builder: (context, scale, child) =>
                                Transform.scale(scale: scale, child: child),
                            child: Text(
                              msg['emoji']?.toString() ?? '🎁',
                              style: const TextStyle(fontSize: 32),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              msg['text']?.toString() ?? 'A gift was sent!',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                  return Container(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${msg['user']}: ',
                          style: const TextStyle(
                            color: Colors.pinkAccent,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            msg['text'],
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),

            // Bottom Input & Mic Controls
            Container(
              padding: const EdgeInsets.all(12),
              color: partyColors.first.withValues(alpha: 0.72),
              child: SafeArea(
                child: Row(
                  children: [
                    IconButton(
                      icon: Icon(
                        isUserSeated
                            ? (_isMuted ? Icons.mic_off : Icons.mic)
                            : Icons.mic_none,
                        color: isUserSeated
                            ? (_isMuted ? Colors.red : Colors.green)
                            : Colors.white38,
                      ),
                      onPressed: () {
                        unawaited(_toggleMicrophone());
                      },
                    ),
                    Expanded(
                      child: TextField(
                        controller: _msgController,
                        maxLength: 500,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          hintText: 'Say something in party...',
                          hintStyle: const TextStyle(color: Colors.white54),
                          counterText: '',
                          filled: true,
                          fillColor: Colors.white.withValues(alpha: 0.05),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                        ),
                        onSubmitted: (_) => _sendMessage(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(Icons.send, color: Colors.pink),
                      onPressed: _sendMessage,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildToolButton(
    IconData icon,
    String label,
    Color color,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 10),
          ),
        ],
      ),
    );
  }
}
