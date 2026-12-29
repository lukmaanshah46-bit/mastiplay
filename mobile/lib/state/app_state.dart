import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:socket_io_client/socket_io_client.dart' as sio;
import 'package:video_player/video_player.dart';
import '../models/masti_models.dart';
import '../services/api_client.dart';
import '../services/native_bridge.dart';
import '../services/realtime_service.dart';

class AppState extends ChangeNotifier {
  final ApiClient api = ApiClient();
  final NativeBridge native = NativeBridge();

  MastiUser? user;
  bool loading = false;
  String? errorMessage;
  bool backendOnline = false;
  Map<String, dynamic>? availableUpdate;

  String appName = 'MastiPlay';
  String tagline = 'Watch, Voice Chat & Play Together';
  String launcherAlias = 'com.mastiplay.mastiplay_app.LauncherDefault';

  List<MastiTheme> themes = _fallbackThemes;
  List<DpFrame> dpFrames = _fallbackFrames;
  List<EntryEffectItem> entryEffects = _fallbackEntries;
  List<MicRingItem> micRings = _fallbackMicRings;
  List<Map<String, dynamic>> chatBubbles = _fallbackChatBubbles;
  String activeEntryId = 'entry_bugatti_drift';
  String activeMicRingId = 'ring_neon_pulse';
  String activeBubbleId = 'bubble_clean_transparent';
  Set<String> unlockedStoreItems = {};
  bool reduceRoomAnimations = false;
  List<RoomSummary> rooms = _fallbackRooms;
  List<GiftItem> gifts = _fallbackGifts;
  List<ApkPluginItem> apkPlugins = _fallbackApks;
  List<Map<String, dynamic>> localApkFiles = [];
  List<Map<String, dynamic>> installedUserApps = [];
  Set<String> permittedAppPackages = {};
  bool _sessionRestored = false;
  String deviceId = '';
  List<Map<String, dynamic>> coinLedger = [];
  Map<String, dynamic>? ownerDirectory;
  RealtimeService? activeRealtime;
  StreamSubscription<String>? activeVoiceTxSub;
  Timer? _presenceRefreshDebounce;
  RoomSummary? activeMinimizedRoom;
  VideoPlayerController? minimizedVideoCtrl;
  bool minimizedVideoMode = false;
  bool minimizedYoutubeMode = false;
  bool minimizedAudioMode = false;
  String minimizedAudioTitle = '';
  String minimizedAudioArtist = '';
  String minimizedAudioArtUrl = '';
  List<Map<String, dynamic>> minimizedAudioPlaylist = [];
  int minimizedAudioIndex = 0;
  bool minimizedIsMiniPlayer = false;
  String minimizedQuality = 'auto';
  String minimizedMediaUrl = '';
  List<Map<String, dynamic>> downloadedSongs = [];
  List<Map<String, dynamic>> recentSongs = [];
  List<Map<String, dynamic>> phoneLibrarySongs = [];
  List<Map<String, dynamic>> watchHistory = [];
  List<Map<String, dynamic>> liveUsers = [];
  int onlineUsersCount = 0;
  int realUsersCount = 0;
  Map<String, dynamic> deviceProfile = {};
  List<Map<String, dynamic>> deviceSummary = [];
  int totalTrackedDevices = 0;
  Map<String, dynamic>? latestRoomInvite;
  Map<String, dynamic>? latestFriendOnlineNotice;
  Map<String, dynamic> remoteConfig = {};
  List<Map<String, dynamic>> serverEmojis = List<Map<String, dynamic>>.from(_defaultServerEmojis);
  static const List<Map<String, dynamic>> _defaultServerEmojis = [
    {
      'id': 'srv_cry_tears',
      'code': 'SRV:srv_cry_tears',
      'label': 'Crying Tears',
      'subtitle': 'Sad Cry',
      'assetUrl': '/emojis/cry_tears.webp',
      'bundledAsset': 'assets/emojis/cry_tears.webp',
      'fallbackGlyph': '😭',
    },
    {
      'id': 'srv_teasing_monkey',
      'code': 'SRV:srv_teasing_monkey',
      'label': 'Naughty Monkey',
      'subtitle': 'Tease',
      'assetUrl': '/emojis/teasing_monkey.webp',
      'bundledAsset': 'assets/emojis/teasing_monkey.webp',
      'fallbackGlyph': '😜',
    },
    {
      'id': 'srv_teasing_cat',
      'code': 'SRV:srv_teasing_cat',
      'label': 'Tom Cat Tease',
      'subtitle': 'Playful Cat',
      'assetUrl': '/emojis/teasing_cat.webp',
      'bundledAsset': 'assets/emojis/teasing_cat.webp',
      'fallbackGlyph': '😼',
    },
    {
      'id': 'srv_watching_angry',
      'code': 'SRV:srv_watching_angry',
      'label': 'Watching You',
      'subtitle': 'Warning',
      'assetUrl': '/emojis/watching_angry.webp',
      'bundledAsset': 'assets/emojis/watching_angry.webp',
      'fallbackGlyph': '😠',
    },
  ];

