import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:lottie/lottie.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';
import '../models/masti_models.dart';
import '../services/realtime_service.dart';
import '../state/app_state.dart';
import '../widgets/board_games_sheet.dart';
import '../widgets/holo_toon_emoji.dart';
import '../widgets/masti_ai_sheet.dart';
import '../widgets/room_notice_sheet.dart';
import '../widgets/social_inbox_sheets.dart';

class RoomScreen extends StatefulWidget {
  final RoomSummary roomSummary;
  final String roomPin;
  final String? initialSheet;
  const RoomScreen({super.key, required this.roomSummary, this.roomPin = '', this.initialSheet});

  @override
  State<RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends State<RoomScreen> with TickerProviderStateMixin {
  late final AppState _app;
  late final RealtimeService _rt;
  final GlobalKey _roomCaptureKey = GlobalKey();
  bool _minimizedOnExit = false;
  final _chatCtrl = TextEditingController();
  final _chatFocus = FocusNode();
  final _chatScrollCtrl = ScrollController();
  final _movieUrlCtrl = TextEditingController();

  late final AnimationController _entryCarCtrl;
  late final AnimationController _micWaveCtrl;
  late final AnimationController _liveEmojiCtrl;
  late final AnimationController _audioDiscCtrl;
  late final AnimationController _edgeSpectrumCtrl;

  double _discTop = 230.0;
  bool _discExpanded = false;
  Timer? _discCollapseTimer;
  Timer? _roomSyncPulseTimer;
  Timer? _seatKeepaliveTimer;
  int? _wantedSeatIndex;
  bool _seatOpInFlight = false;
  List<Map<String, dynamic>> _audioPlaylist = [];
  int _audioTrackIndex = 0;

  String? _activeLiveEmojiId;
  String _activeLiveEmojiSender = '';

  VideoPlayerController? _videoCtrl;
  Timer? _previewTimer;
  Timer? _micLevelTimer;
  StreamSubscription<String>? _voiceTxSub;
  final Map<String, int> _remoteSpeakerActiveUntil = {};
  DateTime _lastRemoteSpeakerUiTick = DateTime.fromMillisecondsSinceEpoch(0);

  late String _roomTitle;
  String _roomDpUrl = '';
  String? _customBgImagePath;
  String _syncedRoomCustomBgUrl = '';
  String _syncedRoomThemeId = '';
  bool _superAdminSeatEnabled = true;
  bool _videoModeEnabled = false;
  VideoPlayerController? _entryVideoCtrl;
  String _customEntryVideoPath = '';
  bool _youtubeMode = false;
  String _youtubeWebUrl = 'https://m.youtube.com';
  bool _liveTvMode = false;
  String _liveTvChannelName = '';
  List<Map<String, dynamic>> _liveTvChannels = [];
  int _liveTvIndex = 0;
  final Set<String> _unlockedVipChannels = {};
  bool _audioPlayerMode = false;
  String _audioTrackTitle = '';
  String _audioTrackArtist = '';
  String _audioTrackArtUrl = '';
  bool _isMiniPlayer = false;
  bool _videoBuffering = false;
  String? _videoError;
  bool _roomLocked = false;
  String _roomPin = '';
  String _roomNotice = '';
  String _roomNoticeFont = 'classic';
  String _roomNoticeUpdatedBy = '';
  bool _noticeShownOnJoin = false;
  bool _boardArenaOpen = false;
  int _lastHandledGameInviteTs = 0;
  StreamSubscription<Map<String, dynamic>>? _gameInviteSub;
  StreamSubscription<Map<String, dynamic>>? _callStateSub;
  bool _autoMutedByCall = false;
  bool _pausedMediaByCall = false;
  DateTime? _lastCoupleEmojiAt;
  int? _lastCoupleEmojiSeatIdx;
  int _streamMaxHeight = 480; // Normal Mode = 480p; allowed range 144p..720p max
  Map<String, dynamic>? _activeLiveTvChannel;
  bool _isFullscreen = false;
  bool _isLandscape = false;
  bool _isScreenSharing = false;
  bool _remoteScreenActive = false;
  String _currentMediaUrl = 'https://media.w3.org/2010/05/bunny/movie.mp4';
  String _currentMovieTitle = '';
  String _currentMoviePoster = '';
  String _movieAudioLanguage = 'Auto';
  bool _showPlayerControls = true;
  String _screenFitMode = 'fit'; // half | fit | fill
  Timer? _controlsHideTimer;
  Timer? _progressSaveTimer;

  bool _micMuted = false;
  bool _speakerOn = true;
  bool _noiseCancellation = true;
  double _movieVolume = 0.85;
  double _voiceVolume = 1.0;
  final ValueNotifier<double> _micLevelNotifier = ValueNotifier<double>(0.0);
  bool _resumedFromMinimize = false;
  String _voiceChanger = 'normal';
  String _selectedQuality = '480p';
  bool _dataSaverEnabled = false;
  int _lastRoomSyncVersion = 0;
  int _voiceTxCount = 0;
  int _voiceRxCount = 0;
  String _voiceRoute = 'speaker';

  int _previewRemainingSec = 180;
  bool _previewUnlocked = false;
  bool _approvalRequested = false;
  int _chatTabIndex = 0; // 0 = Room Chat, 1 = Global Gaming Wins
  final List<Map<String, dynamic>> _gamingWins = [];
  bool _isBlockedByOwner = false;
  String _accessMode = 'preview_3m';
  int _activeSeatCount = 10; // Presets: 2, 5, 10, 15, 20
  int _liveViewerCount = 1;
  bool _useRoomDpAsWallpaper = false;
  String _stageStyle = 'throne'; // throne | couple | female | mehfil | party

  String? _mentionUserName;
  late final AnimationController _giftAnimCtrl;
  final List<Map<String, dynamic>> _entryQueue = [];
  Map<String, dynamic>? _activeEntryItem;
  String? _seatReactionEmoji;
  final Map<int, String> _seatEmojis = {};
  List<Map<String, dynamic>> _topContributors = [];
  String _tickerText = '';
  Map<String, dynamic>? _activeGiftOverlay;
  final List<Map<String, dynamic>> _floatingHearts = [];
  GiftItem? _comboGift;
  String? _comboRecipientId;
  int _comboQuantity = 1;
  int _comboCount = 0;
  Timer? _comboResetTimer;
  final Set<String> _superAdmins = {};
  final Set<String> _normalAdmins = {};
  final Set<String> _blockedUsers = {};

  List<SeatInfo> _seats = List.generate(22, (i) => SeatInfo(seatIndex: i));
  final List<Map<String, dynamic>> _chat = [];
  final Set<String> _seenClientMsgIds = {};
  List<Map<String, dynamic>> _visitors = [];
  List<String> _pendingApprovals = [];

  static const List<Map<String, String>> _helloYoSeatEmojis = [
    {'emoji': '🤣', 'label': 'Haha'},
    {'emoji': '😍', 'label': 'Love'},
    {'emoji': '🔥', 'label': 'Fire'},
    {'emoji': '👏', 'label': 'Clap'},
    {'emoji': '🥳', 'label': 'Party'},
    {'emoji': '😎', 'label': 'Swag'},
    {'emoji': '💋', 'label': 'Kiss'},
    {'emoji': '😜', 'label': 'Cheeky'},
    {'emoji': '😭', 'label': 'Cry'},
    {'emoji': '🥺', 'label': 'Shy'},
    {'emoji': '😱', 'label': 'OMG'},
    {'emoji': '🤑', 'label': 'Rich'},
    {'emoji': '👑', 'label': 'King'},
    {'emoji': '👸', 'label': 'Queen'},
    {'emoji': '💃', 'label': 'Dance'},
    {'emoji': '🎤', 'label': 'Singer'},
    {'emoji': '🌹', 'label': 'Rose'},
    {'emoji': '🏆', 'label': 'Winner'},
    {'emoji': '🫡', 'label': 'Salute'},
    {'emoji': '😉', 'label': 'Wink'},
    {'emoji': '😴', 'label': 'Sleepy'},
    {'emoji': '💔', 'label': 'Heartbreak'},
    {'emoji': '🏏', 'label': 'Sixer'},
    {'emoji': '🎉', 'label': 'Congrats'},
  ];

  static const List<String> _abrQualities = ['auto', '720p', '480p', '360p', '240p', '144p'];
  static const List<int> _seatPresets = [2, 5, 10, 15, 20];
  static const List<Map<String, String>> _live3dEmojis = [
    {'id': 'new_year_2027', 'icon': '🎆', 'label': 'Happy 2027', 'desc': '3D Fireworks'},
    {'id': 'left_right_kiss', 'icon': '💑', 'label': 'Couple Kiss', 'desc': 'Left ↔ Right'},
    {'id': 'left_kiss', 'icon': '💋', 'label': 'Left Kiss', 'desc': 'Slides Right'},
    {'id': 'right_kiss', 'icon': '😘', 'label': 'Right Kiss', 'desc': 'Slides Left'},
    {'id': 'flying_kiss', 'icon': '😘', 'label': 'Flying Kiss', 'desc': '3D Hearts'},
    {'id': 'good_morning', 'icon': '🌅', 'label': 'Good Morning', 'desc': '3D Sunrise'},
    {'id': 'good_night', 'icon': '🌙', 'label': 'Good Night', 'desc': '3D Moon'},
    {'id': 'hi', 'icon': '👋', 'label': 'Hi!', 'desc': '3D Wave'},
    {'id': 'hello', 'icon': '🤗', 'label': 'Hello!', 'desc': '3D Pop'},
    {'id': 'namaste', 'icon': '🙏', 'label': 'Namaste', 'desc': '3D Glow'},
    {'id': 'bye', 'icon': '💫', 'label': 'Bye-Bye', 'desc': '3D Glide'},
  ];
  static const List<Map<String, String>> _voicePresets = [
    {'id': 'normal', 'label': 'Original HD'},
    {'id': 'chipmunk', 'label': 'Chipmunk'},
    {'id': 'deep_bass', 'label': 'Deep Bass'},
    {'id': 'robot', 'label': 'Cyber Robot'},
    {'id': 'studio', 'label': 'Concert Hall'},
  ];

  @override
  void initState() {
    super.initState();
    _app = context.read<AppState>();
    final resumingMinimized = _app.activeMinimizedRoom?.id == widget.roomSummary.id && _app.activeRealtime != null;
    _resumedFromMinimize = resumingMinimized;
    _rt = _app.obtainRoomRealtime(widget.roomSummary);
    if (resumingMinimized) {
      _videoCtrl = _app.minimizedVideoCtrl;
      _videoModeEnabled = _app.minimizedVideoMode;
      _youtubeMode = _app.minimizedYoutubeMode;
      _audioPlayerMode = _app.minimizedAudioMode;
      _audioTrackTitle = _app.minimizedAudioTitle;
      _audioTrackArtist = _app.minimizedAudioArtist;
      _audioTrackArtUrl = _app.minimizedAudioArtUrl;
      _audioPlaylist = List<Map<String, dynamic>>.from(_app.minimizedAudioPlaylist);
      _audioTrackIndex = _app.minimizedAudioIndex;
      _isMiniPlayer = _app.minimizedIsMiniPlayer;
      _selectedQuality = _app.minimizedQuality;
      if (_app.minimizedMediaUrl.isNotEmpty) {
        _currentMediaUrl = _app.minimizedMediaUrl;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) => _app.clearMinimizedBanner());
    }
    _roomTitle = widget.roomSummary.title;
    _roomDpUrl = widget.roomSummary.coverUrl;
    _syncedRoomCustomBgUrl = widget.roomSummary.customBgUrl;
    _syncedRoomThemeId = widget.roomSummary.roomThemeId;
    _superAdminSeatEnabled = widget.roomSummary.superAdminSeatEnabled;
    _roomLocked = widget.roomSummary.isLocked;
    _roomNotice = widget.roomSummary.notice;
    _roomNoticeFont = widget.roomSummary.noticeFont;
    _roomNoticeUpdatedBy = widget.roomSummary.noticeUpdatedBy;
    _entryCarCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 3400));
    _micWaveCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 550))..repeat(reverse: true);
    _liveEmojiCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
    _giftAnimCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
    _audioDiscCtrl = AnimationController(vsync: this, duration: const Duration(seconds: 4));
    _edgeSpectrumCtrl = AnimationController(vsync: this, duration: const Duration(seconds: 3));
    _gameInviteSub = _rt.gameInviteStream.listen((data) async {
      if (!mounted) return;
      final fromUid = data['fromUserId']?.toString() ?? '';
      final myUid = _app.user?.id ?? '';
      final ts = (data['timestamp'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch;
      if (fromUid.isEmpty || fromUid == myUid || ts <= _lastHandledGameInviteTs) return;
      _lastHandledGameInviteTs = ts;
      if (_boardArenaOpen) return;
      final gameId = data['gameId']?.toString() == 'ludo' ? 'ludo' : 'carrom';
      final fromName = data['fromName']?.toString() ?? 'Player';
      _boardArenaOpen = true;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.deepPurple.shade800,
          duration: const Duration(seconds: 3),
          content: Text(
            '🎮 $fromName opened ${gameId == 'ludo' ? 'Royal Ludo' : 'Royal Carrom'} — Joining live!',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          ),
        ),
      );
      await openRealBoardGamesSheet(
        context,
        _app,
        initialGame: gameId,
        roomId: widget.roomSummary.id,
        rt: _rt,
      );
      _boardArenaOpen = false;
    });
    if (_audioPlayerMode && (_videoCtrl?.value.isPlaying == true)) {
      _audioDiscCtrl.repeat();
      _edgeSpectrumCtrl.repeat();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _initRoom();
      if (widget.initialSheet == 'movies') {
        _openOnlineMoviesSheet(_app);
      } else if (widget.initialSheet == 'livetv') {
        _openLiveTvModeSheet(_app);
      }
    });
  }

  bool _isOwner(AppState app) => app.user != null && app.user!.id == widget.roomSummary.ownerId;
  bool _isSuperAdmin(AppState app) => _isOwner(app) || (app.user != null && _superAdmins.contains(app.user!.id));
  bool _isModerator(AppState app) => _isSuperAdmin(app) || (app.user != null && _normalAdmins.contains(app.user!.id));
  bool _isMeSeated(String uid) => _seats.any((s) => s.userId == uid);

  Future<bool> _activateSeatMicHardware(AppState app, MastiUser user) async {
    try {
      var micStatus = await Permission.microphone.status;
      if (!micStatus.isGranted) {
        micStatus = await Permission.microphone.request();
      }
      if (!micStatus.isGranted && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 6),
            content: const Text('Microphone permission required for live voice chat!'),
            action: SnackBarAction(
              label: 'Allow in Settings',
              onPressed: () => openAppSettings(),
            ),
          ),
        );
        return false;
      }
      try {
        await Permission.bluetoothConnect.request();
      } catch (_) {}
    } catch (_) {}
    if (app.native.isAndroidNative) {
      try {
        await app.native.configureAudioSession(speakerOn: _speakerOn);
        final res = await app.native.startRelayCapture(roomTitle: _roomTitle, speakerOn: _speakerOn);
        final ok = res['ok'] == true;
        if (!ok && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not open phone microphone — check mic permission or close other voice apps.')),
          );
        }
        return ok;
      } catch (_) {
        return false;
      }
    }
    try {
      await app.native.configureAudioSession(speakerOn: _speakerOn);
      await app.native.setMicMuted(false);
      await app.native.startVoiceDsp(localMonitor: false);
    } catch (_) {}
    final ok = await _rt.resumeMicHardware(widget.roomSummary.id, speakerOn: _speakerOn);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open phone microphone — check mic permission or close other voice apps.')),
      );
    }
    return ok;
  }

  Future<void> _ensureSeatVoiceAliveIfUnmuted(AppState app) async {
    final activeUser = _app.user;
    if (activeUser == null || _micMuted || !_isMeSeated(activeUser.id)) return;
    if (app.native.isAndroidNative) {
      try {
        final st = await app.native.audioStatus();
        if (st['running'] != true || st['micMuted'] == true) {
          await _activateSeatMicHardware(app, activeUser);
        } else {
          await app.native.setMicMuted(false);
        }
      } catch (_) {}
    } else {
      try {
        _rt.setMicMuted(false);
      } catch (_) {}
    }
  }

  Future<void> _releaseMicCompletely(AppState app) async {
    if (app.native.isAndroidNative) {
      try {
        await app.native.stopRelayCapture();
      } catch (_) {}
      return;
    }
    await _rt.releaseMicHardware();
    try {
      await app.native.stopVoiceDsp();
    } catch (_) {}
  }

  Future<void> _syncRoomPresenceAndJoin(AppState app, MastiUser fallbackUser) async {
    final user = app.user ?? fallbackUser;
    final prevSeatedIdx = _wantedSeatIndex ?? _seats.indexWhere((s) => s.userId == user.id);
    final prevUnmuted = prevSeatedIdx >= 0 && !_micMuted;
    final sendAvatar = !user.avatarUrl.startsWith('data:') || user.avatarUrl.length <= 16384;
    await _rt.emitWithAck('user:online', {
      'userId': user.id,
      'mastiId': user.mastiId,
      'displayName': user.displayName,
      if (sendAvatar) 'avatarUrl': user.avatarUrl,
      'userProfile': {
        'id': user.id,
        'mastiId': user.mastiId,
        'displayName': user.displayName,
        'provider': user.provider,
        'email': user.email,
        'phone': user.phone,
        if (sendAvatar) 'avatarUrl': user.avatarUrl,
        'activeFrameId': user.activeFrameId,
        'activeThemeId': user.activeThemeId,
        'deviceId': app.deviceId,
        if ((app.deviceProfile['brand'] ?? app.deviceProfile['model']) != null)
          'deviceModel': ('${app.deviceProfile['brand'] ?? ''} ${app.deviceProfile['model'] ?? ''}').trim(),
        if (app.deviceProfile['release'] != null) 'androidRelease': app.deviceProfile['release'].toString(),
        if (app.deviceProfile['abi'] != null) 'deviceAbi': app.deviceProfile['abi'].toString(),
      },
    });
    final joinAck = await _rt.emitWithAck('room:join', {
      'roomId': widget.roomSummary.id,
      'userId': user.id,
      'roomPin': widget.roomPin,
    });
    if (joinAck != null && joinAck['ok'] == false && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(joinAck['error']?.toString() ?? 'Could not join room')),
      );
      if (mounted) Navigator.of(context).pop();
      return;
    }
    await _rt.measureClockOffset();

    if (joinAck != null && joinAck['ok'] == true && joinAck['room'] is Map) {
      final roomMap = Map<String, dynamic>.from(joinAck['room'] as Map);
      if (mounted) {
        setState(() {
          _roomTitle = roomMap['title']?.toString() ?? _roomTitle;
          if (roomMap['coverUrl'] != null && roomMap['coverUrl'].toString().isNotEmpty) {
            _roomDpUrl = roomMap['coverUrl'].toString();
          }
          if (roomMap['customBgUrl'] != null) {
            _syncedRoomCustomBgUrl = roomMap['customBgUrl'].toString();
            if (_syncedRoomCustomBgUrl.isNotEmpty) _customBgImagePath = null;
          }
          if (roomMap['roomThemeId'] != null) {
            _syncedRoomThemeId = roomMap['roomThemeId'].toString();
          }
          if (roomMap['superAdminSeatEnabled'] is bool) {
            _superAdminSeatEnabled = roomMap['superAdminSeatEnabled'] == true;
          }
          if (roomMap['notice'] != null) {
            _roomNotice = roomMap['notice'].toString();
          }
          if (roomMap['noticeFont'] != null && roomMap['noticeFont'].toString().isNotEmpty) {
            _roomNoticeFont = roomMap['noticeFont'].toString();
          }
          if (roomMap['noticeUpdatedBy'] != null) {
            _roomNoticeUpdatedBy = roomMap['noticeUpdatedBy'].toString();
          }
          if (!_noticeShownOnJoin && _roomNotice.trim().isNotEmpty) {
            _noticeShownOnJoin = true;
            _chat.removeWhere((m) => m['type'] == 'room_notice');
            _chat.add({
              'id': 'room_notice_entry',
              'type': 'room_notice',
              'displayName': 'Room Notice',
              'text': _roomNotice.trim(),
              'font': _roomNoticeFont,
              'updatedBy': _roomNoticeUpdatedBy,
              'timestamp': DateTime.now().millisecondsSinceEpoch,
            });
          }
          _activeSeatCount = (roomMap['activeSeatCount'] as num?)?.toInt() ?? _activeSeatCount;
          _liveViewerCount = (roomMap['viewerCount'] as num?)?.toInt() ?? _liveViewerCount;
          _stageStyle = roomMap['stageStyle']?.toString() ?? _stageStyle;
          if (roomMap['superAdmins'] is List) {
            _superAdmins
              ..clear()
              ..addAll((roomMap['superAdmins'] as List).map((e) => e.toString()));
          }
          if (roomMap['admins'] is List) {
            _normalAdmins
              ..clear()
              ..addAll((roomMap['admins'] as List).map((e) => e.toString()));
          }
          if (_isModerator(app)) _previewUnlocked = true;
          if (roomMap['visitorHistory'] is List) {
            _visitors = (roomMap['visitorHistory'] as List)
                .map((e) => Map<String, dynamic>.from(e as Map))
                .toList();
          }
          if (roomMap['topContributors'] is List) {
            _topContributors = (roomMap['topContributors'] as List)
                .map((e) => Map<String, dynamic>.from(e as Map))
                .toList();
          }
          if (roomMap['seats'] is List) {
            final parsed = (roomMap['seats'] as List)
                .map((e) => SeatInfo.fromJson(Map<String, dynamic>.from(e as Map)))
                .toList();
            while (parsed.length < 22) {
              parsed.add(SeatInfo(seatIndex: parsed.length));
            }
            _seats = parsed;
          }
        });
        final seatedIds = _seats.where((s) => s.userId != null).map((s) => s.userId!).toList();
        if (!_isMeSeated(user.id) && prevSeatedIdx >= 0) {
          // Auto-reclaim previous seat seamlessly after reconnect/app-switch/DP pick
          final sendAvatarReclaim = !user.avatarUrl.startsWith('data:') || user.avatarUrl.length <= 16384;
          final reclaimAck = await _rt.emitWithAck('seat:take', {
            'roomId': widget.roomSummary.id,
            'userId': user.id,
            'seatIndex': prevSeatedIdx,
            'mastiId': user.mastiId,
            'displayName': user.displayName,
            if (sendAvatarReclaim) 'avatarUrl': user.avatarUrl,
            'deviceId': app.deviceId,
          });
          if (reclaimAck != null && reclaimAck['ok'] == true && reclaimAck['seats'] is List && mounted) {
            _wantedSeatIndex = prevSeatedIdx;
            setState(() {
              final parsed = (reclaimAck['seats'] as List)
                  .map((e) => SeatInfo.fromJson(Map<String, dynamic>.from(e as Map)))
                  .toList();
              while (parsed.length < 22) {
                parsed.add(SeatInfo(seatIndex: parsed.length));
              }
              _seats = parsed;
            });
          }
        }
        if (_isMeSeated(user.id)) {
          final mySeat = _seats.firstWhere((s) => s.userId == user.id);
          _wantedSeatIndex = mySeat.seatIndex;
          final serverMuted = mySeat.preMuted || (prevSeatedIdx >= 0 ? !prevUnmuted : mySeat.isMuted);
          if (mounted) setState(() => _micMuted = serverMuted);
          if (!serverMuted) {
            final activated = await _activateSeatMicHardware(app, user);
            if (!activated && mounted) setState(() => _micMuted = true);
            await _rt.emitWithAck('seat:audio_state', {
              'roomId': widget.roomSummary.id,
              'userId': user.id,
              'isMuted': !activated,
            });
          } else {
            await _releaseMicCompletely(app);
          }
        } else {
          if (mounted) setState(() => _micMuted = true);
          await _releaseMicCompletely(app);
        }
        if (!app.native.isAndroidNative || _isScreenSharing) {
          await _rt.syncSeatVoicePeers(user.id, widget.roomSummary.id, seatedIds);
        }
      }
      if (roomMap['media'] is Map && !_resumedFromMinimize) {
        await _applySyncedMedia(Map<String, dynamic>.from(roomMap['media'] as Map));
      }
      if (_isOwner(app)) {
        await _syncOrPersistOwnerRoles(app);
      }
    }
  }

  Future<void> _persistOwnerRoles(AppState app) async {
    if (!_isOwner(app)) return;
    try {
      await app.native.savePref(
        'room_roles_${widget.roomSummary.id}',
        jsonEncode({
          'superAdmins': _superAdmins.toList(),
          'admins': _normalAdmins.toList(),
        }),
      );
    } catch (_) {}
  }

  Future<void> _syncOrPersistOwnerRoles(AppState app) async {
    if (!_isOwner(app)) return;
    final key = 'room_roles_${widget.roomSummary.id}';
    if (_superAdmins.isNotEmpty || _normalAdmins.isNotEmpty) {
      await _persistOwnerRoles(app);
      return;
    }
    try {
      final raw = await app.native.loadPref(key);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final savedSupers = (decoded['superAdmins'] as List? ?? const []).map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
      final savedAdmins = (decoded['admins'] as List? ?? const []).map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
      if (savedSupers.isEmpty && savedAdmins.isEmpty) return;
      final res = await app.api.postJson(
        '/rooms/${Uri.encodeComponent(widget.roomSummary.id)}/sync-roles',
        {
          'ownerId': app.user!.id,
          'superAdmins': savedSupers,
          'admins': savedAdmins,
        },
      );
      if (res['ok'] == true && mounted) {
        setState(() {
          if (res['superAdmins'] is List) {
            _superAdmins
              ..clear()
              ..addAll((res['superAdmins'] as List).map((e) => e.toString()));
          }
          if (res['admins'] is List) {
            _normalAdmins
              ..clear()
              ..addAll((res['admins'] as List).map((e) => e.toString()));
          }
        });
      }
    } catch (_) {}
  }

  Future<bool> _assignRoomRole(AppState app, String targetId, String role) async {
    if (app.user == null || targetId.isEmpty) return false;
    Map<String, dynamic>? ack = await _rt.emitWithAck('room:assign_role', {
      'roomId': widget.roomSummary.id,
      'ownerId': app.user!.id,
      'targetUserId': targetId,
      'role': role,
    });
    if (ack == null) {
      try {
        ack = await app.api.postJson(
          '/rooms/${Uri.encodeComponent(widget.roomSummary.id)}/assign-role',
          {
            'ownerId': app.user!.id,
            'targetUserId': targetId,
            'role': role,
          },
        );
      } catch (e) {
        ack = {'ok': false, 'error': e.toString().replaceFirst('Exception: ', '')};
      }
    }
    if (ack['ok'] == true) {
      if (mounted) {
        setState(() {
          if (ack!['superAdmins'] is List) {
            _superAdmins
              ..clear()
              ..addAll((ack['superAdmins'] as List).map((e) => e.toString()));
          }
          if (ack['admins'] is List) {
            _normalAdmins
              ..clear()
              ..addAll((ack['admins'] as List).map((e) => e.toString()));
          }
        });
      }
      await _persistOwnerRoles(app);
      return true;
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ack['error']?.toString() ?? 'Could not update role — try again')),
      );
    }
    return false;
  }

  Future<void> _initRoom() async {
    final app = context.read<AppState>();
    final user = app.user;
    if (user == null) return;
    _previewUnlocked = user.id == widget.roomSummary.ownerId;

    // Load cached Room DP, Data Saver preference & global gaming wins without pulling bulky base64 every poll
    try {
      final ce = await app.native.loadPref('custom_entry_video_path');
      if (ce != null && ce.isNotEmpty && File(ce).existsSync()) {
        _customEntryVideoPath = ce;
      }
      final ds = await app.native.loadPref('data_saver_enabled');
      if (ds == '0' && mounted) {
        setState(() {
          _dataSaverEnabled = false;
          _selectedQuality = 'auto';
        });
      }
      final savedDp = await app.native.loadPref('room_dp_${widget.roomSummary.id}');
      if (savedDp != null && savedDp.isNotEmpty && (_roomDpUrl.isEmpty || _roomDpUrl.contains('picsum.photos')) && mounted) {
        setState(() => _roomDpUrl = savedDp);
      }
      if (_syncedRoomCustomBgUrl.isEmpty && _syncedRoomThemeId.isEmpty) {
        final savedBg = await app.native.loadPref('room_bg_photo_${widget.roomSummary.id}');
        if (savedBg != null && savedBg.isNotEmpty && File(savedBg).existsSync() && mounted) {
          setState(() => _customBgImagePath = savedBg);
        }
      }
      final winsSnap = await app.api.getJson('/games/recent-wins', timeout: const Duration(seconds: 4));
      if (winsSnap['wins'] is List && mounted) {
        setState(() {
          _gamingWins
            ..clear()
            ..addAll((winsSnap['wins'] as List).map((e) => Map<String, dynamic>.from(e as Map)));
        });
      }
    } catch (_) {}

    if (!_resumedFromMinimize) {
      // Keep hardware mic COMPLETELY RELEASED while in audience so background phone calls work!
      await _releaseMicCompletely(app);
    } else {
      await _ensureSeatVoiceAliveIfUnmuted(app);
    }
    if (app.native.isAndroidNative) {
      await _voiceTxSub?.cancel();
      await _app.activeVoiceTxSub?.cancel();
      _voiceTxSub = app.native.voiceTxFrames.listen((b64Frame) {
        final activeUid = _app.user?.id ?? user.id;
        if (!_micMuted && activeUid.isNotEmpty) {
          _rt.emitVoiceRelayFrame(widget.roomSummary.id, activeUid, b64Frame);
        }
      });
      _app.activeVoiceTxSub = _voiceTxSub;
      await _callStateSub?.cancel();
      _callStateSub = app.native.callStateEvents.listen((ev) async {
        if (!mounted) return;
        final inCall = ev['inCall'] == true;
        if (inCall) {
          final uid = _app.user?.id ?? user.id;
          if (!_micMuted && _isMeSeated(uid)) {
            _autoMutedByCall = true;
            setState(() => _micMuted = true);
            await app.native.setMicMuted(true);
            unawaited(_rt.emitWithAck('seat:mute', {
              'roomId': widget.roomSummary.id,
              'userId': uid,
              'muted': true,
            }));
          }
          if (_videoCtrl != null && _videoCtrl!.value.isPlaying) {
            _pausedMediaByCall = true;
            await _videoCtrl?.pause();
          }
        } else {
          if (_autoMutedByCall) {
            _autoMutedByCall = false;
            final uid = _app.user?.id ?? user.id;
            if (_isMeSeated(uid)) {
              setState(() => _micMuted = false);
              await app.native.setMicMuted(false);
              unawaited(_rt.emitWithAck('seat:mute', {
                'roomId': widget.roomSummary.id,
                'userId': uid,
                'muted': false,
              }));
            }
          }
          if (_pausedMediaByCall && _videoCtrl != null && !_videoCtrl!.value.isPlaying && !_isPreviewLocked) {
            _pausedMediaByCall = false;
            await _videoCtrl?.play();
          }
        }
      });
      if (_resumedFromMinimize) {
        try {
          final st = await app.native.audioStatus();
          if (st['running'] == true && st['micMuted'] != true && mounted) {
            setState(() => _micMuted = false);
          }
        } catch (_) {}
      }
      unawaited(app.native.startRelayPlayback(speakerOn: _speakerOn));
    }

    // Trigger Cinematic Animated VIP Entry + Upper-Right Glowing Winged DP
    _enqueueEntryBanner(
      user.displayName,
      entryId: app.activeEntryId,
      level: user.rechargeLevel,
      gender: user.gender,
      avatarUrl: user.avatarUrl,
      localAvatarPath: user.localAvatarPath,
      entryVideoPath: _customEntryVideoPath,
    );

    // Lightweight 18-second socket heartbeat keeps Realme 1 / Android 6 NAT alive even when mic is muted
    _seatKeepaliveTimer?.cancel();
    _seatKeepaliveTimer = Timer.periodic(const Duration(seconds: 18), (_) async {
      if (!mounted) return;
      if (_rt.isConnected) {
        await _rt.measureClockOffset();
        if (app.native.isAndroidNative) {
          unawaited(app.native.configureVoiceTuning({'rttMs': _rt.lastRttMs}));
        }
      } else {
        unawaited(_syncRoomPresenceAndJoin(app, _app.user ?? user));
      }
    });

    // Lightweight 22-second delta sync fallback (returns ~120 bytes unchanged response when Socket.IO is synced!)
    _roomSyncPulseTimer = Timer.periodic(const Duration(seconds: 22), (_) async {
      if (!mounted || _seatOpInFlight) return;
      try {
        final snap = await app.api.getJson(
          '/rooms/${Uri.encodeComponent(widget.roomSummary.id)}?userId=${Uri.encodeComponent(user.id)}&lite=1&sinceVersion=$_lastRoomSyncVersion&t=${DateTime.now().millisecondsSinceEpoch}',
          timeout: const Duration(seconds: 5),
        );
        final roomMap = snap['room'];
        if (roomMap is Map && mounted) {
          final rm = Map<String, dynamic>.from(roomMap);
          if (rm['syncVersion'] != null) {
            _lastRoomSyncVersion = (rm['syncVersion'] as num).toInt();
          }
          if (rm['unchanged'] == true) {
            if (rm['viewerCount'] != null) {
              final nextC = (rm['viewerCount'] as num).toInt();
              if (nextC != _liveViewerCount) setState(() => _liveViewerCount = nextC);
            }
            if (rm['media'] is Map) {
              final syncedMedia = Map<String, dynamic>.from(rm['media'] as Map);
              final incomingUrl = syncedMedia['mediaUrl']?.toString() ?? '';
              if (incomingUrl.isNotEmpty &&
                  !(_audioPlayerMode && (_videoCtrl?.value.isPlaying == true)) &&
                  (incomingUrl != _currentMediaUrl || (syncedMedia['isPlaying'] == true && !_videoModeEnabled && !_audioPlayerMode))) {
                await _applySyncedMedia(syncedMedia);
              }
            }
            return;
          }
          final nextTitle = rm['title']?.toString() ?? _roomTitle;
          final nextDp = (rm['coverUrl'] != null && rm['coverUrl'].toString().isNotEmpty)
              ? rm['coverUrl'].toString()
              : _roomDpUrl;
          final nextCustomBg = rm['customBgUrl'] != null ? rm['customBgUrl'].toString() : _syncedRoomCustomBgUrl;
          final nextThemeId = rm['roomThemeId'] != null ? rm['roomThemeId'].toString() : _syncedRoomThemeId;
          final nextSuperSeat =
              rm['superAdminSeatEnabled'] is bool ? rm['superAdminSeatEnabled'] == true : _superAdminSeatEnabled;
          final nextCount =
              rm['viewerCount'] != null ? (rm['viewerCount'] as num).toInt() : _liveViewerCount;
          final nextSupers = rm['superAdmins'] is List
              ? (rm['superAdmins'] as List).map((e) => e.toString()).toList()
              : _superAdmins.toList();
          final nextAdmins = rm['admins'] is List
              ? (rm['admins'] as List).map((e) => e.toString()).toList()
              : _normalAdmins.toList();
          final nextSeats = rm['seats'] is List
              ? (rm['seats'] as List).map((e) => SeatInfo.fromJson(Map<String, dynamic>.from(e as Map))).toList()
              : _seats;
          while (nextSeats.length < 22) {
            nextSeats.add(SeatInfo(seatIndex: nextSeats.length));
          }
          final seatsSig = nextSeats.map((s) => '${s.userId ?? ""}:${s.displayName ?? ""}:${s.avatarUrl ?? ""}:${s.isMuted}:${s.isSpeaking}').join('|');
          final curSeatsSig = _seats.map((s) => '${s.userId ?? ""}:${s.displayName ?? ""}:${s.avatarUrl ?? ""}:${s.isMuted}:${s.isSpeaking}').join('|');
          final changed = nextTitle != _roomTitle ||
              nextDp != _roomDpUrl ||
              nextCustomBg != _syncedRoomCustomBgUrl ||
              nextThemeId != _syncedRoomThemeId ||
              nextSuperSeat != _superAdminSeatEnabled ||
              nextCount != _liveViewerCount ||
              nextSupers.join(',') != _superAdmins.join(',') ||
              nextAdmins.join(',') != _normalAdmins.join(',') ||
              seatsSig != curSeatsSig;

          if (changed) {
            setState(() {
              _roomTitle = nextTitle;
              _roomDpUrl = nextDp;
              _syncedRoomCustomBgUrl = nextCustomBg;
              if (_syncedRoomCustomBgUrl.isNotEmpty ||
                  (_syncedRoomCustomBgUrl.isEmpty && _syncedRoomThemeId != nextThemeId && nextThemeId.isNotEmpty && nextThemeId != 'custom_gif')) {
                _customBgImagePath = null;
              }
              _syncedRoomThemeId = nextThemeId;
              _superAdminSeatEnabled = nextSuperSeat;
              _liveViewerCount = nextCount;
              _superAdmins
                ..clear()
                ..addAll(nextSupers);
              _normalAdmins
                ..clear()
                ..addAll(nextAdmins);
              _seats = nextSeats;
            });
            if (seatsSig != curSeatsSig && !_seatOpInFlight) {
              final seatedIds = _seats.where((s) => s.userId != null).map((s) => s.userId!).toList();
              final activeUidNow = _app.user?.id ?? user.id;
              final sameDev = app.deviceId.isNotEmpty && _seats.any((s) => s.deviceId == app.deviceId && s.userId != null);
              if (!_isMeSeated(activeUidNow) && !sameDev) {
                if (_wantedSeatIndex != null && _rt.isConnected) {
                  unawaited(_syncRoomPresenceAndJoin(app, _app.user ?? user));
                } else if (_wantedSeatIndex == null) {
                  await _releaseMicCompletely(app);
                }
              }
              if (!app.native.isAndroidNative || _isScreenSharing) {
                await _rt.syncSeatVoicePeers(user.id, widget.roomSummary.id, seatedIds);
              }
            }
          }
          if (rm['media'] is Map) {
            final syncedMedia = Map<String, dynamic>.from(rm['media'] as Map);
            final incomingUrl = syncedMedia['mediaUrl']?.toString() ?? '';
            if (incomingUrl.isNotEmpty &&
                !(_audioPlayerMode && (_videoCtrl?.value.isPlaying == true)) &&
                (incomingUrl != _currentMediaUrl || (syncedMedia['isPlaying'] == true && !_videoModeEnabled && !_audioPlayerMode))) {
              await _applySyncedMedia(syncedMedia);
            }
          }
        }
      } catch (_) {}
    });

    _micLevelTimer = Timer.periodic(const Duration(milliseconds: 260), (_) async {
      if (!mounted) return;
      final activeUid = _app.user?.id ?? user.id;
      final seated = _isMeSeated(activeUid);
      if (app.native.isAndroidNative) {
        try {
          final st = await app.native.audioStatus();
          final lvl = (!_micMuted && seated) ? ((st['micLevel'] as num?)?.toDouble() ?? 0.0) : 0.0;
          final tx = (st['txFrames'] as num?)?.toInt() ?? _voiceTxCount;
          final rx = (st['rxFrames'] as num?)?.toInt() ?? _voiceRxCount;
          final route = st['audioRoute']?.toString() ?? _voiceRoute;
          _micLevelNotifier.value = lvl;
          if (mounted && (tx != _voiceTxCount || rx != _voiceRxCount || route != _voiceRoute)) {
            setState(() {
              _voiceTxCount = tx;
              _voiceRxCount = rx;
              _voiceRoute = route;
            });
          }
          return;
        } catch (_) {}
      }
      if (_micMuted || !seated) {
        if (_micLevelNotifier.value != 0.0) _micLevelNotifier.value = 0.0;
        return;
      }
      _micLevelNotifier.value = 0.35 + ((DateTime.now().millisecond % 5) * 0.12);
    });

    try {
      await _rt.connect(
      app.api.socketOrigin,
      onMediaSync: (media, action, actor) => _applySyncedMedia(media),
      onSeatsUpdated: (seatsJson) {
        if (!mounted || _seatOpInFlight) return;
        final activeUid = _app.user?.id ?? user.id;
        setState(() {
          final parsed = seatsJson.map((e) => SeatInfo.fromJson(Map<String, dynamic>.from(e as Map))).toList();
          while (parsed.length < 22) {
            parsed.add(SeatInfo(seatIndex: parsed.length));
          }
          _seats = parsed;
          final highestOccupied = parsed
              .where((s) => s.userId != null && s.seatIndex >= 2)
              .fold<int>(0, (mx, s) => s.seatIndex > mx ? s.seatIndex : mx);
          if (highestOccupied >= _activeSeatCount + 2) {
            _activeSeatCount = highestOccupied <= 10 ? 10 : (highestOccupied <= 15 ? 15 : 20);
          }
        });
        final seatedIds = _seats.where((s) => s.userId != null).map((s) => s.userId!).toList();
        final sameDeviceSeated = app.deviceId.isNotEmpty && _seats.any((s) => s.deviceId == app.deviceId && s.userId != null);
        if (!_isMeSeated(activeUid) && !sameDeviceSeated) {
          if (_wantedSeatIndex != null) {
            unawaited(_syncRoomPresenceAndJoin(app, _app.user ?? user));
          } else {
            _releaseMicCompletely(app);
          }
        }
        if (!app.native.isAndroidNative || _isScreenSharing) {
          _rt.syncSeatVoicePeers(activeUid, widget.roomSummary.id, seatedIds);
        }
      },
      onSeatAudioUpdated: (seatData) {
        if (!mounted) return;
        final idx = (seatData['seatIndex'] as num?)?.toInt();
        if (idx == null || idx < 0 || idx >= _seats.length) return;
        setState(() {
          final cur = _seats[idx];
          _seats[idx] = SeatInfo(
            seatIndex: cur.seatIndex,
            userId: cur.userId,
            mastiId: cur.mastiId,
            displayName: cur.displayName,
            avatarUrl: cur.avatarUrl,
            activeFrameId: cur.activeFrameId,
            frameLevel: cur.frameLevel,
            isMuted: seatData['isMuted'] is bool ? seatData['isMuted'] == true : cur.isMuted,
            preMuted: cur.preMuted,
            isSpeakerOn: seatData['isSpeakerOn'] is bool ? seatData['isSpeakerOn'] == true : cur.isSpeakerOn,
            voiceChanger: seatData['voiceChanger']?.toString() ?? cur.voiceChanger,
            noiseCancellation:
                seatData['noiseCancellation'] is bool ? seatData['noiseCancellation'] == true : cur.noiseCancellation,
            isSpeaking: seatData['isSpeaking'] is bool ? seatData['isSpeaking'] == true : cur.isSpeaking,
          );
        });
      },
      onChatMessage: (msg) {
        if (!mounted) return;
        final cid = msg['clientMsgId']?.toString();
        final mid = msg['id']?.toString();
        if (cid != null && _seenClientMsgIds.contains(cid)) return;
        if (mid != null && _chat.any((c) => c['id']?.toString() == mid)) return;
        final senderId = msg['userId']?.toString() ?? '';
        final rawText = msg['text']?.toString() ?? '';
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        final dupOptimistic = senderId == user.id &&
            _chat.any((c) =>
                (c['clientMsgId']?.toString().isNotEmpty == true) &&
                c['userId']?.toString() == senderId &&
                c['text']?.toString() == rawText &&
                (nowMs - ((c['timestamp'] as num?)?.toInt() ?? 0)).abs() < 6000);
        if (dupOptimistic) return;
        if (cid != null && cid.isNotEmpty) _seenClientMsgIds.add(cid);
        final match = RegExp(r'^\[EMOJI3D:([a-z0-9_]+)\]\s*').firstMatch(rawText);
        if (match != null) {
          _playLiveEmojiEffect(match.group(1)!, senderName: msg['displayName']?.toString() ?? 'Guest');
        }
        setState(() => _chat.add(msg));
        _scrollChatToBottom();
      },
      onGift: (tx) {
        if (!mounted) return;
        final luckyWin = (tx['luckyWinCoins'] as num?)?.toInt() ?? 0;
        final senderName = tx['senderName']?.toString() ?? 'Someone';
        final giftName = tx['giftName']?.toString() ?? 'Gift';
        final emoji = tx['giftEmoji']?.toString() ?? '🎁';
        final qty = (tx['quantity'] as num?)?.toInt() ?? 1;
        final effectType = tx['effectType']?.toString() ?? 'burst';
        if (tx['topContributors'] is List) {
          setState(() {
            _topContributors = (tx['topContributors'] as List)
                .map((e) => Map<String, dynamic>.from(e as Map))
                .toList();
          });
        }
        setState(() {
          _tickerText = luckyWin > 0
              ? '🎰 JACKPOT! $senderName won +$luckyWin coins on $giftName!'
              : '$emoji $senderName sent ${qty > 1 ? "${qty}x " : ""}$giftName to ${tx['recipientName'] ?? 'Host'}!';
        });
        if (effectType != 'burst' || luckyWin > 0 || qty >= 10) {
          _triggerLuxuryGiftOverlay(tx);
        } else {
          _spawnFloatingHearts(count: 4);
        }
      },
      onViewerJoined: (viewer) {
        if (!mounted) return;
        final vName = viewer['displayName']?.toString() ?? 'Guest';
        final eId = viewer['activeEntryId']?.toString() ?? 'entry_royal_car';
        final lvl = (viewer['rechargeLevel'] as num?)?.toInt() ?? 1;
        setState(() {
          _liveViewerCount = (viewer['viewerCount'] as num?)?.toInt() ?? (_liveViewerCount + 1);
          if (viewer['visitorHistory'] is List) {
            _visitors = (viewer['visitorHistory'] as List)
                .map((e) => Map<String, dynamic>.from(e as Map))
                .toList();
          } else {
            final vid = viewer['userId']?.toString() ?? '';
            if (vid.isNotEmpty && !_visitors.any((v) => v['userId'] == vid)) {
              _visitors.insert(0, viewer);
            }
          }
        });
        _enqueueEntryBanner(
          vName,
          entryId: eId,
          level: lvl,
          gender: viewer['gender']?.toString() ?? 'Male',
          avatarUrl: viewer['avatarUrl']?.toString() ?? '',
        );
      },
      onViewerLeft: (left) {
        if (!mounted) return;
        final uid = left['userId']?.toString();
        setState(() {
          if (uid != null) _visitors.removeWhere((v) => v['userId'] == uid);
          _liveViewerCount = (_liveViewerCount - 1).clamp(1, 9999);
        });
      },
      onVisitorsUpdated: (data) {
        if (!mounted) return;
        setState(() {
          _liveViewerCount = (data['viewerCount'] as num?)?.toInt() ?? _liveViewerCount;
          if (data['visitorHistory'] is List) {
            _visitors = (data['visitorHistory'] as List)
                .map((e) => Map<String, dynamic>.from(e as Map))
                .toList();
          }
          if (data['seats'] is List && !_seatOpInFlight) {
            final parsed = (data['seats'] as List)
                .map((e) => SeatInfo.fromJson(Map<String, dynamic>.from(e as Map)))
                .toList();
            while (parsed.length < 22) {
              parsed.add(SeatInfo(seatIndex: parsed.length));
            }
            _seats = parsed;
          }
        });
        final seatedIds = _seats.where((s) => s.userId != null).map((s) => s.userId!).toList();
        if (!app.native.isAndroidNative || _isScreenSharing) {
          _rt.syncSeatVoicePeers(user.id, widget.roomSummary.id, seatedIds);
        }
      },
      onRolesUpdated: (roles) {
        if (!mounted) return;
        setState(() {
          if (roles['superAdmins'] is List) {
            _superAdmins
              ..clear()
              ..addAll((roles['superAdmins'] as List).map((e) => e.toString()));
          }
          if (roles['admins'] is List) {
            _normalAdmins
              ..clear()
              ..addAll((roles['admins'] as List).map((e) => e.toString()));
          }
          if (_isModerator(app)) _previewUnlocked = true;
        });
        unawaited(_persistOwnerRoles(app));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isSuperAdmin(app)
                  ? '⭐ You are Super Admin! You can now play/pause movies & edit room.'
                  : (_isModerator(app) ? '🛡️ You are now Room Admin!' : 'Room permissions updated'),
            ),
          ),
        );
      },
      onRoomSettingsUpdated: (settings) {
        if (!mounted) return;
        final remoteActor = settings['updatedById']?.toString() != _app.user?.id;
        setState(() {
          if (settings['title'] != null) _roomTitle = settings['title'].toString();
          if (settings['coverUrl'] != null) _roomDpUrl = settings['coverUrl'].toString();
          if (settings['customBgUrl'] != null) {
            _syncedRoomCustomBgUrl = settings['customBgUrl'].toString();
            if (_syncedRoomCustomBgUrl.isNotEmpty || remoteActor) {
              _customBgImagePath = null;
            }
          }
          if (settings['roomThemeId'] != null) {
            _syncedRoomThemeId = settings['roomThemeId'].toString();
            if (remoteActor && _syncedRoomCustomBgUrl.isEmpty) {
              _customBgImagePath = null;
            }
          }
          if (settings['superAdminSeatEnabled'] is bool) {
            _superAdminSeatEnabled = settings['superAdminSeatEnabled'] == true;
          }
          if (settings['activeSeatCount'] != null) {
            _activeSeatCount = (settings['activeSeatCount'] as num).toInt();
          }
          if (settings['stageStyle'] != null) _stageStyle = settings['stageStyle'].toString();
          if (settings['isLocked'] is bool) _roomLocked = settings['isLocked'] == true;
          final auditText = settings['auditText']?.toString() ?? '';
          if (auditText.isNotEmpty) {
            _tickerText = auditText;
          }
        });
        final auditText = settings['auditText']?.toString() ?? '';
        if (auditText.isNotEmpty && settings['updatedById']?.toString() != _app.user?.id) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(auditText)));
        }
        _app.updateLocalRoomSummaryCache(
          widget.roomSummary.id,
          title: _roomTitle,
          coverUrl: _roomDpUrl,
          roomThemeId: _syncedRoomThemeId,
          customBgUrl: _syncedRoomCustomBgUrl,
          superAdminSeatEnabled: _superAdminSeatEnabled,
        );
      },
      onSeatCountUpdated: (data) {
        if (!mounted) return;
        setState(() {
          if (data['activeSeatCount'] != null) {
            _activeSeatCount = (data['activeSeatCount'] as num).toInt();
          }
        });
      },
      onGamingWinTicker: (win) {
        if (!mounted) return;
        final name = win['playerName']?.toString() ?? 'Player';
        final game = win['gameName']?.toString() ?? 'Game';
        final coins = (win['winCoins'] as num?)?.toInt() ?? 0;
        setState(() {
          _gamingWins.insert(0, win);
          if (_gamingWins.length > 40) _gamingWins.removeLast();
          if (coins > 0) {
            _tickerText = '🎮 $name won +$coins coins in $game!';
          }
        });
      },
      onVoiceRelayFrame: (frame) {
        final keepAliveMinimized = _app.activeMinimizedRoom?.id == widget.roomSummary.id && _app.activeRealtime == _rt;
        if ((!mounted && !keepAliveMinimized) || !app.native.isAndroidNative) return;
        final fromId = frame['fromUserId']?.toString() ?? '';
        final data = frame['data']?.toString() ?? '';
        final activeUid = _app.user?.id ?? user.id;
        if (fromId.isEmpty || fromId == activeUid || data.isEmpty) return;
        app.native.pushRelayFrame(fromId, data);
        if (!mounted) return;
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        _remoteSpeakerActiveUntil[fromId] = nowMs + 700;
        final now = DateTime.now();
        if (now.difference(_lastRemoteSpeakerUiTick).inMilliseconds >= 260) {
          _lastRemoteSpeakerUiTick = now;
          if (mounted) setState(() {});
        }
      },
      onSeatDropped: (data) {
        _wantedSeatIndex = null;
        if (!mounted) return;
        setState(() => _micMuted = true);
        unawaited(_releaseMicCompletely(app));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('You were moved off mic seat by Room Moderator.')),
        );
      },
      onKicked: (data) {
        _wantedSeatIndex = null;
        if (!mounted) return;
        unawaited(_releaseMicCompletely(app));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('You have been kicked from this room.')),
        );
        unawaited(_exitRoom());
      },
      onNoticeUpdated: (data) {
        if (!mounted) return;
        final nextText = data['notice']?.toString() ?? '';
        final nextFont = data['noticeFont']?.toString() ?? 'classic';
        final nextBy = data['noticeUpdatedBy']?.toString() ?? '';
        setState(() {
          _roomNotice = nextText;
          _roomNoticeFont = nextFont;
          _roomNoticeUpdatedBy = nextBy;
          if (nextText.trim().isNotEmpty) {
            _chat.removeWhere((m) => m['type'] == 'room_notice');
            _chat.add({
              'id': 'room_notice_${DateTime.now().millisecondsSinceEpoch}',
              'type': 'room_notice',
              'displayName': 'Room Notice',
              'text': nextText.trim(),
              'font': nextFont,
              'updatedBy': nextBy,
              'timestamp': DateTime.now().millisecondsSinceEpoch,
            });
          }
        });
        _scrollChatToBottom();
      },
      onFriendOnlineNotice: (data) {
        if (!mounted || !_app.followerOnlineAlertsEnabled) return;
        final fname = data['displayName']?.toString() ?? 'Friend';
        final mid = data['mastiId']?.toString() ?? '';
        final ev = data['event']?.toString() ?? 'online';
        final msgText = ev == 'room_opened'
            ? '🟢 $fname${mid.isNotEmpty ? " ($mid)" : ""} opened room "${data['roomTitle'] ?? 'Live Room'}"!'
            : (ev == 'followed_you'
                ? '💛 $fname just followed you!'
                : '🟢 Followed User $fname${mid.isNotEmpty ? " ($mid)" : ""} is now Online!');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.teal.shade800,
            duration: const Duration(seconds: 4),
            content: Text(msgText, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
          ),
        );
      },
      onReconnect: () {
        if (mounted) _syncRoomPresenceAndJoin(app, _app.user ?? user);
      },
      onLikeHeartBurst: (data) {
        if (!mounted) return;
        final c = (data['count'] as num?)?.toInt() ?? 2;
        _spawnFloatingHearts(count: c);
      },
      onSeatEmojiBurst: (data) {
        if (!mounted) return;
        final uid = data['userId']?.toString() ?? '';
        final em = data['emoji']?.toString() ?? '🔥';
        final eId = data['emojiId']?.toString() ?? '';
        final lbl = data['label']?.toString() ?? '';
        final senderName = data['displayName']?.toString() ?? 'Guest';
        final sIdx = (data['seatIndex'] as num?)?.toInt() ?? -1;
        int resolved = sIdx >= 0 ? sIdx : _seats.indexWhere((s) => s.userId == uid);
        if (resolved >= 0) {
          _flashSeatEmoji(resolved, em);
          final secondIdx = _superAdminSeatEnabled ? 1 : 2;
          if (_activeSeatCount == 2 && (resolved == 0 || resolved == secondIdx)) {
            final now = DateTime.now();
            final otherReacted = _lastCoupleEmojiAt != null &&
                _lastCoupleEmojiSeatIdx != resolved &&
                now.difference(_lastCoupleEmojiAt!).inSeconds <= 8;
            _lastCoupleEmojiAt = now;
            _lastCoupleEmojiSeatIdx = resolved;
            if (otherReacted || eId == 'left_right_kiss') {
              _playLiveEmojiEffect('left_right_kiss', senderName: 'Couple 3D Kiss');
            }
          }
        } else if (uid != user.id) {
          // Audience user reaction -> broadcast clearly via floating hearts + stage ticker
          _spawnFloatingHearts(count: 3);
        }
        setState(() {
          _tickerText = lbl.isNotEmpty
              ? '$senderName: $lbl'
              : '$senderName reacted $em';
        });
        if (eId.isNotEmpty &&
            !eId.startsWith('holo_toon_') &&
            !eId.startsWith('SRV:') &&
            !eId.startsWith('srv_') &&
            uid != user.id) {
          _playLiveEmojiEffect(eId, senderName: senderName);
        }
      },
      onPreviewUnlocked: (reason) {
        if (!mounted) return;
        setState(() {
          _previewUnlocked = true;
          _approvalRequested = false;
        });
      },
      onApprovalRequested: (pending) {
        if (!mounted) return;
        setState(() => _pendingApprovals = pending);
      },
      onAccessUpdated: (accessData) {
        if (!mounted) return;
        setState(() {
          if (accessData['accessMode'] != null) {
            _accessMode = accessData['accessMode'].toString();
            if (_accessMode == 'open_all') {
              _previewUnlocked = true;
              _isBlockedByOwner = false;
            } else if (_accessMode == 'approved_only' && !_isOwner(app)) {
              _previewUnlocked = false;
              _videoCtrl?.pause();
            }
          }
          final decision = accessData['decision']?.toString();
          if (decision == 'block') {
            _isBlockedByOwner = true;
            _previewUnlocked = false;
            _videoCtrl?.pause();
          } else if (decision == 'continue') {
            _isBlockedByOwner = false;
            _previewUnlocked = true;
          } else if (decision == 'require_gift') {
            _isBlockedByOwner = false;
            _previewUnlocked = false;
            _previewRemainingSec = 0;
            _videoCtrl?.pause();
          }
        });
      },
      onRemoteScreenChanged: (active, label) {
        if (!mounted) return;
        setState(() => _remoteScreenActive = active);
      },
    );

      await _syncRoomPresenceAndJoin(app, user);
    } catch (e) {
      app.recordDiagnostic('Room realtime join error: $e');
    }

    if (_visitors.isEmpty && mounted) {
      setState(() {
        _visitors = [
          {
            'userId': user.id,
            'mastiId': user.mastiId,
            'displayName': user.displayName,
            'joinedAtMs': DateTime.now().millisecondsSinceEpoch,
          }
        ];
      });
    }

    _previewTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_previewUnlocked || !mounted) return;
      if (_previewRemainingSec > 0) {
        setState(() => _previewRemainingSec--);
        if (_previewRemainingSec == 0) {
          _videoCtrl?.pause();
        }
      }
    });
  }

  void _enqueueEntryBanner(
    String name, {
    String entryId = 'entry_bugatti_drift',
    int level = 1,
    String gender = 'Male',
    String avatarUrl = '',
    String? localAvatarPath,
    String entryVideoPath = '',
  }) {
    if (_app.reduceRoomAnimations) return;
    _entryQueue.add({
      'name': name,
      'entryId': entryId,
      'level': level,
      'gender': gender,
      'avatarUrl': avatarUrl,
      'localAvatarPath': localAvatarPath ?? '',
      'entryVideoPath': entryVideoPath,
    });
    if (_activeEntryItem == null) {
      _playNextEntryFromQueue();
    }
  }

  Future<void> _playNextEntryFromQueue() async {
    if (!mounted || _entryQueue.isEmpty) {
      await _entryVideoCtrl?.dispose();
      _entryVideoCtrl = null;
      if (mounted) setState(() => _activeEntryItem = null);
      return;
    }
    final next = _entryQueue.removeAt(0);
    await _entryVideoCtrl?.dispose();
    _entryVideoCtrl = null;
    final vidPath = next['entryVideoPath']?.toString() ?? '';
    if (vidPath.isNotEmpty && (vidPath.startsWith('content://') || File(vidPath).existsSync())) {
      try {
        final c = vidPath.startsWith('content://')
            ? VideoPlayerController.contentUri(Uri.parse(vidPath), videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true))
            : VideoPlayerController.file(File(vidPath), videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
        await c.initialize();
        await c.setVolume(0.0);
        await c.play();
        _entryVideoCtrl = c;
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() => _activeEntryItem = next);
    _entryCarCtrl.forward(from: 0);
    Future.delayed(const Duration(milliseconds: 3800), () async {
      if (!mounted) return;
      await _entryVideoCtrl?.dispose();
      _entryVideoCtrl = null;
      if (mounted) setState(() => _activeEntryItem = null);
      if (_entryQueue.isNotEmpty) {
        Future.delayed(const Duration(milliseconds: 220), _playNextEntryFromQueue);
      }
    });
  }

  void _triggerLuxuryGiftOverlay(Map<String, dynamic> tx) {
    if (!mounted) return;
    setState(() => _activeGiftOverlay = tx);
    _giftAnimCtrl.forward(from: 0.0).whenComplete(() {
      if (mounted) setState(() => _activeGiftOverlay = null);
    });
  }

  void _flashSeatEmoji(int seatIdx, String emoji) {
    if (!mounted) return;
    setState(() => _seatEmojis[seatIdx] = emoji);
    Future.delayed(const Duration(milliseconds: 3800), () {
      if (mounted && _seatEmojis[seatIdx] == emoji) {
        setState(() => _seatEmojis.remove(seatIdx));
      }
    });
  }

  void _spawnFloatingHearts({int count = 2}) {
    if (!mounted || _app.reduceRoomAnimations) return;
    const heartGlyphs = ['❤️', '💖', '💛', '💜', '🩵', '🧡'];
    for (var i = 0; i < count.clamp(1, 8); i++) {
      final id = 'h_${DateTime.now().microsecondsSinceEpoch}_$i';
      final item = {
        'id': id,
        'emoji': heartGlyphs[(DateTime.now().millisecond + i) % heartGlyphs.length],
        'offsetX': ((i % 4) * 14.0) - 20.0,
      };
      setState(() {
        _floatingHearts.add(item);
        if (_floatingHearts.length > 24) _floatingHearts.removeAt(0);
      });
      Future.delayed(const Duration(milliseconds: 1600), () {
        if (mounted) {
          setState(() => _floatingHearts.removeWhere((h) => h['id'] == id));
        }
      });
    }
  }

  void _scrollChatToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_chatScrollCtrl.hasClients) {
        _chatScrollCtrl.animateTo(
          _chatScrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
    });
  }

  bool _isDirectMediaUrl(String url) {
    final low = url.toLowerCase();
    return low.contains('.mp4') ||
        low.contains('.m3u8') ||
        low.contains('.webm') ||
        low.contains('.mkv') ||
        low.contains('archive.org/download/');
  }

  Future<void> _applySyncedMedia(Map<String, dynamic> media) async {
    final incomingUrl = media['mediaUrl']?.toString().trim() ?? '';
    final lowUrl = incomingUrl.toLowerCase();
    final isAudioMedia = media['mediaType']?.toString() == 'audio' ||
        lowUrl.endsWith('.mp3') ||
        lowUrl.endsWith('.m4a') ||
        lowUrl.endsWith('.aac') ||
        lowUrl.endsWith('.ogg') ||
        lowUrl.endsWith('.flac') ||
        lowUrl.contains('itunes.apple.com') ||
        lowUrl.contains('audius.co') ||
        lowUrl.contains('/stream') ||
        lowUrl.contains('downloaded_music') ||
        lowUrl.contains('archive.org/download/');
    if (_audioPlayerMode && (_videoCtrl?.value.isPlaying == true) && media['isPlaying'] != true) {
      return;
    }
    if (media['isPlaying'] != true && _audioPlayerMode && !isAudioMedia) {
      return;
    }
    if (isAudioMedia && incomingUrl.isNotEmpty) {
      if (media['isPlaying'] != true) {
        if (_audioPlayerMode) {
          await _videoCtrl?.pause();
          _audioDiscCtrl.stop();
          _edgeSpectrumCtrl.stop();
          if (mounted) {
            setState(() {
              _audioPlayerMode = false;
              _currentMediaUrl = '';
            });
          }
        }
        return;
      }
      if (incomingUrl != _currentMediaUrl || !_audioPlayerMode) {
        if (mounted) {
          setState(() {
            _audioPlayerMode = true;
            _videoModeEnabled = false;
            _youtubeMode = false;
            _liveTvMode = false;
            _audioTrackTitle = media['title']?.toString() ?? _audioTrackTitle;
          });
        }
        await _switchMovieSource(incomingUrl, audioOnly: true);
      }
      return;
    }
    if (incomingUrl.isEmpty) {
      if (_youtubeMode || _liveTvMode || _audioPlayerMode) return;
    } else if (_isDirectMediaUrl(incomingUrl)) {
      if (incomingUrl != _currentMediaUrl || _youtubeMode || _audioPlayerMode) {
        if (mounted) {
          setState(() {
            _liveTvMode = false;
            _isScreenSharing = false;
            _youtubeMode = false;
            _audioPlayerMode = false;
            _videoModeEnabled = true;
          });
        }
        await _switchMovieSource(incomingUrl);
      }
    } else {
      // Sync YouTube or Web stream URL live to all viewers in the room
      if (!_youtubeMode || _youtubeWebUrl != incomingUrl) {
        await _videoCtrl?.pause();
        if (mounted) {
          setState(() {
            _liveTvMode = false;
            _isScreenSharing = false;
            _audioPlayerMode = false;
            _youtubeWebUrl = incomingUrl;
            _youtubeMode = true;
            _videoModeEnabled = true;
            _showPlayerControls = true;
          });
        }
        _resetControlsAutoHide();
      }
      return;
    }
    if (_youtubeMode || _audioPlayerMode) return;
    final ctrl = _videoCtrl;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    final targetMs = _rt.computeTargetPositionMs(media);
    final currentMs = ctrl.value.position.inMilliseconds;
    if ((targetMs - currentMs).abs() > 650) {
      await ctrl.seekTo(Duration(milliseconds: targetMs));
    }
    if (media['isPlaying'] == true && !_isPreviewLocked && _videoModeEnabled) {
      await ctrl.play();
    } else {
      await ctrl.pause();
    }
  }

  String _formatMs(int ms) {
    final totalSec = (ms / 1000).floor().clamp(0, 86400);
    final h = totalSec ~/ 3600;
    final m = (totalSec % 3600) ~/ 60;
    final s = totalSec % 60;
    if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  void _resetControlsAutoHide() {
    _controlsHideTimer?.cancel();
    if (!_videoModeEnabled) return;
    _controlsHideTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted || !_videoModeEnabled) return;
      final isShowingMedia = _youtubeMode || _liveTvMode || (_videoCtrl?.value.isInitialized == true);
      if (isShowingMedia && _showPlayerControls) {
        setState(() => _showPlayerControls = false);
      }
    });
  }

  void _togglePlayerControls() {
    if (!_videoModeEnabled) return;
    setState(() => _showPlayerControls = !_showPlayerControls);
    if (_showPlayerControls) _resetControlsAutoHide();
  }

  void _cycleScreenFitMode() {
    setState(() {
      if (_screenFitMode == 'fit') {
        _screenFitMode = 'fill';
      } else if (_screenFitMode == 'fill') {
        _screenFitMode = 'half';
      } else {
        _screenFitMode = 'fit';
      }
      _showPlayerControls = true;
    });
    _resetControlsAutoHide();
    if (mounted) {
      final label = _screenFitMode == 'fill'
          ? 'Screen Adjust: Full Zoom Fill'
          : (_screenFitMode == 'half' ? 'Screen Adjust: Half Screen' : 'Screen Adjust: Fit Screen');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(label), duration: const Duration(milliseconds: 1100)),
      );
    }
  }

  Future<void> _saveCurrentWatchProgress() async {
    if (_audioPlayerMode) return;
    final url = _youtubeMode ? _youtubeWebUrl : _currentMediaUrl;
    if (url.trim().isEmpty) return;
    final ctrl = _videoCtrl;
    final posMs = (!_youtubeMode && ctrl != null && ctrl.value.isInitialized) ? ctrl.value.position.inMilliseconds : 0;
    final durMs = (!_youtubeMode && ctrl != null && ctrl.value.isInitialized) ? ctrl.value.duration.inMilliseconds : 0;
    final title = _currentMovieTitle.isNotEmpty
        ? _currentMovieTitle
        : (_liveTvMode && _liveTvChannelName.isNotEmpty ? 'LIVE TV: $_liveTvChannelName' : (_youtubeMode ? 'YouTube Video' : 'MastiPlay Cinema'));
    await _app.recordMovieProgress(
      title: title,
      streamUrl: url,
      posterUrl: _currentMoviePoster,
      type: _youtubeMode ? 'youtube' : 'mp4',
      positionMs: posMs,
      durationMs: durMs,
    );
  }

  Future<void> _switchMovieSource(
    String newUrl, {
    bool isContentUri = false,
    bool audioOnly = false,
    String? backupUrl,
  }) async {
    final trimmed = newUrl.trim();
    if (trimmed.isEmpty) return;
    final useContent = isContentUri || trimmed.startsWith('content://');
    final isHls = !audioOnly && !useContent && trimmed.toLowerCase().contains('.m3u8');
    final langParam = _movieAudioLanguage == 'Auto' ? 'auto' : _movieAudioLanguage;
    final playUrl = isHls
        ? _app.buildHlsStreamUrl(trimmed, maxHeight: _streamMaxHeight, lang: langParam)
        : trimmed;
    await _saveCurrentWatchProgress();
    _currentMediaUrl = trimmed;
    _progressSaveTimer?.cancel();
    if (mounted) {
      setState(() {
        _youtubeMode = false;
        _audioPlayerMode = audioOnly;
        _videoModeEnabled = !audioOnly;
        if (audioOnly) _liveTvMode = false;
        _showPlayerControls = true;
        _videoBuffering = true;
        _videoError = null;
      });
    }
    final oldCtrl = _videoCtrl;
    try {
      final nextCtrl = useContent
          ? VideoPlayerController.contentUri(
              Uri.parse(playUrl),
              videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
            )
          : (playUrl.startsWith('http://') || playUrl.startsWith('https://')
              ? VideoPlayerController.networkUrl(
                  Uri.parse(playUrl),
                  videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
                )
              : VideoPlayerController.file(
                  File(playUrl),
                  videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
                ));
      _videoCtrl = nextCtrl;
      await nextCtrl.initialize().timeout(const Duration(seconds: 22));
      await nextCtrl.setVolume(_movieVolume);
      await oldCtrl?.dispose();
      final savedMs = (!audioOnly && !_liveTvMode) ? _app.getSavedResumePositionMs(trimmed) : 0;
      final totalMs = nextCtrl.value.duration.inMilliseconds;
      final canResume = savedMs > 3000 && (totalMs == 0 || savedMs < totalMs - 4000);
      if (canResume) {
        await nextCtrl.seekTo(Duration(milliseconds: savedMs));
      }
      if (mounted) {
        setState(() {
          _videoBuffering = false;
          _videoError = null;
        });
        if (_videoModeEnabled || _audioPlayerMode) {
          await nextCtrl.play();
          if (_audioPlayerMode) {
            _audioDiscCtrl.repeat();
            _edgeSpectrumCtrl.repeat();
          }
          if (!audioOnly) {
            _resetControlsAutoHide();
            if (canResume && mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Resumed playback from ${_formatMs(savedMs)}'),
                  duration: const Duration(seconds: 2),
                ),
              );
            }
            await _saveCurrentWatchProgress();
            _progressSaveTimer = Timer.periodic(const Duration(seconds: 4), (_) => _saveCurrentWatchProgress());
          }
        }
      }
    } catch (e) {
      await oldCtrl?.dispose();
      try {
        await _videoCtrl?.dispose();
      } catch (_) {}
      _videoCtrl = null;
      if (backupUrl != null && backupUrl.trim().isNotEmpty && backupUrl.trim() != trimmed) {
        await _switchMovieSource(backupUrl.trim(), isContentUri: useContent, audioOnly: audioOnly);
        return;
      }
      if (playUrl != trimmed && !useContent) {
        try {
          final fallbackCtrl = VideoPlayerController.networkUrl(
            Uri.parse(trimmed),
            videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
          );
          _videoCtrl = fallbackCtrl;
          await fallbackCtrl.initialize().timeout(const Duration(seconds: 18));
          await fallbackCtrl.setVolume(_movieVolume);
          if (mounted) {
            setState(() {
              _videoBuffering = false;
              _videoError = null;
            });
            await fallbackCtrl.play();
          }
          return;
        } catch (_) {}
      }
      if (mounted) {
        setState(() {
          _videoBuffering = false;
          _videoError = 'Stream busy — tap 144p/240p, CH+, or Audio Player';
        });
      }
    }
  }

  Future<void> _playAudioTrack(
    AppState app,
    Map<String, dynamic> track, {
    List<Map<String, dynamic>>? playlist,
    int index = 0,
  }) async {
    if (playlist != null && playlist.isNotEmpty) {
      _audioPlaylist = List<Map<String, dynamic>>.from(playlist);
      _audioTrackIndex = index.clamp(0, _audioPlaylist.length - 1);
    }
    final localPath = track['localPath']?.toString() ?? '';
    final streamUrl = track['streamUrl']?.toString() ?? '';
    final cachedMatch = app.downloadedSongs.firstWhere(
      (s) => s['streamUrl']?.toString() == streamUrl && (s['localPath']?.toString().isNotEmpty == true),
      orElse: () => {},
    );
    final cachedPath = cachedMatch['localPath']?.toString() ?? '';
    final playable = (localPath.isNotEmpty && File(localPath).existsSync())
        ? localPath
        : ((cachedPath.isNotEmpty && File(cachedPath).existsSync()) ? cachedPath : streamUrl);
    if (playable.isEmpty) return;

    setState(() {
      _audioPlayerMode = true;
      _discExpanded = true;
      _videoModeEnabled = false;
      _youtubeMode = false;
      _isScreenSharing = false;
      _audioTrackTitle = track['title']?.toString() ?? 'Audio Track';
      _audioTrackArtist = track['artist']?.toString() ?? 'Artist';
      _audioTrackArtUrl = track['artworkUrl']?.toString() ?? '';
    });
    _scheduleDiscCollapse();
    await app.recordPlayedSong(track);
    await _switchMovieSource(playable, audioOnly: true);
    if (_dataSaverEnabled && streamUrl.startsWith('http') && playable == streamUrl) {
      // Cache audio track on disk once so replays/loops consume 0 KB mobile data
      unawaited(app.downloadSongOffline(track));
    }
    if (streamUrl.startsWith('http')) {
      _rt.emitWithAck('media:action', {
        'roomId': widget.roomSummary.id,
        'action': 'play',
        'mediaUrl': streamUrl,
        'mediaType': 'audio',
        'title': _audioTrackTitle,
      });
    }
  }

  Future<void> _stepAudioTrack(AppState app, int delta) async {
    if (_audioPlaylist.isEmpty) {
      _openOnlineMusicSearchSheet(app);
      return;
    }
    final nextIdx = (_audioTrackIndex + delta + _audioPlaylist.length) % _audioPlaylist.length;
    await _playAudioTrack(app, _audioPlaylist[nextIdx], playlist: _audioPlaylist, index: nextIdx);
  }

  Future<void> _seekAudioBy(int deltaMs) async {
    final ctrl = _videoCtrl;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    final dur = ctrl.value.duration.inMilliseconds;
    final next = (ctrl.value.position.inMilliseconds + deltaMs).clamp(0, dur > 0 ? dur : 600000);
    await ctrl.seekTo(Duration(milliseconds: next));
  }

  bool get _isPreviewLocked =>
      _isBlockedByOwner ||
      (_accessMode == 'approved_only' && !_previewUnlocked) ||
      (_accessMode == 'preview_3m' && !_previewUnlocked && _previewRemainingSec <= 0);

  Future<void> _toggleFullscreen() async {
    final nextFs = !_isFullscreen;
    setState(() {
      _isFullscreen = nextFs;
      _isLandscape = nextFs;
    });
    if (nextFs) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      if (_youtubeMode) {
        await _app.native.ytToggleFullscreen(true);
      }
    } else {
      if (_youtubeMode) {
        await _app.native.ytToggleFullscreen(false);
      }
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    }
  }

  Future<void> _rotateScreenToggle() async {
    final nextLs = !_isLandscape;
    setState(() {
      _isLandscape = nextLs;
      _isFullscreen = nextLs;
    });
    if (nextLs) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      if (_youtubeMode) {
        await _app.native.ytToggleFullscreen(true);
      }
    } else {
      if (_youtubeMode) {
        await _app.native.ytToggleFullscreen(false);
      }
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    }
  }

  void _sendComment(AppState app, {String? customText}) {
    final raw = (customText ?? _chatCtrl.text).trim();
    if (raw.isEmpty) return;
    if (raw.toLowerCase().startsWith('/ai')) {
      final prompt = raw.substring(3).trim();
      _chatCtrl.clear();
      if (prompt.isEmpty) {
        showMastiAiSheet(
          context,
          onPlayTrack: (tr) => _playAudioTrack(app, tr, playlist: [tr], index: 0),
        );
        return;
      }
      app.askAssistant(prompt).then((res) {
        if (!mounted) return;
        setState(() {
          _chat.add({
            'id': 'ai_${DateTime.now().microsecondsSinceEpoch}',
            'userId': 'masti_ai',
            'mastiId': 'AI-HOST',
            'displayName': 'Masti AI',
            'text': res['summary']?.toString() ?? 'Done',
            'timestamp': DateTime.now().millisecondsSinceEpoch,
          });
        });
      });
      return;
    }
    if (!app.isSafeContentText(raw)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Blocked by MastiPlay Safety Filter: Vulgar language is not allowed.')),
        );
      }
      return;
    }
    final user = app.user!;
    final prefix = _mentionUserName != null && !raw.startsWith('@') ? '@$_mentionUserName ' : '';
    final fullText = '$prefix$raw';
    final cid = 'c_${DateTime.now().microsecondsSinceEpoch}';
    _seenClientMsgIds.add(cid);

    final msg = {
      'id': cid,
      'clientMsgId': cid,
      'userId': user.id,
      'mastiId': user.mastiId,
      'displayName': user.displayName,
      'text': fullText,
      'mentionName': _mentionUserName,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    };

    setState(() {
      _chat.add(msg);
      if (customText == null) _chatCtrl.clear();
      _mentionUserName = null;
    });
    _scrollChatToBottom();

    _rt.emitWithAck('room:chat', {
      'roomId': widget.roomSummary.id,
      'userId': user.id,
      'text': fullText,
      'clientMsgId': cid,
    });
  }

  void _minimizeRoom() {
    _saveCurrentWatchProgress();
    _controlsHideTimer?.cancel();
    _progressSaveTimer?.cancel();
    _minimizedOnExit = true;
    final ctrlToKeep = _videoCtrl;
    _videoCtrl = null; // Hand controller over so dispose() keeps video/audio running live!
    _app.minimizeActiveRoom(
      widget.roomSummary,
      videoCtrl: ctrlToKeep,
      videoMode: _videoModeEnabled,
      youtubeMode: _youtubeMode,
      audioMode: _audioPlayerMode,
      audioTitle: _audioTrackTitle,
      audioArtist: _audioTrackArtist,
      audioArtUrl: _audioTrackArtUrl,
      audioPlaylist: _audioPlaylist,
      audioIndex: _audioTrackIndex,
      isMiniPlayer: _isMiniPlayer,
      quality: _selectedQuality,
      mediaUrl: _currentMediaUrl,
    );
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _exitRoom() async {
    _wantedSeatIndex = null;
    await _saveCurrentWatchProgress();
    _controlsHideTimer?.cancel();
    _progressSaveTimer?.cancel();
    _minimizedOnExit = false;
    try {
      await _rt.emitWithAck('room:leave', {
        'roomId': widget.roomSummary.id,
        'userId': _app.user?.id,
      }).timeout(const Duration(seconds: 2));
    } catch (_) {}
    await _app.exitActiveRoom();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _saveCurrentWatchProgress();
    _controlsHideTimer?.cancel();
    _progressSaveTimer?.cancel();
    _previewTimer?.cancel();
    _micLevelTimer?.cancel();
    _comboResetTimer?.cancel();
    _discCollapseTimer?.cancel();
    _roomSyncPulseTimer?.cancel();
    _seatKeepaliveTimer?.cancel();
    _gameInviteSub?.cancel();
    _callStateSub?.cancel();
    _micLevelNotifier.dispose();
    _entryCarCtrl.dispose();
    _micWaveCtrl.dispose();
    _liveEmojiCtrl.dispose();
    _giftAnimCtrl.dispose();
    _audioDiscCtrl.dispose();
    _edgeSpectrumCtrl.dispose();
    _entryVideoCtrl?.dispose();
    _chatCtrl.dispose();
    _chatFocus.dispose();
    _chatScrollCtrl.dispose();
    _movieUrlCtrl.dispose();
    if (!_minimizedOnExit) {
      _voiceTxSub?.cancel();
      _videoCtrl?.dispose();
      _app.clearMinimizedBanner();
      _rt.disposeVoice();
      _rt.disconnect();
      _app.native.stopRelayAll();
    }
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final theme = app.activeTheme;
    final user = app.user;
    if (user == null) return const SizedBox.shrink();

    final isCoupleMode = _activeSeatCount == 2 || _stageStyle == 'couple';
    final isFemaleStyle = _stageStyle == 'female';
    final isMehfil = _stageStyle == 'mehfil';

    final fullBgColors = isCoupleMode || isFemaleStyle
        ? [const Color(0xFF4A123B), const Color(0xFF230A2B), const Color(0xFF0E0717)]
        : (isMehfil
            ? [const Color(0xFF33250B), const Color(0xFF1A1429), const Color(0xFF0C0A16)]
            : [theme.secondary.withValues(alpha: 0.55), theme.surface, theme.background]);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _minimizeRoom();
      },
      child: RepaintBoundary(
      key: _roomCaptureKey,
      child: Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: theme.background,
      extendBodyBehindAppBar: true,
      extendBody: true,
      appBar: _isFullscreen
          ? null
          : AppBar(
              toolbarHeight: 42,
              automaticallyImplyLeading: false,
              leadingWidth: 0,
              titleSpacing: 8,
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              title: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () {
                        if (_isModerator(app)) _openRoomProfileAndEditSheet(app);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 0),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 13,
                              backgroundColor: Colors.white.withValues(alpha: 0.14),
                              backgroundImage: _roomCoverProvider(_roomDpUrl),
                              child: _roomCoverProvider(_roomDpUrl) == null
                                  ? const Icon(Icons.live_tv_rounded, size: 14, color: Colors.white)
                                  : null,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                _roomTitle,
                                maxLines: 2,
                                softWrap: true,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: _roomTitle.length > 26 ? 11.0 : (_roomTitle.length > 16 ? 12.0 : 13.5),
                                  fontWeight: FontWeight.bold,
                                  height: 1.12,
                                  shadows: const [Shadow(color: Colors.black87, blurRadius: 8)],
                                ),
                              ),
                            ),
                            if (_isModerator(app))
                              Padding(
                                padding: const EdgeInsets.only(left: 3, right: 2),
                                child: Icon(Icons.edit_rounded, size: 13, color: theme.accent),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  _transparentTopAction(
                    tooltip: 'Room Notice (1000+ chars, All Fonts & Emojis)',
                    icon: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Icon(
                          Icons.campaign_rounded,
                          size: 19,
                          color: _roomNotice.trim().isNotEmpty ? Colors.amberAccent : Colors.white70,
                        ),
                        if (_roomNotice.trim().isNotEmpty)
                          const Positioned(
                            right: -2,
                            top: -2,
                            child: CircleAvatar(radius: 3.2, backgroundColor: Colors.greenAccent),
                          ),
                      ],
                    ),
                    onPressed: () => _openRoomNoticePopup(app, theme),
                  ),
                ],
              ),
              actions: [
                _transparentTopAction(
                  tooltip: 'People & Live Count ($_liveViewerCount Live)',
                  icon: Badge(label: Text('$_liveViewerCount'), child: const Icon(Icons.people_alt_rounded, color: Colors.white, size: 20)),
                  onPressed: () => _openVisitorsSheet(app),
                ),
                _transparentTopAction(
                  tooltip: _isModerator(app) ? 'Room Power Menu (Music, Minimize, Exit)' : 'Minimize or Exit Room',
                  icon: PopupMenuButton<String>(
                    padding: EdgeInsets.zero,
                    tooltip: _isModerator(app) ? 'Music Player, Minimize or Exit Room' : 'Minimize or Exit Room',
                    icon: const Icon(
                      Icons.power_settings_new_rounded,
                      color: Colors.redAccent,
                      size: 20,
                      shadows: [Shadow(color: Colors.redAccent, blurRadius: 10)],
                    ),
                    onSelected: (choice) {
                      if (choice == 'music' && _isModerator(app)) {
                        _openOnlineMusicSearchSheet(app);
                      } else if (choice == 'minimize') {
                        _minimizeRoom();
                      } else if (choice == 'exit') {
                        _exitRoom();
                      }
                    },
                    itemBuilder: (_) => [
                      if (_isModerator(app))
                        PopupMenuItem(
                          value: 'music',
                          child: Row(
                            children: [
                              Icon(Icons.album_rounded, color: _audioPlayerMode ? Colors.amberAccent : Colors.cyanAccent),
                              const SizedBox(width: 8),
                              const Text('Masti Music Player'),
                            ],
                          ),
                        ),
                      const PopupMenuItem(
                        value: 'minimize',
                        child: Row(
                          children: [
                            Icon(Icons.picture_in_picture_alt_rounded, color: Colors.amber),
                            SizedBox(width: 8),
                            Text('Minimize Room'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'exit',
                        child: Row(
                          children: [
                            Icon(Icons.exit_to_app_rounded, color: Colors.redAccent),
                            SizedBox(width: 8),
                            Text('Exit Room'),
                          ],
                        ),
                      ),
                    ],
                  ),
                  onPressed: () {},
                ),
              ],
            ),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: fullBgColors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Stack(
            children: [
              // Synced Looping Custom GIF / Photo Theme / Room Theme Wallpaper — Crystal Clear (no dark veil!)
              Builder(
                builder: (_) {
                  final effectiveTheme = _syncedRoomThemeId.isNotEmpty
                      ? app.themes.firstWhere((t) => t.id == _syncedRoomThemeId, orElse: () => theme)
                      : theme;
                  ImageProvider? bgProv;
                  if (_syncedRoomCustomBgUrl.isNotEmpty) {
                    bgProv = safeAvatarProvider(_syncedRoomCustomBgUrl, localPath: _customBgImagePath);
                  } else if (_customBgImagePath != null) {
                    bgProv = safeAvatarProvider(null, localPath: _customBgImagePath);
                  } else if (effectiveTheme.wallpaperUrl.isNotEmpty) {
                    bgProv = safeAvatarProvider(effectiveTheme.wallpaperUrl);
                  } else if (_useRoomDpAsWallpaper) {
                    bgProv = _roomCoverProvider(_roomDpUrl);
                  }
                  final hasCustomWallpaper = bgProv != null;
                  return Stack(
                    children: [
                      if (bgProv != null)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: RepaintBoundary(
                              child: Image(
                                image: bgProv,
                                fit: BoxFit.cover,
                                gaplessPlayback: true,
                                errorBuilder: (_, _, _) => const SizedBox.shrink(),
                              ),
                            ),
                          ),
                        ),
                      // Show MastiPlay filigree branding ONLY on default gradient background (never over changed/custom themes)
                      if (!hasCustomWallpaper && !_isFullscreen)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: RepaintBoundary(
                              child: CustomPaint(
                                painter: _RoyalRoomBackdropPainter(
                                  accent: isCoupleMode || isFemaleStyle ? const Color(0xFFFF80AB) : const Color(0xFFFFD54F),
                                  appName: app.appName,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
              // Adaptive 4-Edge & 4-Corner Multi-Color Neon Light Ring while Masti Music Plays
              if (_audioPlayerMode && _videoCtrl?.value.isPlaying == true)
                Positioned.fill(
                  child: IgnorePointer(
                    child: RepaintBoundary(
                      child: AnimatedBuilder(
                        animation: _edgeSpectrumCtrl,
                        builder: (_, _) => CustomPaint(
                          painter: _MusicEdgeSpectrumPainter(
                            progress: _edgeSpectrumCtrl.value,
                            playbackPosMs: _videoCtrl?.value.position.inMilliseconds ?? 0,
                            isPlaying: _videoCtrl?.value.isPlaying == true,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: EdgeInsets.only(
                  top: _isFullscreen ? 0 : (MediaQuery.paddingOf(context).top + 42),
                  left: _isFullscreen ? 0 : MediaQuery.paddingOf(context).left,
                  right: _isFullscreen ? 0 : MediaQuery.paddingOf(context).right,
                ),
                child: Column(
                  children: [
                    if (_videoModeEnabled && !_audioPlayerMode)
                      (_isFullscreen
                          ? Expanded(child: RepaintBoundary(child: _buildVideoSection(app, theme)))
                          : RepaintBoundary(child: _buildVideoSection(app, theme))),
                    if (!_isFullscreen) ...[
                      _buildRoomHudStrip(app, theme),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: MediaQuery.sizeOf(context).height * (_videoModeEnabled ? 0.28 : 0.44),
                        ),
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.only(top: 2, bottom: 2),
                          child: RepaintBoundary(child: _buildSeatStage(app, theme, user)),
                        ),
                      ),
                      // Expanded Full-Height Crystal-Transparent Bubble-Free Comment Area + Gaming Wins Feed
                      Expanded(
                        child: RepaintBoundary(child: _buildLiveChat(theme)),
                      ),
                      AnimatedPadding(
                        duration: const Duration(milliseconds: 110),
                        curve: Curves.easeOut,
                        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
                        child: _buildBottomControlBar(app, theme, user),
                      ),
                    ],
                  ],
                ),
              ),
              // FIFO VIP Entry Vehicle / Chariot / Dragon Overlay
              if (_activeEntryItem != null)
                _buildVipEntryOverlay(app, theme),
              // Luxury / Jackpot Gift Showstopper Overlay
              if (_activeGiftOverlay != null)
                _buildLuxuryGiftOverlay(),
              // Tap-to-Like Floating Hearts + Quick Arcade Combo Badge
              if (!_isFullscreen) ...[
                ..._floatingHearts.map((h) => Positioned(
                      right: 22.0 + ((h['offsetX'] as num?)?.toDouble() ?? 0.0),
                      bottom: 132,
                      child: IgnorePointer(
                        child: TweenAnimationBuilder<double>(
                          key: ValueKey(h['id']),
                          tween: Tween(begin: 0.0, end: 1.0),
                          duration: const Duration(milliseconds: 1500),
                          curve: Curves.easeOut,
                          builder: (_, t, child) => Transform.translate(
                            offset: Offset(math.sin(t * 7) * 14, -t * 170),
                            child: Opacity(opacity: (1.0 - t).clamp(0.0, 1.0), child: child),
                          ),
                          child: Text(h['emoji']?.toString() ?? '❤️', style: const TextStyle(fontSize: 22)),
                        ),
                      ),
                    )),
                Positioned(
                  right: 10,
                  bottom: 122,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (_comboGift != null && _comboCount > 0)
                        GestureDetector(
                          onTap: () => _executeGiftSend(
                            app,
                            _comboGift!,
                            recipientId: _comboRecipientId,
                            quantity: _comboQuantity,
                          ),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(colors: [Color(0xFFFF2E93), Color(0xFFFF9800)]),
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 8)],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(_comboGift!.emoji, style: const TextStyle(fontSize: 16)),
                                const SizedBox(width: 4),
                                Text(
                                  'COMBO x$_comboCount',
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                        ),
                      GestureDetector(
                        onTap: () {
                          _spawnFloatingHearts(count: 3);
                          _rt.emitWithAck('room:like_heart', {
                            'roomId': widget.roomSummary.id,
                            'userId': user.id,
                            'count': 3,
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.pinkAccent.withValues(alpha: 0.25),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.pinkAccent.withValues(alpha: 0.6)),
                          ),
                          child: const Icon(Icons.favorite_rounded, color: Colors.pinkAccent, size: 18),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              // Hidden audio playback surface when MP3 Disc runs with Video Mode OFF
              if (_audioPlayerMode && !_videoModeEnabled && _videoCtrl != null && _videoCtrl!.value.isInitialized)
                Positioned(
                  left: 0,
                  top: 0,
                  child: SizedBox(width: 1, height: 1, child: VideoPlayer(_videoCtrl!)),
                ),
              // Draggable Floating Spinning Music Disc Player (Play, Pause, Next, Seek, Volume)
              if (_audioPlayerMode)
                _buildFloatingMusicDisc(app, theme),
              // 3D Live Animated Stage Emoji Overlay
              if (_activeLiveEmojiId != null)
                Positioned.fill(
                  child: IgnorePointer(
                    child: RepaintBoundary(
                      child: _Live3DEmojiOverlay(
                        animation: _liveEmojiCtrl,
                        emojiId: _activeLiveEmojiId!,
                        senderName: _activeLiveEmojiSender,
                        leftAvatarUrl: _seats.isNotEmpty ? _seats[0].avatarUrl : null,
                        rightAvatarUrl: _seats.length > (_superAdminSeatEnabled ? 1 : 2)
                            ? _seats[_superAdminSeatEnabled ? 1 : 2].avatarUrl
                            : null,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
    );
  }

  Widget _buildVideoSection(AppState app, MastiTheme theme) {
    final video = _videoCtrl;
    final height = _isFullscreen
        ? double.infinity
        : (_screenFitMode == 'half'
            ? MediaQuery.of(context).size.height * 0.42
            : (_isMiniPlayer ? 132.0 : 210.0));

    return SizedBox(
      height: _isFullscreen ? null : height,
      width: double.infinity,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: _togglePlayerControls,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Container(
              color: Colors.black,
              child: _isScreenSharing
                  ? RTCVideoView(_rt.screenRenderer, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitContain)
                  : (_remoteScreenActive && _rt.hasRemoteScreen
                      ? RTCVideoView(_rt.remoteScreenRenderer, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitContain)
                      : (_youtubeMode
                          ? KeyedSubtree(
                              key: ValueKey(_youtubeWebUrl),
                              child: AndroidView(
                                viewType: 'com.mastiplay/youtube_webview',
                                creationParams: {'url': _youtubeWebUrl},
                                creationParamsCodec: const StandardMessageCodec(),
                              ),
                            )
                          : (video != null && video.value.isInitialized
                              ? (_audioPlayerMode
                                  ? _buildOnlineAudioPlayerCard(app, theme, video)
                                  : (_screenFitMode == 'fill'
                                      ? ClipRect(
                                          child: FittedBox(
                                            fit: BoxFit.cover,
                                            child: SizedBox(
                                              width: video.value.size.width > 0 ? video.value.size.width : 1280,
                                              height: video.value.size.height > 0 ? video.value.size.height : 720,
                                              child: VideoPlayer(video),
                                            ),
                                          ),
                                        )
                                      : Center(
                                          child: AspectRatio(
                                            aspectRatio: video.value.aspectRatio,
                                            child: VideoPlayer(video),
                                          ),
                                        )))
                              : (_videoBuffering
                                  ? const Center(child: CircularProgressIndicator())
                                  : _buildReadyMediaChooser(app, theme))))),
            ),
            Positioned(
              top: 6,
              left: 8,
              right: 8,
              child: AnimatedOpacity(
                opacity: (_showPlayerControls || _videoError != null || _videoBuffering) ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 220),
                child: IgnorePointer(
                  ignoring: !(_showPlayerControls || _videoError != null || _videoBuffering),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: _liveTvMode ? Colors.redAccent.withValues(alpha: 0.85) : Colors.black54,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          _liveTvMode
                              ? 'LIVE TV • ${_liveTvChannelName.isEmpty ? "Channel ${_liveTvIndex + 1}" : _liveTvChannelName}'
                              : (_youtubeMode
                                  ? (_youtubeWebUrl.contains('youtube.com') ? 'YouTube • 480p' : 'Web Cinema')
                                  : (_previewUnlocked
                                      ? 'Full Access'
                                      : 'Preview: ${_previewRemainingSec ~/ 60}:${(_previewRemainingSec % 60).toString().padLeft(2, '0')}')),
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                        ),
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_youtubeMode && _isModerator(app))
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'YouTube Home',
                                  icon: const Icon(Icons.home_rounded, color: Colors.white, size: 18),
                                  onPressed: () {
                                    _resetControlsAutoHide();
                                    app.native.ytGoHome();
                                  },
                                ),
                              if (_isModerator(app)) ...[
                                ActionChip(
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  backgroundColor: Colors.black54,
                                  label: Text('${_streamMaxHeight}p', style: TextStyle(color: theme.accent, fontSize: 10, fontWeight: FontWeight.bold)),
                                  onPressed: () {
                                    _resetControlsAutoHide();
                                    _openStreamQualitySheet(app);
                                  },
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Dual Audio / Language ($_movieAudioLanguage)',
                                  icon: Icon(
                                    Icons.translate_rounded,
                                    color: _movieAudioLanguage == 'Auto' ? Colors.white : theme.accent,
                                    size: 18,
                                  ),
                                  onPressed: () {
                                    _resetControlsAutoHide();
                                    _openMovieLanguageSheet(app);
                                  },
                                ),
                              ],
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: 'Adjust Screen (Half / Fit / Zoom Fill)',
                                icon: Icon(
                                  Icons.aspect_ratio_rounded,
                                  color: _screenFitMode == 'fit' ? Colors.white : theme.accent,
                                  size: 18,
                                ),
                                onPressed: _cycleScreenFitMode,
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: _isMiniPlayer ? 'Normal Player Size' : 'Mini Player Size',
                                icon: Icon(_isMiniPlayer ? Icons.picture_in_picture_alt : Icons.branding_watermark, color: Colors.white, size: 18),
                                onPressed: () {
                                  setState(() => _isMiniPlayer = !_isMiniPlayer);
                                  _resetControlsAutoHide();
                                },
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: 'Horizontal Landscape Fullscreen',
                                icon: Icon(Icons.screen_rotation, color: _isLandscape ? theme.accent : Colors.white, size: 18),
                                onPressed: _rotateScreenToggle,
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: _isFullscreen ? 'Exit Fullscreen' : 'Fullscreen',
                                icon: Icon(_isFullscreen ? Icons.fullscreen_exit : Icons.fullscreen, color: Colors.white, size: 18),
                                onPressed: _toggleFullscreen,
                              ),
                              if (!_youtubeMode && _isModerator(app))
                                PopupMenuButton<String>(
                                  initialValue: _selectedQuality,
                                  onSelected: (q) {
                                    setState(() => _selectedQuality = q);
                                    _resetControlsAutoHide();
                                    _rt.emitWithAck('media:action', {
                                      'roomId': widget.roomSummary.id,
                                      'action': 'quality',
                                      'quality': q,
                                    });
                                  },
                                  itemBuilder: (_) => _abrQualities.map((q) => PopupMenuItem(value: q, child: Text('Quality: $q'))).toList(),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(color: theme.primary.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(14)),
                                    child: Text('ABR: $_selectedQuality', style: const TextStyle(color: Colors.white, fontSize: 11)),
                                  ),
                                ),
                              if (_isModerator(app))
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Select / Change Video',
                                  icon: const Icon(Icons.video_library_rounded, color: Colors.amberAccent, size: 18),
                                  onPressed: () {
                                    _resetControlsAutoHide();
                                    _openShareSheet(app);
                                  },
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () async {
                          await _saveCurrentWatchProgress();
                          _controlsHideTimer?.cancel();
                          _progressSaveTimer?.cancel();
                          if (_isFullscreen) {
                            await _toggleFullscreen();
                          }
                          if (_isScreenSharing) {
                            await _rt.stopScreenShare(widget.roomSummary.id, app.user!.id);
                          }
                          await _videoCtrl?.pause();
                          _audioDiscCtrl.stop();
                          _edgeSpectrumCtrl.stop();
                          if (_isModerator(app)) {
                            unawaited(_rt.emitWithAck('media:action', {
                              'roomId': widget.roomSummary.id,
                              'action': 'stop',
                            }));
                          }
                          if (mounted) {
                            setState(() {
                              _currentMediaUrl = '';
                              _isScreenSharing = false;
                              _youtubeMode = false;
                              _liveTvMode = false;
                              _audioPlayerMode = false;
                              _videoModeEnabled = false;
                            });
                          }
                        },
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.72),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white38, width: 1),
                          ),
                          child: const Icon(Icons.close_rounded, color: Colors.white, size: 16),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (!_youtubeMode && _isModerator(app) && video != null && video.value.isInitialized)
              Positioned(
                bottom: 4,
                left: 6,
                right: 6,
                child: AnimatedOpacity(
                  opacity: _showPlayerControls ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 220),
                  child: IgnorePointer(
                    ignoring: !_showPlayerControls,
                    child: Row(
                      children: [
                        IconButton(
                          icon: Icon(video.value.isPlaying ? Icons.pause_circle : Icons.play_circle, color: Colors.white, size: 30),
                          onPressed: () {
                            _resetControlsAutoHide();
                            final isPlaying = video.value.isPlaying;
                            final pos = video.value.position.inMilliseconds;
                            _rt.emitWithAck('media:action', {
                              'roomId': widget.roomSummary.id,
                              'action': isPlaying ? 'pause' : 'play',
                              'positionMs': pos,
                            });
                            if (isPlaying) {
                              video.pause();
                              _saveCurrentWatchProgress();
                            } else if (!_isPreviewLocked) {
                              video.play();
                            }
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.forward_10, color: Colors.white),
                          onPressed: () {
                            _resetControlsAutoHide();
                            final next = video.value.position.inMilliseconds + 10000;
                            video.seekTo(Duration(milliseconds: next));
                            _rt.emitWithAck('media:action', {
                              'roomId': widget.roomSummary.id,
                              'action': 'seek',
                              'positionMs': next,
                            });
                          },
                        ),
                        if (_liveTvMode && _liveTvChannels.isNotEmpty) ...[
                          FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                            ),
                            icon: const Icon(Icons.skip_previous, size: 16),
                            label: const Text('CH-', style: TextStyle(fontSize: 11)),
                            onPressed: () {
                              _resetControlsAutoHide();
                              final prev = (_liveTvIndex - 1 + _liveTvChannels.length) % _liveTvChannels.length;
                              _tuneLiveTvChannel(app, _liveTvChannels[prev], _liveTvChannels, prev);
                            },
                          ),
                          const SizedBox(width: 4),
                          FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                            ),
                            icon: const Icon(Icons.skip_next, size: 16),
                            label: const Text('CH+', style: TextStyle(fontSize: 11)),
                            onPressed: () {
                              _resetControlsAutoHide();
                              final nextIdx = (_liveTvIndex + 1) % _liveTvChannels.length;
                              _tuneLiveTvChannel(app, _liveTvChannels[nextIdx], _liveTvChannels, nextIdx);
                            },
                          ),
                          IconButton(
                            tooltip: 'All TV Channels',
                            icon: const Icon(Icons.live_tv, color: Colors.amberAccent, size: 20),
                            onPressed: () => _openLiveTvModeSheet(app),
                          ),
                        ],
                        FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          icon: const Icon(Icons.translate_rounded, size: 15),
                          label: Text(_movieAudioLanguage == 'Auto' ? 'Dual Audio' : _movieAudioLanguage, style: const TextStyle(fontSize: 10.5)),
                          onPressed: () {
                            _resetControlsAutoHide();
                            _openMovieLanguageSheet(app);
                          },
                        ),
                        const Spacer(),
                      ],
                    ),
                  ),
                ),
              ),
          if (_isPreviewLocked)
            Container(
              color: Colors.black87,
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(_isBlockedByOwner ? Icons.block : Icons.lock, color: _isBlockedByOwner ? Colors.redAccent : Colors.amber, size: 34),
                  const SizedBox(height: 4),
                  Text(
                    _isBlockedByOwner
                        ? 'Blocked by Room Admin'
                        : (_accessMode == 'approved_only' ? 'Private Room — Approval Required' : '3-Minute Free Preview Ended'),
                    style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  if (!_isBlockedByOwner) ...[
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        FilledButton(onPressed: () => _openGiftSheet(app), child: const Text('Send Gift')),
                        const SizedBox(width: 10),
                        OutlinedButton(
                          onPressed: _approvalRequested
                              ? null
                              : () async {
                                  setState(() => _approvalRequested = true);
                                  await _rt.emitWithAck('room:request_access', {
                                    'roomId': widget.roomSummary.id,
                                    'userId': app.user!.id,
                                  });
                                },
                          child: Text(_approvalRequested ? 'Requested...' : 'Ask Owner'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
      ),
    );
  }

  void _scheduleDiscCollapse() {
    _discCollapseTimer?.cancel();
    _discCollapseTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _discExpanded) {
        setState(() => _discExpanded = false);
      }
    });
  }

  Widget _buildFloatingMusicDisc(AppState app, MastiTheme theme) {
    final ctrl = _videoCtrl;
    final isPlaying = ctrl?.value.isPlaying == true;
    final size = MediaQuery.of(context).size;

    return Positioned(
      right: 6.0,
      top: _discTop.clamp(60.0, math.max(60.0, size.height - 230.0)),
      child: GestureDetector(
        onVerticalDragUpdate: (d) {
          setState(() {
            _discTop = (_discTop + d.delta.dy).clamp(60.0, math.max(60.0, size.height - 230.0));
          });
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: EdgeInsets.symmetric(horizontal: _discExpanded ? 8 : 3, vertical: _discExpanded ? 6 : 3),
          decoration: BoxDecoration(
            gradient: _discExpanded
                ? LinearGradient(
                    colors: [
                      Colors.black.withValues(alpha: 0.88),
                      theme.primary.withValues(alpha: 0.48),
                    ],
                  )
                : null,
            color: _discExpanded ? null : Colors.transparent,
            borderRadius: BorderRadius.circular(32),
            border: _discExpanded ? Border.all(color: Colors.amberAccent.withValues(alpha: 0.65), width: 1.4) : null,
            boxShadow: _discExpanded
                ? const [BoxShadow(color: Colors.black54, blurRadius: 14, offset: Offset(0, 6))]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_discExpanded) ...[
                SizedBox(
                  width: 192,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          _LiveMicBars(level: isPlaying ? 0.85 : 0.12, anim: _micWaveCtrl),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _audioTrackTitle.isNotEmpty ? _audioTrackTitle : 'Music Playing',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11.5),
                            ),
                          ),
                          if (_isModerator(app))
                            InkWell(
                              onTap: () {
                                _scheduleDiscCollapse();
                                _openOnlineMusicSearchSheet(app);
                              },
                              child: const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 3),
                                child: Icon(Icons.library_music_rounded, color: Colors.cyanAccent, size: 16),
                              ),
                            ),
                          InkWell(
                            onTap: () async {
                              _discCollapseTimer?.cancel();
                              await _videoCtrl?.pause();
                              _audioDiscCtrl.stop();
                              _edgeSpectrumCtrl.stop();
                              if (_isModerator(app)) {
                                unawaited(_rt.emitWithAck('media:action', {
                                  'roomId': widget.roomSummary.id,
                                  'action': 'stop',
                                }));
                              }
                              if (mounted) {
                                setState(() {
                                  _currentMediaUrl = '';
                                  _discExpanded = false;
                                  _audioPlayerMode = false;
                                });
                              }
                            },
                            child: const Padding(
                              padding: EdgeInsets.only(left: 2),
                              child: Icon(Icons.close_rounded, color: Colors.redAccent, size: 16),
                            ),
                          ),
                        ],
                      ),
                      if (_isModerator(app))
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            InkWell(
                              onTap: () {
                                _scheduleDiscCollapse();
                                _stepAudioTrack(app, -1);
                              },
                              child: const Icon(Icons.skip_previous_rounded, color: Colors.white, size: 20),
                            ),
                            InkWell(
                              onTap: () {
                                _scheduleDiscCollapse();
                                _seekAudioBy(-10000);
                              },
                              child: const Icon(Icons.replay_10_rounded, color: Colors.white70, size: 18),
                            ),
                            InkWell(
                              onTap: () async {
                                _scheduleDiscCollapse();
                                if (ctrl == null) return;
                                if (ctrl.value.isPlaying) {
                                  await ctrl.pause();
                                  _audioDiscCtrl.stop();
                                  _edgeSpectrumCtrl.stop();
                                  unawaited(_rt.emitWithAck('media:action', {
                                    'roomId': widget.roomSummary.id,
                                    'action': 'pause',
                                  }));
                                } else {
                                  await ctrl.play();
                                  _audioDiscCtrl.repeat();
                                  _edgeSpectrumCtrl.repeat();
                                  unawaited(_rt.emitWithAck('media:action', {
                                    'roomId': widget.roomSummary.id,
                                    'action': 'play',
                                    'mediaType': 'audio',
                                  }));
                                }
                                if (mounted) setState(() {});
                              },
                              child: Icon(
                                isPlaying ? Icons.pause_circle_filled_rounded : Icons.play_circle_filled_rounded,
                                color: Colors.amberAccent,
                                size: 26,
                              ),
                            ),
                            InkWell(
                              onTap: () {
                                _scheduleDiscCollapse();
                                _seekAudioBy(10000);
                              },
                              child: const Icon(Icons.forward_10_rounded, color: Colors.white70, size: 18),
                            ),
                            InkWell(
                              onTap: () {
                                _scheduleDiscCollapse();
                                _stepAudioTrack(app, 1);
                              },
                              child: const Icon(Icons.skip_next_rounded, color: Colors.white, size: 20),
                            ),
                          ],
                        ),
                      SizedBox(
                        height: 20,
                        child: Row(
                          children: [
                            const Icon(Icons.volume_down_rounded, color: Colors.white70, size: 14),
                            Expanded(
                              child: SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  trackHeight: 2,
                                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                                ),
                                child: Slider(
                                  value: _movieVolume,
                                  min: 0.0,
                                  max: 1.0,
                                  onChanged: (v) async {
                                    _scheduleDiscCollapse();
                                    setState(() => _movieVolume = v);
                                    await _videoCtrl?.setVolume(v);
                                  },
                                ),
                              ),
                            ),
                            const Icon(Icons.volume_up_rounded, color: Colors.white70, size: 14),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
              ],
              GestureDetector(
                onTap: () {
                  setState(() => _discExpanded = !_discExpanded);
                  if (_discExpanded) {
                    _scheduleDiscCollapse();
                  } else {
                    _discCollapseTimer?.cancel();
                  }
                },
                child: AnimatedBuilder(
                  animation: _micWaveCtrl,
                  builder: (_, child) {
                    final pulse = isPlaying ? (1.0 + _micWaveCtrl.value * 0.14) : 1.0;
                    return Container(
                      padding: const EdgeInsets.all(2.5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.amberAccent.withValues(alpha: isPlaying ? 0.65 : 0.2),
                            blurRadius: isPlaying ? 14 * pulse : 5,
                            spreadRadius: isPlaying ? 2.5 : 0,
                          ),
                        ],
                      ),
                      child: Transform.scale(scale: pulse, child: child),
                    );
                  },
                  child: RotationTransition(
                    turns: _audioDiscCtrl,
                    child: CircleAvatar(
                      radius: 22,
                      backgroundColor: Colors.black,
                      backgroundImage: safeAvatarProvider(_audioTrackArtUrl),
                      child: safeAvatarProvider(_audioTrackArtUrl) == null
                          ? const Icon(Icons.album_rounded, color: Colors.amberAccent, size: 28)
                          : Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: Colors.black,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.amberAccent, width: 1.5),
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOnlineAudioPlayerCard(AppState app, MastiTheme theme, VideoPlayerController ctrl) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [theme.primary.withValues(alpha: 0.5), const Color(0xFF1A0F32), Colors.black],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(16, 40, 16, 44),
      child: Row(
        children: [
          SizedBox(width: 1, height: 1, child: VideoPlayer(ctrl)),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: _audioTrackArtUrl.isNotEmpty
                ? Image.network(_audioTrackArtUrl, width: 78, height: 78, fit: BoxFit.cover)
                : Container(
                    width: 78,
                    height: 78,
                    color: theme.primary.withValues(alpha: 0.4),
                    child: const Icon(Icons.music_note_rounded, color: Colors.amberAccent, size: 40),
                  ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _audioTrackTitle.isNotEmpty ? _audioTrackTitle : 'Online Audio Stream',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 3),
                Text(
                  _audioTrackArtist.isNotEmpty ? _audioTrackArtist : 'MastiPlay Music',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _LiveMicBars(level: ctrl.value.isPlaying ? 0.85 : 0.1, anim: _micWaveCtrl),
                    if (_isModerator(app)) ...[
                      const SizedBox(width: 8),
                      ActionChip(
                        avatar: const Icon(Icons.search, size: 15, color: Colors.amberAccent),
                        label: const Text('Search Song', style: TextStyle(fontSize: 11)),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _openOnlineMusicSearchSheet(app),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _openDirectPhoneVideoSheet(AppState app) async {
    if (!_isModerator(app)) return;
    try {
      await Permission.videos.request();
    } catch (_) {}
    final videos = await app.native.scanPhoneVideos();
    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.64,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Phone Videos (Direct In-App Player)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  TextButton.icon(
                    icon: const Icon(Icons.folder_open),
                    label: const Text('Browse Files'),
                    onPressed: () async {
                      Navigator.pop(ctx);
                      final uri = await app.native.pickLocalVideoUri();
                      if (uri != null && uri.isNotEmpty) {
                        await _switchMovieSource(uri, isContentUri: uri.startsWith('content://'));
                      }
                    },
                  ),
                ],
              ),
              const Text(
                'Plays directly inside MastiPlay without any external PlayIt prompt.',
                style: TextStyle(color: Colors.greenAccent, fontSize: 11),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: videos.isEmpty
                    ? Center(
                        child: FilledButton.icon(
                          icon: const Icon(Icons.video_library),
                          label: const Text('Choose Video File Directly'),
                          onPressed: () async {
                            Navigator.pop(ctx);
                            final uri = await app.native.pickLocalVideoUri();
                            if (uri != null && uri.isNotEmpty) {
                              await _switchMovieSource(uri, isContentUri: uri.startsWith('content://'));
                            }
                          },
                        ),
                      )
                    : ListView.builder(
                        itemCount: videos.length,
                        itemBuilder: (_, i) {
                          final v = videos[i];
                          return ListTile(
                            leading: const CircleAvatar(child: Icon(Icons.movie_rounded, color: Colors.amberAccent)),
                            title: Text(v['title']?.toString() ?? 'Video', maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text('${v['durationSec'] ?? 0}s • Ready to play'),
                            trailing: const Icon(Icons.play_arrow_rounded, color: Colors.amberAccent),
                            onTap: () async {
                              Navigator.pop(ctx);
                              await _switchMovieSource(v['localPath'].toString());
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openOnlineMusicSearchSheet(AppState app) {
    if (!_isModerator(app)) return;
    final searchCtrl = TextEditingController();
    List<Map<String, dynamic>> tracks = [];
    bool loading = true;
    bool initialized = false;
    final Set<String> downloadingIds = {};

    Future<void> runSearch(StateSetter setSheetState, String query) async {
      setSheetState(() => loading = true);
      final results = await app.searchOnlineMusic(query);
      if (mounted) {
        setSheetState(() {
          tracks = results;
          loading = false;
        });
      }
    }

    Widget buildTrackRow(BuildContext ctx, StateSetter setSheetState, Map<String, dynamic> t, List<Map<String, dynamic>> list, int idx, {bool showDelete = false}) {
      final state = ctx.watch<AppState>();
      final id = t['id']?.toString() ?? '';
      final art = t['artworkUrl']?.toString() ?? '';
      final title = t['title']?.toString() ?? 'Track';
      final artist = t['artist']?.toString() ?? '';
      final badge = t['badge']?.toString() ?? 'MP3';
      final isDl = state.isSongDownloaded(id);
      final isBusy = downloadingIds.contains(id);

      return ListTile(
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: art.isNotEmpty
              ? Image.network(art, width: 42, height: 42, fit: BoxFit.cover)
              : const CircleAvatar(child: Icon(Icons.music_note_rounded)),
        ),
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
        subtitle: Text('$artist • $badge', maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showDelete)
              IconButton(
                tooltip: 'Delete saved song',
                icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                onPressed: () async {
                  await state.removeDownloadedSong(id);
                  setSheetState(() {});
                },
              )
            else
              IconButton(
                tooltip: isDl ? 'Saved Offline' : 'Download Song Offline',
                icon: isBusy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : Icon(
                        isDl ? Icons.offline_pin_rounded : Icons.download_for_offline_outlined,
                        color: isDl ? Colors.greenAccent : Colors.cyanAccent,
                        size: 22,
                      ),
                onPressed: (isDl || isBusy)
                    ? null
                    : () async {
                        setSheetState(() => downloadingIds.add(id));
                        final msg = await state.downloadSongOffline(t);
                        setSheetState(() => downloadingIds.remove(id));
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                        }
                      },
              ),
            IconButton(
              icon: const Icon(Icons.play_circle_fill, color: Colors.amberAccent, size: 28),
              onPressed: () async {
                Navigator.pop(ctx);
                await _playAudioTrack(state, t, playlist: list, index: idx);
              },
            ),
          ],
        ),
      );
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DefaultTabController(
        length: 4,
        child: StatefulBuilder(
          builder: (ctx, setSheetState) {
            final state = ctx.watch<AppState>();
            if (!initialized) {
              initialized = true;
              runSearch(setSheetState, 'hindi bollywood hits');
              () async {
                try {
                  final a = await Permission.audio.request();
                  if (!a.isGranted) {
                    await Permission.storage.request();
                  }
                } catch (_) {
                  try {
                    await Permission.storage.request();
                  } catch (_) {}
                }
                await state.refreshPhoneMusicLibrary();
                if (ctx.mounted) setSheetState(() {});
              }();
            }
            return SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.78,
              child: Padding(
                padding: EdgeInsets.fromLTRB(14, 12, 14, MediaQuery.of(ctx).viewInsets.bottom + 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'MastiPlay Music Player (Global + Offline)',
                      style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, color: Colors.amberAccent),
                    ),
                    const SizedBox(height: 6),
                    const TabBar(
                      isScrollable: true,
                      tabs: [
                        Tab(text: 'Search & New'),
                        Tab(text: 'Downloaded'),
                        Tab(text: 'Phone Music'),
                        Tab(text: 'Recent'),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: TabBarView(
                        children: [
                          Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: searchCtrl,
                                      textInputAction: TextInputAction.search,
                                      onSubmitted: (v) => runSearch(setSheetState, v),
                                      decoration: const InputDecoration(
                                        hintText: 'Hindi, Mewati, Urdu Nazam, Punjabi, Old/New...',
                                        prefixIcon: Icon(Icons.search),
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  FilledButton(
                                    onPressed: () => runSearch(setSheetState, searchCtrl.text),
                                    child: const Text('Search'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Expanded(
                                child: loading
                                    ? const Center(child: CircularProgressIndicator())
                                    : (tracks.isEmpty
                                        ? const Center(child: Text('No songs found — try another keyword.'))
                                        : ListView.builder(
                                            itemCount: tracks.length,
                                            itemBuilder: (_, i) => buildTrackRow(ctx, setSheetState, tracks[i], tracks, i),
                                          )),
                              ),
                            ],
                          ),
                          state.downloadedSongs.isEmpty
                              ? const Center(
                                  child: Text(
                                    'No downloaded songs yet.\nTap the Download icon on any song in Search to save offline permanently!',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: Colors.white60, fontSize: 12),
                                  ),
                                )
                              : ListView.builder(
                                  itemCount: state.downloadedSongs.length,
                                  itemBuilder: (_, i) => buildTrackRow(
                                    ctx,
                                    setSheetState,
                                    state.downloadedSongs[i],
                                    state.downloadedSongs,
                                    i,
                                    showDelete: true,
                                  ),
                                ),
                          Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Expanded(
                                    child: Text(
                                      'Privacy Mode: Scans ONLY /Music & /Download (never calls/voice logs).',
                                      style: TextStyle(color: Colors.greenAccent, fontSize: 11),
                                    ),
                                  ),
                                  TextButton.icon(
                                    icon: const Icon(Icons.refresh, size: 16),
                                    label: const Text('Scan'),
                                    onPressed: () async {
                                      bool granted = false;
                                      try {
                                        final a = await Permission.audio.request();
                                        granted = a.isGranted;
                                        if (!granted) {
                                          final s = await Permission.storage.request();
                                          granted = s.isGranted;
                                        }
                                      } catch (_) {
                                        try {
                                          final s = await Permission.storage.request();
                                          granted = s.isGranted;
                                        } catch (_) {}
                                      }
                                      await state.refreshPhoneMusicLibrary();
                                      if (ctx.mounted) setSheetState(() {});
                                      if (mounted && state.phoneLibrarySongs.isEmpty) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              granted
                                                  ? 'No MP3/audio songs found in Music or Downloads folders.'
                                                  : 'Please allow Audio/Storage permission to view Phone Music.',
                                            ),
                                            action: granted
                                                ? null
                                                : SnackBarAction(
                                                    label: 'Settings',
                                                    onPressed: () => openAppSettings(),
                                                  ),
                                          ),
                                        );
                                      }
                                    },
                                  ),
                                ],
                              ),
                              Expanded(
                                child: state.phoneLibrarySongs.isEmpty
                                    ? const Center(
                                        child: Text(
                                          'No MP3s found in /Music or /Download yet.\nTap Scan after granting Audio permission.',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(color: Colors.white60, fontSize: 12),
                                        ),
                                      )
                                    : ListView.builder(
                                        itemCount: state.phoneLibrarySongs.length,
                                        itemBuilder: (_, i) => buildTrackRow(
                                          ctx,
                                          setSheetState,
                                          state.phoneLibrarySongs[i],
                                          state.phoneLibrarySongs,
                                          i,
                                        ),
                                      ),
                              ),
                            ],
                          ),
                          state.recentSongs.isEmpty
                              ? const Center(
                                  child: Text(
                                    'Songs you play will appear here for instant replay.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: Colors.white60, fontSize: 12),
                                  ),
                                )
                              : ListView.builder(
                                  itemCount: state.recentSongs.length,
                                  itemBuilder: (_, i) => buildTrackRow(ctx, setSheetState, state.recentSongs[i], state.recentSongs, i),
                                ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildReadyMediaChooser(AppState app, MastiTheme theme) {
    final canMod = _isModerator(app);
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF1E1338), Color(0xFF0E091B)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _videoError ?? (canMod
                    ? 'Watch YouTube, Phone Video, or Screen Share together'
                    : 'Waiting for Host / Admin to start room media'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _videoError != null ? Colors.amberAccent : Colors.white70,
                  fontSize: 12,
                ),
              ),
              if (canMod) ...[
                const SizedBox(height: 10),
                Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
                    icon: const Icon(Icons.ondemand_video_rounded, size: 18),
                    label: const Text('YouTube (480p)'),
                    onPressed: () => setState(() {
                      _youtubeWebUrl = 'https://m.youtube.com';
                      _liveTvMode = false;
                      _youtubeMode = true;
                      _audioPlayerMode = false;
                      _videoModeEnabled = true;
                      _isScreenSharing = false;
                    }),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: Colors.deepPurple),
                    icon: const Icon(Icons.movie_filter_rounded, size: 18),
                    label: const Text('Online Movies & URL'),
                    onPressed: () => _openOnlineMoviesSheet(app),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: Colors.teal),
                    icon: const Icon(Icons.live_tv_rounded, size: 18),
                    label: const Text('Live TV Mode'),
                    onPressed: () => _openLiveTvModeSheet(app),
                  ),
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.music_note_rounded, size: 18, color: Colors.amberAccent),
                    label: const Text('Audio Player'),
                    onPressed: () => _openOnlineMusicSearchSheet(app),
                  ),
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.video_library, size: 18),
                    label: const Text('Phone Video'),
                    onPressed: () => _openDirectPhoneVideoSheet(app),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.screen_share_rounded, size: 18),
                    label: const Text('Share Screen'),
                    onPressed: () async {
                      final ok = await _rt.startScreenShare(widget.roomSummary.id, app.user!.id);
                      if (mounted) {
                        setState(() {
                          _isScreenSharing = ok;
                          if (ok) _youtubeMode = false;
                        });
                      }
                    },
                  ),
                ],
              ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSeatStage(AppState app, MastiTheme theme, MastiUser user) {
    final visibleCount = _activeSeatCount.clamp(2, 20);
    final sz = MediaQuery.sizeOf(context);
    final compactRatio = sz.height < 720 ? 1.06 : (sz.width > 560 ? 1.18 : 0.98);

    return Container(
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 2),
      color: Colors.transparent,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (visibleCount == 2)
            _buildCoupleDualSeats(app, theme, user)
          else ...[
            // Top Row: Owner Mic (Seat 0 - unnumbered) + Optional Super Admin VIP Seat (Seat 1 - Bubble-free Transparent)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _buildSingleSeatTile(app, theme, user, 0, large: true),
                  if (_superAdminSeatEnabled) ...[
                    const SizedBox(width: 10),
                    _buildSingleSeatTile(app, theme, user, 1, large: true),
                  ],
                ],
              ),
            ),
            // Public Numbered Guest/Admin Seats: 1 .. visibleCount (indices 2 .. 2 + visibleCount - 1)
            GridView.builder(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: visibleCount,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: visibleCount <= 4 ? visibleCount : 5,
                mainAxisSpacing: 4,
                crossAxisSpacing: 6,
                childAspectRatio: compactRatio,
              ),
              itemBuilder: (_, idx) => _buildSingleSeatTile(app, theme, user, idx + 2, large: false),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCoupleDualSeats(AppState app, MastiTheme theme, MastiUser user) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 14),
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
      child: CustomPaint(
        painter: _CoupleGiantHeartPainter(
          pulse: _micWaveCtrl.value,
          color: theme.accent,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildSingleSeatTile(app, theme, user, 0, large: true),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedBuilder(
                      animation: _micWaveCtrl,
                      builder: (_, _) => Transform.scale(
                        scale: 0.96 + _micWaveCtrl.value * 0.22,
                        child: const Icon(Icons.favorite_rounded, color: Color(0xFFFF3377), size: 32),
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'COUPLE',
                      style: TextStyle(color: Colors.pinkAccent, fontSize: 8.5, fontWeight: FontWeight.w800, letterSpacing: 1.2),
                    ),
                  ],
                ),
              ),
              _buildSingleSeatTile(app, theme, user, _superAdminSeatEnabled ? 1 : 2, large: true),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSingleSeatTile(AppState app, MastiTheme theme, MastiUser user, int idx, {required bool large}) {
    final seat = idx < _seats.length ? _seats[idx] : SeatInfo(seatIndex: idx);
    final occupied = seat.userId != null;
    final isMe = seat.userId == user.id;
    final frameColor = _resolveFrameColor(seat.activeFrameId, app, isMe, theme);
    final avatarRadius = large ? 28.0 : 16.5;

    return ValueListenableBuilder<double>(
      valueListenable: _micLevelNotifier,
      builder: (_, micLvl, _) {
        final remoteSpeaking = seat.userId != null &&
            (_remoteSpeakerActiveUntil[seat.userId] ?? 0) > DateTime.now().millisecondsSinceEpoch;
        final isSpeakingNow = occupied && !seat.isMuted && (isMe ? micLvl > 0.025 : (seat.isSpeaking || remoteSpeaking));
        return Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                // Tap on DP/Avatar -> Sit on empty seat OR Open Profile Modal (NEVER mutes mic!)
                GestureDetector(
                  onTap: () => occupied
                      ? _onSeatDpTapped(app, seat, idx)
                      : (_isModerator(app)
                          ? _openEmptySeatMenuSheet(app, user, idx, seat)
                          : _sitOnEmptySeat(app, user, idx, seat)),
                  onLongPress: !occupied && _isModerator(app)
                      ? () => _openEmptySeatMenuSheet(app, user, idx, seat)
                      : null,
                  child: isSpeakingNow
                      ? AnimatedBuilder(
                          animation: _micWaveCtrl,
                          builder: (_, _) {
                            final glowSpread = 4.0 + _micWaveCtrl.value * 5.0;
                            return _buildSeatAvatarBody(
                              idx: idx,
                              occupied: occupied,
                              large: large,
                              avatarRadius: avatarRadius,
                              frameColor: frameColor,
                              glowSpread: glowSpread,
                              isSpeakingNow: true,
                              seat: seat,
                              isMe: isMe,
                              user: user,
                              theme: theme,
                            );
                          },
                        )
                      : _buildSeatAvatarBody(
                          idx: idx,
                          occupied: occupied,
                          large: large,
                          avatarRadius: avatarRadius,
                          frameColor: frameColor,
                          glowSpread: 0.0,
                          isSpeakingNow: false,
                          seat: seat,
                          isMe: isMe,
                          user: user,
                          theme: theme,
                        ),
                ),
                // Reaction Emoji / Hologram Toon — strictly aligned & clipped inside User's circular DP frame above Name
                if (_seatEmojis[idx] != null || (isMe && _seatReactionEmoji != null))
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Center(
                        child: SizedBox(
                          width: avatarRadius * 2,
                          height: avatarRadius * 2,
                          child: ClipOval(
                            child: Builder(
                              builder: (_) {
                                final em = _seatEmojis[idx] ?? _seatReactionEmoji!;
                                if (em.startsWith('SRV:')) {
                                  return Container(
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.black.withValues(alpha: 0.34),
                                    ),
                                    padding: EdgeInsets.all(large ? 2.5 : 1.5),
                                    alignment: Alignment.center,
                                    child: _buildAnimatedStickerWidget(
                                      app,
                                      em,
                                      size: avatarRadius * 1.92,
                                    ).animate().scale(
                                          begin: const Offset(0.72, 0.72),
                                          duration: const Duration(milliseconds: 240),
                                          curve: Curves.easeOutBack,
                                        ),
                                  );
                                }
                                if (em.startsWith('HOLO:')) {
                                  return Container(
                                    color: const Color(0xE8070314),
                                    alignment: Alignment.center,
                                    child: HoloToonEmoji(
                                      code: em,
                                      size: avatarRadius * 2,
                                      zoomScale: app.holoEmojiScale,
                                    ),
                                  );
                                }
                                return Container(
                                  color: Colors.black.withValues(alpha: 0.25),
                                  alignment: Alignment.center,
                                  child: AnimatedReactionGlyph(
                                    emoji: em,
                                    size: large ? 34 : 21,
                                    showAura: true,
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                // Quiet muted dot only; unmuted talking uses the glowing Animated Speaking Ring around DP
                if (occupied && seat.isMuted)
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: Colors.redAccent.withValues(alpha: 0.92),
                          shape: BoxShape.circle,
                          boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 4, offset: Offset(0, 1))],
                        ),
                        child: Icon(Icons.mic_off_rounded, size: large ? 10 : 8, color: Colors.white),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              occupied
                  ? (idx == 0
                      ? '👑 ${seat.displayName ?? "Owner"}'
                      : (idx == 1
                          ? '⭐ ${seat.displayName ?? "Super Admin"}'
                          : '${_superAdmins.contains(seat.userId) ? "⭐ " : (_normalAdmins.contains(seat.userId) ? "🛡️ " : "")}${seat.displayName ?? "User"}'))
                  : (idx == 0
                      ? '👑 Owner'
                      : (idx == 1
                          ? '⭐ Super Admin'
                          : ((seat.isLocked || seat.preMuted) ? 'Locked ${idx - 1}' : '${idx - 1}'))),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: occupied
                    ? Colors.white
                    : (idx == 0 ? Colors.amberAccent : (idx == 1 ? Colors.cyanAccent : Colors.white70)),
                fontSize: large ? 12 : 9.5,
                fontWeight: (occupied || idx <= 1) ? FontWeight.bold : FontWeight.w500,
              ),
            ),
            if (occupied && seat.mastiId != null)
              Text(
                seat.mastiId!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: theme.accent.withValues(alpha: 0.85), fontSize: 7.5),
              ),
          ],
        );
      },
    );
  }

  Color _resolveFrameColor(String? frameId, AppState app, bool isMe, MastiTheme theme) {
    final targetId = isMe ? app.user!.activeFrameId : (frameId ?? 'frame_starter_glow');
    final match = app.dpFrames.where((f) => f.id == targetId);
    if (match.isNotEmpty) return match.first.previewColor;
    return theme.accent;
  }

  Future<void> _sitOnEmptySeat(AppState app, MastiUser user, int idx, SeatInfo seat) async {
    if (seat.isLocked && !_isModerator(app)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Seat ${idx > 1 ? idx - 1 : idx} is locked by Room Admin.')),
        );
      }
      return;
    }
    if (idx == 0 && user.id != widget.roomSummary.ownerId) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Owner Mic is reserved exclusively for the Room Owner!')),
        );
      }
      return;
    }
    if (idx == 1) {
      if (!_superAdminSeatEnabled) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Super Admin VIP seat is currently turned off.')),
          );
        }
        return;
      }
      if (!_superAdmins.contains(user.id)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Only Super Admins can sit on this VIP seat (normal Admins & guests use Seats 1-10).')),
          );
        }
        return;
      }
    }
    final previousSeats = List<SeatInfo>.from(_seats);
    final previousMicMuted = _micMuted;
    final previousWantedSeat = _wantedSeatIndex;
    final wasAlreadySeated = _isMeSeated(user.id);
    final lockedMuted = seat.preMuted;
    _seatOpInFlight = true;
    _wantedSeatIndex = idx;
    try {
      setState(() {
        for (var i = 0; i < _seats.length; i++) {
          if (_seats[i].userId == user.id) {
            _seats[i] = SeatInfo(seatIndex: i, preMuted: _seats[i].preMuted);
          }
        }
        if (lockedMuted) {
          _micMuted = true;
        } else if (!wasAlreadySeated) {
          // Freshly sitting down from Audience -> automatically activate mic for 2-way voice talk
          _micMuted = false;
        }
        _seats[idx] = SeatInfo(
          seatIndex: idx,
          userId: user.id,
          mastiId: user.mastiId,
          displayName: user.displayName,
          avatarUrl: user.avatarUrl,
          activeFrameId: user.activeFrameId,
          frameLevel: user.frameLevels[user.activeFrameId] ?? 1,
          isMuted: lockedMuted ? true : _micMuted,
          preMuted: lockedMuted,
          isSpeakerOn: _speakerOn,
          voiceChanger: _voiceChanger,
          noiseCancellation: _noiseCancellation,
        );
      });
      if (lockedMuted || _micMuted) {
        await _releaseMicCompletely(app);
      } else {
        final ok = await _activateSeatMicHardware(app, user);
        if (!ok && mounted) {
          setState(() {
            _micMuted = true;
            _seats[idx] = SeatInfo(
              seatIndex: idx,
              userId: user.id,
              mastiId: user.mastiId,
              displayName: user.displayName,
              avatarUrl: user.avatarUrl,
              activeFrameId: user.activeFrameId,
              frameLevel: user.frameLevels[user.activeFrameId] ?? 1,
              isMuted: true,
              preMuted: lockedMuted,
              isSpeakerOn: _speakerOn,
              voiceChanger: _voiceChanger,
              noiseCancellation: _noiseCancellation,
            );
          });
        }
      }
      final sendAvatarSeat = !user.avatarUrl.startsWith('data:') || user.avatarUrl.length <= 16384;
      var ack = await _rt.emitWithAck('seat:take', {
        'roomId': widget.roomSummary.id,
        'userId': user.id,
        'seatIndex': idx,
        'mastiId': user.mastiId,
        'displayName': user.displayName,
        if (sendAvatarSeat) 'avatarUrl': user.avatarUrl,
        'deviceId': app.deviceId,
      });
      if (ack == null) {
        try {
          final rest = await app.api.postJson(
            '/rooms/${Uri.encodeComponent(widget.roomSummary.id)}/seats/take',
            {
              'userId': user.id,
              'seatIndex': idx,
              'mastiId': user.mastiId,
              'displayName': user.displayName,
              if (sendAvatarSeat) 'avatarUrl': user.avatarUrl,
              'deviceId': app.deviceId,
            },
          );
          ack = Map<String, dynamic>.from(rest);
          unawaited(_syncRoomPresenceAndJoin(app, user));
        } catch (_) {}
      }
      final resolvedAck = ack;
      if (resolvedAck != null && resolvedAck['ok'] == true && resolvedAck['seats'] is List && mounted) {
        setState(() {
          final parsed = (resolvedAck['seats'] as List)
              .map((e) => SeatInfo.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList();
          while (parsed.length < 22) {
            parsed.add(SeatInfo(seatIndex: parsed.length));
          }
          _seats = parsed;
        });
      } else if (mounted) {
        _wantedSeatIndex = previousWantedSeat;
        setState(() {
          _seats = previousSeats;
          _micMuted = previousMicMuted;
        });
        if (_micMuted || !_isMeSeated(user.id)) {
          await _releaseMicCompletely(app);
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(resolvedAck?['error']?.toString() ?? 'Seat shift did not reach server — try again')),
          );
        }
      }
      final seatedIds = _seats.where((s) => s.userId != null).map((s) => s.userId!).toList();
      await _rt.syncSeatVoicePeers(user.id, widget.roomSummary.id, seatedIds);
    } finally {
      _seatOpInFlight = false;
    }
  }

  Future<void> _toggleEmptySeatPreMute(AppState app, int idx, SeatInfo seat) async {
    final nextPreMute = !seat.preMuted;
    setState(() {
      _seats[idx] = SeatInfo(
        seatIndex: idx,
        preMuted: nextPreMute,
        isMuted: nextPreMute,
        isLocked: seat.isLocked,
      );
    });
    await _rt.emitWithAck('seat:premute', {
      'roomId': widget.roomSummary.id,
      'actorId': app.user!.id,
      'seatIndex': idx,
      'preMuted': nextPreMute,
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(nextPreMute ? 'Seat ${idx > 1 ? idx - 1 : idx} pre-muted (Admin unlock required)' : 'Seat ${idx > 1 ? idx - 1 : idx} mic unlocked')),
      );
    }
  }

  Future<void> _toggleEmptySeatLock(AppState app, int idx, SeatInfo seat) async {
    final nextLock = !seat.isLocked;
    setState(() {
      _seats[idx] = SeatInfo(
        seatIndex: idx,
        preMuted: seat.preMuted,
        isMuted: seat.isMuted,
        isLocked: nextLock,
      );
    });
    await _rt.emitWithAck('seat:lock', {
      'roomId': widget.roomSummary.id,
      'actorId': app.user!.id,
      'seatIndex': idx,
      'isLocked': nextLock,
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(nextLock ? '🔒 Seat ${idx > 1 ? idx - 1 : idx} locked (Admin only)' : '🔓 Seat ${idx > 1 ? idx - 1 : idx} unlocked for everyone')),
      );
    }
  }

  void _openEmptySeatMenuSheet(AppState app, MastiUser user, int idx, SeatInfo seat) {
    final label = idx == 0 ? 'Owner Seat' : (idx == 1 ? 'VIP Super Admin Seat' : 'Seat ${idx - 1}');
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF140D2A),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$label Controls (Moderator)',
                style: const TextStyle(color: Colors.amberAccent, fontSize: 15, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(Icons.event_seat_rounded, color: Colors.cyanAccent),
                title: const Text('Sit on This Mic', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _sitOnEmptySeat(app, user, idx, seat);
                },
              ),
              ListTile(
                leading: Icon(seat.preMuted ? Icons.mic_rounded : Icons.mic_off_rounded, color: seat.preMuted ? Colors.greenAccent : Colors.orangeAccent),
                title: Text(
                  seat.preMuted ? 'Unmute Empty Seat Mic (Allow Talking)' : 'Mute Empty Seat Mic (Pre-Mute ON)',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _toggleEmptySeatPreMute(app, idx, seat);
                },
              ),
              ListTile(
                leading: Icon(seat.isLocked ? Icons.lock_open_rounded : Icons.lock_rounded, color: seat.isLocked ? Colors.greenAccent : Colors.redAccent),
                title: Text(
                  seat.isLocked ? 'Unlock Seat (Let Users Sit)' : 'Lock Seat (Block Normal Users)',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _toggleEmptySeatLock(app, idx, seat);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openRoomNoticePopup(AppState app, MastiTheme theme) async {
    await openRoomNoticeSheet(
      context: context,
      roomTitle: _roomTitle,
      currentNotice: _roomNotice,
      currentFont: _roomNoticeFont,
      updatedBy: _roomNoticeUpdatedBy,
      canEdit: _isModerator(app),
      accentColor: theme.accent,
      onSave: (text, font) async {
        final ack = await _rt.emitWithAck('room:update_notice', {
          'roomId': widget.roomSummary.id,
          'actorId': app.user?.id,
          'notice': text,
          'noticeFont': font,
        });
        if (ack?['ok'] == true && mounted) {
          setState(() {
            _roomNotice = ack?['notice']?.toString() ?? text;
            _roomNoticeFont = ack?['noticeFont']?.toString() ?? font;
            _roomNoticeUpdatedBy = ack?['noticeUpdatedBy']?.toString() ?? (app.user?.displayName ?? '');
          });
        }
      },
    );
  }

  Future<void> _onMicBadgeTapped(AppState app, SeatInfo seat, int idx) async {
    final isMe = seat.userId == app.user!.id;
    if (isMe) {
      if (seat.preMuted && !_isModerator(app)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Seat mic is locked by Admin. Ask an Admin to unmute.')),
        );
        return;
      }
      setState(() {
        _micMuted = !_micMuted;
        _seats[idx] = SeatInfo(
          seatIndex: idx,
          userId: seat.userId,
          mastiId: seat.mastiId,
          displayName: seat.displayName,
          avatarUrl: seat.avatarUrl,
          activeFrameId: seat.activeFrameId,
          frameLevel: seat.frameLevel,
          isMuted: _micMuted,
          preMuted: seat.preMuted,
          isSpeakerOn: _speakerOn,
          voiceChanger: _voiceChanger,
          noiseCancellation: _noiseCancellation,
        );
      });
      if (_micMuted) {
        await _releaseMicCompletely(app);
      } else {
        final ok = await _activateSeatMicHardware(app, app.user!);
        if (!ok && mounted) {
          setState(() {
            _micMuted = true;
            _seats[idx] = SeatInfo(
              seatIndex: idx,
              userId: seat.userId,
              mastiId: seat.mastiId,
              displayName: seat.displayName,
              avatarUrl: seat.avatarUrl,
              activeFrameId: seat.activeFrameId,
              frameLevel: seat.frameLevel,
              isMuted: true,
              preMuted: seat.preMuted,
              isSpeakerOn: _speakerOn,
              voiceChanger: _voiceChanger,
              noiseCancellation: _noiseCancellation,
            );
          });
        }
        final seatedIds = _seats.where((s) => s.userId != null).map((s) => s.userId!).toList();
        await _rt.syncSeatVoicePeers(app.user!.id, widget.roomSummary.id, seatedIds);
      }
      await _rt.emitWithAck('seat:audio_state', {
        'roomId': widget.roomSummary.id,
        'userId': app.user!.id,
        'isMuted': _micMuted,
      });
    } else if (_isModerator(app)) {
      final nextMute = !seat.isMuted;
      setState(() {
        _seats[idx] = SeatInfo(
          seatIndex: idx,
          userId: seat.userId,
          mastiId: seat.mastiId,
          displayName: seat.displayName,
          avatarUrl: seat.avatarUrl,
          activeFrameId: seat.activeFrameId,
          frameLevel: seat.frameLevel,
          isMuted: nextMute,
          preMuted: seat.preMuted,
        );
      });
      await _rt.emitWithAck('room:mod_mute', {
        'roomId': widget.roomSummary.id,
        'actorId': app.user!.id,
        'targetUserId': seat.userId,
        'muted': nextMute,
      });
    }
  }

  void _onSeatDpTapped(AppState app, SeatInfo seat, int idx) {
    final isMe = seat.userId == app.user!.id;
    if (isMe) {
      _openMyEditableSeatProfile(app, idx);
    } else {
      _openOtherUserProfileSheet(app, seat, idx);
    }
  }

  void _openMyEditableSeatProfile(AppState app, int idx) {
    final user = app.user!;
    final nameCtrl = TextEditingController(text: user.displayName);
    final dpPresets = [
      '',
      'https://api.dicebear.com/7.x/avataaars/png?seed=${Uri.encodeComponent(user.mastiId)}',
      'https://api.dicebear.com/7.x/avataaars/png?seed=RoyalKing',
      'https://api.dicebear.com/7.x/avataaars/png?seed=QueenMasti',
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('My Seat Profile (${user.mastiId})', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 10),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Edit Display Name', prefixIcon: Icon(Icons.edit)),
                ),
                const SizedBox(height: 12),
                const Text('Change DP Avatar:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ...dpPresets.map((url) {
                      final selected = user.avatarUrl == url;
                      return GestureDetector(
                        onTap: () async {
                          await app.updateFullProfile(avatarUrl: url);
                          if (!mounted) return;
                          final updated = app.user!;
                          setState(() {
                            _seats[idx] = SeatInfo(
                              seatIndex: idx,
                              userId: updated.id,
                              mastiId: updated.mastiId,
                              displayName: updated.displayName,
                              avatarUrl: updated.avatarUrl,
                              activeFrameId: updated.activeFrameId,
                              frameLevel: updated.frameLevels[updated.activeFrameId] ?? 1,
                              isMuted: _micMuted,
                              preMuted: _seats[idx].preMuted,
                              isSpeakerOn: _speakerOn,
                              voiceChanger: _voiceChanger,
                              noiseCancellation: _noiseCancellation,
                            );
                          });
                          final sendAvatar = (!updated.avatarUrl.startsWith('data:') || updated.avatarUrl.length <= 16384);
                          unawaited(_rt.emitWithAck('user:online', {
                            'userId': updated.id,
                            'mastiId': updated.mastiId,
                            'displayName': updated.displayName,
                            if (sendAvatar) 'avatarUrl': updated.avatarUrl,
                            'userProfile': {
                              'id': updated.id,
                              'mastiId': updated.mastiId,
                              'displayName': updated.displayName,
                              if (sendAvatar) 'avatarUrl': updated.avatarUrl,
                              'activeFrameId': updated.activeFrameId,
                              'activeThemeId': updated.activeThemeId,
                              'deviceId': app.deviceId,
                            },
                          }));
                          await _ensureSeatVoiceAliveIfUnmuted(app);
                          if (ctx.mounted) setSheetState(() {});
                        },
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: selected ? Colors.amber : Colors.transparent, width: 2.5),
                          ),
                          child: CircleAvatar(
                            radius: 20,
                            backgroundImage: safeAvatarProvider(url),
                            child: url.isEmpty ? Text(user.displayName.characters.first.toUpperCase()) : null,
                          ),
                        ),
                      );
                    }),
                    ActionChip(
                      avatar: const Icon(Icons.photo_library_rounded, size: 16, color: Colors.amberAccent),
                      label: const Text('Phone Photo DP', style: TextStyle(fontSize: 11)),
                      onPressed: () async {
                        final path = await app.native.pickLocalImagePath();
                        await _ensureSeatVoiceAliveIfUnmuted(app);
                        if (path != null && path.isNotEmpty) {
                          final err = await app.updateFullProfile(localAvatarPath: path);
                          if (!mounted) return;
                          if (err != null) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
                          } else {
                            final updated = app.user!;
                            setState(() {
                              _seats[idx] = SeatInfo(
                                seatIndex: idx,
                                userId: updated.id,
                                mastiId: updated.mastiId,
                                displayName: updated.displayName,
                                avatarUrl: updated.avatarUrl,
                                activeFrameId: updated.activeFrameId,
                                frameLevel: updated.frameLevels[updated.activeFrameId] ?? 1,
                                isMuted: _micMuted,
                                preMuted: _seats[idx].preMuted,
                                isSpeakerOn: _speakerOn,
                                voiceChanger: _voiceChanger,
                                noiseCancellation: _noiseCancellation,
                              );
                            });
                            final sendAvatar = (!updated.avatarUrl.startsWith('data:') || updated.avatarUrl.length <= 16384);
                            unawaited(_rt.emitWithAck('user:online', {
                              'userId': updated.id,
                              'mastiId': updated.mastiId,
                              'displayName': updated.displayName,
                              if (sendAvatar) 'avatarUrl': updated.avatarUrl,
                              'userProfile': {
                                'id': updated.id,
                                'mastiId': updated.mastiId,
                                'displayName': updated.displayName,
                                if (sendAvatar) 'avatarUrl': updated.avatarUrl,
                                'activeFrameId': updated.activeFrameId,
                                'activeThemeId': updated.activeThemeId,
                                'deviceId': app.deviceId,
                              },
                            }));
                            await _ensureSeatVoiceAliveIfUnmuted(app);
                            if (ctx.mounted) setSheetState(() {});
                          }
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text('Change Animated DP Frame:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: app.dpFrames.map((f) {
                    return ChoiceChip(
                      label: Text('${f.name} (${f.format.toUpperCase()})', style: const TextStyle(fontSize: 11)),
                      selected: user.activeFrameId == f.id,
                      onSelected: (_) async {
                        await app.upgradeFrame(f);
                        setSheetState(() {});
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                const Text('VIP Entry Vehicle / Frame:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: app.entryEffects.map((e) {
                    return ChoiceChip(
                      label: Text('${e.emoji} ${e.name}', style: const TextStyle(fontSize: 11)),
                      selected: app.activeEntryId == e.id,
                      onSelected: (_) async {
                        await app.setRoomFxPreferences(entryId: e.id);
                        setSheetState(() {});
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                const Text('Speaking Mic Wave Ring:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: app.micRings.map((r) {
                    return ChoiceChip(
                      label: Text(r.name, style: const TextStyle(fontSize: 11)),
                      selected: app.activeMicRingId == r.id,
                      onSelected: (_) async {
                        await app.setRoomFxPreferences(micRingId: r.id);
                        setSheetState(() {});
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.exit_to_app),
                        label: const Text('Leave Seat'),
                        onPressed: () async {
                          _wantedSeatIndex = null;
                          Navigator.pop(ctx);
                          setState(() => _seats[idx] = SeatInfo(seatIndex: idx, preMuted: _seats[idx].preMuted));
                          await _releaseMicCompletely(app);
                          await _rt.emitWithAck('seat:leave', {'roomId': widget.roomSummary.id, 'userId': user.id});
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () async {
                          await app.updateFullProfile(displayName: nameCtrl.text);
                          if (!mounted) return;
                          final updatedUser = app.user!;
                          setState(() {
                            _seats[idx] = SeatInfo(
                              seatIndex: idx,
                              userId: updatedUser.id,
                              mastiId: updatedUser.mastiId,
                              displayName: updatedUser.displayName,
                              avatarUrl: updatedUser.avatarUrl,
                              activeFrameId: updatedUser.activeFrameId,
                              frameLevel: updatedUser.frameLevels[updatedUser.activeFrameId] ?? 1,
                              isMuted: _micMuted,
                              preMuted: _seats[idx].preMuted,
                              isSpeakerOn: _speakerOn,
                              voiceChanger: _voiceChanger,
                              noiseCancellation: _noiseCancellation,
                            );
                          });
                          if (ctx.mounted) Navigator.pop(ctx);
                          final sendAvatar = (!updatedUser.avatarUrl.startsWith('data:') || updatedUser.avatarUrl.length <= 16384);
                          unawaited(_rt.emitWithAck('user:online', {
                            'userId': updatedUser.id,
                            'mastiId': updatedUser.mastiId,
                            'displayName': updatedUser.displayName,
                            if (sendAvatar) 'avatarUrl': updatedUser.avatarUrl,
                            'userProfile': {
                              'id': updatedUser.id,
                              'mastiId': updatedUser.mastiId,
                              'displayName': updatedUser.displayName,
                              if (sendAvatar) 'avatarUrl': updatedUser.avatarUrl,
                              'activeFrameId': updatedUser.activeFrameId,
                              'activeThemeId': updatedUser.activeThemeId,
                              'deviceId': app.deviceId,
                            },
                          }));
                          await _ensureSeatVoiceAliveIfUnmuted(app);
                        },
                        child: const Text('Save Profile'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openOtherUserProfileSheet(AppState app, SeatInfo seat, int idx) {
    final targetId = seat.userId!;
    final targetName = seat.displayName ?? 'User';
    final canMod = _isModerator(app);
    final isTargetBlocked = _blockedUsers.contains(targetId);
    final displayMastiId = (seat.mastiId ?? targetId).replaceFirst(RegExp(r'^[#@]+'), '');

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Container(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xF51D0F38), Color(0xF80A0516)],
            ),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.55), width: 1.3),
            boxShadow: [
              BoxShadow(color: Colors.amber.withValues(alpha: 0.18), blurRadius: 24, spreadRadius: 2),
            ],
          ),
          padding: EdgeInsets.fromLTRB(18, 16, 18, MediaQuery.paddingOf(ctx).bottom + 18),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [Color(0xFFFFD54F), Color(0xFFFF8F00), Color(0xFFFF4081)],
                      ),
                      boxShadow: [
                        BoxShadow(color: Colors.amberAccent.withValues(alpha: 0.45), blurRadius: 16, spreadRadius: 2),
                      ],
                    ),
                    child: CircleAvatar(
                      radius: 38,
                      backgroundColor: const Color(0xFF28164A),
                      backgroundImage: safeAvatarProvider(seat.avatarUrl),
                      child: safeAvatarProvider(seat.avatarUrl) != null
                          ? null
                          : Text(
                              targetName.characters.first.toUpperCase(),
                              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  targetName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.amberAccent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.4)),
                    ),
                    child: Text(
                      'ID: $displayMastiId • Seat ${idx + 1}',
                      style: const TextStyle(color: Colors.amberAccent, fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.amberAccent.withValues(alpha: 0.18),
                          foregroundColor: Colors.amberAccent,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        icon: Icon(
                          app.isFriendUser(targetId)
                              ? Icons.how_to_reg_rounded
                              : Icons.person_add_alt_1_rounded,
                          size: 18,
                        ),
                        label: Text(
                          app.isFriendUser(targetId) ? 'Friends' : 'Add Friend',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onPressed: () async {
                          final msg = await app.toggleFollowUser(targetId);
                          if (ctx.mounted) setSheetState(() {});
                          if (mounted && msg != null) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          backgroundColor: app.isFollowingUser(targetId)
                              ? Colors.pinkAccent.withValues(alpha: 0.24)
                              : Colors.white.withValues(alpha: 0.10),
                          foregroundColor: app.isFollowingUser(targetId) ? Colors.pinkAccent : Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        icon: Icon(
                          app.isFollowingUser(targetId) ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                          size: 18,
                        ),
                        label: Text(
                          app.isFollowingUser(targetId) ? 'Following' : 'Follow',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onPressed: () async {
                          final msg = await app.toggleFollowUser(targetId);
                          if (ctx.mounted) setSheetState(() {});
                          if (mounted && msg != null) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.cyanAccent,
                          side: BorderSide(color: Colors.cyanAccent.withValues(alpha: 0.5)),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        icon: const Icon(Icons.mail_outline_rounded, size: 18),
                        label: const Text('Message'),
                        onPressed: () {
                          Navigator.pop(ctx);
                          showDirectChatSheet(
                            context,
                            app,
                            {
                              'id': targetId,
                              'mastiId': displayMastiId,
                              'displayName': targetName,
                              'avatarUrl': seat.avatarUrl ?? '',
                              'isFriend': app.isFriendUser(targetId),
                            },
                            screenCaptureKey: _roomCaptureKey,
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFFF4081),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        icon: const Icon(Icons.card_giftcard_rounded, size: 18),
                        label: const Text('Send Gift'),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _openGiftSheet(app, recipientId: targetId);
                        },
                      ),
                    ),
                  ],
                ),
                if (canMod) ...[
                  const Divider(height: 20),
                  const Text('Moderation Controls:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.amberAccent)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.arrow_downward_rounded, color: Colors.orangeAccent),
                        label: const Text('Drop Down (Off Seat)'),
                        onPressed: () async {
                          Navigator.pop(ctx);
                          setState(() => _seats[idx] = SeatInfo(seatIndex: idx, preMuted: _seats[idx].preMuted));
                          await _rt.emitWithAck('seat:leave', {
                            'roomId': widget.roomSummary.id,
                            'targetUserId': targetId,
                            'actorId': app.user!.id,
                          });
                        },
                      ),
                      OutlinedButton.icon(
                        icon: Icon(seat.isMuted ? Icons.mic : Icons.mic_off),
                        label: Text(seat.isMuted ? 'Unmute Mic' : 'Mute Mic'),
                        onPressed: () async {
                          Navigator.pop(ctx);
                          await _onMicBadgeTapped(app, seat, idx);
                        },
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.logout_rounded, size: 16, color: Colors.redAccent),
                        label: const Text('Kick Out'),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _openKickDurationPicker(app, idx, targetId, targetName);
                        },
                      ),
                      OutlinedButton.icon(
                        icon: Icon(isTargetBlocked ? Icons.lock_open : Icons.block, color: Colors.redAccent),
                        label: Text(isTargetBlocked ? 'Unblock' : 'Block'),
                        onPressed: () async {
                          Navigator.pop(ctx);
                          setState(() {
                            if (isTargetBlocked) {
                              _blockedUsers.remove(targetId);
                            } else {
                              _blockedUsers.add(targetId);
                            }
                          });
                          await _rt.emitWithAck('room:viewer_control', {
                            'roomId': widget.roomSummary.id,
                            'ownerId': app.user!.id,
                            'targetUserId': targetId,
                            'decision': isTargetBlocked ? 'continue' : 'block',
                          });
                        },
                      ),
                    ],
                  ),
                ],
                if (_isOwner(app)) ...[
                  const Divider(height: 20),
                  const Text('Admin Role Assignment:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.cyanAccent)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ActionChip(
                        avatar: const Icon(Icons.security_rounded, size: 16, color: Colors.cyanAccent),
                        label: Text(_normalAdmins.contains(targetId) ? 'Remove Admin' : 'Make Admin (${_normalAdmins.length}/30)'),
                        onPressed: () async {
                          final make = !_normalAdmins.contains(targetId);
                          Navigator.pop(ctx);
                          await _assignRoomRole(app, targetId, make ? 'admin' : 'none');
                        },
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.star_rounded, size: 16, color: Colors.amberAccent),
                        label: Text(_superAdmins.contains(targetId) ? 'Remove Super Admin' : 'Make Super Admin (${_superAdmins.length}/4)'),
                        onPressed: () async {
                          final make = !_superAdmins.contains(targetId);
                          Navigator.pop(ctx);
                          await _assignRoomRole(app, targetId, make ? 'super_admin' : 'none');
                        },
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLiveChat(MastiTheme theme) {
    final latestWin = _gamingWins.isNotEmpty ? _gamingWins.first : null;
    final hasWins = _gamingWins.isNotEmpty;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      color: Colors.transparent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: () => setState(() => _chatTabIndex = 0),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  child: Text(
                    '💬 Room Chat',
                    style: TextStyle(
                      color: _chatTabIndex == 0 ? theme.accent : Colors.white60,
                      fontWeight: FontWeight.bold,
                      fontSize: 11.5,
                      shadows: const [Shadow(color: Colors.black87, blurRadius: 6)],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              GestureDetector(
                onTap: () => setState(() => _chatTabIndex = 1),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  child: Text(
                    hasWins ? '🏆 Gaming Wins (${_gamingWins.length})' : '🏆 Gaming Wins',
                    style: TextStyle(
                      color: _chatTabIndex == 1 ? Colors.amberAccent : Colors.white60,
                      fontWeight: FontWeight.bold,
                      fontSize: 11.5,
                      shadows: const [Shadow(color: Colors.black87, blurRadius: 6)],
                    ),
                  ),
                ),
              ),
              if (latestWin != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '🎮 ${latestWin['playerName']} +${latestWin['winCoins']} (${latestWin['gameName']})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      color: Colors.amberAccent,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      shadows: [Shadow(color: Colors.black87, blurRadius: 6)],
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (_roomNotice.trim().isNotEmpty)
            GestureDetector(
              onTap: () => _openRoomNoticePopup(_app, theme),
              child: Container(
                margin: const EdgeInsets.only(bottom: 4),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.55)),
                ),
                child: Text(
                  '📢 Room Notice: ${_roomNotice.trim()}',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.amberAccent, fontSize: 11.5, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          Expanded(
            child: _chatTabIndex == 1
                ? (hasWins
                    ? ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        itemCount: _gamingWins.length,
                        itemBuilder: (_, i) {
                          final w = _gamingWins[i];
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Text(
                              '🏆 ${w['playerName']} (${w['mastiId'] ?? ''}) won +${w['winCoins']} coins in ${w['gameName']}!',
                              style: const TextStyle(
                                color: Colors.amberAccent,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                shadows: [Shadow(color: Colors.black87, blurRadius: 6)],
                              ),
                            ),
                          );
                        },
                      )
                    : const Align(
                        alignment: Alignment.topLeft,
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                          child: Text(
                            '🎮 Live app-wide gaming winners appear here instantly.',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 11.5,
                              shadows: [Shadow(color: Colors.black87, blurRadius: 6)],
                            ),
                          ),
                        ),
                      ))
                : (_chat.isEmpty
                    ? const Align(
                        alignment: Alignment.bottomLeft,
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                          child: Text(
                            '✨ Room Chat Open — Say hi!',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                              shadows: [Shadow(color: Colors.black87, blurRadius: 6)],
                            ),
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: _chatScrollCtrl,
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        itemCount: _chat.length,
                        itemBuilder: (_, i) {
                          final msg = _chat[i];
                          final name = msg['displayName']?.toString() ?? 'User';
                          final rawText = msg['text']?.toString() ?? '';
                          if (msg['type'] == 'room_notice') {
                            return InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => _openRoomNoticePopup(_app, theme),
                              child: Container(
                                margin: const EdgeInsets.symmetric(vertical: 4),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      theme.accent.withValues(alpha: 0.24),
                                      const Color(0xCC120A24),
                                    ],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: theme.accent.withValues(alpha: 0.65), width: 1.1),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(Icons.campaign_rounded, size: 15, color: theme.accent),
                                        const SizedBox(width: 5),
                                        Text(
                                          '📢 Room Notice',
                                          style: TextStyle(color: theme.accent, fontWeight: FontWeight.bold, fontSize: 12),
                                        ),
                                        const Spacer(),
                                        const Text('Tap to expand', style: TextStyle(color: Colors.white54, fontSize: 10)),
                                      ],
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      rawText,
                                      softWrap: true,
                                      style: buildRoomNoticeTextStyle(
                                        msg['font']?.toString() ?? _roomNoticeFont,
                                        fontSize: 12.8,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }
                          final isSystem = msg['type'] == 'system' || msg['type'] == 'gift';
                          final text = rawText.replaceFirst(RegExp(r'^\[EMOJI3D:[a-z0-9_]+\]\s*'), '');
                          final bubbleCfg = _app.chatBubbles.firstWhere(
                            (b) => b['id']?.toString() == _app.activeBubbleId,
                            orElse: () => const {'id': 'bubble_clean_transparent'},
                          );
                          final hasVipBubble = !isSystem && bubbleCfg['id'] != 'bubble_clean_transparent';
                          final bColorHex = bubbleCfg['colorHex']?.toString() ?? '#FFD54F';
                          final bColor = Color(int.tryParse('FF${bColorHex.replaceAll('#', '')}', radix: 16) ?? 0xFFFFD54F);
                          return Container(
                            margin: const EdgeInsets.symmetric(vertical: 2),
                            padding: hasVipBubble ? const EdgeInsets.symmetric(horizontal: 8, vertical: 3) : EdgeInsets.zero,
                            decoration: hasVipBubble
                                ? BoxDecoration(
                                    color: bColor.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: bColor.withValues(alpha: 0.38), width: 0.8),
                                  )
                                : null,
                            child: RichText(
                              text: TextSpan(
                                children: [
                                  WidgetSpan(
                                    alignment: PlaceholderAlignment.baseline,
                                    baseline: TextBaseline.alphabetic,
                                    child: GestureDetector(
                                      onTap: () {
                                        setState(() => _mentionUserName = name);
                                        _chatFocus.requestFocus();
                                      },
                                      child: Text(
                                        '$name: ',
                                        style: TextStyle(
                                          color: isSystem ? Colors.amberAccent : theme.accent,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12.5,
                                          shadows: const [Shadow(color: Colors.black87, blurRadius: 6)],
                                        ),
                                      ),
                                    ),
                                  ),
                                  TextSpan(
                                    text: text,
                                    style: TextStyle(
                                      color: isSystem ? Colors.amber[100] : Colors.white,
                                      fontSize: 12.5,
                                      height: 1.25,
                                      shadows: const [Shadow(color: Colors.black87, blurRadius: 6)],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      )),
          ),
        ],
      ),
    );
  }

  Widget _transparentCtrlIcon({
    required String tooltip,
    required IconData icon,
    required Color color,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 40, minHeight: 38),
      tooltip: tooltip,
      icon: Icon(
        icon,
        color: color,
        size: 24,
        shadows: [
          Shadow(color: color.withValues(alpha: 0.85), blurRadius: 12),
          const Shadow(color: Colors.black87, blurRadius: 4),
        ],
      ),
      onPressed: onPressed,
    );
  }

  Widget _buildBottomControlBar(AppState app, MastiTheme theme, MastiUser user) {
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(10, 4, 10, 8 + bottomPad),
      color: Colors.transparent,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_mentionUserName != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Chip(
                  label: Text('Replying to @$_mentionUserName', style: const TextStyle(fontSize: 11)),
                  visualDensity: VisualDensity.compact,
                  onDeleted: () => setState(() => _mentionUserName = null),
                ),
              ),
            ),
          // Row 1: Single clean full-width transparent comment bar (zero blur over room background)
          Container(
            height: 36,
            padding: const EdgeInsets.only(left: 12, right: 4),
            decoration: BoxDecoration(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _chatCtrl,
                    focusNode: _chatFocus,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _sendComment(app),
                    decoration: InputDecoration(
                      hintText: _mentionUserName != null ? '@$_mentionUserName...' : 'Say hi in room...',
                          hintStyle: const TextStyle(color: Colors.white54, fontSize: 12.5),
                          isCollapsed: true,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                        ),
                      ),
                    ),
                    IconButton(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                      tooltip: 'Send Comment',
                      icon: Icon(Icons.send_rounded, size: 18, color: theme.accent),
                      onPressed: () => _sendComment(app),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              // Row 2: Clean 5 Ringless Glowing Festive Icons (Mic, Speaker, Message Box, Emoji, Four Dots Toolbox)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _transparentCtrlIcon(
                    tooltip: _isMeSeated(user.id)
                        ? (_micMuted ? 'Unmute Mic' : 'Mute Mic (Releases Hardware Mic)')
                        : 'Sit on a seat to activate mic',
                    icon: (_micMuted || !_isMeSeated(user.id)) ? Icons.mic_off_rounded : Icons.mic_rounded,
                    color: (_micMuted || !_isMeSeated(user.id)) ? Colors.redAccent : theme.accent,
                    onPressed: () async {
                      if (!_isMeSeated(user.id)) {
                        await _releaseMicCompletely(app);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Tap any empty seat first — mic stays OFF in audience so phone calls work!')),
                        );
                        return;
                      }
                      setState(() => _micMuted = !_micMuted);
                      if (_micMuted) {
                        await _releaseMicCompletely(app);
                      } else {
                        final ok = await _activateSeatMicHardware(app, user);
                        if (!ok && mounted) setState(() => _micMuted = true);
                        final seatedIds = _seats.where((s) => s.userId != null).map((s) => s.userId!).toList();
                        await _rt.syncSeatVoicePeers(user.id, widget.roomSummary.id, seatedIds);
                      }
                      await _rt.emitWithAck('seat:audio_state', {
                        'roomId': widget.roomSummary.id,
                        'userId': user.id,
                        'isMuted': _micMuted,
                      });
                    },
                  ),
                  _transparentCtrlIcon(
                    tooltip: 'Speaker',
                    icon: _speakerOn ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                    color: _speakerOn ? Colors.cyanAccent : Colors.white60,
                    onPressed: () async {
                      setState(() => _speakerOn = !_speakerOn);
                      await _rt.setSpeakerEnabled(_speakerOn);
                      await app.native.setSpeakerEnabled(_speakerOn);
                    },
                  ),
                  if (app.native.isAndroidNative && (_isMeSeated(_app.user?.id ?? user.id) || _voiceRxCount > 0))
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black38,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: _voiceRxCount > 0 ? Colors.greenAccent.withValues(alpha: 0.6) : Colors.white24,
                        ),
                      ),
                      child: Text(
                        '${_voiceRoute == 'bluetooth' ? 'BT' : (_voiceRoute == 'wired' ? 'HP' : 'SPK')} $_voiceTxCount/$_voiceRxCount',
                        style: const TextStyle(fontSize: 9, color: Colors.white70, fontWeight: FontWeight.w700),
                      ),
                    ),
                  _transparentCtrlIcon(
                    tooltip: 'Message Box (Inbox & Friends)',
                    icon: Icons.mark_chat_unread_rounded,
                    color: Colors.amberAccent,
                    onPressed: () => showInboxThreadsSheet(context, app, screenCaptureKey: _roomCaptureKey),
                  ),
                  _transparentCtrlIcon(
                    tooltip: 'Emoji Reactions',
                    icon: Icons.emoji_emotions_rounded,
                    color: Colors.pinkAccent,
                    onPressed: () => _openEmojiPicker(app),
                  ),
                  _transparentCtrlIcon(
                    tooltip: 'Room Tools (Themes, GIF, Voice FX, DP, Games)',
                    icon: Icons.grid_view_rounded,
                    color: const Color(0xFFFFD54F),
                    onPressed: () => _openFourDotsMenuSheet(app),
                  ),
                  _transparentCtrlIcon(
                    tooltip: 'New Year Gifts & Lucky 50x',
                    icon: Icons.card_giftcard_rounded,
                    color: const Color(0xFFFF4081),
                    onPressed: () => _openGiftSheet(app),
                  ),
                ],
              ),
            ],
          ),
    );
  }

  void _openFourDotsMenuSheet(AppState app) {
    final canEdit = _isSuperAdmin(app);
    final canMod = _isModerator(app);
    final items = <Map<String, dynamic>>[
      {
        'icon': Icons.card_giftcard_rounded,
        'label': 'NY Gifts',
        'color': Colors.pinkAccent,
        'onTap': () => _openGiftSheet(app),
      },
      {
        'icon': Icons.storefront_rounded,
        'label': 'Masti Store',
        'color': Colors.amberAccent,
        'onTap': () => _openMastiStoreSheet(app),
      },
      {
        'icon': Icons.palette_rounded,
        'label': 'Room Themes',
        'color': Colors.amberAccent,
        'onTap': () => _openRoomThemeAndPhotoSheet(app),
      },
      {
        'icon': Icons.directions_car_filled_rounded,
        'label': 'VIP Entry Video',
        'color': Colors.deepOrangeAccent,
        'onTap': () => _openEntryVideoPickerSheet(app),
      },
      {
        'icon': Icons.record_voice_over_rounded,
        'label': 'Voice FX',
        'color': Colors.cyanAccent,
        'onTap': () => _openVoiceFxSheet(app),
      },
      if (canMod)
        {
          'icon': Icons.badge_rounded,
          'label': 'Room Name/DP',
          'color': Colors.lightGreenAccent,
          'onTap': () => _openRoomProfileAndEditSheet(app),
        },
      if (canMod)
        {
          'icon': Icons.movie_filter_rounded,
          'label': 'Movies',
          'color': Colors.orangeAccent,
          'onTap': () => _openOnlineMoviesSheet(app),
        },
      if (canMod)
        {
          'icon': Icons.live_tv_rounded,
          'label': 'Live TV',
          'color': Colors.tealAccent,
          'onTap': () => _openLiveTvModeSheet(app),
        },
      {
        'icon': Icons.sports_esports_rounded,
        'label': 'Room Games',
        'color': Colors.purpleAccent,
        'onTap': () => _openInRoomArcadeSheet(app),
      },
      if (canMod)
        {
          'icon': Icons.screen_share_rounded,
          'label': 'Video / Cast',
          'color': Colors.lightBlueAccent,
          'onTap': () => _openShareSheet(app),
        },
      if (canMod)
        {
          'icon': Icons.apps_rounded,
          'label': 'Permitted Apps',
          'color': Colors.greenAccent,
          'onTap': () => _openInRoomAppsSheet(app),
        },
      {
        'icon': Icons.person_add_alt_1_rounded,
        'label': 'Invite Friends',
        'color': Colors.lightGreenAccent,
        'onTap': () => _openInvitePeopleSheet(app),
      },
      if (canMod)
        {
          'icon': Icons.tune_rounded,
          'label': 'Room Settings',
          'color': Colors.amber,
          'onTap': () => _openRoomSettingsSheet(app),
        },
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Container(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xEE180E30), Color(0xF50B0618)],
            ),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.45)),
          ),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 22),
          child: SafeArea(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Text('✨ New Year 2027 Room Toolbox', style: TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold, fontSize: 16)),
                  const Spacer(),
                  IconButton(icon: const Icon(Icons.close, color: Colors.white60), onPressed: () => Navigator.pop(ctx)),
                ],
              ),
              if (canEdit)
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('⭐ Super Admin VIP Seat (Next to Owner)', style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600)),
                  subtitle: const Text('Strictly reserved for Super Admins; Admins & guests cannot sit here', style: TextStyle(color: Colors.white60, fontSize: 10.5)),
                  value: _superAdminSeatEnabled,
                  activeThumbColor: Colors.amberAccent,
                  onChanged: (val) async {
                    setState(() => _superAdminSeatEnabled = val);
                    setSheetState(() {});
                    await _rt.emitWithAck('room:update_settings', {
                      'roomId': widget.roomSummary.id,
                      'actorId': app.user!.id,
                      'superAdminSeatEnabled': val,
                    });
                  },
                ),
              const SizedBox(height: 8),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: items.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 8,
                  childAspectRatio: 0.95,
                ),
                itemBuilder: (_, i) {
                  final item = items[i];
                  final col = item['color'] as Color;
                  return InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      Navigator.pop(ctx);
                      (item['onTap'] as VoidCallback)();
                    },
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          item['icon'] as IconData,
                          color: col,
                          size: 28,
                          shadows: [Shadow(color: col.withValues(alpha: 0.8), blurRadius: 12)],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          item['label'].toString(),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
            ),
          ),
        ),
      ),
    );
  }

  void _openMastiStoreSheet(AppState app) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF140F26),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStoreState) => DefaultTabController(
          length: 4,
          child: SafeArea(
            child: SizedBox(
              height: MediaQuery.sizeOf(ctx).height * 0.72,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 12, 4),
                    child: Row(
                      children: [
                        const Text(
                          '🛍️ Masti Store — Entries, Frames & Bubbles',
                          style: TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        const Spacer(),
                        Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text('🪙 ${app.formatCoins(app.user?.coins ?? 0)}', style: const TextStyle(fontSize: 11)),
                        ),
                      ],
                    ),
                  ),
                  const TabBar(
                    isScrollable: true,
                    tabs: [
                      Tab(text: '🏎️ Entries'),
                      Tab(text: '🖼️ DP Frames'),
                      Tab(text: '💬 Bubbles'),
                      Tab(text: '🎤 Mic Rings'),
                    ],
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        // Entries Tab
                        ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: app.entryEffects.length,
                          itemBuilder: (_, i) {
                            final e = app.entryEffects[i];
                            final eq = app.activeEntryId == e.id;
                            return Card(
                              color: Colors.white.withValues(alpha: 0.06),
                              child: ListTile(
                                leading: Text(e.emoji, style: const TextStyle(fontSize: 26)),
                                title: Text(e.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                subtitle: Text(
                                  e.priceCoins == 0 ? '${e.badge} • Free' : '${e.badge} • ${e.priceCoins} coins',
                                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: 'Preview Entry',
                                      icon: const Icon(Icons.play_circle_outline_rounded, color: Colors.cyanAccent),
                                      onPressed: () {
                                        Navigator.pop(ctx);
                                        _enqueueEntryBanner(
                                          app.user?.displayName ?? 'VIP',
                                          entryId: e.id,
                                          level: app.user?.rechargeLevel ?? 4,
                                          gender: app.user?.gender ?? 'Male',
                                          avatarUrl: app.user?.avatarUrl ?? '',
                                          localAvatarPath: app.user?.localAvatarPath,
                                        );
                                      },
                                    ),
                                    FilledButton(
                                      onPressed: eq
                                          ? null
                                          : () async {
                                              final msg = await app.purchaseOrEquipStoreItem(
                                                category: 'entry',
                                                itemId: e.id,
                                                name: e.name,
                                                priceCoins: e.priceCoins,
                                              );
                                              setStoreState(() {});
                                              if (mounted) {
                                                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                                              }
                                            },
                                      child: Text(eq ? 'Equipped' : (e.priceCoins == 0 ? 'Equip' : 'Buy')),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                        // DP Frames Tab
                        ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: app.dpFrames.length,
                          itemBuilder: (_, i) {
                            final f = app.dpFrames[i];
                            final eq = app.user?.activeFrameId == f.id;
                            return Card(
                              color: Colors.white.withValues(alpha: 0.06),
                              child: ListTile(
                                leading: Icon(Icons.auto_awesome, color: f.previewColor, size: 28),
                                title: Text(f.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                subtitle: Text(
                                  f.priceCoins == 0 ? 'Free • Animated Halo' : '${f.priceCoins} coins • Glowing Crest',
                                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                                ),
                                trailing: FilledButton(
                                  onPressed: eq
                                      ? null
                                      : () async {
                                          final msg = await app.purchaseOrEquipStoreItem(
                                            category: 'frame',
                                            itemId: f.id,
                                            name: f.name,
                                            priceCoins: f.priceCoins,
                                          );
                                          setStoreState(() {});
                                          setState(() {});
                                          if (mounted) {
                                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                                          }
                                        },
                                  child: Text(eq ? 'Equipped' : (f.priceCoins == 0 ? 'Equip' : 'Buy')),
                                ),
                              ),
                            );
                          },
                        ),
                        // Chat Bubbles Tab
                        ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: app.chatBubbles.length,
                          itemBuilder: (_, i) {
                            final b = app.chatBubbles[i];
                            final bid = b['id']?.toString() ?? 'bubble_clean_transparent';
                            final name = b['name']?.toString() ?? 'Bubble';
                            final price = (b['priceCoins'] as num?)?.toInt() ?? 0;
                            final hex = b['colorHex']?.toString() ?? '#FFD54F';
                            final col = Color(int.tryParse('FF${hex.replaceAll('#', '')}', radix: 16) ?? 0xFFFFD54F);
                            final eq = app.activeBubbleId == bid;
                            return Card(
                              color: Colors.white.withValues(alpha: 0.06),
                              child: ListTile(
                                leading: Icon(Icons.chat_bubble_outline_rounded, color: col, size: 26),
                                title: Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                subtitle: Text(price == 0 ? 'Free • Crystal Clean' : '$price coins • VIP Highlight',
                                    style: const TextStyle(color: Colors.white70, fontSize: 12)),
                                trailing: FilledButton(
                                  onPressed: eq
                                      ? null
                                      : () async {
                                          final msg = await app.purchaseOrEquipStoreItem(
                                            category: 'bubble',
                                            itemId: bid,
                                            name: name,
                                            priceCoins: price,
                                          );
                                          setStoreState(() {});
                                          setState(() {});
                                          if (mounted) {
                                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                                          }
                                        },
                                  child: Text(eq ? 'Equipped' : (price == 0 ? 'Equip' : 'Buy')),
                                ),
                              ),
                            );
                          },
                        ),
                        // Mic Rings Tab
                        ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: app.micRings.length,
                          itemBuilder: (_, i) {
                            final r = app.micRings[i];
                            final eq = app.activeMicRingId == r.id;
                            return Card(
                              color: Colors.white.withValues(alpha: 0.06),
                              child: ListTile(
                                leading: Icon(Icons.surround_sound_rounded, color: r.color, size: 28),
                                title: Text(r.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                subtitle: Text('${r.style} Mic Wave Halo', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                                trailing: FilledButton(
                                  onPressed: eq
                                      ? null
                                      : () async {
                                          final msg = await app.purchaseOrEquipStoreItem(
                                            category: 'mic_ring',
                                            itemId: r.id,
                                            name: r.name,
                                            priceCoins: 0,
                                          );
                                          setStoreState(() {});
                                          setState(() {});
                                          if (mounted) {
                                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                                          }
                                        },
                                  child: Text(eq ? 'Equipped' : 'Equip'),
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openEntryVideoPickerSheet(AppState app) {
    final user = app.user;
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF140F26),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('🏎️ VIP Entry Animation & 3-4s Custom Video Entry',
                  style: TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold, fontSize: 15.5)),
              const SizedBox(height: 8),
              FilledButton.icon(
                icon: const Icon(Icons.bolt_rounded),
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD50000), foregroundColor: Colors.white),
                label: const Text('Preview Iron Mech Transform & Jet Entry (2s)'),
                onPressed: () {
                  Navigator.pop(ctx);
                  _enqueueEntryBanner(
                    user?.displayName ?? 'VIP',
                    entryId: 'entry_iron_mech_flight',
                    level: user?.rechargeLevel ?? 4,
                    gender: user?.gender ?? 'Male',
                    avatarUrl: user?.avatarUrl ?? '',
                    localAvatarPath: user?.localAvatarPath,
                  );
                },
              ),
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                icon: const Icon(Icons.play_circle_fill_rounded),
                label: const Text('Preview Bugatti Neon Night Drift Entry'),
                onPressed: () {
                  Navigator.pop(ctx);
                  _enqueueEntryBanner(
                    user?.displayName ?? 'VIP',
                    entryId: 'entry_bugatti_drift',
                    level: user?.rechargeLevel ?? 4,
                    gender: user?.gender ?? 'Male',
                    avatarUrl: user?.avatarUrl ?? '',
                    localAvatarPath: user?.localAvatarPath,
                  );
                },
              ),
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                icon: const Icon(Icons.video_file_rounded),
                label: const Text('Pick 3-4s Custom Entry Video (MP4)'),
                onPressed: () async {
                  final picked = await app.native.pickLocalVideoUri();
                  if (picked == null || picked.isEmpty) return;
                  _customEntryVideoPath = picked;
                  await app.native.savePref('custom_entry_video_path', picked);
                  if (ctx.mounted) Navigator.pop(ctx);
                  _enqueueEntryBanner(
                    user?.displayName ?? 'VIP',
                    entryId: 'custom_video',
                    level: user?.rechargeLevel ?? 4,
                    gender: user?.gender ?? 'Male',
                    avatarUrl: user?.avatarUrl ?? '',
                    localAvatarPath: user?.localAvatarPath,
                    entryVideoPath: picked,
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _playLiveEmojiEffect(String emojiId, {required String senderName}) {
    if (!mounted) return;
    setState(() {
      _activeLiveEmojiId = emojiId;
      _activeLiveEmojiSender = senderName;
    });
    _liveEmojiCtrl.forward(from: 0.0).whenComplete(() {
      if (mounted && _activeLiveEmojiId == emojiId) {
        setState(() => _activeLiveEmojiId = null);
      }
    });
  }

  Widget _buildAnimatedStickerWidget(AppState app, String codeOrUrl, {required double size}) {
    final meta = app.findServerEmoji(codeOrUrl);
    final bundled = meta?['bundledAsset']?.toString() ?? '';
    if (bundled.isNotEmpty) {
      return Image.asset(
        bundled,
        width: size,
        height: size,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => Text(meta?['fallbackGlyph']?.toString() ?? '😎', style: TextStyle(fontSize: size * 0.6)),
      );
    }
    final netUrl = app.resolveServerEmojiUrl(codeOrUrl);
    if (netUrl.isNotEmpty) {
      final lowNet = netUrl.toLowerCase();
      if (lowNet.endsWith('.json') || lowNet.contains('.json?')) {
        return Lottie.network(
          netUrl,
          width: size,
          height: size,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => Text(meta?['fallbackGlyph']?.toString() ?? '😎', style: TextStyle(fontSize: size * 0.6)),
        );
      }
      return Image.network(
        netUrl,
        width: size,
        height: size,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => Text(meta?['fallbackGlyph']?.toString() ?? '😎', style: TextStyle(fontSize: size * 0.6)),
      );
    }
    return Text(meta?['fallbackGlyph']?.toString() ?? '😎', style: TextStyle(fontSize: size * 0.6));
  }

  void _openEmojiPicker(AppState app) {
    final user = app.user;
    if (user == null) return;
    final mySeatIdx = _seats.indexWhere((s) => s.userId == user.id);
    List<Map<String, dynamic>> liveServerStickers = List<Map<String, dynamic>>.from(app.serverEmojis);
    bool fetchedOnce = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF140F26),
      builder: (ctx) => StatefulBuilder(
        builder: (sCtx, setPickerState) {
          if (!fetchedOnce) {
            fetchedOnce = true;
            app.fetchServerEmojis().then((fresh) {
              if (sCtx.mounted) {
                setPickerState(() => liveServerStickers = List<Map<String, dynamic>>.from(fresh));
              }
            });
          }
          return SafeArea(
            child: DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.72,
              maxChildSize: 0.92,
              builder: (_, scrollCtrl) => ListView(
                controller: scrollCtrl,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Animated Room Emojis & Party Reactions',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.amber),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.white54),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    '🔥 Express HD Animated Emojis (Auto Server Sync — No Update Needed):',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: Colors.pinkAccent),
                  ),
                  const SizedBox(height: 8),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: liveServerStickers.length,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 4,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 0.85,
                    ),
                    itemBuilder: (_, idx) {
                      final st = liveServerStickers[idx];
                      final stId = st['id']?.toString() ?? '';
                      final stUrl = st['fullUrl']?.toString() ?? st['assetUrl']?.toString() ?? stId;
                      final stCode = st['bundledAsset']?.toString().isNotEmpty == true ? 'SRV:$stId' : 'SRV:$stUrl';
                      final lbl = st['label']?.toString() ?? 'Emoji';
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          Navigator.pop(ctx);
                          if (mySeatIdx < 0) {
                            _playLiveEmojiEffect(stCode, senderName: user.displayName);
                          }
                          _sendSeatEmoji(app, mySeatIdx, stCode, lbl, emojiId: stCode);
                        },
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.pinkAccent.withValues(alpha: 0.35)),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Expanded(child: _buildAnimatedStickerWidget(app, stCode, size: 54)),
                              const SizedBox(height: 3),
                              Text(
                                lbl,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 14),
              const Text('In-Room Interactive Mini-Games (Hello Yo / Yalla):', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ActionChip(
                    avatar: const Text('🎲'),
                    label: const Text('Roll Dice (1–6)'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      final face = (DateTime.now().microsecondsSinceEpoch % 6) + 1;
                      const diceIcons = ['⚀', '⚁', '⚂', '⚃', '⚄', '⚅'];
                      final icon = diceIcons[face - 1];
                      _sendSeatEmoji(app, mySeatIdx, icon, 'Rolled Dice: $face $icon');
                    },
                  ),
                  ActionChip(
                    avatar: const Text('✊'),
                    label: const Text('Rock Paper Scissors'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      const picks = [
                        {'icon': '✊', 'name': 'Rock'},
                        {'icon': '✋', 'name': 'Paper'},
                        {'icon': '✌️', 'name': 'Scissors'},
                      ];
                      final p = picks[DateTime.now().microsecondsSinceEpoch % 3];
                      _sendSeatEmoji(app, mySeatIdx, p['icon']!, 'RPS: ${p['name']} ${p['icon']}');
                    },
                  ),
                  ActionChip(
                    avatar: const Text('🪙'),
                    label: const Text('Toss Coin'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      final isHeads = DateTime.now().microsecondsSinceEpoch.isEven;
                      _sendSeatEmoji(app, mySeatIdx, isHeads ? '👑' : '🦅', isHeads ? 'Coin Toss: HEADS 👑' : 'Coin Toss: TAILS 🦅');
                    },
                  ),
                  ActionChip(
                    avatar: const Text('🎰'),
                    label: const Text('Quick Greedy / Teen Patti'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _openInRoomArcadeSheet(app);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Text(
                '✨ Live Hologram Toons (Tom & Jerry Style • Smooth 60fps):',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.cyanAccent),
              ),
              const SizedBox(height: 8),
              HoloToonPickerSection(
                onSelected: (spec) {
                  Navigator.pop(ctx);
                  _sendSeatEmoji(app, mySeatIdx, spec.code, '${spec.label} • ${spec.subtitle}', emojiId: spec.id);
                },
              ),
              const SizedBox(height: 14),
              const Text('Hello Yo Mic Seat Emojis (24 Live Moving Reactions):', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white)),
              const SizedBox(height: 8),
              ClassicEmojiPickerGrid(
                emojis: _helloYoSeatEmojis,
                borderColor: Colors.amberAccent,
                onSelected: (item) {
                  final em = item['emoji']!;
                  final lbl = item['label']!;
                  Navigator.pop(ctx);
                  _sendSeatEmoji(app, mySeatIdx, em, '$em $lbl');
                },
              ),
              const SizedBox(height: 16),
              const Text('3D Live Stage Emojis (Full-Screen):', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.amber)),
              const SizedBox(height: 8),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _live3dEmojis.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 2.8,
                ),
                itemBuilder: (_, i) {
                  final item = _live3dEmojis[i];
                  final id = item['id']!;
                  final icon = item['icon']!;
                  final label = item['label']!;
                  final desc = item['desc']!;
                  return InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      Navigator.pop(ctx);
                      _playLiveEmojiEffect(id, senderName: user.displayName);
                      _sendSeatEmoji(app, mySeatIdx, icon, label, emojiId: id);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.deepPurple.shade800.withValues(alpha: 0.85),
                            Colors.pink.shade900.withValues(alpha: 0.55),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.amber.withValues(alpha: 0.35)),
                      ),
                      child: Row(
                        children: [
                          Text(icon, style: const TextStyle(fontSize: 24)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                                Text(desc, maxLines: 1, overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white70, fontSize: 10)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        );
      },
    ),
    );
  }

  void _sendSeatEmoji(AppState app, int mySeatIdx, String emoji, String chatText, {String emojiId = ''}) {
    setState(() {
      _seatReactionEmoji = emoji;
      if (mySeatIdx >= 0) _seatEmojis[mySeatIdx] = emoji;
    });
    _rt.emitWithAck('room:seat_emoji', {
      'roomId': widget.roomSummary.id,
      'userId': app.user!.id,
      'displayName': app.user!.displayName,
      'seatIndex': mySeatIdx,
      'emoji': emoji,
      'emojiId': emojiId,
      'label': chatText,
    });
    Future.delayed(const Duration(milliseconds: 3800), () {
      if (!mounted) return;
      setState(() {
        if (_seatReactionEmoji == emoji) _seatReactionEmoji = null;
        if (mySeatIdx >= 0 && _seatEmojis[mySeatIdx] == emoji) {
          _seatEmojis.remove(mySeatIdx);
        }
      });
    });
  }

  Widget _buildSheetAppIcon(Map<String, dynamic> item) {
    final raw = item['iconBytes'];
    if (raw is List && raw.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.memory(
          Uint8List.fromList(raw.cast<int>()),
          width: 38,
          height: 38,
          fit: BoxFit.cover,
        ),
      );
    }
    return const CircleAvatar(backgroundColor: Colors.green, child: Icon(Icons.apps, color: Colors.white));
  }

  void _openInRoomAppsSheet(AppState app) async {
    if (!_isModerator(app)) return;
    await app.refreshDeviceApks();
    if (!mounted) return;
    String search = '';
    bool manageMode = app.visibleAllowedApps.isEmpty;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final source = manageMode ? app.installedUserApps : app.visibleAllowedApps;
          final filtered = source.where((item) {
            final q = search.trim().toLowerCase();
            return q.isEmpty ||
                (item['name']?.toString().toLowerCase().contains(q) ?? false) ||
                (item['packageName']?.toString().toLowerCase().contains(q) ?? false);
          }).toList();

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.68,
            maxChildSize: 0.9,
            builder: (_, scrollCtrl) => Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        manageMode ? 'Select Permitted Apps' : 'Permitted In-Room Apps',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      Row(
                        children: [
                          TextButton.icon(
                            icon: Icon(manageMode ? Icons.check_circle_outline : Icons.checklist_rounded, size: 17),
                            label: Text(manageMode ? 'Done' : 'Allow'),
                            onPressed: () => setSheetState(() => manageMode = !manageMode),
                          ),
                          TextButton.icon(
                            icon: const Icon(Icons.install_mobile, size: 17),
                            label: const Text('.APK'),
                            onPressed: () async {
                              Navigator.pop(ctx);
                              await app.native.pickAndInstallApk();
                              await app.refreshDeviceApks();
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search apps...',
                      prefixIcon: Icon(Icons.search, size: 18),
                      isDense: true,
                    ),
                    onChanged: (v) => setSheetState(() => search = v),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: filtered.isEmpty
                        ? Center(
                            child: Text(
                              manageMode
                                  ? 'No external APKs installed yet. Tap ".APK" to install one!'
                                  : 'No permitted apps yet. Tap "Allow" to pick specific apps to show here.',
                              textAlign: TextAlign.center,
                            ),
                          )
                        : ListView.builder(
                            controller: scrollCtrl,
                            itemCount: filtered.length,
                            itemBuilder: (_, i) {
                              final item = filtered[i];
                              final pkg = item['packageName']?.toString() ?? '';
                              if (manageMode) {
                                return CheckboxListTile(
                                  value: app.permittedAppPackages.contains(pkg),
                                  onChanged: (_) async {
                                    await app.togglePermittedApp(pkg);
                                    setSheetState(() {});
                                  },
                                  secondary: _buildSheetAppIcon(item),
                                  title: Text(item['name']?.toString() ?? 'App'),
                                  subtitle: Text(pkg, style: const TextStyle(fontSize: 11)),
                                );
                              }
                              return ListTile(
                                leading: _buildSheetAppIcon(item),
                                title: Text(item['name']?.toString() ?? 'App'),
                                subtitle: Text(pkg, style: const TextStyle(fontSize: 11)),
                                trailing: FilledButton(
                                  onPressed: () async {
                                    Navigator.pop(ctx);
                                    // Launch adjacent split-screen + WebRTC screen broadcast so Host & Viewers watch together!
                                    final sharing = await _rt.startScreenShare(widget.roomSummary.id, app.user!.id);
                                    if (mounted) setState(() => _isScreenSharing = sharing);
                                    await app.native.launchApk(pkg, adjacentMode: true);
                                  },
                                  child: const Text('Open & Share'),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _openRoomSettingsSheet(AppState app) {
    if (!_isModerator(app)) return;
    final canEditRoom = _isSuperAdmin(app);
    final titleCtrl = TextEditingController(text: _roomTitle);
    final pinCtrl = TextEditingController(text: _roomPin);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  canEditRoom ? 'Room Settings (Owner / Super Admin)' : 'Room Theme & Data Saver Settings',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 8),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Ultra Data Saver (Low-Data Audio/Video)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    _dataSaverEnabled
                        ? 'ON: 18kbps DTX Voice, 360p Video, Song Auto-Cache & Delta Sync'
                        : 'OFF: Full HD Video & Uncapped Audio Bitrate',
                    style: const TextStyle(fontSize: 11, color: Colors.white70),
                  ),
                  value: _dataSaverEnabled,
                  onChanged: (v) async {
                    setState(() {
                      _dataSaverEnabled = v;
                      _selectedQuality = v ? '360p' : 'auto';
                    });
                    await app.native.savePref('data_saver_enabled', v ? '1' : '0');
                    setSheetState(() {});
                  },
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    _noiseCancellation ? 'Clean Voice (Noise Cancel ON)' : 'Super Mic (Full Background ON)',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.cyanAccent),
                  ),
                  subtitle: Text(
                    _noiseCancellation
                        ? 'ON: Cancels fan/traffic noise for crystal clear voice (Tap OFF for Super Mic)'
                        : 'Super Mic Active: Captures full raw background audio & music without filtering',
                    style: const TextStyle(fontSize: 11, color: Colors.white70),
                  ),
                  value: _noiseCancellation,
                  onChanged: (v) async {
                    setState(() => _noiseCancellation = v);
                    setSheetState(() {});
                    await app.native.setNoiseCancellation(v);
                    if (_isMeSeated(app.user?.id ?? '')) {
                      await _rt.emitWithAck('seat:audio_state', {
                        'roomId': widget.roomSummary.id,
                        'userId': app.user!.id,
                        'noiseCancellation': v,
                      });
                    }
                  },
                ),
                const SizedBox(height: 10),
                const Text('🎨 Room Theme (Night City, Jungle, Starry) & Custom Photo:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.amberAccent)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: app.themes.map((t) {
                    return ChoiceChip(
                      label: Text(t.name, style: const TextStyle(fontSize: 11)),
                      selected: _customBgImagePath == null && app.activeTheme.id == t.id,
                      onSelected: (_) => _applyRoomPresetTheme(app, t, () => setSheetState(() {})),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    FilledButton.icon(
                      icon: const Icon(Icons.add_photo_alternate_rounded, size: 18),
                      label: const Text('Pick Phone Photo / GIF Background'),
                      onPressed: () => _pickRoomCustomBackground(app, () => setSheetState(() {})),
                    ),
                    if (_customBgImagePath != null || _syncedRoomCustomBgUrl.isNotEmpty)
                      OutlinedButton.icon(
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: const Text('Remove Photo'),
                        onPressed: () => _clearRoomCustomBackground(app, () => setSheetState(() {})),
                      ),
                  ],
                ),
                const Divider(height: 20),
                if (canEditRoom) ...[
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(labelText: 'Room Title', prefixIcon: Icon(Icons.title)),
                  ),
                  const SizedBox(height: 10),
                  const Text('Mic Seats (2 Couple, 5, 10, 15, 20):', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: _seatPresets.map((c) {
                      return ChoiceChip(
                        label: Text(c == 2 ? '2 (Couple)' : '$c'),
                        selected: _activeSeatCount == c,
                        onSelected: (_) {
                          setState(() {
                            _activeSeatCount = c;
                            if (c == 2) _stageStyle = 'couple';
                          });
                          setSheetState(() {});
                          _rt.emitWithAck('seat:resize', {
                            'roomId': widget.roomSummary.id,
                            'ownerId': app.user!.id,
                            'count': c,
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                  const Text('Stage & Mic Design:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: [
                      ChoiceChip(
                        label: const Text('👑 Host Throne'),
                        selected: _stageStyle == 'throne',
                        onSelected: (_) {
                          setState(() => _stageStyle = 'throne');
                          setSheetState(() {});
                        },
                      ),
                      ChoiceChip(
                        label: const Text('Mehfil'),
                        selected: _stageStyle == 'mehfil',
                        onSelected: (_) {
                          setState(() => _stageStyle = 'mehfil');
                          setSheetState(() {});
                        },
                      ),
                      ChoiceChip(
                        label: const Text('Couple'),
                        selected: _stageStyle == 'couple',
                        onSelected: (_) {
                          setState(() => _stageStyle = 'couple');
                          setSheetState(() {});
                        },
                      ),
                      ChoiceChip(
                        label: const Text('Female'),
                        selected: _stageStyle == 'female',
                        onSelected: (_) {
                          setState(() => _stageStyle = 'female');
                          setSheetState(() {});
                        },
                      ),
                      ChoiceChip(
                        label: const Text('Party'),
                        selected: _stageStyle == 'party',
                        onSelected: (_) {
                          setState(() => _stageStyle = 'party');
                          setSheetState(() {});
                        },
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                const Text('Voice Mic & Movie Volume:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                Row(
                  children: [
                    const Icon(Icons.record_voice_over, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Slider(
                        value: _voiceVolume,
                        min: 0.0,
                        max: 1.0,
                        onChanged: (v) {
                          setState(() => _voiceVolume = v);
                          setSheetState(() {});
                        },
                      ),
                    ),
                    Text('${(_voiceVolume * 100).round()}%', style: const TextStyle(fontSize: 12)),
                  ],
                ),
                Row(
                  children: [
                    const Icon(Icons.movie, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Slider(
                        value: _movieVolume,
                        min: 0.0,
                        max: 1.0,
                        onChanged: (v) async {
                          setState(() => _movieVolume = v);
                          setSheetState(() {});
                          await _videoCtrl?.setVolume(v);
                        },
                      ),
                    ),
                    Text('${(_movieVolume * 100).round()}%', style: const TextStyle(fontSize: 12)),
                  ],
                ),
                const SizedBox(height: 10),
                const Text('Room Full-Frame Background:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.add_photo_alternate, size: 18),
                      label: const Text('Upload Photo Background'),
                      onPressed: () async {
                        final imgPath = await app.native.pickLocalImagePath();
                        if (imgPath != null && imgPath.isNotEmpty) {
                          final safety = await app.native.checkImageSafety(imgPath);
                          if (safety['safe'] == false) {
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(safety['reason']?.toString() ?? 'Blocked by Photo Safety Filter')),
                              );
                            }
                            return;
                          }
                          setState(() => _customBgImagePath = imgPath);
                          setSheetState(() {});
                        }
                      },
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.record_voice_over, size: 18, color: Colors.orangeAccent),
                      label: const Text('Voice Changer / FX'),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _openVoiceFxSheet(app);
                      },
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.tv, size: 18),
                      label: const Text('MastiPlay Royal Logo'),
                      onPressed: () {
                        setState(() {
                          _customBgImagePath = null;
                          _roomDpUrl = '';
                        });
                        setSheetState(() {});
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text('Change Room Theme:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: app.themes.map((t) {
                    return ChoiceChip(
                      label: Text(t.name, style: const TextStyle(fontSize: 11)),
                      selected: app.activeTheme.id == t.id,
                      onSelected: (_) async {
                        await app.selectOrUnlockTheme(t);
                        setSheetState(() {});
                      },
                    );
                  }).toList(),
                ),
                if (_isModerator(app))
                  SwitchListTile(
                    title: const Text('Video Mode ON / OFF'),
                    value: _videoModeEnabled,
                    onChanged: (v) {
                      setState(() => _videoModeEnabled = v);
                      setSheetState(() {});
                    },
                  ),
                SwitchListTile(
                  title: const Text('Lightweight Mode (Reduce Entry Animations)'),
                  subtitle: const Text('Best for older Android devices & battery saving'),
                  value: app.reduceRoomAnimations,
                  onChanged: (v) async {
                    await app.setRoomFxPreferences(reduceMotion: v);
                    setSheetState(() {});
                  },
                ),
                if (_isModerator(app))
                  OutlinedButton.icon(
                    icon: const Icon(Icons.admin_panel_settings, color: Colors.amber),
                    label: const Text('Owner / Admin Access Control'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _openOwnerAccessSheet(app);
                    },
                  ),
                if (canEditRoom) ...[
                  SwitchListTile(
                    title: const Text('🔒 Private Locked Room'),
                    subtitle: const Text('Require PIN for guests to enter'),
                    value: _roomLocked,
                    onChanged: (v) {
                      setState(() => _roomLocked = v);
                      setSheetState(() {});
                    },
                  ),
                  if (_roomLocked)
                    TextField(
                      controller: pinCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Room PIN (e.g. 1234)',
                        prefixIcon: Icon(Icons.pin),
                      ),
                    ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: () async {
                      setState(() {
                        _roomTitle = titleCtrl.text.trim().isEmpty ? _roomTitle : titleCtrl.text.trim();
                        _roomPin = pinCtrl.text.trim().isEmpty ? '1234' : pinCtrl.text.trim();
                      });
                      Navigator.pop(ctx);
                      await _rt.emitWithAck('room:update_settings', {
                        'roomId': widget.roomSummary.id,
                        'actorId': app.user!.id,
                        'title': _roomTitle,
                        'activeSeatCount': _activeSeatCount,
                        'stageStyle': _stageStyle,
                        'superAdminSeatEnabled': _superAdminSeatEnabled,
                        'isLocked': _roomLocked,
                        'roomPin': _roomPin,
                      });
                    },
                    child: const Text('Apply Room Settings'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _applyRoomPresetTheme(AppState app, MastiTheme t, VoidCallback refreshSheet) async {
    setState(() {
      _customBgImagePath = null;
      _syncedRoomCustomBgUrl = '';
      _syncedRoomThemeId = t.id;
      _useRoomDpAsWallpaper = false;
    });
    await app.native.savePref('room_bg_photo_${widget.roomSummary.id}', null);
    await app.selectOrUnlockTheme(t);
    if (_isModerator(app)) {
      final ack = await _rt.emitWithAck('room:update_settings', {
        'roomId': widget.roomSummary.id,
        'actorId': app.user!.id,
        'roomThemeId': t.id,
        'customBgUrl': '',
      });
      if (ack?['ok'] != true && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ack?['error']?.toString() ?? 'Theme saved locally; room broadcast failed')),
        );
      }
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Personal theme preview applied (Room Owner/Admin can sync to everyone).')),
      );
    }
    refreshSheet();
  }

  Future<void> _pickRoomCustomBackground(AppState app, VoidCallback refreshSheet) async {
    final imgPath = await app.native.pickLocalImagePath();
    if (imgPath == null || imgPath.isEmpty) return;
    final isGif = imgPath.toLowerCase().endsWith('.gif');
    if (isGif && !(app.user?.canUseGifTheme ?? true)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Animated GIF Background Themes unlock at Recharge Level 5 after 7-day free trial!')),
        );
      }
      return;
    }
    final enc = await app.native.encodeSafeImageBase64(imgPath);
    if (enc['safe'] == false) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(enc['reason']?.toString() ?? 'Blocked by Photo Safety Filter')),
        );
      }
      return;
    }
    final b64 = enc['base64']?.toString() ?? '';
    final mime = enc['mime']?.toString() ?? (isGif ? 'image/gif' : 'image/jpeg');
    final dataUri = b64.isNotEmpty ? 'data:$mime;base64,$b64' : '';
    await app.native.savePref('room_bg_photo_${widget.roomSummary.id}', imgPath);
    setState(() {
      _customBgImagePath = imgPath;
      if (dataUri.isNotEmpty) _syncedRoomCustomBgUrl = dataUri;
    });
    if (_isModerator(app) && dataUri.isNotEmpty) {
      final ack = await _rt.emitWithAck('room:update_settings', {
        'roomId': widget.roomSummary.id,
        'actorId': app.user!.id,
        'customBgUrl': dataUri,
        'roomThemeId': 'custom_gif',
      });
      if (ack?['ok'] != true && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ack?['error']?.toString() ?? 'Background upload failed to broadcast')),
        );
      }
    } else if (!_isModerator(app) && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Only Room Owner / Super Admin / Admin can sync backgrounds to everyone.')),
      );
    }
    refreshSheet();
  }

  Future<void> _clearRoomCustomBackground(AppState app, VoidCallback refreshSheet) async {
    await app.native.savePref('room_bg_photo_${widget.roomSummary.id}', null);
    setState(() {
      _customBgImagePath = null;
      _syncedRoomCustomBgUrl = '';
      _syncedRoomThemeId = app.activeTheme.id;
    });
    if (_isModerator(app)) {
      await _rt.emitWithAck('room:update_settings', {
        'roomId': widget.roomSummary.id,
        'actorId': app.user!.id,
        'customBgUrl': '',
        'roomThemeId': app.activeTheme.id,
      });
    }
    refreshSheet();
  }

  void _openRoomThemeAndPhotoSheet(AppState app) {
    final user = app.user;
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF140F26),
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('🎨 Room Themes & Looping GIF / Photo Background',
                      style: TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 6),
                  Text(
                    user != null && user.isNewUserTrialActive
                        ? '7-Day New User Pass Active (${user.trialDaysLeft}d left): All GIF Themes Unlocked Free!'
                        : ((user?.canUseGifTheme ?? false)
                            ? 'Select Night City, Emerald Jungle, Starry Sky or upload a GIF / Photo (synced live!):'
                            : 'Static Themes Free • Animated GIF Themes unlock at Recharge Level 5 (Lv.${user?.rechargeLevel ?? 1})'),
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: app.themes.map((t) {
                      final activeId = _syncedRoomThemeId.isNotEmpty ? _syncedRoomThemeId : app.activeTheme.id;
                      final selected = _customBgImagePath == null && _syncedRoomCustomBgUrl.isEmpty && activeId == t.id;
                      return ChoiceChip(
                        label: Text(t.name, style: const TextStyle(fontSize: 12)),
                        selected: selected,
                        onSelected: (_) => _applyRoomPresetTheme(app, t, () => setSheetState(() {})),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    icon: const Icon(Icons.gif_box_rounded),
                    label: const Text('Upload Custom Animated GIF or Photo Theme'),
                    onPressed: () => _pickRoomCustomBackground(app, () => setSheetState(() {})),
                  ),
                  if (_customBgImagePath != null || _syncedRoomCustomBgUrl.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.clear),
                      label: const Text('Clear Custom GIF / Photo Theme'),
                      onPressed: () => _clearRoomCustomBackground(app, () => setSheetState(() {})),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openVisitorsSheet(AppState app) {
    final seatedIds = _seats.where((s) => s.userId != null).map((s) => s.userId!).toSet();
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF140F26),
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '👥 Live People in Room ($_liveViewerCount Online • ${seatedIds.length}/$_activeSeatCount Seated)',
                  style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: _visitors.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 20),
                          child: Text('Waiting for room members...', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70)),
                        )
                      : ListView.builder(
                          shrinkWrap: true,
                          itemCount: _visitors.length,
                          itemBuilder: (_, i) {
                            final v = _visitors[i];
                            final vid = v['userId']?.toString() ?? '';
                            final vName = v['displayName']?.toString() ?? 'Guest';
                            final isSAdmin = _superAdmins.contains(vid);
                            final isAdm = _normalAdmins.contains(vid);
                            final isOwnerUser = vid == widget.roomSummary.ownerId;
                            return ListTile(
                              leading: CircleAvatar(
                                backgroundImage: safeAvatarProvider(v['avatarUrl']?.toString()),
                                child: safeAvatarProvider(v['avatarUrl']?.toString()) != null
                                    ? null
                                    : Text(vName.characters.first.toUpperCase()),
                              ),
                              title: Text(
                                '${isOwnerUser ? "👑 " : (isSAdmin ? "⭐ " : (isAdm ? "🛡️ " : ""))}$vName',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                              ),
                              subtitle: Text(
                                'ID: ${v['mastiId'] ?? vid} • ${seatedIds.contains(vid) ? "On Mic Seat" : "Audience"}',
                                style: const TextStyle(color: Colors.white70, fontSize: 11),
                              ),
                              trailing: vid == app.user?.id
                                  ? const Chip(label: Text('You', style: TextStyle(fontSize: 10)))
                                  : Wrap(
                                      spacing: 4,
                                      children: [
                                        if (_isOwner(app)) ...[
                                          ActionChip(
                                            label: Text(isSAdmin ? 'Remove S.Admin' : 'Super Admin', style: const TextStyle(fontSize: 10)),
                                            onPressed: () async {
                                              final nextRole = isSAdmin ? 'none' : 'super_admin';
                                              await _assignRoomRole(app, vid, nextRole);
                                              if (ctx.mounted) setSheetState(() {});
                                            },
                                          ),
                                          ActionChip(
                                            label: Text(isAdm ? 'Remove Admin' : 'Admin', style: const TextStyle(fontSize: 10)),
                                            onPressed: () async {
                                              final nextRole = isAdm ? 'none' : 'admin';
                                              await _assignRoomRole(app, vid, nextRole);
                                              if (ctx.mounted) setSheetState(() {});
                                            },
                                          ),
                                        ],
                                        if (_isModerator(app))
                                          IconButton(
                                            icon: const Icon(Icons.block, color: Colors.redAccent, size: 18),
                                            onPressed: () async {
                                              await _rt.emitWithAck('room:viewer_control', {
                                                'roomId': widget.roomSummary.id,
                                                'ownerId': app.user!.id,
                                                'targetUserId': vid,
                                                'decision': 'block',
                                              });
                                              if (ctx.mounted) Navigator.pop(ctx);
                                            },
                                          ),
                                      ],
                                    ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openVoiceFxSheet(AppState app) {
    showModalBottomSheet(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Multi-Threaded Voice DSP & Noise Cancellation', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              SwitchListTile(
                title: Text(_noiseCancellation ? 'Clean Voice (Noise Cancellation ON)' : 'Super Mic (Raw HD + Background)'),
                subtitle: Text(
                  _noiseCancellation
                      ? 'Cancels ambient fan/hiss noise for clear speech'
                      : 'Captures all background audio & ambience with zero filtering',
                  style: const TextStyle(fontSize: 11),
                ),
                value: _noiseCancellation,
                onChanged: (v) async {
                  setState(() => _noiseCancellation = v);
                  setSheetState(() {});
                  await app.native.setNoiseCancellation(v);
                },
              ),
              const Text('Select Voice Changer (5 Presets):'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: _voicePresets.map((p) {
                  return ChoiceChip(
                    label: Text(p['label']!),
                    selected: _voiceChanger == p['id'],
                    onSelected: (_) async {
                      setState(() => _voiceChanger = p['id']!);
                      setSheetState(() {});
                      await app.native.setVoiceChanger(_voiceChanger);
                      await _rt.emitWithAck('seat:audio_state', {
                        'roomId': widget.roomSummary.id,
                        'userId': app.user!.id,
                        'voiceChanger': _voiceChanger,
                      });
                    },
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _executeGiftSend(
    AppState app,
    GiftItem gift, {
    String? recipientId,
    bool sendToAllMic = false,
    int quantity = 1,
  }) async {
    final seatedIds = _seats.where((s) => s.userId != null && s.userId != app.user!.id).map((s) => s.userId!).toList();
    final targetList = sendToAllMic
        ? (seatedIds.isNotEmpty ? seatedIds : [widget.roomSummary.ownerId])
        : [recipientId ?? widget.roomSummary.ownerId];

    final ack = await _rt.emitWithAck('room:send_gift', {
      'roomId': widget.roomSummary.id,
      'senderId': app.user!.id,
      'recipientId': targetList.first,
      if (sendToAllMic) 'recipientIds': targetList,
      'giftId': gift.id,
      'quantity': quantity,
    });
    if (!mounted) return;
    if (ack != null && ack['ok'] == true && ack['transaction'] is Map) {
      final tx = Map<String, dynamic>.from(ack['transaction'] as Map);
      app.user!.coins = (tx['senderBalance'] as num).toInt();
      if (tx['topContributors'] is List) {
        _topContributors = (tx['topContributors'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
      _triggerLuxuryGiftOverlay(tx);
    } else {
      final totalCost = gift.coinCost * quantity * targetList.length;
      app.user!.coins = (app.user!.coins - totalCost).clamp(0, 9999999999999);
    }

    _comboResetTimer?.cancel();
    setState(() {
      _previewUnlocked = true;
      if (_comboGift?.id == gift.id) {
        _comboCount += quantity;
      } else {
        _comboGift = gift;
        _comboCount = quantity;
      }
      _comboRecipientId = sendToAllMic ? null : targetList.first;
      _comboQuantity = quantity;
    });
    _comboResetTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _comboCount = 0);
    });
    _sendComment(
      app,
      customText: '${gift.emoji} sent ${quantity > 1 ? "${quantity}x " : ""}${gift.name}${sendToAllMic ? " to ALL on Mic!" : "!"}',
    );
  }

  void _openGiftSheet(AppState app, {String? recipientId}) {
    String activeCategory = 'popular';
    String selectedTarget = recipientId ?? widget.roomSummary.ownerId;
    bool sendToAllMic = false;
    int selectedQty = 1;
    final gifts = app.gifts;
    GiftItem? selectedGift = gifts.isNotEmpty ? gifts.first : null;
    final seatedSpeakers = _seats.where((s) => s.userId != null).toList();
    const categories = [
      {'id': 'popular', 'label': '🔥 Popular'},
      {'id': 'lucky', 'label': '🍀 Lucky 50x'},
      {'id': 'luxury', 'label': '👑 Luxury'},
      {'id': 'couple', 'label': '💑 Couple'},
      {'id': 'newyear', 'label': '🎆 2027'},
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF120C22),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final filtered = gifts.where((g) => g.category == activeCategory).toList();
          final displayList = filtered.isNotEmpty ? filtered : gifts;
          if (selectedGift == null || !displayList.any((g) => g.id == selectedGift!.id)) {
            selectedGift = displayList.first;
          }
          final targetCount = sendToAllMic
              ? seatedSpeakers.where((s) => s.userId != app.user!.id).length.clamp(1, 20)
              : 1;
          final estCost = (selectedGift?.coinCost ?? 10) * selectedQty * targetCount;

          return SafeArea(
            child: SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.72,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('🪙 ${app.formatCoins(app.user!.coins)}',
                            style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold, fontSize: 14)),
                        TextButton.icon(
                          icon: const Icon(Icons.add_circle, size: 16),
                          label: const Text('+1T Coins'),
                          onPressed: () {
                            app.addUnlimitedCoins();
                            setSheetState(() {});
                          },
                        ),
                      ],
                    ),
                    // Recipient Selector ("Host" / Speaker Seats / "All on Mic")
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text('✨ All on Mic (${seatedSpeakers.length})', style: const TextStyle(fontSize: 11)),
                              selected: sendToAllMic,
                              onSelected: (_) => setSheetState(() => sendToAllMic = true),
                            ),
                          ),
                          for (final sp in seatedSpeakers)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text('${sp.seatIndex == 0 ? "👑 " : ""}${sp.displayName ?? "Seat"}', style: const TextStyle(fontSize: 11)),
                                selected: !sendToAllMic && selectedTarget == sp.userId,
                                onSelected: (_) => setSheetState(() {
                                  sendToAllMic = false;
                                  selectedTarget = sp.userId ?? widget.roomSummary.ownerId;
                                }),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    // Gift Category Tabs
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: categories.map((cat) {
                          final active = activeCategory == cat['id'];
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(cat['label']!, style: const TextStyle(fontSize: 11.5)),
                              selected: active,
                              onSelected: (_) => setSheetState(() {
                                activeCategory = cat['id']!;
                                final next = gifts.where((g) => g.category == activeCategory).toList();
                                if (next.isNotEmpty) selectedGift = next.first;
                              }),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    // 4-Column Pro Gift Grid
                    Expanded(
                      child: GridView.builder(
                        itemCount: displayList.length,
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          childAspectRatio: 0.78,
                        ),
                        itemBuilder: (_, i) {
                          final g = displayList[i];
                          final selected = selectedGift?.id == g.id;
                          return InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => setSheetState(() => selectedGift = g),
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: selected
                                    ? Colors.pinkAccent.withValues(alpha: 0.22)
                                    : Colors.white.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: selected ? Colors.amberAccent : Colors.white.withValues(alpha: 0.12),
                                  width: selected ? 1.8 : 1,
                                ),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (g.isLucky)
                                    Align(
                                      alignment: Alignment.topRight,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                        decoration: BoxDecoration(color: Colors.amber, borderRadius: BorderRadius.circular(6)),
                                        child: const Text('50x', style: TextStyle(color: Colors.black, fontSize: 8, fontWeight: FontWeight.w900)),
                                      ),
                                    ),
                                  Text(g.emoji, style: const TextStyle(fontSize: 26)),
                                  const SizedBox(height: 4),
                                  Text(
                                    g.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600),
                                  ),
                                  Text(
                                    '🪙 ${g.coinCost}',
                                    style: const TextStyle(color: Colors.amberAccent, fontSize: 9.5, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 8),
                    // Multipliers (x1, x5, x10, x66, x99, x520) + Send CTA
                    Row(
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [1, 5, 10, 66, 99, 520].map((q) {
                                final active = selectedQty == q;
                                return Padding(
                                  padding: const EdgeInsets.only(right: 4),
                                  child: ChoiceChip(
                                    label: Text('x$q', style: const TextStyle(fontSize: 11)),
                                    selected: active,
                                    onSelected: (_) => setSheetState(() => selectedQty = q),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: Colors.pinkAccent),
                          icon: const Icon(Icons.send_rounded, size: 16),
                          label: Text('Send ($estCost)'),
                          onPressed: selectedGift == null
                              ? null
                              : () async {
                                  final g = selectedGift!;
                                  Navigator.pop(ctx);
                                  await _executeGiftSend(
                                    app,
                                    g,
                                    recipientId: selectedTarget,
                                    sendToAllMic: sendToAllMic,
                                    quantity: selectedQty,
                                  );
                                },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _playCustomMediaOrWebsiteUrl(AppState app, String rawUrl, {String title = 'Movie / Web Stream'}) async {
    var url = rawUrl.trim();
    if (url.isEmpty) return;
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'https://$url';
    }
    final isDirectMedia = _isDirectMediaUrl(url);
    if (!isDirectMedia && _dataSaverEnabled && !url.contains('vq=')) {
      url = url.contains('?') ? '$url&vq=small' : '$url?vq=small';
    }
    if (isDirectMedia) {
      setState(() {
        _liveTvMode = false;
        _isScreenSharing = false;
        _videoModeEnabled = true;
        _youtubeMode = false;
      });
      await _switchMovieSource(url);
      await _rt.emitWithAck('media:action', {
        'roomId': widget.roomSummary.id,
        'userId': app.user!.id,
        'action': 'share_movie',
        'mediaUrl': url,
        'title': title,
      });
    } else {
      setState(() {
        _liveTvMode = false;
        _isScreenSharing = false;
        _audioPlayerMode = false;
        _youtubeWebUrl = url;
        _youtubeMode = true;
        _videoModeEnabled = true;
        _showPlayerControls = true;
      });
      _resetControlsAutoHide();
      await _rt.emitWithAck('media:action', {
        'roomId': widget.roomSummary.id,
        'userId': app.user!.id,
        'action': 'share_movie',
        'mediaUrl': url,
        'title': title,
      });
      await app.recordMovieProgress(
        title: title,
        streamUrl: url,
        posterUrl: _currentMoviePoster,
        type: 'youtube',
      );
    }
  }

  Future<void> _openKickDurationPicker(
    AppState app,
    int seatIdx,
    String targetId,
    String targetName,
  ) async {
    const options = [
      {'label': '10 Minutes', 'hours': 0.167},
      {'label': '1 Hour', 'hours': 1.0},
      {'label': '2 Hours', 'hours': 2.0},
      {'label': '24 Hours', 'hours': 24.0},
    ];
    await showModalBottomSheet(
      context: context,
      builder: (dCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Kick Out $targetName', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 6),
              const Text('Select kick-out ban duration:', style: TextStyle(fontSize: 12, color: Colors.white70)),
              const SizedBox(height: 10),
              ...options.map((opt) => ListTile(
                    dense: true,
                    leading: const Icon(Icons.timer_off_rounded, color: Colors.redAccent),
                    title: Text(opt['label']!.toString()),
                    onTap: () async {
                      Navigator.pop(dCtx);
                      if (seatIdx >= 0 && seatIdx < _seats.length) {
                        setState(() => _seats[seatIdx] = SeatInfo(seatIndex: seatIdx, preMuted: _seats[seatIdx].preMuted));
                      }
                      await _rt.emitWithAck('room:kick_user', {
                        'roomId': widget.roomSummary.id,
                        'actorId': app.user!.id,
                        'targetUserId': targetId,
                        'hours': opt['hours'],
                      });
                    },
                  )),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openStreamQualitySheet(AppState app) async {
    const presets = [
      {'h': 144, 'label': '144p • Ultra Low Data (No Buffer)'},
      {'h': 240, 'label': '240p • Data Saver Smooth'},
      {'h': 360, 'label': '360p • Smooth Balanced'},
      {'h': 480, 'label': '480p • Normal Mode (Default)'},
      {'h': 720, 'label': '720p • Max Allowed HD'},
    ];
    await showModalBottomSheet(
      context: context,
      builder: (qCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Stream Quality Cap (144p – 720p)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 4),
              const Text('Normal mode plays 480p; cap stays strictly at 720p max to prevent buffering.', style: TextStyle(fontSize: 11.5, color: Colors.white70)),
              const SizedBox(height: 8),
              ...presets.map((p) {
                final h = p['h'] as int;
                final sel = _streamMaxHeight == h;
                return ListTile(
                  dense: true,
                  leading: Icon(sel ? Icons.check_circle : Icons.speed_rounded, color: sel ? app.activeTheme.accent : Colors.white70),
                  title: Text(p['label']!.toString()),
                  onTap: () async {
                    Navigator.pop(qCtx);
                    setState(() {
                      _streamMaxHeight = h;
                      _selectedQuality = '${h}p';
                    });
                    if (_currentMediaUrl.isNotEmpty && _currentMediaUrl.toLowerCase().contains('.m3u8')) {
                      await _switchMovieSource(_currentMediaUrl, backupUrl: _activeLiveTvChannel?['backupUrl']?.toString());
                    }
                  },
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _tuneLiveTvChannel(
    AppState app,
    Map<String, dynamic> ch,
    List<Map<String, dynamic>> list,
    int idx,
  ) async {
    final id = ch['id']?.toString() ?? '';
    final isVip = ch['accessTier'] == 'vip' && !_unlockedVipChannels.contains(id);
    final cost = (ch['unlockCoins'] as num?)?.toInt() ?? 25;
    if (isVip) {
      if ((app.user?.coins ?? 0) < cost) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Need $cost coins to unlock VIP channel ${ch['name']}')),
          );
        }
        return;
      }
      app.user!.coins -= cost;
      _unlockedVipChannels.add(id);
    }
    String url = ch['streamUrl']?.toString() ?? '';
    final altMap = ch['altStreams'] is Map ? Map<String, dynamic>.from(ch['altStreams'] as Map) : null;
    if (altMap != null && _movieAudioLanguage != 'Auto') {
      final matchedKey = altMap.keys.firstWhere(
        (k) => k.toLowerCase() == _movieAudioLanguage.toLowerCase(),
        orElse: () => '',
      );
      if (matchedKey.isNotEmpty && altMap[matchedKey]?.toString().isNotEmpty == true) {
        url = altMap[matchedKey].toString();
      }
    }
    if (url.isEmpty) return;
    setState(() {
      _activeLiveTvChannel = Map<String, dynamic>.from(ch);
      _liveTvChannels = List<Map<String, dynamic>>.from(list);
      _liveTvIndex = idx.clamp(0, _liveTvChannels.length - 1);
      _liveTvChannelName = ch['name']?.toString() ?? 'Live TV';
      _liveTvMode = true;
      _isScreenSharing = false;
      _youtubeMode = false;
      _audioPlayerMode = false;
      _videoModeEnabled = true;
    });
    await _switchMovieSource(url, backupUrl: ch['backupUrl']?.toString());
    await _rt.emitWithAck('media:action', {
      'roomId': widget.roomSummary.id,
      'userId': app.user!.id,
      'action': 'share_movie',
      'mediaUrl': url,
      'title': 'LIVE TV: $_liveTvChannelName',
    });
  }

  Future<void> _openLiveTvModeSheet(AppState app) async {
    if (!_isModerator(app)) return;
    final searchCtrl = TextEditingController();
    String cat = 'all';
    List<Map<String, dynamic>> channels = await app.fetchLiveTvChannels();
    bool loading = false;
    if (!mounted) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          Future<void> reload() async {
            setSheetState(() => loading = true);
            final list = await app.fetchLiveTvChannels(category: cat, query: searchCtrl.text);
            if (!ctx.mounted) return;
            setSheetState(() {
              channels = list;
              loading = false;
            });
          }

          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.78,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.live_tv_rounded, color: Colors.tealAccent),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Live TV Mode (Hindi, Punjabi, Sports, Discovery)',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.translate_rounded, size: 14),
                        label: Text('Audio: $_movieAudioLanguage', style: const TextStyle(fontSize: 10.5)),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _openMovieLanguageSheet(app);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        const Text('Quality: ', style: TextStyle(fontSize: 11, color: Colors.white70)),
                        for (final h in [144, 240, 360, 480, 720])
                          Padding(
                            padding: const EdgeInsets.only(right: 5),
                            child: ChoiceChip(
                              label: Text(h == 480 ? '480p Normal' : (h == 720 ? '720p Max' : '${h}p'), style: const TextStyle(fontSize: 10.5)),
                              selected: _streamMaxHeight == h,
                              onSelected: (_) {
                                setState(() {
                                  _streamMaxHeight = h;
                                  _selectedQuality = '${h}p';
                                });
                                setSheetState(() {});
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: searchCtrl,
                          onSubmitted: (_) => reload(),
                          decoration: const InputDecoration(
                            hintText: 'Search 9XM, Punjabi, Cricket, Discovery, Animal Planet...',
                            isDense: true,
                            prefixIcon: Icon(Icons.search),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      FilledButton.tonal(onPressed: reload, child: const Text('Find')),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: ['all', 'Music', 'Punjabi', 'Sports', 'Discovery', 'Dual Audio', 'Movies', 'News', 'VIP'].map((c) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(c == 'all' ? 'All' : c, style: const TextStyle(fontSize: 11)),
                            selected: cat == c,
                            onSelected: (_) {
                              cat = c;
                              reload();
                            },
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  if (loading) const LinearProgressIndicator(minHeight: 2),
                  const SizedBox(height: 6),
                  Expanded(
                    child: ListView.builder(
                      itemCount: channels.length,
                      itemBuilder: (_, i) {
                        final ch = channels[i];
                        final isVip = ch['accessTier'] == 'vip' && !_unlockedVipChannels.contains(ch['id']);
                        final isDual = ch['dualAudio'] == true;
                        final langs = (ch['languages'] is List) ? (ch['languages'] as List).join(', ') : '';
                        return Card(
                          child: ListTile(
                            dense: true,
                            leading: CircleAvatar(
                              backgroundColor: isVip ? Colors.amber.withValues(alpha: 0.25) : Colors.teal.withValues(alpha: 0.25),
                              child: Icon(isVip ? Icons.workspace_premium : Icons.tv, color: isVip ? Colors.amber : Colors.tealAccent, size: 18),
                            ),
                            title: Row(
                              children: [
                                Expanded(child: Text(ch['name']?.toString() ?? 'TV', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
                                if (isDual)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                    decoration: BoxDecoration(color: Colors.pinkAccent.withValues(alpha: 0.22), borderRadius: BorderRadius.circular(6)),
                                    child: const Text('Dual Audio', style: TextStyle(fontSize: 9, color: Colors.pinkAccent, fontWeight: FontWeight.bold)),
                                  ),
                              ],
                            ),
                            subtitle: Text('${ch['category']} • ${ch['badge']}${langs.isNotEmpty ? " [$langs]" : ""}', style: const TextStyle(fontSize: 10.5)),
                            trailing: FilledButton(
                              onPressed: () {
                                Navigator.pop(ctx);
                                _tuneLiveTvChannel(app, ch, channels, i);
                              },
                              child: Text(isVip ? 'Unlock ${ch['unlockCoins']}' : 'Watch'),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _openMovieLanguageSheet(AppState app) async {
    const langs = [
      {'name': 'Auto', 'code': 'en', 'subtitle': 'Original audio & tracks'},
      {'name': 'Hindi', 'code': 'hi', 'subtitle': 'हिंदी ऑडियो / डब्ड व कैप्शन'},
      {'name': 'English', 'code': 'en', 'subtitle': 'English audio & subtitles'},
      {'name': 'Tamil', 'code': 'ta', 'subtitle': 'தமிழ் / Tamil dubbed & CC'},
      {'name': 'Telugu', 'code': 'te', 'subtitle': 'తెలుగు / Telugu dubbed & CC'},
      {'name': 'Punjabi', 'code': 'pa', 'subtitle': 'ਪੰਜਾਬੀ / Punjabi audio & CC'},
      {'name': 'Urdu', 'code': 'ur', 'subtitle': 'اردو / Urdu audio & CC'},
      {'name': 'Bengali', 'code': 'bn', 'subtitle': 'বাংলা / Bengali audio & CC'},
    ];

    await showModalBottomSheet(
      context: context,
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.translate_rounded, color: app.activeTheme.accent),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Movie Audio & Language Switcher',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
                Chip(label: Text(_movieAudioLanguage, style: const TextStyle(fontSize: 11))),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Select a language to switch audio/CC tracks on supported players OR find the dubbed movie stream.',
              style: TextStyle(fontSize: 11, color: Colors.white70),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: langs.map((l) {
                final name = l['name']!;
                final code = l['code']!;
                final selected = _movieAudioLanguage == name;
                return ChoiceChip(
                  label: Text(name, style: const TextStyle(fontSize: 12)),
                  selected: selected,
                  onSelected: (_) async {
                    Navigator.pop(context);
                    setState(() => _movieAudioLanguage = name);
                    if (_youtubeMode) {
                      await app.native.ytSetLanguage(code, name);
                    } else if (_liveTvMode && _activeLiveTvChannel != null) {
                      await _tuneLiveTvChannel(app, _activeLiveTvChannel!, _liveTvChannels, _liveTvIndex);
                    } else if (_currentMediaUrl.toLowerCase().contains('.m3u8')) {
                      await _switchMovieSource(_currentMediaUrl);
                    } else if (name != 'Auto') {
                      final results = await app.searchOnlineMovies(_currentMovieTitle.isNotEmpty ? _currentMovieTitle : 'movie', lang: name);
                      final dubbed = results.firstWhere(
                        (m) => m['type'] == 'mp4' && (m['streamUrl']?.toString() ?? '') != _currentMediaUrl,
                        orElse: () => <String, dynamic>{},
                      );
                      if (dubbed.isNotEmpty && dubbed['streamUrl']?.toString().isNotEmpty == true) {
                        setState(() => _currentMovieTitle = dubbed['title']?.toString() ?? _currentMovieTitle);
                        await _switchMovieSource(dubbed['streamUrl'].toString());
                        return;
                      }
                    }
                    if (!mounted) return;
                    if (name == 'Auto') {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Audio & Captions set to Auto/Original')),
                      );
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Language set to $name (audio/CC applied if stream supports it)'),
                          action: SnackBarAction(
                            label: 'Find $name Dub',
                            onPressed: () => _openOnlineMoviesSheet(
                              app,
                              initialLang: name,
                              initialQuery: _currentMovieTitle,
                            ),
                          ),
                        ),
                      );
                    }
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            FilledButton.tonalIcon(
              icon: const Icon(Icons.movie_filter_rounded),
              label: Text(
                _movieAudioLanguage == 'Auto'
                    ? 'Browse Movies by Language'
                    : 'Find Movies in $_movieAudioLanguage Audio',
              ),
              onPressed: () {
                Navigator.pop(context);
                _openOnlineMoviesSheet(
                  app,
                  initialLang: _movieAudioLanguage == 'Auto' ? 'Hindi' : _movieAudioLanguage,
                  initialQuery: _currentMovieTitle,
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openOnlineMoviesSheet(
    AppState app, {
    String? initialQuery,
    String initialLang = 'all',
  }) async {
    if (!_isModerator(app)) return;
    final searchCtrl = TextEditingController(text: initialQuery ?? '');
    final urlCtrl = TextEditingController(text: _movieUrlCtrl.text);
    String selectedLang = initialLang;
    List<Map<String, dynamic>> movies = app.instantDefaultMovies(
      (initialQuery?.trim().isNotEmpty == true) ? initialQuery! : 'latest',
    );
    bool loading = true;
    String selectedTag = initialLang != 'all' ? initialLang : 'Latest';
    if (!mounted) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          Future<void> searchNow([String? overrideQ, String? overrideLang]) async {
            final q = (overrideQ ?? searchCtrl.text).trim();
            final lg = overrideLang ?? selectedLang;
            setSheetState(() => loading = true);
            final list = await app.searchOnlineMovies(q.isEmpty ? 'latest' : q, lang: lg);
            if (!ctx.mounted) return;
            setSheetState(() {
              movies = list;
              loading = false;
            });
          }

          if (loading && movies.length == app.instantDefaultMovies('latest').length) {
            Future.microtask(() async {
              final fresh = await app.searchOnlineMovies(
                (initialQuery?.trim().isNotEmpty == true) ? initialQuery! : 'latest',
                lang: selectedLang,
              );
              if (!ctx.mounted) return;
              setSheetState(() {
                movies = fresh;
                loading = false;
              });
            });
          }

          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.80,
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 14, 16, MediaQuery.of(ctx).viewInsets.bottom + 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Online Movies List, Multi-Search & URL Player',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                      ),
                      DropdownButton<String>(
                        value: selectedLang == 'Auto' ? 'all' : selectedLang,
                        underline: const SizedBox.shrink(),
                        items: const [
                          DropdownMenuItem(value: 'all', child: Text('All Lang', style: TextStyle(fontSize: 12))),
                          DropdownMenuItem(value: 'Hindi', child: Text('Hindi', style: TextStyle(fontSize: 12))),
                          DropdownMenuItem(value: 'English', child: Text('English', style: TextStyle(fontSize: 12))),
                          DropdownMenuItem(value: 'Tamil', child: Text('Tamil', style: TextStyle(fontSize: 12))),
                          DropdownMenuItem(value: 'Telugu', child: Text('Telugu', style: TextStyle(fontSize: 12))),
                          DropdownMenuItem(value: 'Punjabi', child: Text('Punjabi', style: TextStyle(fontSize: 12))),
                          DropdownMenuItem(value: 'Urdu', child: Text('Urdu', style: TextStyle(fontSize: 12))),
                        ],
                        onChanged: (v) {
                          if (v == null) return;
                          setSheetState(() => selectedLang = v);
                          searchNow(null, v);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: searchCtrl,
                          onSubmitted: (_) {
                            selectedTag = 'Custom';
                            searchNow();
                          },
                          decoration: const InputDecoration(
                            hintText: 'Search Any New or Old Movie (Hindi, Action, Sci-Fi...)',
                            isDense: true,
                            prefixIcon: Icon(Icons.movie_creation_outlined),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      FilledButton(
                        onPressed: () {
                          selectedTag = 'Custom';
                          searchNow();
                        },
                        child: const Text('Search'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            avatar: const Icon(Icons.history, size: 14),
                            label: Text('History (${app.watchHistory.length})', style: const TextStyle(fontSize: 11)),
                            selected: selectedTag == 'History',
                            onSelected: (_) {
                              setSheetState(() {
                                selectedTag = 'History';
                                loading = false;
                                movies = app.watchHistory.map((h) {
                                  final posMs = (h['positionMs'] as num?)?.toInt() ?? 0;
                                  final durMs = (h['durationMs'] as num?)?.toInt() ?? 0;
                                  final posStr = _formatMs(posMs);
                                  final durStr = durMs > 0 ? ' / ${_formatMs(durMs)}' : '';
                                  return {
                                    ...h,
                                    'year': 'Resume',
                                    'category': 'Watched Recently',
                                    'badge': posMs > 3000 ? 'Resume $posStr$durStr' : 'Watched',
                                    'supportedLanguages': const ['Resume Playback'],
                                  };
                                }).toList();
                              });
                            },
                          ),
                        ),
                        ...['Latest', 'Video Songs', 'Hollywood Dual', 'Bollywood', 'Hindi', 'Dual Audio', 'Action', 'Sci-Fi', 'Comedy', 'Classic'].map((tag) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(tag, style: const TextStyle(fontSize: 11)),
                              selected: selectedTag == tag,
                              onSelected: (_) {
                                selectedTag = tag;
                                searchCtrl.text = tag == 'Latest' ? '' : tag;
                                searchNow(tag == 'Latest' ? 'latest' : '$tag movie');
                              },
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: urlCtrl,
                          decoration: const InputDecoration(
                            hintText: 'Third-party Movie Website or Direct MP4/M3U8 URL',
                            isDense: true,
                            prefixIcon: Icon(Icons.link),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      FilledButton.tonal(
                        onPressed: () {
                          final u = urlCtrl.text.trim();
                          if (u.isEmpty) return;
                          _movieUrlCtrl.text = u;
                          Navigator.pop(ctx);
                          _playCustomMediaOrWebsiteUrl(app, u, title: 'Custom Movie Stream');
                        },
                        child: const Text('Open URL'),
                      ),
                    ],
                  ),
                  if (loading) const Padding(padding: EdgeInsets.only(top: 6), child: LinearProgressIndicator(minHeight: 2)),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.builder(
                      itemCount: movies.length,
                      itemBuilder: (_, i) {
                        final m = movies[i];
                        final isYt = m['type'] == 'youtube';
                        final isWeb = m['type'] == 'web';
                        final posterUrl = m['posterUrl']?.toString() ?? '';
                        final movieTitle = m['title']?.toString() ?? 'Online Movie';
                        final rawLangs = (m['supportedLanguages'] is List)
                            ? (m['supportedLanguages'] as List).map((e) => e.toString()).toList()
                            : <String>[];
                        final isDual = m['dualAudio'] == true;
                        final savedMs = app.getSavedResumePositionMs(m['streamUrl']?.toString() ?? '');
                        void launchSelectedMovie() {
                          _currentMovieTitle = movieTitle;
                          _currentMoviePoster = posterUrl;
                          Navigator.pop(ctx);
                          _playCustomMediaOrWebsiteUrl(
                            app,
                            m['streamUrl']?.toString() ?? '',
                            title: movieTitle,
                          );
                        }
                        return Card(
                          color: Colors.black.withValues(alpha: 0.35),
                          margin: const EdgeInsets.only(bottom: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: launchSelectedMovie,
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: Container(
                                      width: 54,
                                      height: 74,
                                      color: isYt
                                          ? Colors.redAccent.withValues(alpha: 0.25)
                                          : (isWeb ? Colors.teal.withValues(alpha: 0.25) : Colors.deepPurple.withValues(alpha: 0.3)),
                                      child: posterUrl.isNotEmpty
                                          ? Image.network(
                                              posterUrl,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, _, _) => Icon(
                                                isYt ? Icons.ondemand_video : (isWeb ? Icons.language : Icons.movie),
                                                color: isYt ? Colors.redAccent : (isWeb ? Colors.tealAccent : Colors.amberAccent),
                                                size: 26,
                                              ),
                                            )
                                          : Icon(
                                              isYt ? Icons.ondemand_video : (isWeb ? Icons.language : Icons.movie),
                                              color: isYt ? Colors.redAccent : (isWeb ? Colors.tealAccent : Colors.amberAccent),
                                              size: 26,
                                            ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          movieTitle,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${m['year'] ?? 'HD'} • ${m['category'] ?? 'Cinema'}',
                                          style: const TextStyle(color: Colors.white70, fontSize: 11),
                                        ),
                                        if (rawLangs.isNotEmpty || isDual) ...[
                                          const SizedBox(height: 3),
                                          Text(
                                            '${isDual ? "Dual Audio • " : "Audio: "}${rawLangs.join(" / ")}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(color: Colors.cyanAccent, fontSize: 10, fontWeight: FontWeight.w500),
                                          ),
                                        ],
                                        const SizedBox(height: 4),
                                        Wrap(
                                          spacing: 4,
                                          runSpacing: 4,
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: isYt
                                                    ? Colors.redAccent.withValues(alpha: 0.25)
                                                    : Colors.deepPurpleAccent.withValues(alpha: 0.28),
                                                borderRadius: BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                m['badge']?.toString() ?? 'Playable',
                                                style: const TextStyle(color: Colors.amberAccent, fontSize: 10, fontWeight: FontWeight.w600),
                                              ),
                                            ),
                                            if (savedMs > 3000 && selectedTag != 'History')
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: Colors.greenAccent.withValues(alpha: 0.2),
                                                  borderRadius: BorderRadius.circular(8),
                                                ),
                                                child: Text(
                                                  'Resume ${_formatMs(savedMs)}',
                                                  style: const TextStyle(color: Colors.greenAccent, fontSize: 10, fontWeight: FontWeight.w600),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    ),
                                    onPressed: launchSelectedMovie,
                                    icon: const Icon(Icons.play_arrow, size: 16),
                                    label: const Text('Play', style: TextStyle(fontSize: 12)),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _openShareSheet(AppState app) {
    if (!_isModerator(app)) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Video Sources, Display Share & In-App APK', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 10),
            FilledButton.icon(
              icon: const Icon(Icons.ondemand_video_rounded),
              style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
              label: const Text('Watch YouTube Together (480p Cap)'),
              onPressed: () {
                Navigator.pop(context);
                setState(() {
                  _youtubeWebUrl = 'https://m.youtube.com';
                  _liveTvMode = false;
                  _videoModeEnabled = true;
                  _youtubeMode = true;
                  _audioPlayerMode = false;
                  _isScreenSharing = false;
                });
              },
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: Colors.deepPurple),
                    icon: const Icon(Icons.movie_filter_rounded),
                    label: const Text('Online Movies'),
                    onPressed: () {
                      Navigator.pop(context);
                      _openOnlineMoviesSheet(app);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: Colors.teal),
                    icon: const Icon(Icons.live_tv_rounded),
                    label: const Text('Live TV Mode'),
                    onPressed: () {
                      Navigator.pop(context);
                      _openLiveTvModeSheet(app);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              icon: const Icon(Icons.music_note_rounded, color: Colors.amberAccent),
              label: const Text('Online Searchable Audio / Music Player'),
              onPressed: () {
                Navigator.pop(context);
                _openOnlineMusicSearchSheet(app);
              },
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              icon: const Icon(Icons.video_library),
              label: const Text('Option 1: Play Phone Video Directly'),
              onPressed: () {
                Navigator.pop(context);
                _openDirectPhoneVideoSheet(app);
              },
            ),
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              icon: const Icon(Icons.install_mobile),
              label: const Text('Option 2: Install / Open App (APK) in MastiPlay'),
              onPressed: () {
                Navigator.pop(context);
                _openInRoomAppsSheet(app);
              },
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: Icon(_isScreenSharing ? Icons.stop_screen_share : Icons.screen_share),
              label: Text(_isScreenSharing ? 'Stop Display Screen Share' : 'Share Display / Screen Live'),
              onPressed: () async {
                Navigator.pop(context);
                if (_isScreenSharing) {
                  await _rt.stopScreenShare(widget.roomSummary.id, app.user!.id);
                  if (mounted) setState(() => _isScreenSharing = false);
                } else {
                  final ok = await _rt.startScreenShare(widget.roomSummary.id, app.user!.id);
                  if (mounted) {
                    setState(() {
                      _isScreenSharing = ok;
                      if (ok) _videoModeEnabled = true;
                    });
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(ok ? 'Display Sharing started!' : 'Grant screen capture permission to share display.')),
                    );
                  }
                }
              },
            ),
            const Divider(height: 22),
            const Text('Or Share Online Movie URL with Room:', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            TextField(
              controller: _movieUrlCtrl,
              decoration: const InputDecoration(
                hintText: 'https://.../movie.mp4 or .m3u8',
                prefixIcon: Icon(Icons.movie),
              ),
            ),
            const SizedBox(height: 10),
            FilledButton.tonalIcon(
              icon: const Icon(Icons.cast_connected),
              label: const Text('Play Movie / Website URL in Room'),
              onPressed: () async {
                final url = _movieUrlCtrl.text.trim().isEmpty
                    ? 'https://download.blender.org/durian/trailer/sintel_trailer-480p.mp4'
                    : _movieUrlCtrl.text.trim();
                Navigator.pop(context);
                await _playCustomMediaOrWebsiteUrl(app, url, title: 'Shared Movie / Website');
              },
            ),
          ],
        ),
      ),
    );
  }

  void _openOwnerAccessSheet(AppState app) {
    showModalBottomSheet(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Owner / Admin Playback & Viewer Access Control', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 10),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'open_all', label: Text('Continue All')),
                  ButtonSegment(value: 'preview_3m', label: Text('3m + Gift')),
                  ButtonSegment(value: 'approved_only', label: Text('Private')),
                ],
                selected: {_accessMode},
                onSelectionChanged: (sel) async {
                  final nextMode = sel.first;
                  setState(() => _accessMode = nextMode);
                  setSheetState(() {});
                  await _rt.emitWithAck('room:set_access_mode', {
                    'roomId': widget.roomSummary.id,
                    'ownerId': app.user!.id,
                    'accessMode': nextMode,
                  });
                },
              ),
              const SizedBox(height: 10),
              if (_pendingApprovals.isNotEmpty)
                ..._pendingApprovals.map((uid) => ListTile(
                      dense: true,
                      title: Text('Approval request: $uid'),
                      trailing: FilledButton(
                        onPressed: () async {
                          await _rt.emitWithAck('room:approve_access', {
                            'roomId': widget.roomSummary.id,
                            'ownerId': app.user!.id,
                            'targetUserId': uid,
                          });
                          setState(() => _pendingApprovals.remove(uid));
                          setSheetState(() {});
                        },
                      child: const Text('Approve'),
                      ),
                    )),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSeatAvatarBody({
    required int idx,
    required bool occupied,
    required bool large,
    required double avatarRadius,
    required Color frameColor,
    required double glowSpread,
    required bool isSpeakingNow,
    required SeatInfo seat,
    required bool isMe,
    required MastiUser user,
    required MastiTheme theme,
  }) {
    final waveColor = _app.activeMicRing.color;
    // Constant outer bounds prevent seats from shifting/shaking when speaking ring animates
    final double slotSize = avatarRadius * 2 + (large ? 18.0 : 14.0);
    return SizedBox(
      width: slotSize,
      height: slotSize,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          // Animated Dual-Ring Speaking Wave Halo (positioned so outer seat size stays 100% fixed)
          if (isSpeakingNow)
            Positioned(
              child: IgnorePointer(
                child: Transform.scale(
                  scale: 1.04 + (_micWaveCtrl.value * 0.22),
                  child: Container(
                    width: slotSize,
                    height: slotSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: waveColor.withValues(alpha: (0.88 - _micWaveCtrl.value * 0.35).clamp(0.25, 0.95)),
                        width: large ? 2.6 : 2.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: waveColor.withValues(alpha: 0.45),
                          blurRadius: 8,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          Container(
            padding: EdgeInsets.all(large ? 3.2 : 2.2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: occupied
                    ? frameColor
                    : ((seat.isLocked || seat.preMuted)
                        ? Colors.redAccent
                        : (_stageStyle == 'couple' ? Colors.pinkAccent : Colors.white24)),
                width: occupied ? (large ? 3.0 : 2.2) : 1.2,
              ),
              boxShadow: occupied
                  ? [
                      BoxShadow(
                        color: (isSpeakingNow ? waveColor : frameColor).withValues(alpha: isSpeakingNow ? 0.78 : 0.62),
                        blurRadius: isSpeakingNow ? (glowSpread * 2.4) : (large ? 14 : 9),
                        spreadRadius: isSpeakingNow ? 2.0 : 1.0,
                      ),
                    ]
                  : null,
            ),
            child: CircleAvatar(
              radius: avatarRadius,
              backgroundColor: occupied
                  ? theme.primary
                  : (_stageStyle == 'couple'
                      ? const Color(0x55FF4081)
                      : (_stageStyle == 'mehfil' ? const Color(0x44FFD54F) : const Color(0x336C5CE7))),
              backgroundImage: occupied
                  ? safeAvatarProvider(seat.avatarUrl, localPath: isMe ? user.localAvatarPath : null)
                  : null,
              child: !occupied
                  ? Icon(
                      seat.isLocked
                          ? Icons.lock_rounded
                          : (seat.preMuted
                              ? Icons.mic_off
                              : (idx == 0
                                  ? Icons.workspace_premium_rounded
                                  : (idx == 1
                                      ? Icons.security_rounded
                                      : (_stageStyle == 'couple'
                                          ? Icons.favorite
                                          : (_stageStyle == 'mehfil' ? Icons.mic_rounded : Icons.mic_none_rounded))))),
                      size: large ? 24 : 15,
                      color: (seat.isLocked || seat.preMuted)
                          ? Colors.redAccent
                          : (idx == 0
                              ? Colors.amberAccent
                              : (idx == 1
                                  ? Colors.cyanAccent
                                  : (_stageStyle == 'couple'
                                      ? Colors.pinkAccent.shade100
                                      : (_stageStyle == 'mehfil' ? Colors.amber.shade200 : Colors.white)))),
                    )
                  : (safeAvatarProvider(seat.avatarUrl, localPath: isMe ? user.localAvatarPath : null) != null
                      ? null
                      : Text(
                          (seat.displayName ?? 'U').characters.first.toUpperCase(),
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: large ? 22 : 13),
                        )),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRoomHudStrip(AppState app, MastiTheme theme) {
    final top3 = _topContributors.take(3).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 2, 10, 4),
      child: Row(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _openInRoomArcadeSheet(app),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.deepPurple.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: theme.accent.withValues(alpha: 0.4)),
              ),
              child: const Text('🎮', style: TextStyle(fontSize: 12)),
            ),
          ),
          if (_tickerText.isNotEmpty) ...[
            const SizedBox(width: 6),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
                ),
                child: Text(
                  _tickerText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: theme.accent, fontSize: 10.5, fontWeight: FontWeight.w600),
                ),
              ),
            ),
            const SizedBox(width: 6),
          ] else
            const Spacer(),
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _openTopContributorsSheet(theme),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [Colors.amber.withValues(alpha: 0.3), Colors.pink.withValues(alpha: 0.25)]),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.5)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('🏆', style: TextStyle(fontSize: 12)),
                  const SizedBox(width: 3),
                  Text(
                    top3.isEmpty ? 'Top 3' : '${top3.first['displayName']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVipEntryOverlay(AppState app, MastiTheme theme) {
    final item = _activeEntryItem!;
    final uName = item['name']?.toString() ?? 'Guest';
    final entryId = item['entryId']?.toString() ?? 'entry_bugatti_drift';
    final level = (item['level'] as num?)?.toInt() ?? 4;
    final gender = (item['gender']?.toString() ?? 'Male').toLowerCase();
    final isFemale = gender.contains('female') || gender == 'f';
    final avatarProv = safeAvatarProvider(
      item['avatarUrl']?.toString(),
      localPath: (item['localAvatarPath']?.toString().isNotEmpty == true) ? item['localAvatarPath']?.toString() : null,
    );
    final isElephant = entryId.contains('elephant');
    final isIronMech = entryId.contains('iron_mech') || entryId.contains('mech');
    final customVid = _entryVideoCtrl;

    return Positioned(
      left: 0,
      right: 0,
      bottom: 120,
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _entryCarCtrl,
          builder: (ctx, _) {
            final t = _entryCarCtrl.value;
            final w = MediaQuery.sizeOf(ctx).width;
            final fade = t < 0.10 ? (t / 0.10) : (t > 0.86 ? ((1.0 - t) / 0.14).clamp(0.0, 1.0) : 1.0);
            final pulse = 0.5 + 0.5 * math.sin(t * math.pi * 8);

            return Opacity(
              opacity: fade.clamp(0.0, 1.0),
              child: SizedBox(
                height: 225,
                width: w,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Main Full-Width Animated Entry Stage (Custom MP4 Video OR Neon Bugatti Drift OR Royal Elephant)
                    Positioned.fill(
                      child: (customVid != null && customVid.value.isInitialized)
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(18),
                              child: FittedBox(
                                fit: BoxFit.cover,
                                child: SizedBox(
                                  width: customVid.value.size.width,
                                  height: customVid.value.size.height,
                                  child: VideoPlayer(customVid),
                                ),
                              ),
                            )
                          : (isIronMech
                              ? Stack(
                                  clipBehavior: Clip.none,
                                  alignment: Alignment.center,
                                  children: [
                                    Positioned.fill(
                                      child: CustomPaint(
                                        painter: _IronMechTransformPainter(progress: t),
                                      ),
                                    ),
                                    Transform.translate(
                                      offset: Offset(
                                        (t < 0.25
                                                ? (-w * 0.45 * (1.0 - Curves.easeOutBack.transform((t / 0.25).clamp(0.0, 1.0))))
                                                : (t > 0.72 ? w * 0.78 * Curves.easeInCubic.transform(((t - 0.72) / 0.28).clamp(0.0, 1.0)) : 0.0)) -
                                            26,
                                        math.sin(t * math.pi * 6) * 5.0 - 4,
                                      ),
                                      child: Transform.scale(
                                        scale: (t < 0.22 ? 0.45 + 0.55 * (t / 0.22) : 1.0 + math.sin(t * math.pi) * 0.08),
                                        child: ShaderMask(
                                          blendMode: BlendMode.srcATop,
                                          shaderCallback: (bounds) {
                                            // First 0.36 -> holographic nano suit-up cyan energy scan sweep!
                                            final scanY = (t / 0.36).clamp(0.0, 1.25);
                                            if (t > 0.40) {
                                              return const LinearGradient(colors: [Colors.transparent, Colors.transparent]).createShader(bounds);
                                            }
                                            return LinearGradient(
                                              begin: Alignment.topCenter,
                                              end: Alignment.bottomCenter,
                                              stops: [
                                                (scanY - 0.22).clamp(0.0, 1.0),
                                                (scanY - 0.06).clamp(0.0, 1.0),
                                                scanY.clamp(0.0, 1.0),
                                              ],
                                              colors: const [
                                                Colors.transparent,
                                                Color(0xBB00E5FF),
                                                Color(0xDDFFD54F),
                                              ],
                                            ).createShader(bounds);
                                          },
                                          child: Image.asset(
                                            'assets/entries/iron_mech_flight.png',
                                            width: 265,
                                            height: 175,
                                            fit: BoxFit.contain,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                )
                              : (isElephant
                              ? Transform.translate(
                                  offset: Offset(
                                    (t < 0.35 ? (-1.0 + Curves.easeOutCubic.transform(t / 0.35)) : (t < 0.72 ? 0.0 : Curves.easeInCubic.transform((t - 0.72) / 0.28))) * (w * 0.55),
                                    math.sin(t * math.pi * 10) * 4.5,
                                  ),
                                  child: Center(
                                    child: SizedBox(
                                      width: 220,
                                      height: 125,
                                      child: CustomPaint(
                                        painter: _GoldenElephantEntryPainter(
                                          walkPhase: t * math.pi * 10,
                                          isFemale: isFemale,
                                          sparklePhase: t,
                                        ),
                                      ),
                                    ),
                                  ),
                                )
                              : RepaintBoundary(
                                  child: CustomPaint(
                                    painter: _BugattiNeonDriftPainter(progress: t),
                                  ),
                                ))),
                    ),
                    // Upper-Right Corner Glowing Winged User DP + Crown + Level Shield + Glowing Name
                    Positioned(
                      right: 14,
                      top: 6,
                      child: Transform.scale(
                        scale: 0.94 + pulse * 0.07,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 112,
                              height: 92,
                              child: Stack(
                                alignment: Alignment.center,
                                clipBehavior: Clip.none,
                                children: [
                                  Positioned.fill(
                                    child: CustomPaint(
                                      painter: _GoldenWingsCrestPainter(glowPhase: pulse),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.all(3),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: const LinearGradient(
                                        colors: [Color(0xFFFFEA00), Color(0xFFFF9100), Color(0xFFFF2E93)],
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: const Color(0xFFFFD54F).withValues(alpha: 0.75 + pulse * 0.25),
                                          blurRadius: 18 + pulse * 8,
                                          spreadRadius: 2,
                                        ),
                                      ],
                                    ),
                                    child: CircleAvatar(
                                      radius: 25,
                                      backgroundColor: const Color(0xFF1F123A),
                                      backgroundImage: avatarProv,
                                      child: avatarProv == null
                                          ? Text(uName.characters.first.toUpperCase(),
                                              style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold))
                                          : null,
                                    ),
                                  ),
                                  const Positioned(
                                    top: 2,
                                    child: Text('👑', style: TextStyle(fontSize: 16)),
                                  ),
                                  Positioned(
                                    bottom: 0,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                                      decoration: BoxDecoration(
                                        gradient: const LinearGradient(colors: [Color(0xFF4A148C), Color(0xFF7C4DFF)]),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: Colors.amberAccent, width: 1.4),
                                      ),
                                      child: Text(
                                        '$level',
                                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900),
                                      ),
                                    )
                                        .animate(onPlay: (c) => c.repeat())
                                        .shimmer(duration: const Duration(milliseconds: 1100), color: Colors.white70),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 2),
                            Container(
                              constraints: const BoxConstraints(maxWidth: 138),
                              child: Text(
                                uName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w900,
                                  shadows: [
                                    Shadow(color: Color(0xFFFFD54F), blurRadius: 14),
                                    Shadow(color: Color(0xFF00E5FF), blurRadius: 8),
                                    Shadow(color: Colors.black, blurRadius: 8, offset: Offset(0, 2)),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildLuxuryGiftOverlay() {
    final tx = _activeGiftOverlay!;
    final emoji = tx['giftEmoji']?.toString() ?? '👑';
    final giftName = tx['giftName']?.toString() ?? 'Royal Gift';
    final sender = tx['senderName']?.toString() ?? 'Player';
    final rec = tx['recipientName']?.toString() ?? 'Host';
    final qty = (tx['quantity'] as num?)?.toInt() ?? 1;
    final luckyWin = (tx['luckyWinCoins'] as num?)?.toInt() ?? 0;

    return Positioned.fill(
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _giftAnimCtrl,
          builder: (_, _) {
            final t = _giftAnimCtrl.value;
            final fade = t < 0.15 ? (t / 0.15) : (t > 0.85 ? ((1.0 - t) / 0.15) : 1.0);
            final zoom = 0.7 + Curves.elasticOut.transform((t / 0.5).clamp(0.0, 1.0)) * 0.45;
            return Opacity(
              opacity: fade.clamp(0.0, 1.0),
              child: Center(
                child: Transform.scale(
                  scale: zoom,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Color(0xEE1A0B2E), Color(0xEE4A1259)]),
                      borderRadius: BorderRadius.circular(26),
                      border: Border.all(color: Colors.amberAccent, width: 2),
                      boxShadow: const [BoxShadow(color: Color(0xAAFF2E93), blurRadius: 28, spreadRadius: 4)],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(emoji, style: const TextStyle(fontSize: 64)),
                        const SizedBox(height: 6),
                        Text(
                          '${qty > 1 ? "${qty}x " : ""}$giftName',
                          style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.w900, fontSize: 18),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$sender ➔ $rec',
                          style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        if (luckyWin > 0) ...[
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(color: Colors.amber, borderRadius: BorderRadius.circular(12)),
                            child: Text(
                              '🎰 LUCKY ${tx['luckyMultiplier']}x (+$luckyWin Coins!)',
                              style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: 12),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _openTopContributorsSheet(MastiTheme theme) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF140F26),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('🏆 Room Top Gifters Podium', style: TextStyle(color: Colors.amberAccent, fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              if (_topContributors.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Text('No gifts sent in this room yet. Send a gift to claim Crown #1!', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70)),
                )
              else
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: _topContributors.length,
                    itemBuilder: (_, i) {
                      final c = _topContributors[i];
                      final medal = i == 0 ? '🥇' : (i == 1 ? '🥈' : (i == 2 ? '🥉' : '#${i + 1}'));
                      return ListTile(
                        dense: true,
                        leading: Text(medal, style: const TextStyle(fontSize: 20)),
                        title: Text(c['displayName']?.toString() ?? 'User', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                        subtitle: Text('ID: ${c['mastiId'] ?? ''}', style: const TextStyle(color: Colors.white54, fontSize: 11)),
                        trailing: Text('🪙 ${c['totalCoins'] ?? 0}', style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold)),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _openInRoomArcadeSheet(AppState app) {
    String status = 'Pick any quick game to play live in this room!';
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF140F26),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('🎮 Room Entertainment Arcade (🪙 ${app.formatCoins(app.user?.coins ?? 0)})',
                    style: const TextStyle(color: Colors.amberAccent, fontSize: 15, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Text(status, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      icon: const Icon(Icons.fastfood, size: 17),
                      label: const Text('Greedy Pizza (20)'),
                      onPressed: () async {
                        try {
                          final r = await app.api.postJson('/games/greedy/play', {
                            'userId': app.user!.id,
                            'roomId': widget.roomSummary.id,
                            'bets': [{'itemId': 'pizza', 'amount': 20}],
                          });
                          app.user!.coins = (r['balance'] as num).toInt();
                          setSheetState(() => status = 'Greedy: ${(r['winningItem'] as Map)['name']}! Won ${r['payout']} coins');
                        } catch (e) {
                          setSheetState(() => status = 'Play failed: $e');
                        }
                      },
                    ),
                    FilledButton.icon(
                      icon: const Icon(Icons.style_rounded, size: 17),
                      label: const Text('Teen Patti (20)'),
                      onPressed: () async {
                        try {
                          final r = await app.api.postJson('/games/teenpatti/play', {
                            'userId': app.user!.id,
                            'roomId': widget.roomSummary.id,
                            'stakeCoins': 20,
                          });
                          app.user!.coins = (r['balance'] as num).toInt();
                          final cards = (r['cards'] as List).map((c) => c['label']).join(' ');
                          setSheetState(() => status = 'Teen Patti [$cards] • ${r['handRank']} (+${r['payout']})');
                        } catch (e) {
                          setSheetState(() => status = 'Play failed: $e');
                        }
                      },
                    ),
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.bolt_rounded, size: 17),
                      label: const Text('Dragon Tiger (20)'),
                      onPressed: () async {
                        try {
                          final r = await app.api.postJson('/games/dragon-tiger/play', {
                            'userId': app.user!.id,
                            'roomId': widget.roomSummary.id,
                            'stakeCoins': 20,
                            'side': 'dragon',
                          });
                          app.user!.coins = (r['balance'] as num).toInt();
                          setSheetState(() => status = 'Dragon ${(r['dragonCard'] as Map)['label']} vs Tiger ${(r['tigerCard'] as Map)['label']} → +${r['payout']}');
                        } catch (e) {
                          setSheetState(() => status = 'Play failed: $e');
                        }
                      },
                    ),
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.casino_rounded, size: 17),
                      label: const Text('Lucky 777 (20)'),
                      onPressed: () async {
                        try {
                          final r = await app.api.postJson('/games/lucky777/play', {
                            'userId': app.user!.id,
                            'roomId': widget.roomSummary.id,
                            'stakeCoins': 20,
                          });
                          app.user!.coins = (r['balance'] as num).toInt();
                          setSheetState(() => status = '[${(r['reels'] as List).join(' ')}] ${r['label']} (+${r['payout']})');
                        } catch (e) {
                          setSheetState(() => status = 'Play failed: $e');
                        }
                      },
                    ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: Colors.amberAccent, foregroundColor: Colors.black),
                      icon: const Icon(Icons.adjust_rounded, size: 17),
                      label: const Text('Real Carrom'),
                      onPressed: () async {
                        Navigator.of(ctx).pop();
                        _boardArenaOpen = true;
                        await openRealBoardGamesSheet(context, app, initialGame: 'carrom', roomId: widget.roomSummary.id, rt: _rt);
                        _boardArenaOpen = false;
                      },
                    ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: Colors.cyanAccent, foregroundColor: Colors.black),
                      icon: const Icon(Icons.casino_rounded, size: 17),
                      label: const Text('Royal Ludo'),
                      onPressed: () async {
                        Navigator.of(ctx).pop();
                        _boardArenaOpen = true;
                        await openRealBoardGamesSheet(context, app, initialGame: 'ludo', roomId: widget.roomSummary.id, rt: _rt);
                        _boardArenaOpen = false;
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  ImageProvider? _roomCoverProvider(String url) {
    return safeAvatarProvider(url);
  }

  Widget _transparentTopAction({
    required String tooltip,
    required Widget icon,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
      tooltip: tooltip,
      icon: icon,
      onPressed: onPressed,
    );
  }

  void _openRoomProfileAndEditSheet(AppState app) {
    final canEditName = _isSuperAdmin(app);
    final canEditDp = _isModerator(app);
    final nameCtrl = TextEditingController(text: _roomTitle);
    final dpCtrl = TextEditingController(text: _roomDpUrl.startsWith('data:') ? '' : _roomDpUrl);
    String previewDp = _roomDpUrl;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: app.activeTheme.surface.withValues(alpha: 0.94),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final prov = _roomCoverProvider(previewDp);
          return Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 18 + MediaQuery.of(ctx).viewInsets.bottom),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 28,
                        backgroundColor: app.activeTheme.primary.withValues(alpha: 0.25),
                        backgroundImage: prov,
                        child: prov == null ? const Icon(Icons.live_tv_rounded, color: Colors.white, size: 28) : null,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_roomTitle, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                            Text(
                              'Host: ${widget.roomSummary.ownerName} (${widget.roomSummary.ownerMastiId})',
                              style: TextStyle(color: app.activeTheme.accent, fontSize: 12),
                            ),
                            Text(
                              'ID: ${widget.roomSummary.id} • ${widget.roomSummary.category}',
                              style: const TextStyle(color: Colors.white60, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Copy Room ID',
                        icon: const Icon(Icons.copy_rounded, color: Colors.white70),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: widget.roomSummary.id));
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Copied Room ID: ${widget.roomSummary.id}')),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Chip(label: Text('${_seats.where((s) => s.userId != null).length}/$_activeSeatCount Seats')),
                      const SizedBox(width: 8),
                      Chip(label: Text('${_visitors.length} Visitors')),
                    ],
                  ),
                  if (canEditDp) ...[
                    const Divider(height: 22),
                    Text(
                      canEditName ? 'Quick Room Name & Room DP Editor' : 'Change Room DP (Admin)',
                      style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold),
                    ),
                    if (canEditName) ...[
                      const SizedBox(height: 8),
                      TextField(
                        controller: nameCtrl,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(
                          labelText: 'Room Name',
                          prefixIcon: Icon(Icons.edit_rounded),
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    TextField(
                      controller: dpCtrl,
                      style: const TextStyle(color: Colors.white),
                      onChanged: (v) => setSheetState(() => previewDp = v.trim()),
                      decoration: const InputDecoration(
                        labelText: 'Room DP Image URL (optional)',
                        prefixIcon: Icon(Icons.image_outlined),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        FilledButton.tonalIcon(
                          icon: const Icon(Icons.photo_library_rounded, size: 17),
                          label: const Text('Pick Phone Photo as DP'),
                          onPressed: () async {
                            final picked = await app.native.pickLocalImagePath();
                            if (picked == null || picked.isEmpty) return;
                            final enc = await app.native.encodeSafeImageBase64(picked);
                            if (enc['safe'] == false) {
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(enc['reason']?.toString() ?? 'Blocked by Safety Filter')),
                                );
                              }
                              return;
                            }
                            final b64 = enc['base64']?.toString() ?? '';
                            final mime = enc['mime']?.toString() ?? 'image/jpeg';
                            if (b64.isNotEmpty) {
                              setSheetState(() {
                                previewDp = 'data:$mime;base64,$b64';
                                dpCtrl.clear();
                              });
                            }
                          },
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.celebration_rounded, size: 17, color: Colors.amber),
                          label: const Text('2027 Gala DP'),
                          onPressed: () {
                            const preset = 'https://picsum.photos/seed/masti_ny2027/640/360';
                            dpCtrl.text = preset;
                            setSheetState(() => previewDp = preset);
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      icon: const Icon(Icons.check_circle_rounded),
                      label: Text(canEditName ? 'Save Room Name & DP' : 'Save Room DP'),
                      onPressed: () async {
                        final newTitle = canEditName && nameCtrl.text.trim().isNotEmpty ? nameCtrl.text.trim() : _roomTitle;
                        final newDp = previewDp.trim();
                        setState(() {
                          _roomTitle = newTitle;
                          _roomDpUrl = newDp;
                        });
                        if (newDp.isNotEmpty) {
                          await app.native.savePref('room_dp_${widget.roomSummary.id}', newDp);
                        }
                        app.updateLocalRoomSummaryCache(
                          widget.roomSummary.id,
                          title: _roomTitle,
                          coverUrl: _roomDpUrl,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        final ack = await _rt.emitWithAck('room:update_settings', {
                          'roomId': widget.roomSummary.id,
                          'actorId': app.user!.id,
                          if (canEditName) 'title': _roomTitle,
                          if (newDp.isNotEmpty) 'coverUrl': newDp,
                        });
                        if (ack != null && ack['ok'] == false && mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(ack['error']?.toString() ?? 'Could not sync Room DP to server')),
                          );
                        }
                        await app.refreshRooms();
                      },
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _openInvitePeopleSheet(AppState app) {
    app.refreshLiveUsers();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: app.activeTheme.surface.withValues(alpha: 0.92),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final users = app.liveUsers.where((u) => u['id']?.toString() != app.user?.id).toList();
          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.65,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Invite Real Users to Room', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                      IconButton(
                        icon: const Icon(Icons.refresh, color: Colors.white70),
                        onPressed: () async {
                          await app.refreshLiveUsers();
                          if (ctx.mounted) setSheetState(() {});
                        },
                      ),
                    ],
                  ),
                  Text('Room: $_roomTitle', style: TextStyle(color: app.activeTheme.accent, fontSize: 12)),
                  const SizedBox(height: 8),
                  Expanded(
                    child: users.isEmpty
                        ? const Center(child: Text('No other users found yet. Share your Masti ID!', style: TextStyle(color: Colors.white70)))
                        : ListView.builder(
                            itemCount: users.length,
                            itemBuilder: (_, idx) {
                              final u = users[idx];
                              final online = u['isOnline'] == true;
                              final name = u['displayName']?.toString() ?? 'User';
                              final mid = u['mastiId']?.toString() ?? '';
                              return ListTile(
                                dense: true,
                                leading: CircleAvatar(
                                  backgroundColor: online ? Colors.green : Colors.white24,
                                  child: Text(name.characters.first.toUpperCase(), style: const TextStyle(color: Colors.white)),
                                ),
                                title: Text('$name ($mid)', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                subtitle: Text(online ? 'LIVE NOW • Ready to join' : 'Offline • Invite queued',
                                    style: TextStyle(color: online ? Colors.greenAccent : Colors.white54, fontSize: 11)),
                                trailing: FilledButton.tonal(
                                  onPressed: () async {
                                    final res = await app.inviteUserToRoom(
                                      targetUserId: u['id']?.toString() ?? '',
                                      roomId: widget.roomSummary.id,
                                      roomTitle: _roomTitle,
                                    );
                                    if (!mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(res['deliveredOnline'] == true
                                            ? 'Live room invite sent to $name!'
                                            : 'Invite queued for $name.'),
                                      ),
                                    );
                                  },
                                  child: const Text('Invite'),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _LiveMicBars extends StatelessWidget {
  final double level;
  final Animation<double> anim;

  const _LiveMicBars({required this.level, required this.anim});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: anim,
      builder: (_, _) {
        final amp = (0.35 + level * 0.65) * (0.6 + anim.value * 0.4);
        return SizedBox(
          width: 14,
          height: 10,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(width: 2.5, height: (4 + 5 * amp).clamp(3, 10), color: Colors.white),
              Container(width: 2.5, height: (5 + 5 * (1.2 - amp * 0.5)).clamp(3, 10), color: Colors.greenAccent),
              Container(width: 2.5, height: (3 + 6 * amp).clamp(3, 10), color: Colors.white),
            ],
          ),
        );
      },
    );
  }
}

class _MusicEdgeSpectrumPainter extends CustomPainter {
  final double progress;
  final int playbackPosMs;
  final bool isPlaying;

  _MusicEdgeSpectrumPainter({
    required this.progress,
    this.playbackPosMs = 0,
    this.isPlaying = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect.deflate(2.5), const Radius.circular(18));
    final colors = const [
      Color(0xFFFF2E93),
      Color(0xFFFFD54F),
      Color(0xFF00E5FF),
      Color(0xFF69F0AE),
      Color(0xFFAA00FF),
      Color(0xFFFF2E93),
    ];
    final beatPhase = isPlaying
        ? (playbackPosMs / 1000.0) * math.pi * 2.4
        : progress * math.pi * 4;
    final pulse = 0.5 + 0.5 * math.sin(beatPhase);

    final shader = SweepGradient(
      colors: colors,
      transform: GradientRotation(progress * math.pi * 2 + (isPlaying ? (playbackPosMs / 2200.0) : 0)),
    ).createShader(rect);

    final outerGlow = Paint()
      ..shader = shader
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5 + pulse * 4.5
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
    canvas.drawRRect(rrect, outerGlow);

    final crispLine = Paint()
      ..shader = shader
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4 + pulse * 1.1;
    canvas.drawRRect(rrect, crispLine);

    // Musical Rhythm Equalizer Bars along Left & Right borders synced with track playback position
    const int barCount = 26;
    final double usableH = size.height - 64.0;
    if (usableH > 40) {
      final stepY = usableH / barCount;
      for (int i = 0; i < barCount; i++) {
        final y = 32.0 + i * stepY;
        final wave1 = math.sin(beatPhase * 1.7 + i * 0.52);
        final wave2 = math.cos(beatPhase * 0.9 - i * 0.35);
        final amp = (0.28 + 0.72 * ((wave1 * 0.6 + wave2 * 0.4).abs()));
        final barLen = 3.5 + amp * 13.5;
        final barColor = colors[(i + (progress * 6).floor()) % colors.length].withValues(alpha: 0.78);
        final barPaint = Paint()
          ..color = barColor
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(Offset(3.0, y), Offset(3.0 + barLen, y), barPaint);
        canvas.drawLine(Offset(size.width - 3.0, y), Offset(size.width - 3.0 - barLen, y), barPaint);
      }
    }

    final cornerRadius = 17.0 + pulse * 9.0;
    final corners = [
      const Offset(9, 9),
      Offset(size.width - 9, 9),
      Offset(9, size.height - 9),
      Offset(size.width - 9, size.height - 9),
    ];
    for (var i = 0; i < corners.length; i++) {
      final cornerPaint = Paint()
        ..color = colors[(i + (progress * 5).floor()) % colors.length].withValues(alpha: 0.52 + pulse * 0.25)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);
      canvas.drawCircle(corners[i], cornerRadius, cornerPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _MusicEdgeSpectrumPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.playbackPosMs != playbackPosMs ||
      oldDelegate.isPlaying != isPlaying;
}

class _RoyalRoomBackdropPainter extends CustomPainter {
  final Color accent;
  final String appName;

  _RoyalRoomBackdropPainter({required this.accent, required this.appName});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height * 0.52;

    // Subtle royal gold/rose orbital rings
    final ringPaint = Paint()
      ..color = accent.withValues(alpha: 0.09)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawCircle(Offset(cx, cy), size.width * 0.36, ringPaint);
    canvas.drawCircle(Offset(cx, cy), size.width * 0.52, ringPaint..color = accent.withValues(alpha: 0.05));

    // Centered watermark TV frame & brand text
    final tvRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, cy - 10), width: 110, height: 74),
      const Radius.circular(14),
    );
    canvas.drawRRect(
      tvRect,
      Paint()
        ..color = accent.withValues(alpha: 0.08)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );

    final playPath = Path()
      ..moveTo(cx - 12, cy - 26)
      ..lineTo(cx + 18, cy - 10)
      ..lineTo(cx - 12, cy + 6)
      ..close();
    canvas.drawPath(playPath, Paint()..color = accent.withValues(alpha: 0.1));

    final tp = TextPainter(
      text: TextSpan(
        text: appName.toUpperCase(),
        style: TextStyle(
          color: accent.withValues(alpha: 0.14),
          fontSize: 20,
          fontWeight: FontWeight.w900,
          letterSpacing: 4,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(cx - tp.width / 2, cy + 36));
  }

  @override
  bool shouldRepaint(covariant _RoyalRoomBackdropPainter oldDelegate) =>
      oldDelegate.accent != accent || oldDelegate.appName != appName;
}

class _Live3DEmojiOverlay extends StatelessWidget {
  final Animation<double> animation;
  final String emojiId;
  final String senderName;
  final String? leftAvatarUrl;
  final String? rightAvatarUrl;

  const _Live3DEmojiOverlay({
    required this.animation,
    required this.emojiId,
    required this.senderName,
    this.leftAvatarUrl,
    this.rightAvatarUrl,
  });

  Widget _badge3D({
    required Widget child,
    required List<Color> glowColors,
    double tiltX = 0.0,
    double tiltY = 0.0,
    double scale = 1.0,
  }) {
    final m = Matrix4.identity()
      ..setEntry(3, 2, 0.0036)
      ..rotateX(tiltX)
      ..rotateY(tiltY);
    return Transform(
      alignment: Alignment.center,
      transform: m,
      child: Transform.scale(
        scale: scale,
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              center: const Alignment(-0.35, -0.4),
              radius: 0.95,
              colors: [
                Colors.white.withValues(alpha: 0.42),
                glowColors.first.withValues(alpha: 0.88),
                glowColors.last.withValues(alpha: 0.82),
              ],
            ),
            border: Border.all(color: Colors.white.withValues(alpha: 0.55), width: 1.8),
            boxShadow: [
              BoxShadow(
                color: glowColors.first.withValues(alpha: 0.82),
                blurRadius: 34,
                spreadRadius: 9,
              ),
              const BoxShadow(color: Colors.black54, blurRadius: 16, offset: Offset(0, 10)),
            ],
          ),
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = animation.value;
        final fade = t < 0.12
            ? (t / 0.12)
            : (t > 0.84 ? ((1.0 - t) / 0.16).clamp(0.0, 1.0) : 1.0);
        final width = MediaQuery.of(context).size.width;
        final height = MediaQuery.of(context).size.height;
        final cy = height * 0.34;

        Widget content;
        String caption = senderName;
        if (emojiId == 'left_right_kiss') {
          final walkT = Curves.easeInOut.transform((t / 0.50).clamp(0.0, 1.0));
          final kissBoom = t >= 0.44 ? math.sin(((t - 0.44) / 0.56) * math.pi) : 0.0;
          final leftX = -width * 0.36 + (width * 0.31 * walkT);
          final rightX = width * 0.36 - (width * 0.31 * walkT);
          final stepBob = math.sin(t * math.pi * 10) * (1.0 - walkT) * 10.0;
          final pA = safeAvatarProvider(leftAvatarUrl);
          final pB = safeAvatarProvider(rightAvatarUrl);
          caption = '$senderName: 3D Couple Kiss 💋';
          content = Stack(
            alignment: Alignment.center,
            children: [
              Transform.translate(
                offset: Offset(leftX, stepBob),
                child: _badge3D(
                  tiltY: 0.34 * (1.0 - walkT * 0.4),
                  tiltX: 0.08,
                  scale: 1.08 + kissBoom * 0.22,
                  glowColors: const [Colors.pinkAccent, Colors.deepPurple],
                  child: pA != null
                      ? CircleAvatar(radius: 30, backgroundImage: pA)
                      : const Text('🧑🏻', style: TextStyle(fontSize: 56)),
                ),
              ),
              Transform.translate(
                offset: Offset(rightX, -stepBob),
                child: _badge3D(
                  tiltY: -0.34 * (1.0 - walkT * 0.4),
                  tiltX: 0.08,
                  scale: 1.08 + kissBoom * 0.22,
                  glowColors: const [Colors.redAccent, Colors.pink],
                  child: pB != null
                      ? CircleAvatar(radius: 30, backgroundImage: pB)
                      : const Text('👩🏻', style: TextStyle(fontSize: 56)),
                ),
              ),
              if (t >= 0.42)
                Transform.translate(
                  offset: Offset(0, -34 - kissBoom * 46),
                  child: _badge3D(
                    tiltY: math.sin(t * 14) * 0.45,
                    tiltX: math.cos(t * 10) * 0.2,
                    scale: 0.95 + kissBoom * 0.78,
                    glowColors: const [Colors.pinkAccent, Colors.amber],
                    child: const Text('💋', style: TextStyle(fontSize: 72)),
                  ),
                ),
              if (t >= 0.46)
                for (var h = -3; h <= 3; h++)
                  Transform.translate(
                    offset: Offset(h * 30.0 * (0.55 + kissBoom), -70 - (t - 0.46) * 195),
                    child: Opacity(
                      opacity: (1.0 - (t - 0.46) * 1.8).clamp(0.0, 1.0),
                      child: Text(h.isEven ? '💖' : '💋', style: const TextStyle(fontSize: 34)),
                    ),
                  ),
            ],
          );
        } else if (emojiId == 'left_kiss' || emojiId == 'right_kiss') {
          final isLeft = emojiId == 'left_kiss';
          final slide = Curves.easeOutBack.transform((t / 0.72).clamp(0.0, 1.0));
          final startX = isLeft ? -width * 0.46 : width * 0.46;
          final dx = startX * (1.0 - slide) + (isLeft ? 24 : -24) * slide;
          caption = isLeft ? '$senderName: 3D Left Kiss 💋' : '$senderName: 3D Right Kiss 😘';
          content = Stack(
            alignment: Alignment.center,
            children: [
              Transform.translate(
                offset: Offset(dx, math.sin(t * math.pi * 4) * 14),
                child: _badge3D(
                  tiltY: (isLeft ? 0.42 : -0.42) + math.sin(t * 12) * 0.28,
                  tiltX: math.cos(t * 8) * 0.2,
                  scale: 1.12 + math.sin(t * math.pi) * 0.38,
                  glowColors: const [Colors.pinkAccent, Colors.redAccent],
                  child: Text(isLeft ? '💋' : '😘', style: const TextStyle(fontSize: 82)),
                ),
              ),
              for (var k = 0; k < 5; k++)
                Transform.translate(
                  offset: Offset(
                    dx + (isLeft ? -34.0 * k : 34.0 * k) * (1.0 - slide * 0.4),
                    -22 - (t * 85) + (k * 10),
                  ),
                  child: Opacity(
                    opacity: (1.0 - t * 0.9).clamp(0.0, 1.0),
                    child: Text(k.isEven ? '💋' : '❤️', style: const TextStyle(fontSize: 32)),
                  ),
                ),
            ],
          );
        } else if (emojiId == 'flying_kiss') {
          final fly = Curves.easeOutCubic.transform(t);
          caption = '$senderName: 3D Flying Kiss 😘';
          content = Stack(
            alignment: Alignment.center,
            children: [
              Transform.translate(
                offset: Offset(-58, math.sin(t * 8) * 12),
                child: _badge3D(
                  tiltY: -0.3 + math.sin(t * 12) * 0.24,
                  tiltX: math.cos(t * 9) * 0.18,
                  scale: 1.1 + math.sin(t * math.pi) * 0.28,
                  glowColors: const [Colors.pink, Colors.deepPurple],
                  child: const Text('😘', style: TextStyle(fontSize: 78)),
                ),
              ),
              for (var k = 0; k < 6; k++)
                Transform.translate(
                  offset: Offset(fly * (125 + k * 28) - 24, -fly * (42 + k * 24) + math.sin(t * 10 + k) * 16),
                  child: Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.003)
                      ..rotateY(t * 6 + k),
                    child: Transform.scale(
                      scale: 0.85 + math.sin(t * math.pi) * 0.55,
                      child: Text(k % 3 == 0 ? '💋' : (k % 3 == 1 ? '💖' : '❤️'), style: const TextStyle(fontSize: 40)),
                    ),
                  ),
                ),
            ],
          );
        } else if (emojiId.startsWith('SRV:')) {
          final appState = context.read<AppState>();
          final meta = appState.findServerEmoji(emojiId);
          final bundled = meta?['bundledAsset']?.toString() ?? '';
          final netUrl = appState.resolveServerEmojiUrl(emojiId);
          final lowNet = netUrl.toLowerCase();
          final pop = Curves.easeOutBack.transform((t / 0.20).clamp(0.0, 1.0));
          caption = '$senderName: ${meta?['label'] ?? 'Live Reaction'}';
          Widget sprite;
          if (bundled.isNotEmpty) {
            sprite = Image.asset(bundled, width: 156, height: 156, fit: BoxFit.contain, gaplessPlayback: true);
          } else if (netUrl.isNotEmpty && (lowNet.endsWith('.json') || lowNet.contains('.json?'))) {
            sprite = Lottie.network(netUrl, width: 164, height: 164, fit: BoxFit.contain);
          } else if (netUrl.isNotEmpty) {
            sprite = Image.network(netUrl, width: 156, height: 156, fit: BoxFit.contain, gaplessPlayback: true);
          } else {
            sprite = Text(meta?['fallbackGlyph']?.toString() ?? '😎', style: const TextStyle(fontSize: 80));
          }
          content = Transform.scale(scale: 0.55 + pop * 0.55, child: sprite);
        } else if (emojiId.startsWith('holo_toon_')) {
          final spec = resolveHoloToonSpec(emojiId);
          final pop = Curves.easeOutBack.transform((t / 0.22).clamp(0.0, 1.0));
          final floatX = emojiId == 'holo_toon_chase' ? (math.sin(t * math.pi * 2) * 32.0) : 0.0;
          caption = '$senderName: ${spec.label} • ${spec.subtitle}';
          content = Transform.translate(
            offset: Offset(floatX, -14 + math.sin(t * math.pi * 4) * 8),
            child: Transform.scale(
              scale: 0.72 + pop * 0.36,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      spec.glowColor.withValues(alpha: 0.28),
                      const Color(0xCC0A0518),
                      Colors.transparent,
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: spec.glowColor.withValues(alpha: 0.55),
                      blurRadius: 36,
                      spreadRadius: 6,
                    ),
                  ],
                ),
                child: HoloToonEmoji(code: spec.code, size: 175),
              ),
            ),
          );
        } else {
          final Map<String, Map<String, dynamic>> meta = {
            'new_year_2027': {'icon': '🎆', 'label': 'Happy New Year 2027!', 'colors': [Color(0xFFFFD54F), Color(0xFFFF2E93)]},
            'good_morning': {'icon': '🌅', 'label': 'Good Morning!', 'colors': [Colors.amber, Colors.deepOrange]},
            'good_night': {'icon': '🌙', 'label': 'Good Night ✨', 'colors': [Colors.indigoAccent, Colors.deepPurple]},
            'hi': {'icon': '👋', 'label': 'Hi Everyone!', 'colors': [Colors.cyanAccent, Colors.blue]},
            'hello': {'icon': '🤗', 'label': 'Hello Friends!', 'colors': [Colors.orangeAccent, Colors.pink]},
            'namaste': {'icon': '🙏', 'label': 'Namaste!', 'colors': [Colors.amberAccent, Colors.deepOrange]},
            'bye': {'icon': '👋', 'label': 'Bye-Bye 💫', 'colors': [Colors.tealAccent, Colors.indigo]},
          };
          final m = meta[emojiId] ?? {'icon': '✨', 'label': 'Live!', 'colors': [Colors.amber, Colors.purple]};
          final colors = (m['colors'] as List<Color>);
          final sway = math.sin(t * math.pi * 6);
          final pop = Curves.elasticOut.transform((t / 0.45).clamp(0.0, 1.0));
          caption = '$senderName: ${m['label']}';
          content = Transform.translate(
            offset: Offset(emojiId == 'bye' ? (t * 80) : 0, -math.sin(t * math.pi) * 36),
            child: _badge3D(
              tiltY: sway * 0.42,
              tiltX: math.cos(t * math.pi * 4) * 0.22,
              scale: 0.95 + pop * 0.42,
              glowColors: colors,
              child: Text(m['icon'].toString(), style: const TextStyle(fontSize: 78)),
            ),
          );
        }

        return Opacity(
          opacity: fade,
          child: Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: EdgeInsets.only(top: cy - 60),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  content,
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.65)),
                    ),
                    child: Text(
                      caption,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _GoldenElephantEntryPainter extends CustomPainter {
  final double walkPhase;
  final bool isFemale;
  final double sparklePhase;

  _GoldenElephantEntryPainter({
    required this.walkPhase,
    required this.isFemale,
    required this.sparklePhase,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final legSwing = math.sin(walkPhase) * 7.0;
    final trunkSwing = math.sin(walkPhase * 0.6) * 8.0;

    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.5, h * 0.92), width: w * 0.62, height: 12),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    final bodyShader = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF9E9E9E), Color(0xFF616161), Color(0xFF424242)],
    ).createShader(Rect.fromLTWH(w * 0.2, h * 0.25, w * 0.58, h * 0.65));

    final goldPaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFFFF176), Color(0xFFFFD54F), Color(0xFFFF8F00)],
      ).createShader(Rect.fromLTWH(0, 0, w, h));

    final armorStroke = Paint()
      ..color = const Color(0xFFFFE082)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.28 - legSwing * 0.4, h * 0.68, 16, 28), const Radius.circular(8)),
      Paint()..color = const Color(0xFF4E4E4E),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.54 + legSwing * 0.4, h * 0.68, 16, 28), const Radius.circular(8)),
      Paint()..color = const Color(0xFF4E4E4E),
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.25, h * 0.38, w * 0.44, h * 0.38), const Radius.circular(26)),
      Paint()..shader = bodyShader,
    );

    final fLeg1X = w * 0.33 + legSwing * 0.55;
    final fLeg2X = w * 0.59 - legSwing * 0.55;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(fLeg1X, h * 0.69, 17, 29), const Radius.circular(8)), Paint()..shader = bodyShader);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(fLeg2X, h * 0.69, 17, 29), const Radius.circular(8)), Paint()..shader = bodyShader);
    canvas.drawRect(Rect.fromLTWH(fLeg1X, h * 0.87, 17, 5), goldPaint);
    canvas.drawRect(Rect.fromLTWH(fLeg2X, h * 0.87, 17, 5), goldPaint);

    final blanketRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.31, h * 0.40, w * 0.29, h * 0.27),
      const Radius.circular(12),
    );
    canvas.drawRRect(
      blanketRect,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFD50000), Color(0xFF880E4F), Color(0xFFFFD54F)],
        ).createShader(blanketRect.outerRect),
    );
    canvas.drawRRect(blanketRect, armorStroke);

    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.35, h * 0.27, w * 0.21, 17), const Radius.circular(6)),
      goldPaint,
    );

    final headCenter = Offset(w * 0.68, h * 0.47);
    canvas.drawCircle(headCenter, 22, Paint()..shader = bodyShader);
    canvas.drawArc(
      Rect.fromCircle(center: headCenter.translate(2, -5), radius: 20),
      -math.pi * 0.85,
      math.pi * 0.9,
      true,
      goldPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(center: headCenter.translate(-12, 2), width: 17, height: 26),
      Paint()..color = const Color(0xFF757575),
    );
    canvas.drawOval(Rect.fromCenter(center: headCenter.translate(-12, 2), width: 17, height: 26), armorStroke);

    final trunkPath = Path()
      ..moveTo(w * 0.77, h * 0.48)
      ..quadraticBezierTo(w * 0.90, h * 0.56 + trunkSwing, w * 0.84, h * 0.74 + trunkSwing * 0.5);
    canvas.drawPath(
      trunkPath,
      Paint()
        ..shader = bodyShader
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round,
    );

    final tuskPath = Path()
      ..moveTo(w * 0.74, h * 0.56)
      ..quadraticBezierTo(w * 0.86, h * 0.62, w * 0.91, h * 0.53);
    canvas.drawPath(
      tuskPath,
      Paint()
        ..color = const Color(0xFFFFF8E1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.5
        ..strokeCap = StrokeCap.round,
    );

    final riderEmoji = isFemale ? '👸🏻' : '🤴🏻';
    final tp = TextPainter(
      text: TextSpan(
        text: riderEmoji,
        style: const TextStyle(fontSize: 30),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(w * 0.39, h * 0.03 + math.sin(walkPhase) * 1.8));

    for (var i = 0; i < 6; i++) {
      final px = w * (0.12 + ((i * 0.16 + sparklePhase) % 0.85));
      final py = h * (0.18 + ((i % 3) * 0.25));
      canvas.drawCircle(
        Offset(px, py),
        2.6,
        Paint()..color = const Color(0xFFFFE57F).withValues(alpha: 0.75),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GoldenElephantEntryPainter old) =>
      old.walkPhase != walkPhase || old.isFemale != isFemale || old.sparklePhase != sparklePhase;
}

class _GoldenWingsCrestPainter extends CustomPainter {
  final double glowPhase;
  _GoldenWingsCrestPainter({required this.glowPhase});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final cy = size.height * 0.48;
    final wingPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFFF59D), Color(0xFFFFD54F), Color(0xFFFF8F00)],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height))
      ..maskFilter = MaskFilter.blur(BlurStyle.solid, 2 + glowPhase * 3);

    for (final dir in [-1.0, 1.0]) {
      for (var feather = 0; feather < 4; feather++) {
        final angle = dir * (0.28 + feather * 0.22);
        final len = size.width * (0.46 - feather * 0.05);
        final path = Path()
          ..moveTo(cx + dir * 16, cy - 6 + feather * 5)
          ..quadraticBezierTo(
            cx + dir * (22 + len * 0.65),
            cy - 24 + feather * 9 - math.sin(angle) * 6,
            cx + dir * (16 + len),
            cy - 18 + feather * 11,
          )
          ..quadraticBezierTo(
            cx + dir * (20 + len * 0.5),
            cy + 4 + feather * 7,
            cx + dir * 14,
            cy + 6 + feather * 4,
          )
          ..close();
        canvas.drawPath(path, wingPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GoldenWingsCrestPainter old) => old.glowPhase != glowPhase;
}

class _BugattiNeonDriftPainter extends CustomPainter {
  final double progress;
  _BugattiNeonDriftPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final bgShader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0x00070B24), Color(0xCC0A1138), Color(0xDD10082B), Color(0x00070B24)],
      stops: [0.0, 0.22, 0.78, 1.0],
    ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..shader = bgShader);

    final bldgPaint = Paint()..color = const Color(0xFF141E4A).withValues(alpha: 0.75);
    for (var i = 0; i < 9; i++) {
      final bx = w * (0.04 + i * 0.11);
      final bh = h * (0.22 + ((i * 17) % 5) * 0.06);
      canvas.drawRect(Rect.fromLTWH(bx, h * 0.48 - bh, w * 0.075, bh), bldgPaint);
    }

    final streakPaint = Paint()..strokeWidth = 2.6..strokeCap = StrokeCap.round;
    for (var i = 0; i < 7; i++) {
      final offset = ((progress * 2.4 + i * 0.17) % 1.0);
      final sx = w * (1.0 - offset);
      final sy = h * (0.56 + (i % 4) * 0.08);
      streakPaint.color = (i.isEven ? const Color(0xFF00E5FF) : const Color(0xFFFF2E93)).withValues(alpha: 0.65);
      canvas.drawLine(Offset(sx - 44, sy), Offset(sx + 26, sy), streakPaint);
    }

    final sweep = progress < 0.32
        ? (-0.35 + Curves.easeOutCubic.transform(progress / 0.32) * 0.85)
        : (progress < 0.75 ? 0.50 : 0.50 + Curves.easeInCubic.transform((progress - 0.75) / 0.25) * 0.75);
    final carCx = w * sweep;
    final carCy = h * 0.68 + math.sin(progress * math.pi * 12) * 1.6;
    const carW = 196.0;
    const carH = 62.0;

    final smokePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.34)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
    canvas.drawOval(Rect.fromCenter(center: Offset(carCx - 84, carCy + 20), width: 64, height: 22), smokePaint);
    canvas.drawOval(Rect.fromCenter(center: Offset(carCx - 115, carCy + 16), width: 48, height: 18), smokePaint);

    final bodyRect = Rect.fromCenter(center: Offset(carCx, carCy), width: carW, height: carH);
    final bodyPath = Path()
      ..moveTo(carCx - carW * 0.46, carCy + carH * 0.22)
      ..quadraticBezierTo(carCx - carW * 0.42, carCy - carH * 0.24, carCx - carW * 0.14, carCy - carH * 0.42)
      ..quadraticBezierTo(carCx + carW * 0.12, carCy - carH * 0.44, carCx + carW * 0.34, carCy - carH * 0.08)
      ..quadraticBezierTo(carCx + carW * 0.50, carCy + carH * 0.04, carCx + carW * 0.48, carCy + carH * 0.26)
      ..close();
    canvas.drawPath(
      bodyPath,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF0B0E17), Color(0xFF28324D), Color(0xFF090B12)],
        ).createShader(bodyRect),
    );
    canvas.drawArc(
      Rect.fromCenter(center: Offset(carCx - 10, carCy + 3), width: 58, height: 38),
      -math.pi * 0.55,
      math.pi * 1.1,
      false,
      Paint()
        ..color = const Color(0xFFE0E6F8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2,
    );

    for (final wx in [carCx - 54, carCx + 52]) {
      canvas.drawCircle(Offset(wx, carCy + 18), 16, Paint()..color = const Color(0xFF0D0F16));
      canvas.drawCircle(
        Offset(wx, carCy + 18),
        10,
        Paint()
          ..color = const Color(0xFFCFD8DC)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2,
      );
    }

    final headPaint = Paint()
      ..color = const Color(0xFF80D8FF)
      ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 6);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(carCx + carW * 0.36, carCy - 2, 16, 4.5), const Radius.circular(2)), headPaint);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(carCx - carW * 0.45, carCy - 3, 22, 4), const Radius.circular(2)),
      Paint()
        ..color = const Color(0xFFFF1744)
        ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 6),
    );
  }

  @override
  bool shouldRepaint(covariant _BugattiNeonDriftPainter old) => old.progress != progress;
}

class _CoupleGiantHeartPainter extends CustomPainter {
  final double pulse;
  final Color color;

  _CoupleGiantHeartPainter({required this.pulse, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final cy = h / 2 + 4;
    final path = Path()
      ..moveTo(cx, cy + h * 0.48)
      ..cubicTo(cx - w * 0.56, cy + h * 0.16, cx - w * 0.46, cy - h * 0.54, cx, cy - h * 0.20)
      ..cubicTo(cx + w * 0.46, cy - h * 0.54, cx + w * 0.56, cy + h * 0.16, cx, cy + h * 0.48)
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFFFF2D78).withValues(alpha: 0.16 + pulse * 0.08),
            color.withValues(alpha: 0.08),
          ],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFFF66A3).withValues(alpha: 0.60 + pulse * 0.30)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4 + pulse * 1.1
        ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 3.5),
    );
  }

  @override
  bool shouldRepaint(covariant _CoupleGiantHeartPainter old) => old.pulse != pulse || old.color != color;
}

class _IronMechTransformPainter extends CustomPainter {
  final double progress;

  _IronMechTransformPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.clamp(0.0, 1.0);
    final cx = size.width * 0.44;
    final cy = size.height * 0.50;

    // 1. Suit-Up Nano Armor Transformation Shockwaves (0.0 .. 0.45)
    if (t < 0.55) {
      final ringT = (t / 0.55).clamp(0.0, 1.0);
      final rad = 28.0 + Curves.easeOutCubic.transform(ringT) * 145.0;
      canvas.drawCircle(
        Offset(cx, cy),
        rad,
        Paint()
          ..color = const Color(0xFF00E5FF).withValues(alpha: (1.0 - ringT) * 0.72)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.5 * (1.0 - ringT * 0.6)
          ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 8),
      );
      canvas.drawCircle(
        Offset(cx, cy),
        rad * 0.72,
        Paint()
          ..color = const Color(0xFFFFD54F).withValues(alpha: (1.0 - ringT) * 0.60)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
    }

    // 2. Supersonic Plasma Jet Contrails & Gold Reactor Sparks across transparent room stage
    final trailAlpha = (t < 0.15 ? t / 0.15 : (t > 0.85 ? (1.0 - t) / 0.15 : 1.0)).clamp(0.0, 1.0);
    final jetPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          Colors.transparent,
          const Color(0xFFFF6D00).withValues(alpha: 0.45 * trailAlpha),
          const Color(0xFF00E5FF).withValues(alpha: 0.82 * trailAlpha),
        ],
      ).createShader(Rect.fromLTWH(0, cy - 35, cx, 70))
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 6.0
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);

    canvas.drawLine(Offset(10, cy + 28), Offset(cx - 38, cy + 16), jetPaint);
    canvas.drawLine(Offset(0, cy + 5), Offset(cx - 50, cy - 6), jetPaint..strokeWidth = 3.5);

    // Sparkling reactor energy fragments
    for (int i = 0; i < 12; i++) {
      final phase = (t * 2.2 + i * 0.11) % 1.0;
      final sx = cx - phase * 185 - (i % 3) * 18;
      final sy = cy + math.sin(i * 1.7 + t * 14) * 34;
      canvas.drawCircle(
        Offset(sx, sy),
        (1.0 - phase) * 3.8 + 1.0,
        Paint()..color = (i.isEven ? const Color(0xFF00E5FF) : const Color(0xFFFFD54F)).withValues(alpha: (1.0 - phase) * trailAlpha),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _IronMechTransformPainter old) => old.progress != progress;
}