  Future<List<Map<String, dynamic>>> fetchServerEmojis() async {
    try {
      final res = await api.getJson('/emojis', timeout: const Duration(seconds: 6));
      if (res['emojis'] is List && (res['emojis'] as List).isNotEmpty) {
        serverEmojis = (res['emojis'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        notifyListeners();
      }
    } catch (_) {}
    return serverEmojis;
  }

  Map<String, dynamic>? findServerEmoji(String codeOrId) {
    final clean = codeOrId.startsWith('SRV:') ? codeOrId.substring(4) : codeOrId;
    for (final e in serverEmojis) {
      if (e['id'] == clean || e['code'] == codeOrId || e['fullUrl'] == clean || e['assetUrl'] == clean) {
        return e;
      }
    }
    return null;
  }

  String resolveServerEmojiUrl(String codeOrId) {
    final clean = codeOrId.startsWith('SRV:') ? codeOrId.substring(4) : codeOrId;
    if (clean.startsWith('http://') || clean.startsWith('https://')) return clean;
    final found = findServerEmoji(codeOrId);
    final full = found?['fullUrl']?.toString() ?? '';
    if (full.isNotEmpty) return full;
    final rel = found?['assetUrl']?.toString() ?? (clean.startsWith('/emojis/') ? clean : '');
    if (rel.startsWith('/')) return '${api.socketOrigin}$rel';
    return '';
  }
  double get holoEmojiScale => ((remoteConfig['ui'] as Map?)?['holoEmojiScale'] as num?)?.toDouble() ?? 1.34;
  bool get followerOnlineAlertsEnabled =>
      (remoteConfig['notifications'] as Map?)?['followerOnlineAlertsEnabled'] != false;
  int inboxUpdateTick = 0;
  sio.Socket? _presenceSocket;
  bool _apksLoaded = false;

  // Masti AI Assistant Framework (Memory, Tasks, Schedules, Privacy & Modularity)
  String aiResponseMode = 'standard'; // compact | standard | comprehensive
  bool aiPrivacyMask = true;
  String aiLanguage = 'hi';
  List<Map<String, dynamic>> aiTasks = [];
  List<Map<String, dynamic>> aiHistory = [];
  List<Map<String, dynamic>> aiSavedNotes = [];
  int get aiPendingTasksCount => aiTasks.where((t) => t['status'] != 'done').length;
  List<Map<String, String>> events = [
    {
      'id': 'evt_ny_2027_launch',
      'title': '🎆 Jan 1, 2027 Grand Product Launch Gala',
      'time': 'COUNTDOWN LIVE • New Year Party & 2027 Gifts',
      'reward': 'Free 2027 Fireworks Crown + 50x New Year Gifts',
    },
    {
      'id': 'evt_ipl_mega',
      'title': 'IPL Mega Watch & Voice Party',
      'time': 'LIVE NOW • Cricket & 10-Seat Voice',
      'reward': 'Win up to 50x Lucky Coins',
    },
    {
      'id': 'evt_greedy_cup',
      'title': 'Greedy Gaming Royal Cup',
      'time': 'Starts in 20m • Mini-Game Event',
      'reward': '5,000 Coin Prize Pool',
    },
    {
      'id': 'evt_bollywood_premiere',
      'title': 'Friday Bollywood 720p Premiere',
      'time': 'Tonight 9:00 PM • 3m Free Preview',
      'reward': 'Free Blazing Crown DP Frame',
    },
  ];

  String formatCoins(int amount) {
    if (amount >= 1000000000000) return '${(amount / 1000000000000).toStringAsFixed(1)}T';
    if (amount >= 1000000000) return '${(amount / 1000000000).toStringAsFixed(1)}B';
    if (amount >= 1000000) return '${(amount / 1000000).toStringAsFixed(1)}M';
    if (amount >= 1000) return '${(amount / 1000).toStringAsFixed(1)}K';
    return '$amount';
  }

  List<Map<String, dynamic>> get visibleAllowedApps {
    if (permittedAppPackages.isEmpty) return [];
    return installedUserApps
        .where((app) => permittedAppPackages.contains(app['packageName']?.toString()))
        .toList();
  }

  Future<void> _saveSession() async {
    try {
      if (user != null) {
        await native.savePref('saved_user', jsonEncode(user!.toJson()));
      }
      await native.savePref('api_base_url', api.baseUrl);
    } catch (_) {}
  }

  Future<void> restoreSession() async {
    if (_sessionRestored) return;
    _sessionRestored = true;
    try {
      final savedUrl = await native.loadPref('api_base_url');
      if (savedUrl != null &&
          savedUrl.isNotEmpty &&
          !savedUrl.contains('127.0.0.1') &&
          !savedUrl.contains('lhr.life') &&
          !savedUrl.contains('serveousercontent.com') &&
          !savedUrl.contains('trycloudflare.com')) {
        api.baseUrl = savedUrl;
      }
      var storedDevice = await native.loadPref('device_id');
      if (storedDevice == null || storedDevice.isEmpty) {
        storedDevice = 'dev_${DateTime.now().millisecondsSinceEpoch}';
        await native.savePref('device_id', storedDevice);
      }
      deviceId = storedDevice;
      final rawPermitted = await native.loadPref('permitted_apps');
      if (rawPermitted != null && rawPermitted.isNotEmpty) {
        final decoded = jsonDecode(rawPermitted);
        if (decoded is List) {
          permittedAppPackages = decoded.map((e) => e.toString()).toSet();
        }
      }
      final rawUser = await native.loadPref('saved_user');
      if (rawUser != null && rawUser.isNotEmpty) {
        user = MastiUser.fromJson(Map<String, dynamic>.from(jsonDecode(rawUser) as Map));
      }
      final rawDl = await native.loadPref('downloaded_songs_v1');
      if (rawDl != null && rawDl.isNotEmpty) {
        final decoded = jsonDecode(rawDl);
        if (decoded is List) {
          downloadedSongs = decoded
              .map((e) => Map<String, dynamic>.from(e as Map))
              .where((s) => s['localPath'] != null && File(s['localPath'].toString()).existsSync())
              .toList();
        }
      }
      final rawRec = await native.loadPref('recent_songs_v1');
      if (rawRec != null && rawRec.isNotEmpty) {
        final decoded = jsonDecode(rawRec);
        if (decoded is List) {
          recentSongs = decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        }
      }
      final rawWatch = await native.loadPref('watch_history_v1');
      if (rawWatch != null && rawWatch.isNotEmpty) {
        final decoded = jsonDecode(rawWatch);
        if (decoded is List) {
          watchHistory = decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        }
      }
      final rawAiPrefs = await native.loadPref('masti_ai_prefs_v1');
      if (rawAiPrefs != null && rawAiPrefs.isNotEmpty) {
        final p = Map<String, dynamic>.from(jsonDecode(rawAiPrefs) as Map);
        aiResponseMode = p['responseMode']?.toString() ?? 'standard';
        aiPrivacyMask = p['privacyMask'] != false;
        aiLanguage = p['language']?.toString() ?? 'hi';
      }
      final rawAiTasks = await native.loadPref('masti_ai_tasks_v1');
      if (rawAiTasks != null && rawAiTasks.isNotEmpty) {
        final decoded = jsonDecode(rawAiTasks);
        if (decoded is List) {
          aiTasks = decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        }
      }
      final rawAiHist = await native.loadPref('masti_ai_history_v1');
      if (rawAiHist != null && rawAiHist.isNotEmpty) {
        final decoded = jsonDecode(rawAiHist);
        if (decoded is List) {
          aiHistory = decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        }
      }
      final rawFx = await native.loadPref('room_fx_prefs_v1');
      if (rawFx != null && rawFx.isNotEmpty) {
        final fx = Map<String, dynamic>.from(jsonDecode(rawFx) as Map);
        activeEntryId = fx['activeEntryId']?.toString() ?? activeEntryId;
        activeMicRingId = fx['activeMicRingId']?.toString() ?? activeMicRingId;
        reduceRoomAnimations = fx['reduceRoomAnimations'] == true;
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> recordMovieProgress({
    required String title,
    required String streamUrl,
    String posterUrl = '',
    String type = 'mp4',
    int positionMs = 0,
    int durationMs = 0,
  }) async {
    final cleanUrl = streamUrl.trim();
    if (cleanUrl.isEmpty) return;
    watchHistory.removeWhere((h) => h['streamUrl']?.toString() == cleanUrl);
    watchHistory.insert(0, {
      'title': title.trim().isEmpty ? 'Watched Video' : title.trim(),
      'streamUrl': cleanUrl,
      'posterUrl': posterUrl,
      'type': type,
      'positionMs': positionMs < 0 ? 0 : positionMs,
      'durationMs': durationMs < 0 ? 0 : durationMs,
      'watchedAt': DateTime.now().millisecondsSinceEpoch,
    });
    if (watchHistory.length > 35) {
      watchHistory = watchHistory.sublist(0, 35);
    }
    try {
      await native.savePref('watch_history_v1', jsonEncode(watchHistory));
    } catch (_) {}
    notifyListeners();
  }

  int getSavedResumePositionMs(String streamUrl) {
    final clean = streamUrl.trim();
    for (final h in watchHistory) {
      if (h['streamUrl']?.toString() == clean) {
        return (h['positionMs'] as num?)?.toInt() ?? 0;
      }
    }
    return 0;
  }

  List<Map<String, dynamic>> instantDefaultMovies([String query = 'latest']) {
    final q = query.trim().isEmpty ? 'Bollywood Full Movie' : query.trim();
    return [
      {
        'id': 'mov_bunny_full',
        'title': 'Big Buck Bunny — Full HD Animated Comedy',
        'year': '2024 HD',
        'category': 'Comedy / Family',
        'supportedLanguages': ['Universal', 'Hindi CC', 'English CC'],
        'dualAudio': true,
        'posterUrl': 'https://upload.wikimedia.org/wikipedia/commons/c/c5/Big_buck_bunny_poster_big.jpg',
        'streamUrl': 'https://media.w3.org/2010/05/bunny/movie.mp4',
        'type': 'mp4',
        'badge': 'Full Movie MP4',
      },
      {
        'id': 'mov_chaplin_fest',
        'title': 'Charlie Chaplin Festival — Full Classic Comedy Film',
        'year': 'Classic',
        'category': 'Comedy / Classic',
        'supportedLanguages': ['Silent / Music', 'Hindi CC', 'English'],
        'dualAudio': true,
        'posterUrl': 'https://archive.org/services/img/charlie_chaplin_film_fest',
        'streamUrl': 'https://archive.org/download/charlie_chaplin_film_fest/charlie_chaplin_film_fest.mp4',
        'type': 'mp4',
        'badge': 'Full Classic MP4',
      },
      {
        'id': 'mov_fast_furious_55',
        'title': 'The Fast and the Furious — Classic Action Thriller',
        'year': 'Classic',
        'category': 'Action / Thrill',
        'supportedLanguages': ['English', 'Hindi CC'],
        'dualAudio': false,
        'posterUrl': 'https://archive.org/services/img/TheFastandtheFuriousJohnIreland1954goofyrip',
        'streamUrl': 'https://archive.org/download/TheFastandtheFuriousJohnIreland1954goofyrip/TheFastandtheFuriousJohnIreland1954goofyrip.mp4',
        'type': 'mp4',
        'badge': 'Full Movie MP4',
      },
      {
        'id': 'mov_his_girl_friday',
        'title': 'His Girl Friday — Evergreen Romance & Drama',
        'year': 'Classic',
        'category': 'Drama / Romance',
        'supportedLanguages': ['English', 'Hindi CC'],
        'dualAudio': false,
        'posterUrl': 'https://archive.org/services/img/his_girl_friday',
        'streamUrl': 'https://archive.org/download/his_girl_friday/his_girl_friday.mp4',
        'type': 'mp4',
        'badge': 'Full Movie MP4',
      },
      {
        'id': 'mov_blue_moon',
        'title': 'View From A Blue Moon — Ultra HD Action Adventure',
        'year': 'HD Cinema',
        'category': 'Action / Adventure',
        'supportedLanguages': ['English', 'Multi-CC'],
        'dualAudio': false,
        'posterUrl': 'https://cdn.plyr.io/static/demo/View_From_A_Blue_Moon_Trailer-HD.jpg',
        'streamUrl': 'https://cdn.plyr.io/static/demo/View_From_A_Blue_Moon_Trailer-576p.mp4',
        'type': 'mp4',
        'badge': 'Direct HD MP4',
      },
      {
        'id': 'mov_sintel_hd',
        'title': 'Sintel — Fantasy Warrior Action Film (HD)',
        'year': 'HD',
        'category': 'Action / Fantasy',
        'supportedLanguages': ['English', 'Hindi CC', 'Multi-Sub'],
        'dualAudio': true,
        'posterUrl': 'https://picsum.photos/seed/sintel_dragon/300/420',
        'streamUrl': 'https://download.blender.org/durian/trailer/sintel_trailer-480p.mp4',
        'type': 'mp4',
        'badge': 'Direct HD MP4',
      },
      {
        'id': 'mov_mux_hls',
        'title': 'Blender 4K Adaptive Stream Showcase',
        'year': 'Live HD',
        'category': 'Sci-Fi / Action',
        'supportedLanguages': ['Dual Audio', 'English', 'Hindi CC'],
        'dualAudio': true,
        'posterUrl': 'https://picsum.photos/seed/blender_hls/300/420',
        'streamUrl': 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
        'type': 'mp4',
        'badge': 'Adaptive HLS',
      },
      {
        'id': 'yt_local_q',
        'title': 'Search & Watch "$q" on YouTube (480p)',
        'year': 'Latest & Old',
        'category': 'YouTube Cinema',
        'supportedLanguages': ['Hindi', 'English', 'Tamil', 'Telugu', 'Dubbed'],
        'dualAudio': true,
        'posterUrl': 'https://picsum.photos/seed/yt_cinema_poster/300/420',
        'streamUrl': 'https://m.youtube.com/results?search_query=${Uri.encodeComponent('$q full movie')}',
        'type': 'youtube',
        'badge': 'YouTube 480p',
      },
    ];
  }

  Future<List<Map<String, dynamic>>> searchOnlineMovies(String query, {String lang = 'all'}) async {
    final q = query.trim().isEmpty ? 'latest' : query.trim();
    try {
      final res = await api.getJson(
        '/videos/movies/search?q=${Uri.encodeComponent(q)}&lang=${Uri.encodeComponent(lang)}',
        timeout: const Duration(seconds: 25),
      );
      if (res['movies'] is List && (res['movies'] as List).isNotEmpty) {
        return (res['movies'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (_) {}
    return instantDefaultMovies(q);
  }

  String buildHlsStreamUrl(String rawUrl, {int maxHeight = 480, String lang = 'auto'}) {
    final trimmed = rawUrl.trim();
    if (!trimmed.toLowerCase().contains('.m3u8')) return trimmed;
    if (trimmed.contains('/videos/hls-proxy')) return trimmed;
    final clamped = maxHeight.clamp(144, 720);
    return '${api.baseUrl}/videos/hls-proxy?url=${Uri.encodeComponent(trimmed)}&maxHeight=$clamped&lang=${Uri.encodeComponent(lang)}';
  }

  Future<List<Map<String, dynamic>>> fetchLiveTvChannels({String category = 'all', String query = ''}) async {
    try {
      final res = await api.getJson(
        '/videos/livetv?category=${Uri.encodeComponent(category)}&q=${Uri.encodeComponent(query)}',
      );
      if (res['channels'] is List) {
        return (res['channels'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (_) {}
    return [
      {
        'id': 'tv_9xm',
        'name': '9XM Bollywood Music',
        'category': 'Music',
        'country': 'IN',
        'streamUrl': 'https://cc-706183qeo55ez.akamaized.net/v1/master/3722c60a815c199d9c0ef36c5b73da68a62b09d1/cc-706183qeo55ez/DIYC/PMSL/9X/9XMusic_IN/9XMusic_IN.m3u8',
        'backupUrl': 'https://fta.ektv.in/live/155/master.m3u8',
        'languages': ['Hindi'],
        'dualAudio': true,
        'badge': 'Hindi Songs • Multi-Res',
        'accessTier': 'free',
        'unlockCoins': 0,
      },
      {
        'id': 'tv_b4u_music',
        'name': 'B4U Music India',
        'category': 'Music',
        'country': 'IN',
        'streamUrl': 'https://cdn.pishow.tv/ott/live/415/master.m3u8',
        'languages': ['Hindi'],
        'dualAudio': false,
        'badge': 'Hindi Songs • 240p-576p',
        'accessTier': 'free',
        'unlockCoins': 0,
      },
      {
        'id': 'tv_9x_tashan',
        'name': '9X Tashan Punjabi',
        'category': 'Punjabi',
        'country': 'IN',
        'streamUrl': 'https://cdn.pishow.tv/ott/live/1613/master.m3u8',
        'languages': ['Punjabi', 'Hindi'],
        'dualAudio': true,
        'badge': 'Punjabi Music • 240p-576p',
        'accessTier': 'free',
        'unlockCoins': 0,
      },
      {
        'id': 'tv_dd_sports',
        'name': 'DD Sports (Cricket & Sports)',
        'category': 'Sports',
        'country': 'IN',
        'streamUrl': 'https://d3qs3d2rkhfqrt.cloudfront.net/out/v1/b17adfe543354fdd8d189b110617cddd/index.m3u8',
        'backupUrl': 'https://cdn.pishow.tv/ott/live/13/master.m3u8',
        'languages': ['Hindi', 'English'],
        'dualAudio': true,
        'badge': 'Cricket • Dual Audio',
        'accessTier': 'free',
        'unlockCoins': 0,
      },
      {
        'id': 'tv_discovery',
        'name': 'Discovery Channel (Multi-Language)',
        'category': 'Discovery',
        'country': 'GLOBAL',
        'streamUrl': 'https://eafbca58.wurl.com/master/319dc4325e352117ff2ba16d22f2fb8968990c39/U2VsZWN0VFZfQ3VyaW9zaXR5Tk9XVVNfSExT/playlist.m3u8',
        'languages': ['English', 'Italian', 'Arabic'],
        'dualAudio': true,
        'badge': 'Discovery Multi-Lang',
        'accessTier': 'free',
        'unlockCoins': 0,
      },
      {
        'id': 'tv_animal_planet',
        'name': 'Animal Planet Wildlife (Dual Feed)',
        'category': 'Discovery',
        'country': 'GLOBAL',
        'streamUrl': 'https://amg00793-amg00793c6-xumo-us-2669.playouts.now.amagi.tv/BBCStudios-BBCEarthA-hls/playlist.m3u8',
        'languages': ['English', 'Espanol'],
        'dualAudio': true,
        'badge': 'Wildlife Dual Audio',
        'accessTier': 'free',
        'unlockCoins': 0,
      },
      {
        'id': 'tv_vip_cinema',
        'name': 'Masti VIP Multi-Audio Showcase',
        'category': 'VIP',
        'country': 'IN',
        'streamUrl': 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
        'languages': ['English', 'French', 'Hindi'],
        'dualAudio': true,
        'badge': 'VIP Multi-Audio • 25 Coins',
        'accessTier': 'vip',
        'unlockCoins': 25,
      },
    ];
  }

  Future<void> _saveAiLocalState() async {
    try {
      await native.savePref(
        'masti_ai_prefs_v1',
        jsonEncode({
          'responseMode': aiResponseMode,
          'privacyMask': aiPrivacyMask,
          'language': aiLanguage,
        }),
      );
      await native.savePref('masti_ai_tasks_v1', jsonEncode(aiTasks));
      await native.savePref('masti_ai_history_v1', jsonEncode(aiHistory.take(25).toList()));
    } catch (_) {}
  }

  void _applyAssistantPayload(Map<String, dynamic> data) {
    if (data['preferences'] is Map) {
      final p = Map<String, dynamic>.from(data['preferences'] as Map);
      aiResponseMode = p['responseMode']?.toString() ?? aiResponseMode;
      aiPrivacyMask = p['privacyMask'] != false;
      aiLanguage = p['language']?.toString() ?? aiLanguage;
      if (p['savedNotes'] is List) {
        aiSavedNotes = (p['savedNotes'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    }
    if (data['tasks'] is List) {
      aiTasks = (data['tasks'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    if (data['history'] is List) {
      aiHistory = (data['history'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    _saveAiLocalState();
    notifyListeners();
  }

  Future<void> refreshAssistantState() async {
    try {
      final uid = Uri.encodeComponent(user?.id ?? 'usr_guest');
      final res = await api.getJson('/assistant/state?userId=$uid');
      _applyAssistantPayload(res);
    } catch (_) {}
  }

  Future<void> updateAiPreferences({
    String? responseMode,
    bool? privacyMask,
    String? language,
    String? addNote,
  }) async {
    if (responseMode != null) aiResponseMode = responseMode;
    if (privacyMask != null) aiPrivacyMask = privacyMask;
    if (language != null) aiLanguage = language;
    await _saveAiLocalState();
    notifyListeners();
    try {
      final res = await api.postJson('/assistant/preferences', {
        'userId': user?.id ?? 'usr_guest',
        'responseMode': ?responseMode,
        'privacyMask': ?privacyMask,
        'language': ?language,
        if (addNote != null && addNote.trim().isNotEmpty) 'addNote': addNote.trim(),
      });
      _applyAssistantPayload(res);
    } catch (_) {}
  }

  Future<void> addAiTask(
    String title, {
    String dueAtLabel = 'Today',
    String priority = 'normal',
    String category = 'Schedule',
  }) async {
    final clean = title.trim();
    if (clean.isEmpty) return;
    try {
      final res = await api.postJson('/assistant/tasks', {
        'userId': user?.id ?? 'usr_guest',
        'title': clean,
        'dueAtLabel': dueAtLabel,
        'priority': priority,
        'category': category,
      });
      _applyAssistantPayload(res);
    } catch (_) {
      aiTasks.insert(0, {
        'id': 'local_${DateTime.now().millisecondsSinceEpoch}',
        'title': clean,
        'dueAtLabel': dueAtLabel,
        'priority': priority,
        'status': 'pending',
        'category': category,
        'createdAt': DateTime.now().millisecondsSinceEpoch,
      });
      await _saveAiLocalState();
      notifyListeners();
    }
  }

  Future<void> toggleAiTask(String taskId) async {
    try {
      final res = await api.postJson('/assistant/tasks/${Uri.encodeComponent(taskId)}/toggle', {
        'userId': user?.id ?? 'usr_guest',
      });
      _applyAssistantPayload(res);
    } catch (_) {
      for (final t in aiTasks) {
        if (t['id'] == taskId) {
          t['status'] = t['status'] == 'done' ? 'pending' : 'done';
        }
      }
      await _saveAiLocalState();
      notifyListeners();
    }
  }

  Future<void> deleteAiTask(String taskId) async {
    try {
      final uid = Uri.encodeComponent(user?.id ?? 'usr_guest');
      final res = await api.deleteJson('/assistant/tasks/${Uri.encodeComponent(taskId)}?userId=$uid');
      _applyAssistantPayload(res);
    } catch (_) {
      aiTasks.removeWhere((t) => t['id'] == taskId);
      await _saveAiLocalState();
      notifyListeners();
    }
  }

  Future<void> clearAiHistory() async {
    aiHistory = [];
    await _saveAiLocalState();
    notifyListeners();
    try {
      final uid = Uri.encodeComponent(user?.id ?? 'usr_guest');
      await api.deleteJson('/assistant/history?userId=$uid');
    } catch (_) {}
  }

  Future<Map<String, dynamic>> askAssistant(String query, {String? modeOverride}) async {
    final mode = modeOverride ?? aiResponseMode;
    Map<String, dynamic> devInfo = {};
    try {
      devInfo = await native.getDeviceBuildInfo();
    } catch (_) {}
    final deviceState = {
      'abi': devInfo['abi'] ?? 'arm64-v8a',
      'sdkInt': devInfo['sdkInt'] ?? '',
      'versionName': devInfo['versionName'] ?? '1.0.16',
      'serverUrl': api.baseUrl,
      'micActive': activeRealtime != null,
    };
    final apps = visibleAllowedApps
        .map((a) => {'label': a['label'] ?? '', 'packageName': a['packageName'] ?? ''})
        .toList();
    try {
      final res = await api.postJson('/assistant/query', {
        'userId': user?.id ?? 'usr_guest',
        'query': query,
        'mode': mode,
        'deviceState': deviceState,
        'permittedApps': apps,
      });
      aiHistory.insert(0, res);
      if (aiHistory.length > 25) aiHistory = aiHistory.sublist(0, 25);
      await refreshAssistantState();
      await _saveAiLocalState();
      notifyListeners();
      return res;
    } catch (e) {
      final fallback = <String, dynamic>{
        'ok': false,
        'intent': 'offline_fallback',
        'mode': mode,
        'needsClarification': true,
        'verifiedSource': 'MastiPlay Offline Fallback',
        'summary': 'Server unreachable right now ($e). Check connection or try local Tasks & Permitted Apps.',
        'bullets': ['Tasks stored locally: ${aiTasks.length}', 'Permitted apps ready: ${apps.length}'],
        'actions': <Map<String, dynamic>>[],
        'createdAt': DateTime.now().millisecondsSinceEpoch,
      };
      aiHistory.insert(0, fallback);
      await _saveAiLocalState();
      notifyListeners();
      return fallback;
    }
  }

  Future<void> togglePermittedApp(String packageName) async {
    if (permittedAppPackages.contains(packageName)) {
      permittedAppPackages.remove(packageName);
    } else {
      permittedAppPackages.add(packageName);
    }
    notifyListeners();
    try {
      await native.savePref('permitted_apps', jsonEncode(permittedAppPackages.toList()));
    } catch (_) {}
  }

  void addUnlimitedCoins() {
    if (user == null) return;
    user!.coins += 1000000000000;
    _saveSession();
    notifyListeners();
  }

  void updateProfile({String? displayName, String? avatarUrl, String? activeFrameId}) {
    updateFullProfile(
      displayName: displayName,
      avatarUrl: avatarUrl,
      activeFrameId: activeFrameId,
    );
  }

  Future<String?> updateFullProfile({
    String? displayName,
    String? avatarUrl,
    String? localAvatarPath,
    String? dob,
    String? gender,
    String? activeFrameId,
    String? newPassword,
    double skinRatio = 0.0,
  }) async {
    if (user == null) return 'Not signed in';
    if (displayName != null && !isSafeContentText(displayName)) {
      return 'Blocked by MastiPlay Safety Filter: Please use an appropriate username.';
    }
    if (avatarUrl != null && !isSafeContentText(avatarUrl)) {
      return 'Blocked by MastiPlay DP Filter: Explicit avatar URL is not allowed.';
    }
    var resolvedAvatarUrl = avatarUrl ?? user!.avatarUrl;
    if (localAvatarPath != null && localAvatarPath.isNotEmpty) {
      final safety = await native.encodeSafeImageBase64(localAvatarPath);
      if (safety['safe'] == false) {
        return safety['reason']?.toString() ?? 'Blocked by MastiPlay DP Filter: Inappropriate photo detected.';
      }
      skinRatio = (safety['skinRatio'] as num?)?.toDouble() ?? skinRatio;
      final b64 = safety['base64']?.toString() ?? '';
      final mime = safety['mime']?.toString() ?? 'image/jpeg';
      if (b64.isNotEmpty) {
        resolvedAvatarUrl = 'data:$mime;base64,$b64';
      }
    }
    user = MastiUser(
      id: user!.id,
      mastiId: user!.mastiId,
      role: user!.role,
      sellerBadgeId: user!.sellerBadgeId,
      sellerCoins: user!.sellerCoins,
      displayName: (displayName != null && displayName.trim().isNotEmpty) ? displayName.trim() : user!.displayName,
      provider: user!.provider,
      email: user!.email,
      phone: user!.phone,
      avatarUrl: resolvedAvatarUrl,
      localAvatarPath: localAvatarPath ?? user!.localAvatarPath,
      dob: dob ?? user!.dob,
      gender: gender ?? user!.gender,
      coins: user!.coins,
      earnedCoins: user!.earnedCoins,
      rechargePoints: user!.rechargePoints,
      rechargeLevel: user!.rechargeLevel,
      sendingPoints: user!.sendingPoints,
      sendingLevel: user!.sendingLevel,
      cpPartnerId: user!.cpPartnerId,
      cpPartnerName: user!.cpPartnerName,
      cpPoints: user!.cpPoints,
      cpLevel: user!.cpLevel,
      activeThemeId: user!.activeThemeId,
      unlockedThemes: user!.unlockedThemes,
      activeFrameId: activeFrameId ?? user!.activeFrameId,
      frameLevels: user!.frameLevels,
      grantedLiveDp: user!.grantedLiveDp,
      createdAt: user!.createdAt,
    );
    await _saveSession();
    notifyListeners();

    try {
      Map<String, dynamic>? res;
      try {
        res = await api.putJson('/users/${user!.id}/profile', {
          'displayName': user!.displayName,
          'avatarUrl': user!.avatarUrl,
          'dob': user!.dob,
          'gender': user!.gender,
          'skinRatio': skinRatio,
          if (newPassword != null && newPassword.trim().isNotEmpty) 'newPassword': newPassword.trim(),
        });
      } catch (_) {
        await syncUserToServer();
        res = await api.putJson('/users/${user!.id}/profile', {
          'displayName': user!.displayName,
          'avatarUrl': user!.avatarUrl,
          'dob': user!.dob,
          'gender': user!.gender,
          'skinRatio': skinRatio,
          if (newPassword != null && newPassword.trim().isNotEmpty) 'newPassword': newPassword.trim(),
        });
      }
      if (res['user'] is Map) {
        final serverUser = MastiUser.fromJson(Map<String, dynamic>.from(res['user'] as Map));
        user = MastiUser(
          id: serverUser.id,
          mastiId: serverUser.mastiId,
          role: serverUser.role,
          sellerBadgeId: serverUser.sellerBadgeId,
          sellerCoins: serverUser.sellerCoins,
          displayName: serverUser.displayName,
          provider: serverUser.provider,
          email: serverUser.email,
          phone: serverUser.phone,
          avatarUrl: serverUser.avatarUrl.isNotEmpty ? serverUser.avatarUrl : resolvedAvatarUrl,
          localAvatarPath: localAvatarPath ?? user!.localAvatarPath,
          dob: serverUser.dob,
          gender: serverUser.gender,
          coins: serverUser.coins,
          earnedCoins: serverUser.earnedCoins,
          rechargePoints: serverUser.rechargePoints,
          rechargeLevel: serverUser.rechargeLevel,
          sendingPoints: serverUser.sendingPoints,
          sendingLevel: serverUser.sendingLevel,
          cpPartnerId: serverUser.cpPartnerId,
          cpPartnerName: serverUser.cpPartnerName,
          cpPoints: serverUser.cpPoints,
          cpLevel: serverUser.cpLevel,
          activeThemeId: serverUser.activeThemeId,
          unlockedThemes: serverUser.unlockedThemes,
          activeFrameId: serverUser.activeFrameId,
          frameLevels: serverUser.frameLevels,
          grantedLiveDp: serverUser.grantedLiveDp,
          createdAt: serverUser.createdAt,
        );
        await _saveSession();
        notifyListeners();
        final uNow = user!;
        final includeInlineAvatar = !uNow.avatarUrl.startsWith('data:') || uNow.avatarUrl.length <= 16384;
        _presenceSocket?.emit('user:online', {
          'userId': uNow.id,
          'mastiId': uNow.mastiId,
          'displayName': uNow.displayName,
          if (includeInlineAvatar) 'avatarUrl': uNow.avatarUrl,
          'userProfile': {
            'id': uNow.id,
            'mastiId': uNow.mastiId,
            'displayName': uNow.displayName,
            'provider': uNow.provider,
            'email': uNow.email,
            'phone': uNow.phone,
            if (includeInlineAvatar) 'avatarUrl': uNow.avatarUrl,
            'activeFrameId': uNow.activeFrameId,
            'activeThemeId': uNow.activeThemeId,
            'deviceId': deviceId,
          },
        });
      }
      return null;
    } catch (_) {
      return null;
    }
  }
  Future<void> launchEvent({required String title, required String time, required String reward}) async {
    events = [
      {
        'id': 'evt_${DateTime.now().millisecondsSinceEpoch}',
        'title': title,
        'time': time,
        'reward': reward,
      },
      ...events,
    ];
    notifyListeners();
  }

  MastiTheme get activeTheme {
    final targetId = user?.activeThemeId ?? 'neon_pulse';
    return themes.firstWhere((t) => t.id == targetId, orElse: () => themes.first);
  }

  DpFrame get activeFrame {
    final targetId = user?.activeFrameId ?? 'frame_starter_glow';
    return dpFrames.firstWhere((f) => f.id == targetId, orElse: () => dpFrames.first);
  }

  EntryEffectItem get activeEntryEffect =>
      entryEffects.firstWhere((e) => e.id == activeEntryId, orElse: () => entryEffects.first);

  MicRingItem get activeMicRing =>
      micRings.firstWhere((r) => r.id == activeMicRingId, orElse: () => micRings.first);

  Future<void> setRoomFxPreferences({String? entryId, String? micRingId, bool? reduceMotion}) async {
    if (entryId != null) activeEntryId = entryId;
    if (micRingId != null) activeMicRingId = micRingId;
    if (reduceMotion != null) reduceRoomAnimations = reduceMotion;
    try {
      await native.savePref(
        'room_fx_prefs_v1',
        jsonEncode({
          'activeEntryId': activeEntryId,
          'activeMicRingId': activeMicRingId,
          'reduceRoomAnimations': reduceRoomAnimations,
        }),
      );
    } catch (_) {}
    notifyListeners();
  }

  Future<void> refreshDeviceApks({bool force = false}) async {
    if (_apksLoaded && !force && installedUserApps.isNotEmpty) return;
    try {
      localApkFiles = await native.listLocalApks();
      installedUserApps = await native.listInstalledUserApps();
      _apksLoaded = true;
      notifyListeners();
    } catch (_) {}
  }

  Future<Map<String, dynamic>?> checkForAppUpdate() async {
    final dev = await native.autoConfigureDevice();
    deviceProfile = dev;
    final vCode = dev['versionCode'] ?? 7018;
    final vName = dev['versionName']?.toString() ?? '1.0.16';
    final abi = Uri.encodeComponent(dev['abi']?.toString() ?? 'arm64-v8a');
    final ts = DateTime.now().millisecondsSinceEpoch;
    final candidates = {
      if (api.baseUrl.isNotEmpty) api.baseUrl,
      ApiClient.permanentCloudServerUrl,
      ...ApiClient.fallbackUrls,
    };
    for (final url in candidates) {
      try {
        api.baseUrl = url;
        final upd = await api.getJson(
          '/app-update?currentVersionCode=$vCode&abi=$abi&t=$ts',
          timeout: Duration(seconds: (url.contains('railway.app') || url.contains('onrender.com')) ? 18 : 5),
        );
        availableUpdate = {
          ...upd,
          'installedVersionName': vName,
          'installedVersionCode': vCode,
          'deviceProfile': dev,
        };
        backendOnline = true;
        notifyListeners();
        return availableUpdate;
      } catch (_) {}
    }
    return null;
  }

  Future<void> _ensureHardwareDeviceId() async {
    final hwId = deviceProfile['androidDeviceId']?.toString().trim() ?? '';
    if (hwId.isNotEmpty && deviceId != hwId) {
      deviceId = hwId;
      await native.savePref('device_id', hwId);
    }
  }

  Future<void> bootstrap() async {
    await restoreSession();
    try {
      deviceProfile = await native.autoConfigureDevice();
      await _ensureHardwareDeviceId();
    } catch (_) {}
    loading = true;
    notifyListeners();
    try {
      Map<String, dynamic>? cfg;
      final bootstrapCandidates = {
        if (api.baseUrl.isNotEmpty) api.baseUrl,
        ApiClient.permanentCloudServerUrl,
        ...ApiClient.fallbackUrls,
      };
      for (final candidate in bootstrapCandidates) {
        try {
          api.baseUrl = candidate;
          cfg = await api.getJson(
            '/config',
            timeout: Duration(seconds: (candidate.contains('railway.app') || candidate.contains('onrender.com')) ? 18 : 4),
          );
          break;
        } catch (_) {}
      }
      if (cfg == null) throw Exception('Backend unreachable');
      final brand = cfg['branding'] as Map<String, dynamic>?;
      if (brand != null) {
        appName = brand['appName']?.toString() ?? appName;
        tagline = brand['tagline']?.toString() ?? tagline;
        launcherAlias = brand['launcherAlias']?.toString() ?? launcherAlias;
      }
      if (cfg['themes'] is List) {
        themes = (cfg['themes'] as List)
            .map((e) => MastiTheme.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
      if (cfg['dpFrames'] is List) {
        dpFrames = (cfg['dpFrames'] as List)
            .map((e) => DpFrame.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
      if (cfg['entryEffects'] is List) {
        entryEffects = (cfg['entryEffects'] as List)
            .map((e) => EntryEffectItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
      if (cfg['micRings'] is List) {
        micRings = (cfg['micRings'] as List)
            .map((e) => MicRingItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
      if (cfg['chatBubbles'] is List) {
        chatBubbles = (cfg['chatBubbles'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }

      if (user != null) {
        await syncUserToServer();
      }

      final roomsData = await api.getJson('/rooms');
      if (roomsData['rooms'] is List) {
        rooms = (roomsData['rooms'] as List)
            .map((e) => RoomSummary.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }

      final catData = await api.getJson('/monetization/catalog');
      if (catData['gifts'] is List) {
        gifts = (catData['gifts'] as List)
            .map((e) => GiftItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
      await fetchAndApplyRemoteConfig();

      final apkData = await api.getJson('/apks');
      if (apkData['apks'] is List) {
        apkPlugins = (apkData['apks'] as List)
            .map((e) => ApkPluginItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
      try {
        final dev = deviceProfile.isNotEmpty ? deviceProfile : await native.autoConfigureDevice();
        final vCode = dev['versionCode'] ?? 7018;
        final vName = dev['versionName']?.toString() ?? '1.0.16';
        final abi = Uri.encodeComponent(dev['abi']?.toString() ?? 'arm64-v8a');
        final ts = DateTime.now().millisecondsSinceEpoch;
        final upd = await api.getJson(
          '/app-update?currentVersionCode=$vCode&abi=$abi&t=$ts',
          timeout: const Duration(seconds: 15),
        );
        availableUpdate = {
          ...upd,
          'installedVersionName': vName,
          'installedVersionCode': vCode,
          'deviceProfile': dev,
        };
      } catch (_) {}
      backendOnline = true;
      errorMessage = null;
      if (user != null) {
        connectPresenceSocket();
        unawaited(refreshLiveUsers());
      }
    } catch (_) {
      backendOnline = false;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> refreshRooms() async {
    try {
      final roomsData = await api.getJson('/rooms');
      if (roomsData['rooms'] is List) {
        rooms = (roomsData['rooms'] as List)
            .map((e) => RoomSummary.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        backendOnline = true;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<RoomSummary?> createLiveRoom({
    required String title,
    required String category,
  }) async {
    if (user == null) return null;
    try {
      final res = await api.postJson('/rooms', {
        'title': title,
        'category': category,
        'ownerId': user!.id,
        'ownerMastiId': user!.mastiId,
        'ownerName': user!.displayName,
      });
      await refreshRooms();
      final roomMap = res['room'] as Map<String, dynamic>?;
      if (roomMap != null) {
        return RoomSummary.fromJson({
          ...roomMap,
          'occupiedSeats': 1,
          'maxQuality': '720p',
          'minQuality': '144p',
        });
      }
    } catch (_) {
      final localRoom = RoomSummary(
        id: 'room_${DateTime.now().millisecondsSinceEpoch}',
        title: title,
        category: category,
        ownerId: user!.id,
        ownerName: user!.displayName,
        coverUrl: '',
        occupiedSeats: 1,
        maxSeats: 10,
        viewerCount: 1,
        isPlaying: true,
        maxQuality: '720p',
        minQuality: '144p',
      );
      rooms = [localRoom, ...rooms];
      notifyListeners();
      return localRoom;
    }
    return null;
  }

  Future<String?> requestOtp(String phone) async {
    try {
      final res = await api.postJson('/auth/otp/request', {'phone': phone});
      return res['devOtp']?.toString();
    } catch (_) {
      return '123456';
    }
  }

  Future<void> verifyOtp(String phone, String code, String displayName) async {
    loading = true;
    errorMessage = null;
    notifyListeners();
    try {
      if (deviceProfile.isEmpty) {
        deviceProfile = await native.autoConfigureDevice();
      }
      await _ensureHardwareDeviceId();
      final devModel = ('${deviceProfile['brand'] ?? ''} ${deviceProfile['model'] ?? ''}').trim();
      final res = await api.postJson('/auth/otp/verify', {
        'phone': phone,
        'code': code,
        'displayName': displayName.isEmpty && devModel.isNotEmpty ? devModel : displayName,
        'deviceId': deviceId,
        if (devModel.isNotEmpty) 'deviceModel': devModel,
        if (deviceProfile['release'] != null) 'androidRelease': deviceProfile['release'].toString(),
        if (deviceProfile['abi'] != null) 'deviceAbi': deviceProfile['abi'].toString(),
      });
      user = MastiUser.fromJson(Map<String, dynamic>.from(res['user'] as Map));
      backendOnline = true;
    } catch (e) {
      if (e.toString().contains('Maximum 4 IDs')) {
        errorMessage = e.toString().replaceFirst('Exception: ', '');
        loading = false;
        notifyListeners();
        return;
      }
      // Local sandbox login fallback scoped strictly to deviceId so two phones never collide
      final devTag = deviceId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '').toLowerCase();
      final suffix = phone.substring(phone.length > 6 ? phone.length - 6 : 0);
      user = MastiUser(
        id: 'usr_otp_${devTag.isNotEmpty ? devTag : suffix}',
        mastiId: 'MP-$suffix',
        displayName: displayName.isEmpty ? 'Player ${phone.substring(phone.length > 4 ? phone.length - 4 : 0)}' : displayName,
        provider: 'mobile_otp',
        phone: phone,
        avatarUrl: '',
        coins: 999000000000,
        earnedCoins: 0,
        activeThemeId: 'neon_pulse',
        unlockedThemes: ['neon_pulse', 'sunset_cinema'],
        activeFrameId: 'frame_starter_glow',
        frameLevels: {'frame_starter_glow': 1},
      );
      errorMessage = null;
    } finally {
      await _saveSession();
      if (user != null) {
        connectPresenceSocket();
        unawaited(refreshLiveUsers());
      }
      loading = false;
      notifyListeners();
    }
  }

  Future<bool> loginWithId(String mastiId, String password) async {
    loading = true;
    errorMessage = null;
    notifyListeners();
    try {
      final res = await api.postJson('/auth/login-id', {
        'mastiId': mastiId.trim(),
        'password': password,
      });
      user = MastiUser.fromJson(Map<String, dynamic>.from(res['user'] as Map));
      backendOnline = true;
      await _saveSession();
      connectPresenceSocket();
      unawaited(refreshLiveUsers());
      return true;
    } catch (e) {
      errorMessage = e.toString().replaceFirst('Exception: ', '');
      return false;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> syncUserToServer() async {
    final currentUser = user;
    if (currentUser == null) return;
    try {
      final devBrand = deviceProfile['brand']?.toString() ?? '';
      final devModelRaw = deviceProfile['model']?.toString() ?? '';
      final devModel = ('$devBrand $devModelRaw').trim();
      final res = await api.postJson('/users/sync', {
        'id': currentUser.id,
        'mastiId': currentUser.mastiId,
        'displayName': currentUser.displayName,
        'provider': currentUser.provider,
        'email': currentUser.email,
        'phone': currentUser.phone,
        'avatarUrl': currentUser.avatarUrl,
        'activeFrameId': currentUser.activeFrameId,
        'activeThemeId': currentUser.activeThemeId,
        'deviceId': deviceId,
        if (devModel.isNotEmpty) 'deviceModel': devModel,
        if (deviceProfile['release'] != null) 'androidRelease': deviceProfile['release'].toString(),
        if (deviceProfile['abi'] != null) 'deviceAbi': deviceProfile['abi'].toString(),
      });
      if (res['user'] is Map) {
        final synced = MastiUser.fromJson(Map<String, dynamic>.from(res['user'] as Map));
        user = MastiUser(
          id: synced.id,
          mastiId: synced.mastiId,
          role: synced.role,
          sellerBadgeId: synced.sellerBadgeId,
          sellerCoins: synced.sellerCoins,
          displayName: synced.displayName,
          provider: synced.provider,
          email: synced.email,
          phone: synced.phone,
          avatarUrl: synced.avatarUrl.isNotEmpty ? synced.avatarUrl : currentUser.avatarUrl,
          localAvatarPath: currentUser.localAvatarPath,
          dob: synced.dob.isNotEmpty ? synced.dob : currentUser.dob,
          gender: synced.gender.isNotEmpty ? synced.gender : currentUser.gender,
          coins: synced.coins,
          earnedCoins: synced.earnedCoins,
          rechargePoints: synced.rechargePoints,
          rechargeLevel: synced.rechargeLevel,
          sendingPoints: synced.sendingPoints,
          sendingLevel: synced.sendingLevel,
          cpPartnerId: synced.cpPartnerId,
          cpPartnerName: synced.cpPartnerName,
          cpPoints: synced.cpPoints,
          cpLevel: synced.cpLevel,
          activeThemeId: synced.activeThemeId,
          unlockedThemes: synced.unlockedThemes,
          activeFrameId: synced.activeFrameId,
          frameLevels: synced.frameLevels,
          grantedLiveDp: synced.grantedLiveDp,
          createdAt: synced.createdAt,
        );
        await _saveSession();
      }
      if (res['personalRoom'] is Map) {
        final pr = RoomSummary.fromJson(Map<String, dynamic>.from(res['personalRoom'] as Map));
        rooms = [pr, ...rooms.where((r) => r.id != pr.id)];
      }
      backendOnline = true;
      notifyListeners();
    } catch (_) {}
  }

  void updateLocalRoomSummaryCache(
    String roomId, {
    String? title,
    String? coverUrl,
    String? roomThemeId,
    String? customBgUrl,
    bool? superAdminSeatEnabled,
  }) {
    rooms = rooms.map((r) {
      if (r.id != roomId) return r;
      return RoomSummary(
        id: r.id,
        title: title ?? r.title,
        category: r.category,
        ownerId: r.ownerId,
        ownerMastiId: r.ownerMastiId,
        ownerName: r.ownerName,
        coverUrl: coverUrl ?? r.coverUrl,
        roomThemeId: roomThemeId ?? r.roomThemeId,
        customBgUrl: customBgUrl ?? r.customBgUrl,
        superAdminSeatEnabled: superAdminSeatEnabled ?? r.superAdminSeatEnabled,
        occupiedSeats: r.occupiedSeats,
        maxSeats: r.maxSeats,
        viewerCount: r.viewerCount,
        isLocked: r.isLocked,
        isPlaying: r.isPlaying,
        maxQuality: r.maxQuality,
        minQuality: r.minQuality,
      );
    }).toList();
    notifyListeners();
  }

  Future<RoomSummary> getOrCreateMyRoom() async {
    if (user != null) {
      await syncUserToServer();
    }
    final currentUser = user;
    final ownerId = currentUser?.id ?? 'usr_local';
    final ownerName = currentUser?.displayName ?? 'Host';
    final canonicalId = 'room_u_$ownerId';
    final existing = rooms.where((r) => r.id == canonicalId || r.ownerId == ownerId).toList();
    if (existing.isNotEmpty) return existing.first;

    try {
      final res = await api.postJson('/rooms', {
        'id': canonicalId,
        'personal': true,
        'title': "$ownerName's Live Room",
        'category': 'Voice Party',
        'ownerId': ownerId,
        'ownerMastiId': currentUser?.mastiId ?? 'MP-100001',
        'ownerName': ownerName,
      });
      if (res['room'] is Map) {
        final createdRoom = RoomSummary.fromJson(Map<String, dynamic>.from(res['room'] as Map));
        rooms = [createdRoom, ...rooms.where((r) => r.id != createdRoom.id)];
        notifyListeners();
        return createdRoom;
      }
    } catch (_) {}

    final localRoom = RoomSummary(
      id: canonicalId,
      title: "$ownerName's Live Room",
      category: 'Voice Party',
      ownerId: ownerId,
      ownerMastiId: currentUser?.mastiId ?? 'MP-100001',
      ownerName: ownerName,
      coverUrl: currentUser?.avatarUrl ?? '',
      occupiedSeats: 1,
      maxSeats: 20,
      viewerCount: 1,
      isPlaying: false,
      maxQuality: '720p',
      minQuality: '144p',
    );
    rooms = [localRoom, ...rooms.where((r) => r.id != localRoom.id)];
    notifyListeners();
    return localRoom;
  }

  Future<List<Map<String, dynamic>>> searchOnlineMusic(String query) async {
    final q = query.trim().isEmpty ? 'bollywood hits' : query.trim();
    try {
      final res = await api.getJson('/music/search?q=${Uri.encodeQueryComponent(q)}', timeout: const Duration(seconds: 10));
      if (res['tracks'] is List) {
        return (res['tracks'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (_) {}
    return [];
  }

  bool isSongDownloaded(String id) => downloadedSongs.any((s) => s['id'] == id);

  Future<String> downloadSongOffline(Map<String, dynamic> track) async {
    final id = track['id']?.toString() ?? 'song_${DateTime.now().millisecondsSinceEpoch}';
    final streamUrl = track['streamUrl']?.toString() ?? '';
    if (streamUrl.isEmpty) return 'No downloadable URL';
    if (isSongDownloaded(id)) return 'Already saved in Downloads!';

    final res = await native.downloadMusicTrack(id, streamUrl);
    if (res['ok'] == true && res['localPath'] != null) {
      final entry = {
        ...track,
        'id': id,
        'localPath': res['localPath'].toString(),
        'badge': 'Downloaded Offline',
        'downloadedAt': DateTime.now().millisecondsSinceEpoch,
      };
      downloadedSongs = [entry, ...downloadedSongs.where((e) => e['id'] != id)];
      await native.savePref('downloaded_songs_v1', jsonEncode(downloadedSongs));
      notifyListeners();
      return 'Saved "${track['title']}" permanently offline!';
    }
    return res['error']?.toString() ?? 'Download failed';
  }

  Future<void> removeDownloadedSong(String id) async {
    final match = downloadedSongs.where((s) => s['id'] == id).toList();
    for (final s in match) {
      await native.deleteMusicTrack(s['localPath']?.toString() ?? '');
    }
    downloadedSongs = downloadedSongs.where((s) => s['id'] != id).toList();
    await native.savePref('downloaded_songs_v1', jsonEncode(downloadedSongs));
    notifyListeners();
  }

  Future<void> recordPlayedSong(Map<String, dynamic> track) async {
    final id = track['id']?.toString() ?? track['streamUrl']?.toString() ?? '';
    if (id.isEmpty) return;
    final entry = {...track, 'playedAt': DateTime.now().millisecondsSinceEpoch};
    recentSongs = [entry, ...recentSongs.where((e) => (e['id'] ?? e['streamUrl']) != id)].take(40).toList();
    await native.savePref('recent_songs_v1', jsonEncode(recentSongs));
    notifyListeners();
  }

  Future<void> refreshDeviceSummary() async {
    try {
      final res = await api.getJson(
        '/devices/summary?t=${DateTime.now().millisecondsSinceEpoch}',
        timeout: const Duration(seconds: 10),
      );
      if (res['devices'] is List) {
        deviceSummary = (res['devices'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        totalTrackedDevices = (res['realDevices'] as num?)?.toInt() ?? deviceSummary.length;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> refreshLiveUsers() async {
    try {
      final vid = user?.id ?? '';
      final res = await api.getJson(
        '/users/live?viewerId=${Uri.encodeQueryComponent(vid)}&t=${DateTime.now().millisecondsSinceEpoch}',
        timeout: const Duration(seconds: 8),
      );
      if (res['users'] is List) {
        liveUsers = (res['users'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        onlineUsersCount = (res['onlineCount'] as num?)?.toInt() ?? liveUsers.where((u) => u['isOnline'] == true).length;
        realUsersCount = (res['realUsersCount'] as num?)?.toInt() ?? liveUsers.where((u) => u['isDemo'] != true).length;
        backendOnline = true;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<Map<String, dynamic>> inviteUserToRoom({
    required String targetUserId,
    required String roomId,
    String? roomTitle,
  }) async {
    if (user == null) return {'ok': false, 'error': 'Sign in required'};
    try {
      final res = await api.postJson('/portal/invite', {
        'fromUserId': user!.id,
        'targetUserId': targetUserId,
        'roomId': roomId,
        if (roomTitle != null) 'roomTitle': roomTitle,
      });
      return res;
    } catch (e) {
      return {'ok': false, 'error': e.toString().replaceFirst('Exception: ', '')};
    }
  }

  void _schedulePresenceRefresh() {
    if (_presenceRefreshDebounce?.isActive == true) return;
    _presenceRefreshDebounce = Timer(const Duration(seconds: 5), () {
      refreshLiveUsers();
      refreshRooms();
    });
  }

  void dismissRoomInvite() {
    latestRoomInvite = null;
    notifyListeners();
  }

  void connectPresenceSocket() {
    if (user == null) return;
    _presenceSocket?.dispose();
    _presenceSocket = sio.io(
      api.socketOrigin,
      sio.OptionBuilder()
          .setTransports(['websocket', 'polling'])
          .enableAutoConnect()
          .enableReconnection()
          .build(),
    );
    _presenceSocket!.on('connect', (_) {
      final liveUser = user;
      if (liveUser == null) return;
      final includeInlineAvatar = !liveUser.avatarUrl.startsWith('data:') || liveUser.avatarUrl.length <= 16384;
      _presenceSocket?.emit('user:online', {
        'userId': liveUser.id,
        'mastiId': liveUser.mastiId,
        'displayName': liveUser.displayName,
        if (includeInlineAvatar) 'avatarUrl': liveUser.avatarUrl,
        'userProfile': {
          'id': liveUser.id,
          'mastiId': liveUser.mastiId,
          'displayName': liveUser.displayName,
          'provider': liveUser.provider,
          'email': liveUser.email,
          'phone': liveUser.phone,
          if (includeInlineAvatar) 'avatarUrl': liveUser.avatarUrl,
          'activeFrameId': liveUser.activeFrameId,
          'activeThemeId': liveUser.activeThemeId,
          'deviceId': deviceId,
        },
      });
      refreshLiveUsers();
      refreshRooms();
    });
    _presenceSocket!.on('users:presence', (_) {
      _schedulePresenceRefresh();
    });
    _presenceSocket!.on('rooms:updated', (_) {
      _schedulePresenceRefresh();
    });
    _presenceSocket!.on('dm:received', (_) {
      inboxUpdateTick++;
      refreshInbox();
      notifyListeners();
    });
    _presenceSocket!.on('social:updated', (_) {
      refreshSocial();
    });
    _presenceSocket!.on('friend:online_notice', (data) {
      if (data is Map && followerOnlineAlertsEnabled) {
        latestFriendOnlineNotice = Map<String, dynamic>.from(data);
        notifyListeners();
      }
    });
    _presenceSocket!.on('remote:config_updated', (data) {
      if (data is Map && data['config'] is Map) {
        _applyRemoteConfigMap(Map<String, dynamic>.from(data['config'] as Map));
      }
    });
    _presenceSocket!.on('portal:room_invite', (data) {
      if (data is Map) {
        latestRoomInvite = Map<String, dynamic>.from(data);
        notifyListeners();
      }
    });
    _presenceSocket!.on('branding:updated', (_) async {
      try {
        final cfg = await api.getJson('/config', timeout: const Duration(seconds: 6));
        final brand = cfg['branding'] as Map<String, dynamic>?;
        if (brand != null) {
          appName = brand['appName']?.toString() ?? appName;
          tagline = brand['tagline']?.toString() ?? tagline;
          launcherAlias = brand['launcherAlias']?.toString() ?? launcherAlias;
        }
        if (cfg['themes'] is List) {
          themes = (cfg['themes'] as List).map((e) => MastiTheme.fromJson(Map<String, dynamic>.from(e as Map))).toList();
        }
        if (cfg['dpFrames'] is List) {
          dpFrames = (cfg['dpFrames'] as List).map((e) => DpFrame.fromJson(Map<String, dynamic>.from(e as Map))).toList();
        }
        if (cfg['entryEffects'] is List) {
          entryEffects = (cfg['entryEffects'] as List).map((e) => EntryEffectItem.fromJson(Map<String, dynamic>.from(e as Map))).toList();
        }
        if (cfg['micRings'] is List) {
          micRings = (cfg['micRings'] as List).map((e) => MicRingItem.fromJson(Map<String, dynamic>.from(e as Map))).toList();
        }
        if (cfg['chatBubbles'] is List) {
          chatBubbles = (cfg['chatBubbles'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        }
        await refreshRooms();
        notifyListeners();
      } catch (_) {}
    });
    _presenceSocket!.on('user:updated', (data) {
      if (data is Map && user != null) {
        final updated = MastiUser.fromJson(Map<String, dynamic>.from(data));
        if (updated.id == user!.id) {
          if (data['activeEntryId'] != null) activeEntryId = data['activeEntryId'].toString();
          if (data['activeMicRingId'] != null) activeMicRingId = data['activeMicRingId'].toString();
          if (data['activeBubbleId'] != null) activeBubbleId = data['activeBubbleId'].toString();
          if (data['unlockedStoreItems'] is List) {
            unlockedStoreItems = (data['unlockedStoreItems'] as List).map((e) => e.toString()).toSet();
          }
          user = MastiUser(
            id: updated.id,
            mastiId: updated.mastiId,
            role: updated.role,
            sellerBadgeId: updated.sellerBadgeId,
            sellerCoins: updated.sellerCoins,
            displayName: updated.displayName,
            provider: updated.provider,
            email: updated.email,
            phone: updated.phone,
            avatarUrl: updated.avatarUrl.isNotEmpty ? updated.avatarUrl : user!.avatarUrl,
            localAvatarPath: user!.localAvatarPath,
            dob: updated.dob.isNotEmpty ? updated.dob : user!.dob,
            gender: updated.gender.isNotEmpty ? updated.gender : user!.gender,
            coins: updated.coins,
            earnedCoins: updated.earnedCoins,
            rechargePoints: updated.rechargePoints,
            rechargeLevel: updated.rechargeLevel,
            sendingPoints: updated.sendingPoints,
            sendingLevel: updated.sendingLevel,
            cpPartnerId: updated.cpPartnerId,
            cpPartnerName: updated.cpPartnerName,
            cpPoints: updated.cpPoints,
            cpLevel: updated.cpLevel,
            activeThemeId: updated.activeThemeId,
            unlockedThemes: updated.unlockedThemes,
            activeFrameId: updated.activeFrameId,
            frameLevels: updated.frameLevels,
            grantedLiveDp: updated.grantedLiveDp,
            createdAt: updated.createdAt,
          );
          _saveSession();
          notifyListeners();
        }
      }
    });
    _presenceSocket!.connect();
  }

  void dismissFriendOnlineNotice() {
    if (latestFriendOnlineNotice != null) {
      latestFriendOnlineNotice = null;
      notifyListeners();
    }
  }

  void _applyRemoteConfigMap(Map<String, dynamic> cfg) {
    remoteConfig = cfg;
    final voice = cfg['voice'];
    if (voice is Map) {
      native.configureVoiceTuning(Map<String, dynamic>.from(voice));
    }
    notifyListeners();
  }

  Future<void> fetchAndApplyRemoteConfig() async {
    try {
      final res = await api.getJson('/remote-config', timeout: const Duration(seconds: 6));
      if (res['config'] is Map) {
        _applyRemoteConfigMap(Map<String, dynamic>.from(res['config'] as Map));
      }
    } catch (_) {}
  }

  Future<Map<String, dynamic>> settleBoardGame({
    required String gameId,
    String? roomId,
    int stakeCoins = 20,
    required bool won,
    double multiplier = 1.85,
  }) async {
    if (user == null) {
      return {'ok': false, 'won': won, 'payout': won ? (stakeCoins * multiplier).round() : 0};
    }
    try {
      final res = await api.postJson('/games/board/play', {
        'userId': user!.id,
        if (roomId != null && roomId.isNotEmpty) 'roomId': roomId,
        'gameId': gameId,
        'stakeCoins': stakeCoins,
        'won': won,
        'multiplier': multiplier,
      });
      if (res['balance'] is num && user != null) {
        user!.coins = (res['balance'] as num).toInt();
        await _saveSession();
        notifyListeners();
      }
      return {'ok': true, ...res};
    } catch (_) {
      return {'ok': false, 'won': won, 'payout': 0};
    }
  }

  Future<void> refreshPhoneMusicLibrary() async {
    try {
      phoneLibrarySongs = await native.scanSafePhoneMusicLibrary();
      notifyListeners();
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> searchUsersById(String query) async {
    final q = query.trim();
    if (q.isEmpty) return [];
    try {
      final vid = user?.id ?? '';
      final res = await api.getJson('/users/search?q=${Uri.encodeQueryComponent(q)}&viewerId=${Uri.encodeQueryComponent(vid)}');
      if (res['users'] is List) {
        return (res['users'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (_) {}
    return [];
  }

  List<Map<String, dynamic>> followingUsers = [];
  List<Map<String, dynamic>> followerUsers = [];
  List<Map<String, dynamic>> friendUsers = [];
  List<Map<String, dynamic>> inboxThreads = [];

  static final RegExp _vulgarRegex = RegExp(
    r'\b(porn|xxx|xvideos|xnxx|pornhub|onlyfans|nude|nudes|naked|hentai|nsfw|boob|boobs|tits|dick|cock|pussy|vagina|penis|fuck|fucking|fucker|bitch|slut|whore|asshole|bastard|sexvideo|sexchat|chut|choot|lund|lauda|gaand|gandu|randi|madarchod|bhenchod|bhosd|bhosdi|chutiya|chutiye|harami|kamina|kamini|nangi|nanga|ashlil|ashleel)\b',
    caseSensitive: false,
  );

  bool isSafeContentText(String text) => !_vulgarRegex.hasMatch(text);

  bool isFollowingUser(String targetId) => followingUsers.any((u) => u['id'] == targetId);
  bool isFriendUser(String targetId) => friendUsers.any((u) => u['id'] == targetId);

  Future<void> refreshSocial() async {
    if (user == null) return;
    try {
      final res = await api.getJson('/social/${user!.id}', timeout: const Duration(seconds: 5));
      followingUsers = ((res['following'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      followerUsers = ((res['followers'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      friendUsers = ((res['friends'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      notifyListeners();
    } catch (_) {}
  }

  Future<String?> toggleFollowUser(String targetUserId) async {
    if (user == null) return 'Please log in first';
    final currentlyFollowing = isFollowingUser(targetUserId);
    try {
      final res = await api.postJson(
        currentlyFollowing ? '/social/unfollow' : '/social/follow',
        {'userId': user!.id, 'targetUserId': targetUserId},
      );
      followingUsers = ((res['following'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      followerUsers = ((res['followers'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      friendUsers = ((res['friends'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      notifyListeners();
      return currentlyFollowing ? 'Unfollowed user' : (isFriendUser(targetUserId) ? 'You are now mutual Friends (Unlimited Inbox)!' : 'Followed!');
    } catch (e) {
      return e.toString().replaceFirst('Exception: ', '');
    }
  }

  Future<void> refreshInbox() async {
    if (user == null) return;
    try {
      final res = await api.getJson('/inbox/${user!.id}', timeout: const Duration(seconds: 5));
      inboxThreads = ((res['threads'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      notifyListeners();
    } catch (_) {}
  }

  Future<Map<String, dynamic>?> fetchDirectThread(String partnerId) async {
    if (user == null) return null;
    try {
      return await api.getJson('/inbox/${user!.id}/$partnerId');
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> sendDirectMessage({
    required String toUserId,
    String type = 'text',
    String text = '',
    String mediaBase64 = '',
    String mediaName = '',
    int durationSec = 0,
    double skinRatio = 0.0,
  }) async {
    if (user == null) return {'ok': false, 'error': 'Please sign in first'};
    if (!isSafeContentText(text) || !isSafeContentText(mediaName)) {
      return {
        'ok': false,
        'error': 'Blocked by MastiPlay Safety Filter: Vulgar or explicit content is not allowed.',
      };
    }
    try {
      final res = await api.postJson('/inbox/send', {
        'fromUserId': user!.id,
        'toUserId': toUserId,
        'type': type,
        'text': text,
        'mediaBase64': mediaBase64,
        'mediaName': mediaName,
        'durationSec': durationSec,
        'skinRatio': skinRatio,
      });
      await refreshInbox();
      return {'ok': true, ...res};
    } catch (e) {
      return {'ok': false, 'error': e.toString().replaceFirst('Exception: ', '')};
    }
  }

  Future<RoomSummary> resolveRoomForUser(Map<String, dynamic> targetUser) async {
    if (targetUser['room'] is Map) {
      return RoomSummary.fromJson(Map<String, dynamic>.from(targetUser['room'] as Map));
    }
    final targetId = targetUser['id']?.toString() ?? '';
    final canonicalId = 'room_u_$targetId';
    final existing = rooms.where((r) => r.id == canonicalId || r.ownerId == targetId).toList();
    if (existing.isNotEmpty) return existing.first;
    final created = await api.postJson('/rooms', {
      'id': canonicalId,
      'personal': true,
      'title': "${targetUser['displayName'] ?? 'User'}'s Live Room",
      'category': 'Voice Party',
      'ownerId': targetId,
      'ownerMastiId': targetUser['mastiId']?.toString() ?? 'MP-100000',
      'ownerName': targetUser['displayName']?.toString() ?? 'User',
    });
    final room = RoomSummary.fromJson(Map<String, dynamic>.from(created['room'] as Map));
    rooms = [room, ...rooms.where((r) => r.id != room.id)];
    notifyListeners();
    return room;
  }

  List<Map<String, dynamic>> feedbackReports = [];
  Map<String, int> feedbackSummary = {};
  final List<String> diagnosticLogs = [];

  void recordDiagnostic(String msg) {
    diagnosticLogs.add('[${DateTime.now().toIso8601String()}] $msg');
    if (diagnosticLogs.length > 30) {
      diagnosticLogs.removeAt(0);
    }
  }

  Future<void> refreshFeedback() async {
    try {
      final res = await api.getJson('/feedback');
      if (res['reports'] is List) {
        feedbackReports = (res['reports'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
      if (res['summaryByCategory'] is Map) {
        feedbackSummary = (res['summaryByCategory'] as Map).map((k, v) => MapEntry(k.toString(), (v as num).toInt()));
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<bool> submitFeedback({
    required String category,
    required String message,
    required int rating,
    bool includeDiagnostics = true,
  }) async {
    final report = {
      'userId': user?.id ?? 'usr_guest',
      'mastiId': user?.mastiId ?? 'MP-GUEST',
      'displayName': user?.displayName ?? 'MastiPlayer',
      'category': category,
      'message': message.trim(),
      'rating': rating,
      'diagnostics': includeDiagnostics ? diagnosticLogs.take(10).join('\n') : null,
      'createdAt': DateTime.now().millisecondsSinceEpoch,
    };
    feedbackReports = [report, ...feedbackReports];
    feedbackSummary[category] = (feedbackSummary[category] ?? 0) + 1;
    notifyListeners();
    try {
      await api.postJson('/feedback', report);
      await refreshFeedback();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> loginOAuth(String provider, String name, String email) async {
    loading = true;
    errorMessage = null;
    notifyListeners();
    try {
      if (deviceProfile.isEmpty) {
        deviceProfile = await native.autoConfigureDevice();
      }
      await _ensureHardwareDeviceId();
      final devTag = deviceId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '').toLowerCase();
      final devModel = ('${deviceProfile['brand'] ?? ''} ${deviceProfile['model'] ?? ''}').trim();
      final isGenericDemo = email == 'player@gmail.com' || email == 'player@fb.com' || email.trim().isEmpty;
      final scopedEmail = isGenericDemo ? '${provider}_${devTag.isNotEmpty ? devTag : 'local'}@mastiplay.app' : email;
      final scopedName = (name == 'MastiPlayer' && devModel.isNotEmpty) ? devModel : name;
      final res = await api.postJson('/auth/oauth/$provider', {
        'token': '${provider}_${devTag.isNotEmpty ? devTag : 'tok'}_${DateTime.now().millisecondsSinceEpoch}',
        'displayName': scopedName,
        'email': scopedEmail,
        'deviceId': deviceId,
        if (devModel.isNotEmpty) 'deviceModel': devModel,
        if (deviceProfile['release'] != null) 'androidRelease': deviceProfile['release'].toString(),
        if (deviceProfile['abi'] != null) 'deviceAbi': deviceProfile['abi'].toString(),
      });
      user = MastiUser.fromJson(Map<String, dynamic>.from(res['user'] as Map));
      backendOnline = true;
    } catch (e) {
      if (e.toString().contains('Maximum 4 IDs')) {
        errorMessage = e.toString().replaceFirst('Exception: ', '');
        loading = false;
        notifyListeners();
        return;
      }
      final devTag = deviceId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '').toLowerCase();
      user = MastiUser(
        id: 'usr_${provider}_${devTag.isNotEmpty ? devTag : 'local'}',
        displayName: name,
        provider: provider,
        email: email,
        avatarUrl: '',
        coins: 999000000000,
        earnedCoins: 0,
        activeThemeId: 'neon_pulse',
        unlockedThemes: ['neon_pulse', 'sunset_cinema'],
        activeFrameId: 'frame_starter_glow',
        frameLevels: {'frame_starter_glow': 1},
      );
    } finally {
      await _saveSession();
      if (user != null) {
        connectPresenceSocket();
        unawaited(refreshLiveUsers());
      }
      loading = false;
      notifyListeners();
    }
  }

  Future<void> updateDynamicBranding({String? newName, String? newTagline, String? alias}) async {
    if (newName != null && newName.trim().isNotEmpty) appName = newName.trim();
    if (newTagline != null && newTagline.trim().isNotEmpty) tagline = newTagline.trim();
    if (alias != null) {
      launcherAlias = alias;
      await native.switchLauncherBranding(alias);
    }
    notifyListeners();
    try {
      await api.putJson('/branding', {
        'appName': appName,
        'tagline': tagline,
        'launcherAlias': launcherAlias,
      });
    } catch (_) {}
  }

  Future<String> purchaseOrEquipStoreItem({
    required String category,
    required String itemId,
    required String name,
    int priceCoins = 0,
  }) async {
    if (user == null) return 'Login first';
    try {
      final res = await api.postJson('/store/purchase', {
        'userId': user!.id,
        'category': category,
        'itemId': itemId,
      });
      if (res['user'] is Map) {
        final m = Map<String, dynamic>.from(res['user'] as Map);
        user = MastiUser.fromJson(m);
        if (m['activeEntryId'] != null) activeEntryId = m['activeEntryId'].toString();
        if (m['activeMicRingId'] != null) activeMicRingId = m['activeMicRingId'].toString();
        if (m['activeBubbleId'] != null) activeBubbleId = m['activeBubbleId'].toString();
        if (m['unlockedStoreItems'] is List) {
          unlockedStoreItems = (m['unlockedStoreItems'] as List).map((e) => e.toString()).toSet();
        }
      }
      await _saveSession();
      notifyListeners();
      return '$name equipped!';
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      if (msg.contains('coins')) return msg;
      final key = '$category:$itemId';
      final isOwned = priceCoins == 0 || user!.isNewUserTrialActive || unlockedStoreItems.contains(key);
      if (!isOwned) {
        if (user!.coins < priceCoins) return 'Need $priceCoins coins for $name';
        user!.coins -= priceCoins;
        unlockedStoreItems.add(key);
      }
      if (category == 'entry') activeEntryId = itemId;
      if (category == 'frame') user!.activeFrameId = itemId;
      if (category == 'bubble') activeBubbleId = itemId;
      if (category == 'mic_ring') activeMicRingId = itemId;
      await _saveSession();
      notifyListeners();
      return '$name equipped!';
    }
  }

  Future<String> selectOrUnlockTheme(MastiTheme theme) async {
    if (user == null) return 'Login first';
    try {
      final res = await api.postJson('/users/${user!.id}/theme', {'themeId': theme.id});
      user = MastiUser.fromJson(Map<String, dynamic>.from(res['user'] as Map));
      await _saveSession();
      notifyListeners();
      return '${theme.name} activated';
    } catch (e) {
      if (!user!.unlockedThemes.contains(theme.id) && theme.isPaid) {
        if (user!.coins < theme.priceCoins) return 'Need ${theme.priceCoins} coins';
        user!.coins -= theme.priceCoins;
        user!.unlockedThemes.add(theme.id);
      }
      user!.activeThemeId = theme.id;
      await _saveSession();
      notifyListeners();
      return '${theme.name} activated';
    }
  }

  Future<String> upgradeFrame(DpFrame frame) async {
    if (user == null) return 'Login first';
    try {
      final res = await api.postJson('/users/${user!.id}/dp-frame/upgrade', {'frameId': frame.id});
      user = MastiUser.fromJson(Map<String, dynamic>.from(res['user'] as Map));
      await _saveSession();
      notifyListeners();
      return '${frame.name} upgraded to Lv.${res['level']}';
    } catch (_) {
      final current = user!.frameLevels[frame.id] ?? 0;
      if (current == 0) {
        if (user!.coins < frame.priceCoins) return 'Need ${frame.priceCoins} coins';
        user!.coins -= frame.priceCoins;
        user!.frameLevels[frame.id] = 1;
      } else if (current < frame.maxLevel) {
        final cost = frame.upgradeCostCoins * current;
        if (user!.coins < cost) return 'Need $cost coins';
        user!.coins -= cost;
        user!.frameLevels[frame.id] = current + 1;
      }
      user!.activeFrameId = frame.id;
      await _saveSession();
      notifyListeners();
      return '${frame.name} active at Lv.${user!.frameLevels[frame.id]}';
    }
  }

  Future<String> buyCoinsGlobal({
    required String providerId,
    required double amount,
    required String currency,
    required String countryCode,
  }) async {
    if (user == null) return 'Login required';
    try {
      final orderRes = await api.postJson('/payments/create-order', {
        'userId': user!.id,
        'providerId': providerId,
        'amount': amount,
        'currency': currency,
        'countryCode': countryCode,
      });
      final orderId = (orderRes['order'] as Map)['orderId'].toString();
      final confirmRes = await api.postJson('/payments/$orderId/confirm', {});
      user = MastiUser.fromJson(Map<String, dynamic>.from(confirmRes['user'] as Map));
      await _saveSession();
      notifyListeners();
      return 'Added ${(orderRes['order'] as Map)['coinsAwarded']} coins via $providerId';
    } catch (_) {
      final rate = currency == 'INR' ? 10 : 800;
      final added = (amount * rate).round();
      user!.coins += added;
      await _saveSession();
      notifyListeners();
      return 'Added $added coins ($providerId $currency)';
    }
  }

  Future<String?> claimOwnerRole(String ownerPin) async {
    if (user == null) return 'Sign in first';
    try {
      final res = await api.postJson('/coins/claim-owner', {
        'userId': user!.id,
        'ownerPin': ownerPin.trim(),
      });
      user = MastiUser.fromJson(Map<String, dynamic>.from(res['user'] as Map));
      await _saveSession();
      notifyListeners();
      return 'App Owner Panel activated!';
    } catch (e) {
      return e.toString().replaceFirst('Exception: ', '');
    }
  }

  Future<String> grantLiveDpToUser(String targetMastiId, {bool granted = true}) async {
    if (user == null) return 'Sign in first';
    try {
      final res = await api.postJson('/admin/features/live-dp', {
        'ownerPin': 'MASTI-OWNER-786',
        'targetMastiId': targetMastiId.trim().toUpperCase(),
        'granted': granted,
      });
      final updated = Map<String, dynamic>.from(res['user'] as Map);
      return granted
          ? 'Live GIF DP granted to ${updated['displayName']} (${updated['mastiId']})!'
          : 'Live GIF DP revoked from ${updated['mastiId']}.';
    } catch (e) {
      return e.toString().replaceFirst('Exception: ', '');
    }
  }

  Future<String> assignSellerCoins(String targetMastiId, int coinsToSeller) async {
    if (user == null) return 'Sign in first';
    try {
      final res = await api.postJson('/coins/owner/assign-seller', {
        'ownerId': user!.id,
        'targetMastiId': targetMastiId.trim(),
        'coinsToSeller': coinsToSeller,
      });
      await refreshCoinLedger();
      final sellerMap = Map<String, dynamic>.from(res['seller'] as Map);
      return 'Promoted ${sellerMap['mastiId']} (${sellerMap['sellerBadgeId']}) +$coinsToSeller Seller coins';
    } catch (e) {
      return e.toString().replaceFirst('Exception: ', '');
    }
  }

  Future<String> transferSellerCoins(String targetMastiId, int amount) async {
    if (user == null) return 'Sign in first';
    try {
      final res = await api.postJson('/coins/seller/transfer', {
        'sellerId': user!.id,
        'targetMastiId': targetMastiId.trim(),
        'amount': amount,
      });
      if (res['seller'] is Map) {
        user = MastiUser.fromJson(Map<String, dynamic>.from(res['seller'] as Map));
        await _saveSession();
      }
      await refreshCoinLedger();
      notifyListeners();
      final rec = Map<String, dynamic>.from(res['recipient'] as Map);
      return 'Sent $amount coins to ${rec['displayName']} (${rec['mastiId']})!';
    } catch (e) {
      return e.toString().replaceFirst('Exception: ', '');
    }
  }

  Future<String> resetUserPasswordByOwner(String targetMastiId, String newPassword) async {
    if (user == null) return 'Sign in first';
    try {
      final res = await api.postJson('/owner/reset-password', {
        'ownerId': user!.id,
        'targetMastiId': targetMastiId.trim(),
        'newPassword': newPassword.trim(),
      });
      return 'Password reset for ${res['displayName']} (${res['mastiId']})';
    } catch (e) {
      return e.toString().replaceFirst('Exception: ', '');
    }
  }

  Future<String?> fetchOwnerDirectory() async {
    if (user == null) return 'Sign in first';
    try {
      final res = await api.getJson('/owner/directory?ownerId=${user!.id}');
      ownerDirectory = res;
      notifyListeners();
      return null;
    } catch (e) {
      return e.toString().replaceFirst('Exception: ', '');
    }
  }

  Future<void> refreshCoinLedger() async {
    if (user == null) return;
    try {
      final res = await api.getJson('/coins/ledger/${user!.id}');
      if (res['ledger'] is List) {
        coinLedger = (res['ledger'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<String> pairCpPartner(String targetMastiId) async {
    if (user == null) return 'Sign in first';
    try {
      final res = await api.postJson('/cp/pair', {
        'userId': user!.id,
        'targetMastiId': targetMastiId.trim(),
      });
      if (res['user'] is Map) {
        user = MastiUser.fromJson(Map<String, dynamic>.from(res['user'] as Map));
        await _saveSession();
      }
      notifyListeners();
      return 'CP Linked with ${user!.cpPartnerName} (CP Lv.${user!.cpLevel})!';
    } catch (e) {
      return e.toString().replaceFirst('Exception: ', '');
    }
  }

  RealtimeService obtainRoomRealtime(RoomSummary room) {
    if (activeRealtime != null && activeMinimizedRoom?.id == room.id) {
      return activeRealtime!;
    }
    try {
      activeVoiceTxSub?.cancel();
    } catch (_) {}
    activeVoiceTxSub = null;
    activeRealtime?.disposeVoice();
    activeRealtime?.disconnect();
    activeRealtime = RealtimeService();
    return activeRealtime!;
  }

  void minimizeActiveRoom(
    RoomSummary room, {
    VideoPlayerController? videoCtrl,
    bool videoMode = false,
    bool youtubeMode = false,
    bool audioMode = false,
    String audioTitle = '',
    String audioArtist = '',
    String audioArtUrl = '',
    List<Map<String, dynamic>> audioPlaylist = const [],
    int audioIndex = 0,
    bool isMiniPlayer = false,
    String quality = 'auto',
    String mediaUrl = '',
  }) {
    activeMinimizedRoom = room;
    minimizedVideoCtrl = videoCtrl;
    minimizedVideoMode = videoMode;
    minimizedYoutubeMode = youtubeMode;
    minimizedAudioMode = audioMode;
    minimizedAudioTitle = audioTitle;
    minimizedAudioArtist = audioArtist;
    minimizedAudioArtUrl = audioArtUrl;
    minimizedAudioPlaylist = audioPlaylist;
    minimizedAudioIndex = audioIndex;
    minimizedIsMiniPlayer = isMiniPlayer;
    minimizedQuality = quality;
    minimizedMediaUrl = mediaUrl;
    notifyListeners();
  }

  void clearMinimizedBanner() {
    if (activeMinimizedRoom != null) {
      activeMinimizedRoom = null;
      minimizedVideoCtrl = null;
      notifyListeners();
    }
  }

  Future<void> exitActiveRoom() async {
    final closingRoomId = activeMinimizedRoom?.id;
    activeMinimizedRoom = null;
    try {
      await activeVoiceTxSub?.cancel();
    } catch (_) {}
    activeVoiceTxSub = null;
    try {
      await native.stopRelayAll();
    } catch (_) {}
    if (closingRoomId != null && activeRealtime != null) {
      try {
        await activeRealtime!.emitWithAck('room:leave', {
          'roomId': closingRoomId,
          'userId': user?.id,
        }).timeout(const Duration(seconds: 2));
      } catch (_) {}
    }
    try {
      await minimizedVideoCtrl?.dispose();
    } catch (_) {}
    minimizedVideoCtrl = null;
    minimizedVideoMode = false;
    minimizedYoutubeMode = false;
    minimizedAudioMode = false;
    minimizedAudioTitle = '';
    minimizedAudioArtist = '';
    minimizedAudioArtUrl = '';
    minimizedAudioPlaylist = [];
    minimizedAudioIndex = 0;
    try {
      await native.stopVoiceDsp();
    } catch (_) {}
    try {
      await activeRealtime?.disposeVoice();
      activeRealtime?.disconnect();
    } catch (_) {}
    activeRealtime = null;
    notifyListeners();
  }

  Future<String> deleteMyAccount() async {
    final current = user;
    if (current == null) return 'Not signed in';
    try {
      await api.postJson('/users/delete-account', {'userId': current.id});
    } catch (_) {}
    await logout();
    return 'Your account and personal room have been permanently deleted.';
  }

  Future<void> logout() async {
    await exitActiveRoom();
    _presenceSocket?.dispose();
    _presenceSocket = null;
    user = null;
    await native.savePref('saved_user', null);
    notifyListeners();
  }

  static final List<MastiTheme> _fallbackThemes = [
    const MastiTheme(
      id: 'new_year_2027',
      name: 'New Year 2027 Gala',
      isPaid: false,
      priceCoins: 0,
      primary: Color(0xFFFF2E93),
      secondary: Color(0xFFFFB300),
      background: Color(0xFF090616),
      surface: Color(0xFF17102C),
      accent: Color(0xFFFFD54F),
      isDark: true,
    ),
    const MastiTheme(
      id: 'city_skyline_lights',
      name: 'Night City Lights',
      isPaid: false,
      priceCoins: 0,
      primary: Color(0xFFFF2E93),
      secondary: Color(0xFF3A86FF),
      background: Color(0xFF070B19),
      surface: Color(0xFF121933),
      accent: Color(0xFF00E5FF),
      wallpaperUrl: 'https://images.unsplash.com/photo-1519501025264-65ba15a82390?w=1080&q=80',
      isDark: true,
    ),
    const MastiTheme(
      id: 'neon_metro_city',
      name: 'Midnight City Towers',
      isPaid: false,
      priceCoins: 0,
      primary: Color(0xFF00E5FF),
      secondary: Color(0xFFFF2E93),
      background: Color(0xFF060A18),
      surface: Color(0xFF101830),
      accent: Color(0xFFFFD54F),
      wallpaperUrl: 'https://images.unsplash.com/photo-1477959858617-67f85cf4f1df?w=1080&q=80',
      isDark: true,
    ),
    const MastiTheme(
      id: 'starry_sky_galaxy',
      name: 'Starry Night Sky',
      isPaid: false,
      priceCoins: 0,
      primary: Color(0xFF7C4DFF),
      secondary: Color(0xFF00B0FF),
      background: Color(0xFF06081A),
      surface: Color(0xFF111636),
      accent: Color(0xFFFFD54F),
      wallpaperUrl: 'https://images.unsplash.com/photo-1419242902214-272b3f66ee7a?w=1080&q=80',
      isDark: true,
    ),
    const MastiTheme(
      id: 'mystic_forest_nature',
      name: 'Emerald Jungle',
      isPaid: false,
      priceCoins: 0,
      primary: Color(0xFF00C853),
      secondary: Color(0xFF1DE9B6),
      background: Color(0xFF05140D),
      surface: Color(0xFF0E291C),
      accent: Color(0xFFA7FFEB),
      wallpaperUrl: 'https://images.unsplash.com/photo-1448375240586-882707db888b?w=1080&q=80',
      isDark: true,
    ),
    const MastiTheme(
      id: 'deep_pine_forest',
      name: 'Misty Jungle Woods',
      isPaid: false,
      priceCoins: 0,
      primary: Color(0xFF00E676),
      secondary: Color(0xFF00897B),
      background: Color(0xFF04120B),
      surface: Color(0xFF0C2418),
      accent: Color(0xFFB9F6CA),
      wallpaperUrl: 'https://images.unsplash.com/photo-1511497584788-876760111969?w=1080&q=80',
      isDark: true,
    ),
    const MastiTheme(
      id: 'neon_pulse',
      name: 'Neon Pulse',
      isPaid: false,
      priceCoins: 0,
      primary: Color(0xFFFF2E93),
      secondary: Color(0xFF6C5CE7),
      background: Color(0xFF0D0B1A),
      surface: Color(0xFF18142E),
      accent: Color(0xFF00E5FF),
      isDark: true,
    ),
    const MastiTheme(
      id: 'sunset_cinema',
      name: 'Sunset Cinema',
      isPaid: false,
      priceCoins: 0,
      primary: Color(0xFFFF6B35),
      secondary: Color(0xFFF7C59F),
      background: Color(0xFF1A110E),
      surface: Color(0xFF2B1B15),
      accent: Color(0xFFFFD166),
      isDark: true,
    ),
    const MastiTheme(
      id: 'royal_gold',
      name: 'Royal Gold VIP',
      isPaid: true,
      priceCoins: 500,
      primary: Color(0xFFF5B041),
      secondary: Color(0xFFB7950B),
      background: Color(0xFF0F0D08),
      surface: Color(0xFF1F1A10),
      accent: Color(0xFFFFE082),
      isDark: true,
    ),
  ];

  static final List<DpFrame> _fallbackFrames = [
    const DpFrame(
      id: 'frame_new_year_2027',
      name: '2027 Fireworks Crown',
      format: 'gif',
      assetUrl: '',
      previewColor: Color(0xFFFFD54F),
      maxLevel: 5,
      upgradeCostCoins: 150,
      priceCoins: 0,
    ),
    const DpFrame(
      id: 'frame_starter_glow',
      name: 'Starter Pulse',
      format: 'webp',
      assetUrl: '',
      previewColor: Color(0xFF00E5FF),
      maxLevel: 5,
      upgradeCostCoins: 100,
      priceCoins: 0,
    ),
    const DpFrame(
      id: 'frame_fire_crown',
      name: 'Blazing Crown',
      format: 'gif',
      assetUrl: '',
      previewColor: Color(0xFFFF5722),
      maxLevel: 5,
      upgradeCostCoins: 250,
      priceCoins: 300,
    ),
  ];

  static final List<RoomSummary> _fallbackRooms = [
    const RoomSummary(
      id: 'room_bollywood_live',
      title: 'Bollywood Night & Voice Party',
      category: 'Movies',
      ownerId: 'user_host_riya',
      ownerName: 'Riya Verma',
      coverUrl: '',
      occupiedSeats: 3,
      maxSeats: 10,
      viewerCount: 28,
      isPlaying: true,
      maxQuality: '720p',
      minQuality: '144p',
    ),
    const RoomSummary(
      id: 'room_cricket_lounge',
      title: 'IPL Fever & Greedy Lounge',
      category: 'Gaming & Cricket',
      ownerId: 'user_host_arjun',
      ownerName: 'Arjun Kapoor',
      coverUrl: '',
      occupiedSeats: 5,
      maxSeats: 10,
      viewerCount: 42,
      isPlaying: true,
      maxQuality: '720p',
      minQuality: '144p',
    ),
    const RoomSummary(
      id: 'room_music_adda',
      title: 'Late Night Bollywood Jam & Voice',
      category: 'Music & Voice',
      ownerId: 'user_host_riya',
      ownerName: 'Riya Verma',
      coverUrl: '',
      occupiedSeats: 4,
      maxSeats: 10,
      viewerCount: 19,
      isPlaying: true,
      maxQuality: '720p',
      minQuality: '144p',
    ),
    const RoomSummary(
      id: 'room_comedy_cinema',
      title: 'Weekend Comedy Watch Party',
      category: 'Movies',
      ownerId: 'user_host_arjun',
      ownerName: 'Arjun Kapoor',
      coverUrl: '',
      occupiedSeats: 2,
      maxSeats: 10,
      viewerCount: 15,
      isPlaying: true,
      maxQuality: '720p',
      minQuality: '144p',
    ),
  ];

  static final List<EntryEffectItem> _fallbackEntries = [
    const EntryEffectItem(id: 'entry_iron_mech_flight', name: 'Iron Mech Transform & Jet Flight', badge: 'Superhero 3D', emoji: '🦾', primaryColor: Color(0xFFFF1744), secondaryColor: Color(0xFF00E5FF)),
    const EntryEffectItem(id: 'entry_royal_car', name: 'Royal Supercar', badge: 'VIP Ride', emoji: '🏎️', primaryColor: Color(0xFFFF9800), secondaryColor: Color(0xFFFF2E93)),
    const EntryEffectItem(id: 'entry_new_year_2027', name: '2027 Fireworks Chariot', badge: '2027 Gala', emoji: '🎆', primaryColor: Color(0xFFFFD54F), secondaryColor: Color(0xFFFF2E93)),
    const EntryEffectItem(id: 'entry_dragon_gold', name: 'Golden Imperial Dragon', badge: 'Mythic', emoji: '🐉', primaryColor: Color(0xFFFFC107), secondaryColor: Color(0xFFFF5722), priceCoins: 800),
    const EntryEffectItem(id: 'entry_phoenix_wings', name: 'Cyber Phoenix Wings', badge: 'Phoenix', emoji: '🦅', primaryColor: Color(0xFFE040FB), secondaryColor: Color(0xFF00E5FF), priceCoins: 600),
    const EntryEffectItem(id: 'entry_yacht_vip', name: 'Billionaire Yacht', badge: 'King', emoji: '🛳️', primaryColor: Color(0xFF00E5FF), secondaryColor: Color(0xFF3A86FF), priceCoins: 1500),
  ];

  static final List<MicRingItem> _fallbackMicRings = [
    const MicRingItem(id: 'ring_neon_pulse', name: 'Neon Pulse Wave', color: Color(0xFF00E5FF), style: 'double_wave'),
    const MicRingItem(id: 'ring_golden_throne', name: 'Royal Gold Halo', color: Color(0xFFFFD54F), style: 'crown_halo'),
    const MicRingItem(id: 'ring_fire_flame', name: 'Blazing Spectrum', color: Color(0xFFFF5722), style: 'flame_burst'),
    const MicRingItem(id: 'ring_pink_couple', name: 'Love Heart Wave', color: Color(0xFFFF4081), style: 'love_pulse'),
    const MicRingItem(id: 'ring_ny_2027', name: '2027 Starlight Ring', color: Color(0xFFB388FF), style: 'starlight'),
  ];

  static final List<GiftItem> _fallbackGifts = [
    const GiftItem(id: 'gift_ny_sparkler', name: '2027 Gold Sparkler', coinCost: 30, isLucky: false, icon: 'sparkler', emoji: '✨', category: 'newyear', effectType: 'fireworks'),
    const GiftItem(id: 'gift_ny_popper', name: 'New Year Party Popper', coinCost: 75, isLucky: true, icon: 'popper', emoji: '🎉', category: 'newyear', effectType: 'fireworks'),
    const GiftItem(id: 'gift_ny_champagne', name: 'Midnight Celebration', coinCost: 150, isLucky: true, icon: 'champagne', emoji: '🥂', category: 'newyear', effectType: 'fireworks'),
    const GiftItem(id: 'gift_ny_fireworks', name: '2027 Grand Fireworks', coinCost: 500, isLucky: true, icon: 'fireworks', emoji: '🎆', category: 'newyear', effectType: 'fireworks'),
    const GiftItem(id: 'gift_ny_launch_trophy', name: 'Jan 1 Launch Crown', coinCost: 1200, isLucky: true, icon: 'crown', emoji: '👑', category: 'newyear', effectType: 'universe'),
    const GiftItem(id: 'gift_chai', name: 'Masala Chai', coinCost: 5, isLucky: false, icon: 'chai', emoji: '☕', category: 'popular', effectType: 'burst'),
    const GiftItem(id: 'gift_heart', name: 'Glowing Heart', coinCost: 10, isLucky: false, icon: 'heart', emoji: '💖', category: 'popular', effectType: 'burst'),
    const GiftItem(id: 'gift_lollipop', name: 'Sweet Lollipop', coinCost: 15, isLucky: false, icon: 'lollipop', emoji: '🍭', category: 'popular', effectType: 'burst'),
    const GiftItem(id: 'gift_kiss', name: 'Flying Kiss', coinCost: 20, isLucky: false, icon: 'kiss', emoji: '💋', category: 'popular', effectType: 'burst'),
    const GiftItem(id: 'gift_flower', name: 'Rose Bouquet', coinCost: 25, isLucky: false, icon: 'flower', emoji: '🌹', category: 'popular', effectType: 'burst'),
    const GiftItem(id: 'gift_mic_gold', name: 'Golden Mic', coinCost: 50, isLucky: false, icon: 'mic', emoji: '🎙️', category: 'popular', effectType: 'burst'),
    const GiftItem(id: 'gift_teddy', name: 'Cuddle Bear', coinCost: 66, isLucky: false, icon: 'teddy', emoji: '🧸', category: 'popular', effectType: 'burst'),
    const GiftItem(id: 'gift_rose_99', name: '99 Roses', coinCost: 99, isLucky: false, icon: 'flower', emoji: '💐', category: 'popular', effectType: 'burst'),
    const GiftItem(id: 'gift_lucky_clover', name: 'Lucky Clover', coinCost: 20, isLucky: true, icon: 'clover', emoji: '🍀', category: 'lucky', effectType: 'burst'),
    const GiftItem(id: 'gift_lucky_wheel', name: 'Spinning Wheel', coinCost: 88, isLucky: true, icon: 'wheel', emoji: '🎡', category: 'lucky', effectType: 'fireworks'),
    const GiftItem(id: 'gift_lucky_dice', name: 'Lucky Dice', coinCost: 100, isLucky: true, icon: 'dice', emoji: '🎲', category: 'lucky', effectType: 'burst'),
    const GiftItem(id: 'gift_lucky_dragon', name: 'Dragon Egg', coinCost: 188, isLucky: true, icon: 'dragon', emoji: '🐉', category: 'lucky', effectType: 'dragon'),
    const GiftItem(id: 'gift_lucky_rocket', name: 'Lucky Rocket', coinCost: 250, isLucky: true, icon: 'rocket', emoji: '🚀', category: 'lucky', effectType: 'plane'),
    const GiftItem(id: 'gift_treasure_box', name: 'Gold Treasure Box', coinCost: 300, isLucky: true, icon: 'treasure', emoji: '🧰', category: 'lucky', effectType: 'fireworks'),
    const GiftItem(id: 'gift_couple', name: 'Couple Love', coinCost: 99, isLucky: false, icon: 'couple', emoji: '💑', category: 'couple', effectType: 'burst'),
    const GiftItem(id: 'gift_ring', name: 'Diamond Ring', coinCost: 199, isLucky: false, icon: 'ring', emoji: '💍', category: 'couple', effectType: 'burst'),
    const GiftItem(id: 'gift_love_lock', name: 'CP Love Lock', coinCost: 299, isLucky: false, icon: 'lock', emoji: '🔐', category: 'couple', effectType: 'fireworks'),
    const GiftItem(id: 'gift_wedding_carriage', name: 'Royal Baraat', coinCost: 1314, isLucky: true, icon: 'carriage', emoji: '🎠', category: 'couple', effectType: 'castle'),
    const GiftItem(id: 'gift_castle', name: 'Mehfil Castle', coinCost: 500, isLucky: true, icon: 'castle', emoji: '🏰', category: 'luxury', effectType: 'castle'),
    const GiftItem(id: 'gift_sports_car', name: 'Ferrari Supercar', coinCost: 999, isLucky: true, icon: 'car', emoji: '🏎️', category: 'luxury', effectType: 'car'),
    const GiftItem(id: 'gift_royal_crown', name: 'Masti Crown', coinCost: 1000, isLucky: true, icon: 'crown', emoji: '👑', category: 'luxury', effectType: 'fireworks'),
    const GiftItem(id: 'gift_private_jet', name: 'Private Jet', coinCost: 1888, isLucky: true, icon: 'plane', emoji: '🛩️', category: 'luxury', effectType: 'plane'),
    const GiftItem(id: 'gift_luxury_yacht', name: 'Dubai Yacht', coinCost: 2500, isLucky: true, icon: 'yacht', emoji: '🛳️', category: 'luxury', effectType: 'yacht'),
    const GiftItem(id: 'gift_universe_castle', name: 'Galaxy Kingdom', coinCost: 5000, isLucky: true, icon: 'universe', emoji: '🌌', category: 'luxury', effectType: 'universe'),
  ];

  static final List<ApkPluginItem> _fallbackApks = [
    const ApkPluginItem(
      id: 'mod_greedy_arcade',
      name: 'Greedy Arcade Pro',
      packageName: 'com.mastiplay.plugin.greedy',
      versionName: '2.1.0',
      versionCode: 21,
      minSdk: 21,
      sizeLabel: '4.2 MB',
      sha256: '',
      description: 'Standalone Greedy Gaming APK module installable directly inside MastiPlay.',
      category: 'Mini-Game APK',
      downloadUrl: '/api/apks/mod_greedy_arcade/package',
    ),
    const ApkPluginItem(
      id: 'mod_cricket_blitz',
      name: 'Masti Cricket Blitz',
      packageName: 'com.mastiplay.plugin.cricket',
      versionName: '1.8.4',
      versionCode: 18,
      minSdk: 21,
      sizeLabel: '6.8 MB',
      sha256: '',
      description: 'Interactive Cricket mini-game & live scorecard plugin APK.',
      category: 'Sports APK',
      downloadUrl: '/api/apks/mod_cricket_blitz/package',
    ),
  ];

  static final List<Map<String, dynamic>> _fallbackChatBubbles = [
    {'id': 'bubble_clean_transparent', 'name': 'Crystal Transparent', 'colorHex': '#FFFFFF', 'priceCoins': 0},
    {'id': 'bubble_gold_vip', 'name': 'Royal Gold Aura', 'colorHex': '#FFD54F', 'priceCoins': 250},
    {'id': 'bubble_cyber_cyan', 'name': 'Cyber Neon Glow', 'colorHex': '#00E5FF', 'priceCoins': 350},
    {'id': 'bubble_purple_galaxy', 'name': 'Galaxy Purple', 'colorHex': '#B388FF', 'priceCoins': 400},
    {'id': 'bubble_rose_heart', 'name': 'Sweetheart Rose', 'colorHex': '#FF4081', 'priceCoins': 500},
  ];
}
