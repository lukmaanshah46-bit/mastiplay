import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import '../models/masti_models.dart';
import '../services/api_client.dart';
import '../state/app_state.dart';
import '../widgets/board_games_sheet.dart';
import '../widgets/masti_ai_sheet.dart';
import '../widgets/social_inbox_sheets.dart';
import 'room_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tabIndex = 0;
  final Set<int> _visitedTabs = {0}; // 0: Home, 1: Discover, 2: My Room, 3: Gaming, 4: Me
  String _discoverSearch = '';
  String _discoverCategory = 'All';
  String _portalPeopleFilter = 'all'; // all | online | real
  String _appSearchQuery = '';
  String _gameResultText = 'Pick any live game below to play and win coins!';
  String _selectedGreedyItem = 'tomato';
  int _greedyBet = 20;
  String _dragonSide = 'dragon';
  final List<String> _gameStreaks = [];
  final _brandNameCtrl = TextEditingController();
  bool _openingMyRoom = false;
  String? _promptedUpdateVersion;
  List<Map<String, dynamic>> _searchedUsers = [];
  bool _searchingUsers = false;
  Timer? _nyCountdownTimer;
  Duration _nyRemaining = DateTime(2027, 1, 1).difference(DateTime.now());

  @override
  void initState() {
    super.initState();
    _nyCountdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final diff = DateTime(2027, 1, 1).difference(DateTime.now());
      setState(() => _nyRemaining = diff.isNegative ? Duration.zero : diff);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final app = context.read<AppState>();
      try {
        // Request Microphone permission immediately after install/launch so 2-way voice works on every seat
        final micStatus = await Permission.microphone.status;
        if (!micStatus.isGranted) {
          await Permission.microphone.request();
        }
        try {
          await Permission.bluetoothConnect.request();
        } catch (_) {}
      } catch (_) {}
      if (!mounted) return;
      final upd = await app.checkForAppUpdate();
      if (!mounted) return;
      if (upd != null && upd['updateAvailable'] == true) {
        final v = upd['latestVersionName']?.toString() ?? '1.0.16';
        if (_promptedUpdateVersion != v) {
          _promptedUpdateVersion = v;
          _showUpdateDialog(app, upd);
        }
      }
      app.refreshFeedback();
    });
  }

  @override
  void dispose() {
    _nyCountdownTimer?.cancel();
    _brandNameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final theme = app.activeTheme;
    final user = app.user!;

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        toolbarHeight: 54,
        backgroundColor: Colors.transparent,
        elevation: 0,
        flexibleSpace: ClipRect(
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withValues(alpha: 0.14),
                    theme.surface.withValues(alpha: 0.55),
                  ],
                ),
                border: Border(bottom: BorderSide(color: Colors.white.withValues(alpha: 0.16))),
              ),
            ),
          ),
        ),
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [theme.primary, theme.accent]),
                borderRadius: BorderRadius.circular(11),
                boxShadow: [BoxShadow(color: theme.primary.withValues(alpha: 0.35), blurRadius: 8)],
              ),
              child: const Icon(Icons.live_tv_rounded, color: Colors.white, size: 19),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    app.appName,
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 16.5),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '🎆 New Year 2027 Edition • v${app.deviceProfile['versionName'] ?? '1.0.16'} • ${app.onlineUsersCount} Online',
                    style: const TextStyle(color: Color(0xFFFFD54F), fontSize: 10, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          Container(
            margin: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: Colors.amberAccent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.45)),
            ),
            child: IconButton(
              tooltip: 'Online Movies & Live TV',
              icon: const Icon(Icons.movie_filter_rounded, color: Colors.amberAccent, size: 21),
              onPressed: () => _openMoviesAndTvQuickLauncher(app, theme),
            ),
          ),
          const SizedBox(width: 6),
          Container(
            margin: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
            decoration: BoxDecoration(
              color: theme.primary.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: theme.accent.withValues(alpha: 0.7)),
            ),
            child: Row(
              children: [
                Icon(Icons.monetization_on_rounded, size: 16, color: theme.accent),
                const SizedBox(width: 4),
                Text(app.formatCoins(user.coins), style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 12.5)),
              ],
            ),
          ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              theme.background,
              theme.secondary.withValues(alpha: 0.18),
              theme.background,
            ],
          ),
          image: theme.wallpaperUrl.isNotEmpty
              ? DecorationImage(
                  image: NetworkImage(theme.wallpaperUrl),
                  fit: BoxFit.cover,
                  colorFilter: ColorFilter.mode(Colors.black.withValues(alpha: 0.42), BlendMode.darken),
                )
              : null,
        ),
        child: Column(
        children: [
          if (app.latestFriendOnlineNotice != null)
            Material(
              color: Colors.teal.shade800.withValues(alpha: 0.94),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                child: Row(
                  children: [
                    const Icon(Icons.notifications_active_rounded, color: Colors.amberAccent, size: 19),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        app.latestFriendOnlineNotice!['event'] == 'room_opened'
                            ? '🟢 ${app.latestFriendOnlineNotice!['displayName']} (${app.latestFriendOnlineNotice!['mastiId'] ?? ''}) opened room "${app.latestFriendOnlineNotice!['roomTitle'] ?? 'Live Room'}"!'
                            : (app.latestFriendOnlineNotice!['event'] == 'followed_you'
                                ? '💛 ${app.latestFriendOnlineNotice!['displayName']} just followed you!'
                                : '🟢 Your friend ${app.latestFriendOnlineNotice!['displayName']} (${app.latestFriendOnlineNotice!['mastiId'] ?? ''}) is LIVE Online!'),
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (app.latestFriendOnlineNotice!['roomId'] != null)
                      FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.amberAccent,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        onPressed: () async {
                          final n = app.latestFriendOnlineNotice!;
                          app.dismissFriendOnlineNotice();
                          final room = await app.resolveRoomForUser({
                            'id': n['userId'],
                            'mastiId': n['mastiId'],
                            'displayName': n['displayName'],
                            'avatarUrl': n['avatarUrl'],
                          });
                          if (!mounted) return;
                          await Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => RoomScreen(roomSummary: room)),
                          );
                        },
                        child: const Text('Join', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                      ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white70, size: 18),
                      onPressed: app.dismissFriendOnlineNotice,
                    ),
                  ],
                ),
              ),
            ),
          if (app.latestRoomInvite != null)
            Material(
              color: theme.primary.withValues(alpha: 0.92),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    const Icon(Icons.mark_chat_unread_rounded, color: Colors.white, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${app.latestRoomInvite!['fromName'] ?? 'User'} (${app.latestRoomInvite!['fromMastiId'] ?? ''}) invited you to "${app.latestRoomInvite!['roomTitle'] ?? 'Live Room'}"',
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black),
                      onPressed: () async {
                        final inv = app.latestRoomInvite!;
                        app.dismissRoomInvite();
                        final rId = inv['roomId']?.toString() ?? '';
                        if (rId.isEmpty) return;
                        final summary = RoomSummary(
                          id: rId,
                          title: inv['roomTitle']?.toString() ?? 'Live Room',
                          category: 'Voice Party',
                          ownerId: inv['fromUserId']?.toString() ?? '',
                          ownerMastiId: inv['fromMastiId']?.toString() ?? '',
                          ownerName: inv['fromName']?.toString() ?? 'Host',
                          coverUrl: inv['fromAvatarUrl']?.toString() ?? '',
                          occupiedSeats: 1,
                          maxSeats: 20,
                          viewerCount: 1,
                          isPlaying: false,
                          maxQuality: '720p',
                          minQuality: '144p',
                        );
                        if (!mounted) return;
                        await Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => RoomScreen(roomSummary: summary)),
                        );
                      },
                      child: const Text('Join Now'),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white70, size: 18),
                      onPressed: app.dismissRoomInvite,
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: IndexedStack(
              index: _tabIndex,
              children: [
                _visitedTabs.contains(0) ? _buildHomeTab(app, theme) : const SizedBox.shrink(),
                _visitedTabs.contains(1) ? _buildDiscoverTab(app, theme) : const SizedBox.shrink(),
                _visitedTabs.contains(2) ? _buildMyRoomTab(app, theme, user) : const SizedBox.shrink(),
                _visitedTabs.contains(3) ? _buildMessagesTab(app, theme) : const SizedBox.shrink(),
                _visitedTabs.contains(4) ? _buildMeTab(app, theme, user) : const SizedBox.shrink(),
              ],
            ),
          ),
          if (app.activeMinimizedRoom != null)
            _buildMinimizedRoomBar(app, theme, app.activeMinimizedRoom!),
        ],
      ),
      ),
      bottomNavigationBar: ClipRRect(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.white.withValues(alpha: 0.12),
                  theme.surface.withValues(alpha: 0.65),
                ],
              ),
              border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.18))),
            ),
            child: NavigationBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
              indicatorColor: theme.accent.withValues(alpha: 0.22),
        selectedIndex: _tabIndex,
        onDestinationSelected: (idx) async {
          if (idx == 2) {
            if (_openingMyRoom) return;
            _openingMyRoom = true;
            try {
              final navigator = Navigator.of(context);
              final myRoom = await app.getOrCreateMyRoom();
              if (!mounted) return;
              await navigator.push(
                MaterialPageRoute(builder: (_) => RoomScreen(roomSummary: myRoom)),
              );
            } catch (e) {
              app.recordDiagnostic('My Room open failed: $e');
              _showSnack('Could not open My Room: $e');
            } finally {
              _openingMyRoom = false;
            }
            return;
          }
          setState(() {
            _tabIndex = idx;
            _visitedTabs.add(idx);
          });
          if (idx == 1) {
            app.refreshRooms();
            app.refreshLiveUsers();
          } else if (idx == 3) {
            app.refreshSocial();
            app.refreshInbox();
          } else if (idx == 4) {
            app.refreshSocial();
            app.refreshInbox();
            app.refreshDeviceSummary();
          }
        },
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          const NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore),
            label: 'Discover',
          ),
          const NavigationDestination(
            icon: Icon(Icons.meeting_room_outlined),
            selectedIcon: Icon(Icons.meeting_room),
            label: 'My Room',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: app.inboxThreads.isNotEmpty,
              label: Text('${app.inboxThreads.length}', style: const TextStyle(fontSize: 9)),
              child: const Icon(Icons.mark_chat_unread_outlined),
            ),
            selectedIcon: const Icon(Icons.mark_chat_unread_rounded),
            label: 'Messages',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: app.availableUpdate?['updateAvailable'] == true,
              smallSize: 8,
              child: const Icon(Icons.person_outline_rounded),
            ),
            selectedIcon: const Icon(Icons.person_rounded),
            label: 'Me',
          ),
        ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _glassPanel({
    required Widget child,
    EdgeInsetsGeometry margin = EdgeInsets.zero,
    EdgeInsetsGeometry padding = EdgeInsets.zero,
    double radius = 18,
    Color? borderColor,
  }) {
    return Container(
      margin: margin,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: 0.14),
                  Colors.white.withValues(alpha: 0.04),
                ],
              ),
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(
                color: borderColor ?? Colors.white.withValues(alpha: 0.22),
                width: 1.0,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }

  Widget _buildNewYearCountdownBanner(AppState app, MastiTheme theme) {
    final totalSec = _nyRemaining.inSeconds.clamp(0, 999999999);
    final days = totalSec ~/ 86400;
    final hrs = (totalSec % 86400) ~/ 3600;
    final mins = (totalSec % 3600) ~/ 60;
    final secs = totalSec % 60;
    final isLaunched = totalSec == 0;

    Widget unitBox(int value, String label) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.32),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFFFD54F).withValues(alpha: 0.55)),
          ),
          child: Column(
            children: [
              Text(value.toString().padLeft(2, '0'),
                  style: const TextStyle(color: Color(0xFFFFD54F), fontWeight: FontWeight.bold, fontSize: 16)),
              Text(label, style: const TextStyle(color: Colors.white70, fontSize: 9.5)),
            ],
          ),
        );

    return _glassPanel(
      radius: 20,
      padding: const EdgeInsets.all(14),
      borderColor: const Color(0xFFFFD54F).withValues(alpha: 0.65),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('🎆', style: TextStyle(fontSize: 24)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isLaunched ? 'Happy New Year 2027 • Product Launched!' : 'New Year 2027 • Jan 1 Launch Countdown',
                      style: const TextStyle(color: Color(0xFFFFD54F), fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    const Text(
                      'Celebration Gifts, 2027 Gala Theme & Jan 1 Live Launch Ready',
                      style: TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                  ],
                ),
              ),
              FilledButton.tonal(
                onPressed: () async {
                  final gala = app.themes.where((t) => t.id == 'new_year_2027').toList();
                  if (gala.isNotEmpty) {
                    _showSnack(await app.selectOrUnlockTheme(gala.first));
                  } else {
                    final room = await app.getOrCreateMyRoom();
                    if (!mounted) return;
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => RoomScreen(roomSummary: room)));
                  }
                },
                child: const Text('2027 Theme', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  unitBox(days, 'DAYS'),
                  const SizedBox(width: 6),
                  unitBox(hrs, 'HRS'),
                  const SizedBox(width: 6),
                  unitBox(mins, 'MIN'),
                  const SizedBox(width: 6),
                  unitBox(secs, 'SEC'),
                ],
              ),
              FilledButton.icon(
                icon: const Icon(Icons.celebration_rounded, size: 16),
                label: const Text('Party Room', style: TextStyle(fontSize: 11.5)),
                onPressed: () async {
                  final room = await app.getOrCreateMyRoom();
                  if (!mounted) return;
                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => RoomScreen(roomSummary: room)));
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHomeTab(AppState app, MastiTheme theme) {
    final upd = app.availableUpdate;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        if (upd != null && upd['updateAvailable'] == true)
          Card(
            color: theme.secondary.withValues(alpha: 0.35),
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
              leading: const Icon(Icons.system_update, color: Colors.amber),
              title: Text(
                'Update Ready: v${upd['latestVersionName']} • ${upd['apkSizeLabel'] ?? ''}',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                upd['releaseNotes']?.toString() ?? '',
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
              trailing: FilledButton(
                onPressed: () => _showUpdateDialog(app, upd),
                child: const Text('Details'),
              ),
            ),
          ),
        _buildNewYearCountdownBanner(app, theme),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [theme.primary, theme.secondary]),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('MastiPlay Live Events', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                    SizedBox(height: 4),
                    Text('Launch & join live watch parties, voice rooms & tournaments', style: TextStyle(color: Colors.white70, fontSize: 12)),
                  ],
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: () => _openLaunchEventDialog(app),
                icon: const Icon(Icons.campaign),
                label: const Text('Launch'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Card(
          color: theme.surface,
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: theme.accent.withValues(alpha: 0.28)),
          ),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: theme.primary.withValues(alpha: 0.2),
              child: Icon(Icons.auto_awesome, color: theme.accent, size: 20),
            ),
            title: const Text('Masti AI Daily Hub & Tasks', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
            subtitle: Text(
              'Mode: ${app.aiResponseMode.toUpperCase()} • ${app.aiPendingTasksCount} pending task(s) • Shield ${app.aiPrivacyMask ? "ON" : "OFF"}',
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
            trailing: Wrap(
              spacing: 4,
              children: [
                IconButton(
                  tooltip: 'Tasks & Schedule',
                  icon: const Icon(Icons.task_alt, color: Colors.amber, size: 20),
                  onPressed: () => showMastiAiSheet(context, initialTab: 1),
                ),
                FilledButton.tonal(
                  onPressed: () => showMastiAiSheet(context, initialTab: 0),
                  child: const Text('Ask AI'),
                ),
              ],
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Launched Events', style: TextStyle(color: theme.accent, fontWeight: FontWeight.bold, fontSize: 16)),
            TextButton.icon(
              onPressed: () => setState(() => _tabIndex = 1),
              icon: const Icon(Icons.explore, size: 18),
              label: const Text('Discover Rooms'),
            ),
          ],
        ),
        ...app.events.map((evt) => Card(
              color: theme.surface,
              margin: const EdgeInsets.only(bottom: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: theme.primary.withValues(alpha: 0.25),
                  child: Icon(Icons.celebration, color: theme.accent),
                ),
                title: Text(evt['title'] ?? 'Event', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                subtitle: Text(
                  '${evt['time'] ?? ''}\n${evt['reward'] ?? ''}',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
                isThreeLine: true,
                trailing: FilledButton(
                  onPressed: () {
                    if (app.rooms.isNotEmpty) {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => RoomScreen(roomSummary: app.rooms.first)),
                      );
                    }
                  },
                  child: const Text('Enter'),
                ),
              ),
            )),
      ],
    );
  }

  Widget _buildDiscoverTab(AppState app, MastiTheme theme) {
    final categories = ['All', ...{for (final r in app.rooms) r.category}];
    final filtered = app.rooms.where((r) {
      final matchesCat = _discoverCategory == 'All' || r.category == _discoverCategory;
      final q = _discoverSearch.trim().toLowerCase();
      final matchesQuery = q.isEmpty ||
          r.title.toLowerCase().contains(q) ||
          r.ownerName.toLowerCase().contains(q) ||
          r.ownerMastiId.toLowerCase().contains(q) ||
          r.id.toLowerCase().contains(q) ||
          r.category.toLowerCase().contains(q);
      return matchesCat && matchesQuery;
    }).toList()
      ..sort((a, b) => (b.viewerCount + b.occupiedSeats).compareTo(a.viewerCount + a.occupiedSeats));

    final portalUsers = app.liveUsers.where((u) {
      if (_portalPeopleFilter == 'online') return u['isOnline'] == true;
      if (_portalPeopleFilter == 'real') return u['isDemo'] != true;
      return true;
    }).toList();

    return Column(
      children: [
        Container(
          margin: const EdgeInsets.fromLTRB(14, 10, 14, 4),
          child: _glassPanel(
            radius: 16,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            borderColor: theme.accent.withValues(alpha: 0.48),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [theme.accent.withValues(alpha: 0.35), theme.primary.withValues(alpha: 0.35)]),
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
                  ),
                  child: const Icon(Icons.hub_rounded, color: Colors.greenAccent, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Real Users Portal • ${app.onlineUsersCount} Online • ${app.realUsersCount} Joined',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12.5),
                      ),
                      Text(
                        'My ID: ${app.user?.mastiId ?? ''} • Tap Copy to share or Join any user',
                        style: TextStyle(color: theme.accent, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.copy_rounded, size: 15),
                  label: const Text('Copy ID', style: TextStyle(fontSize: 11)),
                  onPressed: () {
                    final id = app.user?.mastiId ?? '';
                    if (id.isNotEmpty) {
                      Clipboard.setData(ClipboardData(text: id));
                      _showSnack('Copied your ID: $id — share it with friends!');
                    }
                  },
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  style: const TextStyle(color: Colors.white),
                  onChanged: (v) async {
                    setState(() {
                      _discoverSearch = v;
                      _searchingUsers = v.trim().isNotEmpty;
                    });
                    if (v.trim().isEmpty) {
                      if (mounted) setState(() => _searchedUsers = []);
                      return;
                    }
                    final hits = await app.searchUsersById(v);
                    if (mounted && _discoverSearch == v) {
                      setState(() {
                        _searchedUsers = hits;
                        _searchingUsers = false;
                      });
                    }
                  },
                  decoration: InputDecoration(
                    hintText: 'Search User ID (MP-...), name, or room...',
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                    filled: true,
                    fillColor: theme.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: 'AI Smart Room & User Finder',
                onPressed: () => showMastiAiSheet(
                  context,
                  initialTab: 0,
                  initialQuery: _discoverSearch.trim().isNotEmpty ? _discoverSearch.trim() : 'Live rooms',
                  onJoinRoom: (roomId) async {
                    final match = app.rooms.where((r) => r.id == roomId).toList();
                    if (match.isNotEmpty && mounted) {
                      await Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => RoomScreen(roomSummary: match.first)),
                      );
                    }
                  },
                ),
                icon: Icon(Icons.auto_awesome, color: theme.accent),
              ),
              const SizedBox(width: 4),
              IconButton.filledTonal(
                tooltip: 'Refresh live rooms',
                onPressed: () async {
                  await Future.wait([app.refreshRooms(), app.refreshLiveUsers()]);
                  _showSnack('Refreshed (${app.liveUsers.where((u) => u['isOnline'] == true).length} LIVE users, ${app.rooms.length} rooms)');
                },
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            scrollDirection: Axis.horizontal,
            itemCount: categories.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, idx) {
              final cat = categories[idx];
              return ChoiceChip(
                label: Text(cat),
                selected: _discoverCategory == cat,
                onSelected: (_) => setState(() => _discoverCategory = cat),
              );
            },
          ),
        ),
        if (app.liveUsers.isNotEmpty && _discoverSearch.trim().isEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
            child: Row(
              children: [
                ChoiceChip(
                  label: Text('All People (${app.liveUsers.length})', style: const TextStyle(fontSize: 11)),
                  selected: _portalPeopleFilter == 'all',
                  onSelected: (_) => setState(() => _portalPeopleFilter = 'all'),
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: Text('Online Live (${app.onlineUsersCount})', style: const TextStyle(fontSize: 11)),
                  selected: _portalPeopleFilter == 'online',
                  onSelected: (_) => setState(() => _portalPeopleFilter = 'online'),
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: Text('Real Users (${app.realUsersCount})', style: const TextStyle(fontSize: 11)),
                  selected: _portalPeopleFilter == 'real',
                  onSelected: (_) => setState(() => _portalPeopleFilter = 'real'),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 136,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 6),
              scrollDirection: Axis.horizontal,
              itemCount: portalUsers.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, idx) {
                final u = portalUsers[idx];
                final isOnline = u['isOnline'] == true;
                final isDemo = u['isDemo'] == true;
                final isMe = u['id']?.toString() == app.user?.id;
                final roomMap = u['room'] as Map?;
                final roomTitle = roomMap?['title']?.toString() ?? "${u['displayName']}'s Live Room";
                final name = u['displayName']?.toString() ?? 'User';
                final mastiId = u['mastiId']?.toString() ?? '';
                final avatar = u['avatarUrl']?.toString() ?? '';
                return _glassPanel(
                  radius: 16,
                  padding: const EdgeInsets.all(10),
                  borderColor: isOnline
                      ? Colors.greenAccent.withValues(alpha: 0.78)
                      : (isDemo ? Colors.white.withValues(alpha: 0.14) : theme.accent.withValues(alpha: 0.42)),
                  child: SizedBox(
                    width: 196,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 14,
                              backgroundColor: theme.primary,
                              backgroundImage: safeAvatarProvider(avatar),
                              child: safeAvatarProvider(avatar) == null
                                  ? Text(name.characters.first.toUpperCase(), style: const TextStyle(fontSize: 12))
                                  : null,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                isMe ? '$name (You)' : name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12.5),
                              ),
                            ),
                            if (!isDemo)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                decoration: BoxDecoration(color: Colors.teal, borderRadius: BorderRadius.circular(5)),
                                child: const Text('REAL', style: TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.bold)),
                              ),
                          ],
                        ),
                        Row(
                          children: [
                            Text(mastiId, style: TextStyle(color: theme.accent, fontSize: 10.5, fontWeight: FontWeight.w600)),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(
                                color: isOnline ? Colors.green : Colors.white12,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                isOnline ? 'LIVE' : 'OFFLINE',
                                style: const TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                        Text('🏠 $roomTitle', maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white70, fontSize: 10.5)),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton(
                                style: FilledButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                                  minimumSize: const Size(0, 28),
                                ),
                                onPressed: () async {
                                  try {
                                    final room = await app.resolveRoomForUser(u);
                                    if (!mounted) return;
                                    Navigator.of(context).push(
                                      MaterialPageRoute(builder: (_) => RoomScreen(roomSummary: room)),
                                    );
                                  } catch (e) {
                                    _showSnack('Could not open room: $e');
                                  }
                                },
                                child: const Text('Room', style: TextStyle(fontSize: 11)),
                              ),
                            ),
                            if (!isMe) ...[
                              const SizedBox(width: 2),
                              IconButton(
                                constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                                padding: EdgeInsets.zero,
                                tooltip: app.isFriendUser(u['id']?.toString() ?? '')
                                    ? 'Mutual Friend'
                                    : (app.isFollowingUser(u['id']?.toString() ?? '') ? 'Unfollow' : 'Follow / Add Friend'),
                                icon: Icon(
                                  app.isFriendUser(u['id']?.toString() ?? '')
                                      ? Icons.how_to_reg_rounded
                                      : (app.isFollowingUser(u['id']?.toString() ?? '')
                                          ? Icons.person_remove_outlined
                                          : Icons.person_add_alt_1_rounded),
                                  color: app.isFriendUser(u['id']?.toString() ?? '') ? Colors.greenAccent : Colors.white,
                                  size: 16,
                                ),
                                onPressed: () async {
                                  final msg = await app.toggleFollowUser(u['id']?.toString() ?? '');
                                  if (msg != null) _showSnack(msg);
                                },
                              ),
                              IconButton(
                                constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                                padding: EdgeInsets.zero,
                                tooltip: 'Chat / Inbox DM',
                                icon: const Icon(Icons.chat_bubble_outline_rounded, color: Colors.amber, size: 16),
                                onPressed: () => showDirectChatSheet(context, app, u),
                              ),
                              IconButton(
                                constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                                padding: EdgeInsets.zero,
                                tooltip: 'Invite to My Room',
                                icon: const Icon(Icons.send_to_mobile_rounded, color: Colors.lightBlueAccent, size: 16),
                                onPressed: () async {
                                  final myRoom = await app.getOrCreateMyRoom();
                                  final invRes = await app.inviteUserToRoom(
                                    targetUserId: u['id']?.toString() ?? '',
                                    roomId: myRoom.id,
                                    roomTitle: myRoom.title,
                                  );
                                  _showSnack(invRes['deliveredOnline'] == true
                                      ? 'Live invite sent to $name!'
                                      : 'Room invite queued for $name.');
                                },
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${filtered.length} Running Rooms Live Now',
                style: TextStyle(color: theme.accent, fontWeight: FontWeight.bold, fontSize: 13),
              ),
              Text(
                app.backendOnline ? 'Live Sync Feed' : 'Demo Feed',
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ],
          ),
        ),
        if (_discoverSearch.trim().isNotEmpty && (_searchingUsers || _searchedUsers.isNotEmpty))
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_searchingUsers)
                  const LinearProgressIndicator(minHeight: 2),
                ..._searchedUsers.map((u) => Card(
                      color: theme.surface,
                      margin: const EdgeInsets.only(bottom: 6),
                      child: ListTile(
                        dense: true,
                        leading: CircleAvatar(
                          backgroundColor: theme.primary,
                          backgroundImage: safeAvatarProvider(u['avatarUrl']?.toString()),
                          child: safeAvatarProvider(u['avatarUrl']?.toString()) != null
                              ? null
                              : const Icon(Icons.person, color: Colors.white),
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text('${u['displayName']} (${u['mastiId']})',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                            ),
                            if (u['isOnline'] == true)
                              Container(
                                margin: const EdgeInsets.only(left: 4),
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(6)),
                                child: const Text('LIVE', style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
                              ),
                          ],
                        ),
                        subtitle: Text(
                          u['room'] is Map ? 'Hosting: ${(u['room'] as Map)['title']}' : 'Tap Visit Room or Follow / DM',
                          style: const TextStyle(color: Colors.white70, fontSize: 11),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Inbox DM',
                              icon: const Icon(Icons.mail_outline_rounded, color: Colors.amber, size: 20),
                              onPressed: () => showDirectChatSheet(context, app, u),
                            ),
                            IconButton(
                              tooltip: app.isFollowingUser(u['id']?.toString() ?? '') ? 'Unfollow' : 'Follow',
                              icon: Icon(
                                app.isFriendUser(u['id']?.toString() ?? '')
                                    ? Icons.how_to_reg_rounded
                                    : (app.isFollowingUser(u['id']?.toString() ?? '') ? Icons.person_remove_outlined : Icons.person_add_alt_1_rounded),
                                color: app.isFriendUser(u['id']?.toString() ?? '') ? Colors.greenAccent : Colors.lightBlueAccent,
                                size: 20,
                              ),
                              onPressed: () async {
                                final msg = await app.toggleFollowUser(u['id']?.toString() ?? '');
                                if (msg != null) _showSnack(msg);
                              },
                            ),
                            FilledButton(
                              onPressed: () async {
                                try {
                                  final room = await app.resolveRoomForUser(u);
                                  if (!mounted) return;
                                  Navigator.of(context).push(
                                    MaterialPageRoute(builder: (_) => RoomScreen(roomSummary: room)),
                                  );
                                } catch (e) {
                                  _showSnack('Could not open room: $e');
                                }
                              },
                              child: const Text('Room'),
                            ),
                          ],
                        ),
                      ),
                    )),
              ],
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: app.refreshRooms,
            child: filtered.isEmpty
                ? ListView(
                    children: const [
                      SizedBox(height: 80),
                      Center(child: Text('No live rooms match your filter.', style: TextStyle(color: Colors.white70))),
                    ],
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
                    itemCount: filtered.length,
                    itemBuilder: (_, i) => _buildRoomCard(filtered[i], theme, showLiveBadge: true),
                  ),
          ),
        ),
      ],
    );
  }

  ImageProvider? _coverProvider(String url) {
    return safeAvatarProvider(url);
  }

  void _openExternalRoomProfileSheet(AppState app, RoomSummary room) {
    final theme = app.activeTheme;
    final cov = _coverProvider(room.coverUrl);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: theme.surface.withValues(alpha: 0.94),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [theme.primary, theme.secondary]),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: theme.accent.withValues(alpha: 0.65), width: 1.5),
                    image: cov != null ? DecorationImage(image: cov, fit: BoxFit.cover) : null,
                  ),
                  child: cov == null ? const Icon(Icons.live_tv_rounded, color: Colors.white, size: 32) : null,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(room.title, style: const TextStyle(color: Colors.white, fontSize: 16.5, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 3),
                      Text('Host: ${room.ownerName} (${room.ownerMastiId})', style: TextStyle(color: theme.accent, fontSize: 12.5)),
                      Text('Room ID: ${room.id} • ${room.category}', style: const TextStyle(color: Colors.white60, fontSize: 11)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                Chip(label: Text('Seats: ${room.occupiedSeats}/${room.maxSeats}')),
                Chip(label: Text('${room.viewerCount} Watching')),
                Chip(label: Text('${room.minQuality}-${room.maxQuality}')),
                if (room.isLocked) const Chip(label: Text('🔒 PIN Locked')),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    icon: const Icon(Icons.meeting_room_rounded, size: 18),
                    label: const Text('Join Room'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      if (room.isLocked && room.ownerId != app.user?.id) {
                        _promptLockedRoomPin(room);
                        return;
                      }
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => RoomScreen(roomSummary: room)),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 17, color: Colors.amber),
                  label: const Text('DM Host'),
                  onPressed: () {
                    Navigator.pop(ctx);
                    showDirectChatSheet(context, app, {
                      'id': room.ownerId,
                      'mastiId': room.ownerMastiId,
                      'displayName': room.ownerName,
                      'avatarUrl': room.coverUrl,
                    });
                  },
                ),
                const SizedBox(width: 6),
                IconButton.filledTonal(
                  tooltip: 'Copy Room ID',
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: room.id));
                    _showSnack('Copied Room ID: ${room.id}');
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoomCard(RoomSummary room, MastiTheme theme, {bool showLiveBadge = false}) {
    final cov = _coverProvider(room.coverUrl);
    return _glassPanel(
      margin: const EdgeInsets.only(bottom: 10),
      radius: 18,
      borderColor: showLiveBadge ? theme.accent.withValues(alpha: 0.34) : Colors.white.withValues(alpha: 0.2),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        onTap: () => _openExternalRoomProfileSheet(context.read<AppState>(), room),
        leading: GestureDetector(
          onTap: () => _openExternalRoomProfileSheet(context.read<AppState>(), room),
          child: Stack(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [theme.primary.withValues(alpha: 0.65), theme.secondary.withValues(alpha: 0.65)],
                  ),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.26)),
                  image: cov != null ? DecorationImage(image: cov, fit: BoxFit.cover) : null,
                ),
                child: cov == null ? const Icon(Icons.live_tv_rounded, color: Colors.white, size: 28) : null,
              ),
              if (showLiveBadge)
                Positioned(
                  top: 2,
                  left: 2,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(color: Colors.redAccent.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(6)),
                    child: const Text('LIVE', style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
                  ),
                ),
            ],
          ),
        ),
        title: Text(room.title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              Text('Host: ${room.ownerName} (${room.ownerMastiId})', style: const TextStyle(color: Colors.white70, fontSize: 12)),
              Text('Seats: ${room.occupiedSeats}/${room.maxSeats}', style: TextStyle(color: theme.accent, fontSize: 12)),
              Text('${room.viewerCount} watching', style: const TextStyle(color: Colors.greenAccent, fontSize: 12)),
              Text('${room.minQuality}-${room.maxQuality}', style: const TextStyle(color: Colors.white60, fontSize: 12)),
              if (room.isLocked)
                const Text('🔒 Private', style: TextStyle(color: Colors.amber, fontSize: 11, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
              ),
              child: IconButton(
                tooltip: 'Room Profile & Details',
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                padding: EdgeInsets.zero,
                icon: Icon(Icons.account_circle_outlined, color: theme.accent, size: 19),
                onPressed: () => _openExternalRoomProfileSheet(context.read<AppState>(), room),
              ),
            ),
            const SizedBox(width: 6),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: theme.primary.withValues(alpha: 0.72),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              onPressed: () {
                if (room.isLocked && room.ownerId != context.read<AppState>().user?.id) {
                  _promptLockedRoomPin(room);
                  return;
                }
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => RoomScreen(roomSummary: room)),
                );
              },
              child: const Text('Join'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGamingTab(AppState app, MastiTheme theme) {
    final greedyItems = const [
      {'id': 'tomato', 'label': '🍅 5x'},
      {'id': 'corn', 'label': '🌽 5x'},
      {'id': 'burger', 'label': '🍔 10x'},
      {'id': 'pizza', 'label': '🍕 15x'},
      {'id': 'chicken', 'label': '🍗 25x'},
      {'id': 'steak', 'label': '🥩 45x'},
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [theme.secondary, theme.primary]),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('MastiPlay Live Gaming', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                    SizedBox(height: 4),
                    Text('Greedy Wheel • Teen Patti • Dragon vs Tiger • Lucky 777 • Cricket', style: TextStyle(color: Colors.white70, fontSize: 11.5)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(14)),
                child: Text('🪙 ${app.formatCoins(app.user?.coins ?? 0)}', style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold, fontSize: 12)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Stake & Result Bar
        Card(
          color: theme.surface,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_gameResultText, style: TextStyle(color: theme.accent, fontWeight: FontWeight.w700, fontSize: 13)),
                if (_gameStreaks.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _gameStreaks.take(8).map((s) => Container(
                        margin: const EdgeInsets.only(right: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(s, style: const TextStyle(color: Colors.white70, fontSize: 10.5)),
                      )).toList(),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Text('Stake: ', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600)),
                    for (final amt in [20, 100, 500])
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text('$amt', style: const TextStyle(fontSize: 11)),
                          selected: _greedyBet == amt,
                          onSelected: (_) => setState(() => _greedyBet = amt),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text('1. Greedy Wheel (5x–45x Weighted Algorithm)', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: greedyItems.map((item) {
                    return ChoiceChip(
                      label: Text(item['label']!, style: const TextStyle(fontSize: 11.5)),
                      selected: _selectedGreedyItem == item['id'],
                      onSelected: (_) => setState(() => _selectedGreedyItem = item['id']!),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        icon: const Icon(Icons.fastfood, size: 17),
                        label: Text('Spin Greedy ($_greedyBet)'),
                        onPressed: () => _playGreedy(app),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.tonalIcon(
                        icon: const Icon(Icons.sports_cricket, size: 17),
                        label: Text('Cricket ($_greedyBet)'),
                        onPressed: () => _playCricket(app),
                      ),
                    ),
                  ],
                ),
                const Divider(height: 22),
                const Text('2. Teen Patti (52-Card Shuffle) & Lucky 777 (Up to 50x)', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: Colors.deepPurple),
                        icon: const Icon(Icons.style_rounded, size: 17),
                        label: Text('Teen Patti ($_greedyBet)'),
                        onPressed: () => _playTeenPatti(app),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: Colors.amber.shade800),
                        icon: const Icon(Icons.casino_rounded, size: 17),
                        label: Text('Lucky 777 ($_greedyBet)'),
                        onPressed: () => _playLucky777(app),
                      ),
                    ),
                  ],
                ),
                const Divider(height: 22),
                const Text('4. Board Arena: Real Carrom (Physics) & Royal Ludo', style: TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold, fontSize: 13)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: Colors.amberAccent, foregroundColor: Colors.black),
                        icon: const Icon(Icons.adjust_rounded, size: 17),
                        label: const Text('Play Real Carrom'),
                        onPressed: () => openRealBoardGamesSheet(context, app, initialGame: 'carrom'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: Colors.cyanAccent, foregroundColor: Colors.black),
                        icon: const Icon(Icons.casino_rounded, size: 17),
                        label: const Text('Play Royal Ludo'),
                        onPressed: () => openRealBoardGamesSheet(context, app, initialGame: 'ludo'),
                      ),
                    ),
                  ],
                ),
                const Divider(height: 22),
                const Text('3. Dragon vs Tiger vs Tie (1.95x / 8x)', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (final entry in [
                      {'id': 'dragon', 'label': '🐉 Dragon'},
                      {'id': 'tie', 'label': '⚡ Tie 8x'},
                      {'id': 'tiger', 'label': '🐅 Tiger'},
                    ])
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: ChoiceChip(
                            label: Text(entry['label']!, style: const TextStyle(fontSize: 11)),
                            selected: _dragonSide == entry['id'],
                            onSelected: (_) => setState(() => _dragonSide = entry['id']!),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    icon: const Icon(Icons.bolt_rounded, color: Colors.amberAccent),
                    label: Text('Play ${_dragonSide.toUpperCase()} ($_greedyBet)'),
                    onPressed: () => _playDragonTiger(app),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Allowed In-App Tools & Games', style: TextStyle(color: theme.accent, fontWeight: FontWeight.bold, fontSize: 15)),
            Wrap(
              spacing: 4,
              children: [
                TextButton.icon(
                  onPressed: () => _openAllowedAppsSelector(app),
                  icon: const Icon(Icons.checklist_rounded, size: 17),
                  label: const Text('Select Apps'),
                ),
                TextButton.icon(
                  onPressed: () => app.refreshDeviceApks(force: true),
                  icon: const Icon(Icons.refresh, size: 17),
                  label: const Text('Refresh'),
                ),
              ],
            ),
          ],
        ),
        if (app.visibleAllowedApps.isEmpty)
          Card(
            color: theme.surface,
            child: ListTile(
              leading: const Icon(Icons.security_rounded, color: Colors.amber),
              title: const Text('Only Permitted Apps Show Here', style: TextStyle(color: Colors.white)),
              subtitle: const Text('Tap "Select Apps" to allow only the specific apps you want visible inside MastiPlay.',
                  style: TextStyle(color: Colors.white60, fontSize: 12)),
              trailing: FilledButton(
                onPressed: () => _openAllowedAppsSelector(app),
                child: const Text('Allow'),
              ),
            ),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextField(
              style: const TextStyle(color: Colors.white, fontSize: 13),
              onChanged: (v) => setState(() => _appSearchQuery = v),
              decoration: InputDecoration(
                hintText: 'Search permitted apps...',
                prefixIcon: const Icon(Icons.search, size: 18),
                isDense: true,
                filled: true,
                fillColor: theme.surface,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
            ),
          ),
          ...app.visibleAllowedApps
              .where((item) =>
                  _appSearchQuery.trim().isEmpty ||
                  (item['name']?.toString().toLowerCase().contains(_appSearchQuery.trim().toLowerCase()) ?? false))
              .map((item) => Card(
                    color: theme.surface,
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: _buildAppIcon(item),
                      title: Text(item['name']?.toString() ?? 'App', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                      subtitle: Text('${item['packageName']} • v${item['versionName']}', style: const TextStyle(color: Colors.white60, fontSize: 11)),
                      trailing: FilledButton(
                        onPressed: () => app.native.launchApk(item['packageName'].toString(), adjacentMode: true),
                        child: const Text('Open'),
                      ),
                    ),
                  )),
        ],
      ],
    );
  }

  void _openMoviesAndTvQuickLauncher(AppState app, MastiTheme theme) {
    showModalBottomSheet(
      context: context,
      backgroundColor: theme.surface.withValues(alpha: 0.94),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.movie_filter_rounded, color: Colors.amberAccent),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Movies & Live TV Theater',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
                IconButton(icon: const Icon(Icons.close, color: Colors.white54), onPressed: () => Navigator.pop(ctx)),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Launch cinema streaming directly inside your room — watch together with HD voice.',
              style: TextStyle(color: Colors.white70, fontSize: 12),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.amberAccent,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    icon: const Icon(Icons.search_rounded),
                    label: const Text('Online Movies', style: TextStyle(fontWeight: FontWeight.bold)),
                    onPressed: () async {
                      Navigator.pop(ctx);
                      final myRoom = await app.getOrCreateMyRoom();
                      if (!mounted) return;
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => RoomScreen(roomSummary: myRoom, initialSheet: 'movies')),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.tealAccent,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    icon: const Icon(Icons.live_tv_rounded),
                    label: const Text('57+ Live TV', style: TextStyle(fontWeight: FontWeight.bold)),
                    onPressed: () async {
                      Navigator.pop(ctx);
                      final myRoom = await app.getOrCreateMyRoom();
                      if (!mounted) return;
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => RoomScreen(roomSummary: myRoom, initialSheet: 'livetv')),
                      );
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessagesTab(AppState app, MastiTheme theme) {
    final threads = app.inboxThreads;
    final friends = app.friendUsers;
    final followers = app.followerUsers;
    final following = app.followingUsers;
    return RefreshIndicator(
      onRefresh: () async {
        await app.refreshInbox();
        await app.refreshSocial();
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [theme.primary.withValues(alpha: 0.25), theme.surface.withValues(alpha: 0.8)],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                const Icon(Icons.mark_chat_unread_rounded, color: Colors.amberAccent, size: 30),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Message Box & Friends Inbox', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                      Text('Mutual Friends: Unlimited DM, Photos & Voice Notes • Others: 3 msg limit', style: TextStyle(color: Colors.white70, fontSize: 11)),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Open Friends & Followers List',
                  icon: const Icon(Icons.people_alt_rounded, color: Colors.cyanAccent),
                  onPressed: () => showSocialListsSheet(context, app, initialTab: 2),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _socialStatChip('Following ${following.length}', Colors.cyanAccent, () => showSocialListsSheet(context, app, initialTab: 0)),
              const SizedBox(width: 6),
              _socialStatChip('Followers ${followers.length}', Colors.amberAccent, () => showSocialListsSheet(context, app, initialTab: 1)),
              const SizedBox(width: 6),
              _socialStatChip('Friends ${friends.length}', Colors.greenAccent, () => showSocialListsSheet(context, app, initialTab: 2)),
            ],
          ),
          const SizedBox(height: 14),
          const Text('Recent Conversations', style: TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold, fontSize: 13)),
          const SizedBox(height: 8),
          if (threads.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: theme.surface.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                children: [
                  const Icon(Icons.chat_bubble_outline_rounded, color: Colors.white38, size: 40),
                  const SizedBox(height: 8),
                  const Text('No messages yet. Search a User ID in Discover or tap a friend!', textAlign: TextAlign.center, style: TextStyle(color: Colors.white60, fontSize: 12)),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: () => showSocialListsSheet(context, app, initialTab: 2),
                    icon: const Icon(Icons.person_search_rounded, size: 18),
                    label: const Text('Find Friends to Chat'),
                  ),
                ],
              ),
            )
          else
            ...threads.map((t) {
              final partner = Map<String, dynamic>.from((t['partner'] as Map?) ?? {});
              final last = (t['lastMessage'] as Map?) ?? {};
              final isFriend = t['isFriend'] == true;
              final rem = t['remaining'];
              final type = last['type']?.toString() ?? 'text';
              final preview = type == 'image'
                  ? '📷 Photo'
                  : (type == 'screenshot'
                      ? '📸 Screenshot'
                      : (type == 'audio' ? '🎤 Voice Audio' : (last['text']?.toString() ?? '')));
              final avatar = partner['avatarUrl']?.toString() ?? '';
              final name = partner['displayName']?.toString() ?? 'User';
              final prov = safeAvatarProvider(avatar);
              return Card(
                color: theme.surface.withValues(alpha: 0.72),
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: theme.primary,
                    backgroundImage: prov,
                    child: prov == null ? Text(name.characters.first.toUpperCase()) : null,
                  ),
                  title: Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                  subtitle: Text(preview, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  trailing: Chip(
                    label: Text(isFriend ? 'Unlimited' : '${rem ?? 3}/3 left', style: const TextStyle(fontSize: 10)),
                    backgroundColor: isFriend ? Colors.green.withValues(alpha: 0.25) : Colors.amber.withValues(alpha: 0.25),
                  ),
                  onTap: () => showDirectChatSheet(context, app, partner),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _socialStatChip(String label, Color color, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withValues(alpha: 0.4)),
          ),
          alignment: Alignment.center,
          child: Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold)),
        ),
      ),
    );
  }

  Widget _buildMyRoomTab(AppState app, MastiTheme theme, MastiUser user) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Container(
            margin: const EdgeInsets.fromLTRB(14, 12, 14, 6),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [theme.primary.withValues(alpha: 0.34), theme.surface.withValues(alpha: 0.85)],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.45)),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: theme.primary,
                  backgroundImage: safeAvatarProvider(user.avatarUrl, localPath: user.localAvatarPath),
                  child: safeAvatarProvider(user.avatarUrl, localPath: user.localAvatarPath) == null
                      ? Icon(Icons.meeting_room_rounded, color: theme.accent)
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text("${user.displayName}'s Room",
                          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                      Text('Host ID: ${user.mastiId}', style: TextStyle(color: theme.accent, fontSize: 11, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: Colors.amberAccent, foregroundColor: Colors.black),
                  icon: const Icon(Icons.live_tv, size: 18),
                  label: const Text('Go Live', style: TextStyle(fontWeight: FontWeight.bold)),
                  onPressed: () async {
                    if (_openingMyRoom) return;
                    _openingMyRoom = true;
                    try {
                      final myRoom = await app.getOrCreateMyRoom();
                      if (!mounted) return;
                      await Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => RoomScreen(roomSummary: myRoom)),
                      );
                    } finally {
                      _openingMyRoom = false;
                    }
                  },
                ),
              ],
            ),
          ),
          TabBar(
            labelColor: Colors.amberAccent,
            unselectedLabelColor: Colors.white60,
            indicatorColor: Colors.amberAccent,
            tabs: const [
              Tab(icon: Icon(Icons.sports_esports_rounded, size: 18), text: 'Room Gaming'),
              Tab(icon: Icon(Icons.mark_chat_unread_rounded, size: 18), text: 'Message Box'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildGamingTab(app, theme),
                _buildMessagesTab(app, theme),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMeTab(AppState app, MastiTheme theme, MastiUser user) {
    final activeFrame = app.activeFrame;
    final frameLevel = user.frameLevels[activeFrame.id] ?? 1;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: theme.surface,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: activeFrame.previewColor, width: 3.5),
                    boxShadow: [BoxShadow(color: activeFrame.previewColor.withValues(alpha: 0.6), blurRadius: 12)],
                  ),
                  child: CircleAvatar(
                    radius: 30,
                    backgroundColor: theme.primary,
                    backgroundImage: safeAvatarProvider(user.avatarUrl, localPath: user.localAvatarPath),
                    child: safeAvatarProvider(user.avatarUrl, localPath: user.localAvatarPath) != null
                        ? null
                        : Text(user.displayName.characters.first.toUpperCase(), style: const TextStyle(fontSize: 24, color: Colors.white)),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(user.displayName, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                          ),
                          IconButton(
                            tooltip: 'Edit Profile (Name, DP, DOB, Gender, Password)',
                            icon: Icon(Icons.edit_rounded, size: 18, color: theme.accent),
                            onPressed: () => _openEditProfileDialog(app, user),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          Text('ID: ${user.mastiId}', style: TextStyle(color: theme.accent, fontSize: 13, fontWeight: FontWeight.bold)),
                          const SizedBox(width: 6),
                          IconButton(
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            icon: const Icon(Icons.copy, size: 14, color: Colors.white70),
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: user.mastiId));
                              _showSnack('Copied your MastiPlay ID: ${user.mastiId}');
                            },
                          ),
                        ],
                      ),
                      if (user.dob.isNotEmpty || user.gender.isNotEmpty)
                        Text(
                          '${user.gender}${user.dob.isNotEmpty ? ' • DOB: ${user.dob}' : ''}',
                          style: const TextStyle(color: Colors.white60, fontSize: 11),
                        ),
                      Text('Auth: ${user.provider.toUpperCase()} • Frame: ${activeFrame.name} (${activeFrame.format.toUpperCase()} Lv.$frameLevel)',
                          style: const TextStyle(color: Colors.white70, fontSize: 12)),
                      Text('Wallet: ${app.formatCoins(user.coins)} coins • Play & Earn: ${user.earnedCoins}',
                          style: TextStyle(color: theme.accent, fontSize: 12, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          Chip(
                            label: Text('Recharge Lv.${user.rechargeLevel}', style: const TextStyle(fontSize: 10)),
                            visualDensity: VisualDensity.compact,
                            backgroundColor: Colors.amber.withValues(alpha: 0.2),
                          ),
                          Chip(
                            label: Text('Sending Lv.${user.sendingLevel}', style: const TextStyle(fontSize: 10)),
                            visualDensity: VisualDensity.compact,
                            backgroundColor: Colors.cyanAccent.withValues(alpha: 0.18),
                          ),
                          ActionChip(
                            label: Text(
                              user.cpPartnerName != null
                                  ? '♥ CP Lv.${user.cpLevel} (${user.cpPartnerName})'
                                  : '♥ Pair CP',
                              style: const TextStyle(fontSize: 10),
                            ),
                            visualDensity: VisualDensity.compact,
                            backgroundColor: Colors.pinkAccent.withValues(alpha: 0.22),
                            onPressed: () => _openCpPairDialog(app),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          color: theme.surface,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => showSocialListsSheet(context, app, initialTab: 0),
                    child: Column(
                      children: [
                        Text('${app.followingUsers.length}',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                        const SizedBox(height: 2),
                        const Text('Following', style: TextStyle(color: Colors.white70, fontSize: 11.5)),
                      ],
                    ),
                  ),
                ),
                Container(width: 1, height: 28, color: Colors.white24),
                Expanded(
                  child: InkWell(
                    onTap: () => showSocialListsSheet(context, app, initialTab: 1),
                    child: Column(
                      children: [
                        Text('${app.followerUsers.length}',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                        const SizedBox(height: 2),
                        const Text('Followers', style: TextStyle(color: Colors.white70, fontSize: 11.5)),
                      ],
                    ),
                  ),
                ),
                Container(width: 1, height: 28, color: Colors.white24),
                Expanded(
                  child: InkWell(
                    onTap: () => showSocialListsSheet(context, app, initialTab: 2),
                    child: Column(
                      children: [
                        Text('${app.friendUsers.length}',
                            style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold, fontSize: 16)),
                        const SizedBox(height: 2),
                        const Text('Friends', style: TextStyle(color: Colors.greenAccent, fontSize: 11.5)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          color: theme.surface,
          child: ListTile(
            leading: Badge(
              isLabelVisible: app.inboxThreads.isNotEmpty,
              label: Text('${app.inboxThreads.length}'),
              child: CircleAvatar(
                backgroundColor: theme.primary,
                child: const Icon(Icons.mail_outline_rounded, color: Colors.white),
              ),
            ),
            title: const Text('Messages Inbox', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            subtitle: const Text(
              'Friends: Unlimited Chat • Followers: 3 msgs limit • Screenshot, Photo & Audio',
              style: TextStyle(color: Colors.white70, fontSize: 11.5),
            ),
            trailing: FilledButton.tonal(
              onPressed: () => showInboxThreadsSheet(context, app),
              child: const Text('Open'),
            ),
          ),
        ),
        const SizedBox(height: 14),
        _buildCoinRoleEconomyCard(app, theme, user),
        const SizedBox(height: 16),
        Text('Global Payments (Play & Earn Top-up)', style: TextStyle(color: theme.accent, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              icon: const Icon(Icons.account_balance_wallet),
              label: const Text('PhonePe ₹100'),
              onPressed: () async {
                final msg = await app.buyCoinsGlobal(providerId: 'phonepe', amount: 100, currency: 'INR', countryCode: 'IN');
                _showSnack(msg);
              },
            ),
            FilledButton.tonalIcon(
              icon: const Icon(Icons.payment),
              label: const Text('Google Pay \$5'),
              onPressed: () async {
                final msg = await app.buyCoinsGlobal(providerId: 'google_pay', amount: 5, currency: 'USD', countryCode: 'US');
                _showSnack(msg);
              },
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.credit_card),
              label: const Text('Global Card €5'),
              onPressed: () async {
                final msg = await app.buyCoinsGlobal(providerId: 'global_card', amount: 5, currency: 'EUR', countryCode: 'DE');
                _showSnack(msg);
              },
            ),
          ],
        ),
        const SizedBox(height: 18),
        Text('Upgradable Animated DP Frames (GIF / WebP)', style: TextStyle(color: theme.accent, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        ...app.dpFrames.map((f) {
          final lv = user.frameLevels[f.id] ?? 0;
          return Card(
            color: theme.surface,
            child: ListTile(
              leading: Icon(Icons.auto_awesome, color: f.previewColor),
              title: Text('${f.name} (${f.format.toUpperCase()})', style: const TextStyle(color: Colors.white)),
              subtitle: Text(lv == 0 ? 'Unlock: ${f.priceCoins} coins' : 'Level $lv / ${f.maxLevel}',
                  style: const TextStyle(color: Colors.white70)),
              trailing: TextButton(
                onPressed: () async => _showSnack(await app.upgradeFrame(f)),
                child: Text(lv == 0 ? 'Unlock' : (lv < f.maxLevel ? 'Upgrade' : 'Equip')),
              ),
            ),
          );
        }),
        const SizedBox(height: 18),
        Text('Settings — In-App Updates, Themes, Branding & APKs', style: TextStyle(color: theme.accent, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        _glassPanel(
          radius: 18,
          borderColor: app.availableUpdate?['updateAvailable'] == true
              ? theme.primary.withValues(alpha: 0.65)
              : theme.accent.withValues(alpha: 0.34),
          child: ListTile(
            leading: Badge(
              isLabelVisible: app.availableUpdate?['updateAvailable'] == true,
              label: const Text('NEW'),
              child: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [theme.primary, theme.secondary]),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.system_update_rounded, color: Colors.white, size: 22),
              ),
            ),
            title: Text(
              app.availableUpdate?['updateAvailable'] == true
                  ? 'Update Ready: v${app.availableUpdate?['latestVersionName']} (${app.availableUpdate?['apkSizeLabel'] ?? ''})'
                  : 'MastiPlay v${app.deviceProfile['versionName'] ?? app.availableUpdate?['installedVersionName'] ?? '1.0.16'} (Up to Date)',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13.5),
            ),
            subtitle: Text(
              app.availableUpdate?['updateAvailable'] == true
                  ? (app.availableUpdate?['releaseNotes']?.toString() ?? 'Tap Update Now to install the latest release.')
                  : 'Auto-Configured: ${app.deviceProfile['brand'] ?? 'Android'} ${app.deviceProfile['model'] ?? ''} • Android ${app.deviceProfile['release'] ?? ''} • ${app.deviceProfile['abi'] ?? 'arm64-v8a'}',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white70, fontSize: 11.5),
            ),
            trailing: FilledButton(
              onPressed: () => _handleDirectUpdateCheck(app),
              child: Text(app.availableUpdate?['updateAvailable'] == true ? 'Update Now' : 'Check Update'),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _glassPanel(
          radius: 18,
          borderColor: Colors.greenAccent.withValues(alpha: 0.35),
          child: ListTile(
            leading: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFF00C853), Color(0xFF00B0FF)]),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.devices_rounded, color: Colors.white, size: 22),
            ),
            title: const Text('Device ID & Multi-Account Monitor', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13.5)),
            subtitle: Text(
              'This Device: ${app.deviceId} • ${app.totalTrackedDevices} device(s) on server',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white70, fontSize: 11.5),
            ),
            trailing: FilledButton.tonal(
              onPressed: () => _openDeviceMonitorSheet(app),
              child: const Text('Devices'),
            ),
          ),
        ),
        const SizedBox(height: 8),
        ...app.themes.map((t) {
          final unlocked = !t.isPaid || user.unlockedThemes.contains(t.id);
          return _glassPanel(
            margin: const EdgeInsets.only(bottom: 8),
            radius: 16,
            borderColor: user.activeThemeId == t.id ? theme.accent.withValues(alpha: 0.7) : Colors.white.withValues(alpha: 0.16),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: t.primary,
                backgroundImage: t.wallpaperUrl.isNotEmpty ? NetworkImage(t.wallpaperUrl) : null,
              ),
              title: Text(t.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              subtitle: Text(
                '${t.isPaid ? '${t.priceCoins} coins (Paid)' : 'Free Theme'}${t.wallpaperUrl.isNotEmpty ? ' • Scenic Photo' : ''}',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
              trailing: FilledButton(
                onPressed: () async => _showSnack(await app.selectOrUnlockTheme(t)),
                child: Text(user.activeThemeId == t.id ? 'Active' : (unlocked ? 'Apply' : 'Buy')),
              ),
            ),
          );
        }),
        const SizedBox(height: 8),
        Card(
          color: theme.surface,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                TextField(
                  controller: _brandNameCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: 'Custom App Name (current: ${app.appName})',
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: () => app.updateDynamicBranding(newName: _brandNameCtrl.text),
                        child: const Text('Update Name'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => app.updateDynamicBranding(alias: 'LauncherNeon'),
                        child: const Text('Neon Icon'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          color: theme.surface,
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: theme.accent.withValues(alpha: 0.28)),
          ),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: theme.primary.withValues(alpha: 0.2),
              child: Icon(Icons.auto_awesome, color: theme.accent, size: 20),
            ),
            title: const Text('Masti AI Daily Hub & Tasks', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
            subtitle: Text(
              'Mode: ${app.aiResponseMode.toUpperCase()} • ${app.aiPendingTasksCount} pending task(s) • Shield ${app.aiPrivacyMask ? "ON" : "OFF"}',
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
            trailing: Wrap(
              spacing: 4,
              children: [
                IconButton(
                  tooltip: 'Tasks & Schedule',
                  icon: const Icon(Icons.task_alt, color: Colors.amber, size: 20),
                  onPressed: () => showMastiAiSheet(context, initialTab: 1),
                ),
                FilledButton.tonal(
                  onPressed: () => showMastiAiSheet(context, initialTab: 0),
                  child: const Text('Ask AI'),
                ),
              ],
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Permitted Apps & .APK Installer', style: TextStyle(color: theme.accent, fontWeight: FontWeight.bold)),
            Wrap(
              spacing: 4,
              children: [
                TextButton.icon(
                  onPressed: () => _openAllowedAppsSelector(app),
                  icon: const Icon(Icons.checklist_rounded, size: 17),
                  label: Text('Select (${app.permittedAppPackages.length})'),
                ),
                TextButton.icon(
                  onPressed: () async {
                    await app.refreshDeviceApks();
                    _showSnack('Found ${app.installedUserApps.length} installed app(s) & ${app.localApkFiles.length} APK(s)');
                  },
                  icon: const Icon(Icons.refresh, size: 17),
                  label: const Text('Scan'),
                ),
                TextButton.icon(
                  onPressed: () async {
                    final res = await app.native.pickAndInstallApk();
                    await app.refreshDeviceApks();
                    if (res != null) {
                      _showSnack(res['name'] != null
                          ? '${res['name']} ready — installing...'
                          : (res['ok'] == true ? 'APK installer launched!' : (res['message'] ?? res['error'] ?? 'Check permissions').toString()));
                    }
                  },
                  icon: const Icon(Icons.install_mobile, size: 17),
                  label: const Text('Pick .APK'),
                ),
              ],
            ),
          ],
        ),
        ...app.visibleAllowedApps.map((item) => Card(
              color: theme.surface,
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: _buildAppIcon(item),
                title: Text(item['name']?.toString() ?? 'App', style: const TextStyle(color: Colors.white)),
                subtitle: Text('${item['packageName']} • v${item['versionName']}', style: const TextStyle(color: Colors.white60, fontSize: 11)),
                trailing: FilledButton(
                  onPressed: () => app.native.launchApk(item['packageName'].toString(), adjacentMode: true),
                  child: const Text('Open'),
                ),
              ),
            )),
        ...app.localApkFiles.map((item) => Card(
              color: theme.surface,
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const CircleAvatar(backgroundColor: Colors.teal, child: Icon(Icons.install_mobile, color: Colors.white)),
                title: Text(item['name']?.toString() ?? 'Local APK', style: const TextStyle(color: Colors.white)),
                subtitle: Text('${item['packageName'] ?? ''} • ${item['path'] ?? ''}', style: const TextStyle(color: Colors.white60, fontSize: 11)),
                trailing: FilledButton(
                  onPressed: () async {
                    final res = await app.native.installApkFile(item['path'].toString());
                    await app.refreshDeviceApks();
                    _showSnack(res['ok'] == true ? 'Installing ${item['name']}...' : (res['message'] ?? res['error'] ?? 'Install error').toString());
                  },
                  child: const Text('Install'),
                ),
              ),
            )),
        const SizedBox(height: 14),
        Card(
          color: theme.surface,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.feedback_rounded, color: theme.accent),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'User Feedback & Bug Reports',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    ),
                    if (app.feedbackReports.isNotEmpty)
                      Chip(
                        label: Text('${app.feedbackReports.length}', style: const TextStyle(fontSize: 11)),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Share bugs, crashes, or feature requests. Reports attach recent diagnostics so we can track and fix issues fast.',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        icon: const Icon(Icons.rate_review_outlined, size: 18),
                        label: const Text('Send Feedback'),
                        onPressed: () => _openFeedbackDialog(app),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.analytics_outlined, size: 18),
                        label: const Text('View Bug Stats'),
                        onPressed: () => _openFeedbackInboxSheet(app),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          color: theme.surface,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.auto_awesome, color: theme.accent, size: 18),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Masti AI Memory, Tasks & Privacy Vault',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                    ),
                    TextButton(
                      onPressed: () => showMastiAiSheet(context, initialTab: 2),
                      child: const Text('Configure'),
                    ),
                  ],
                ),
                Text(
                  'Response: ${app.aiResponseMode.toUpperCase()} • ${app.aiPendingTasksCount} Pending Tasks • PII Shield ${app.aiPrivacyMask ? "ON" : "OFF"}',
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: [
                    ActionChip(
                      avatar: const Icon(Icons.task_alt, size: 14),
                      label: Text('Tasks (${app.aiPendingTasksCount})', style: const TextStyle(fontSize: 11)),
                      onPressed: () => showMastiAiSheet(context, initialTab: 1),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.devices_other, size: 14),
                      label: const Text('Device & Launch', style: TextStyle(fontSize: 11)),
                      onPressed: () => showMastiAiSheet(context, initialTab: 3),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.card_giftcard, size: 14),
                      label: const Text('Gifts & Royal Entry Guide', style: TextStyle(fontSize: 11)),
                      onPressed: () => showMastiAiSheet(context, initialTab: 0, initialQuery: 'Royal gifts and car entry info'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          color: theme.surface,
          child: ListTile(
            leading: Icon(Icons.cloud_done_rounded, color: app.backendOnline ? Colors.greenAccent : Colors.amber),
            title: Text(app.backendOnline ? 'Server Connected' : 'Server Offline / Local Mode',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
            subtitle: Text(app.api.baseUrl, style: const TextStyle(color: Colors.white60, fontSize: 11)),
            trailing: TextButton(
              onPressed: () => _openServerUrlDialog(app),
              child: const Text('Change'),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          color: theme.surface,
          child: ListTile(
            leading: Icon(Icons.privacy_tip_rounded, color: theme.accent),
            title: const Text('Privacy Policy & Play Safety', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
            subtitle: Text('${app.api.socketOrigin}/privacy-policy', style: const TextStyle(color: Colors.white60, fontSize: 11)),
            trailing: TextButton(
              onPressed: () => _openPrivacyPolicyDialog(app),
              child: const Text('View'),
            ),
          ),
        ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: app.logout,
          icon: const Icon(Icons.logout),
          label: const Text('Sign Out'),
        ),
        const SizedBox(height: 8),
        TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
          onPressed: () => _confirmDeleteAccount(app),
          icon: const Icon(Icons.delete_forever_rounded),
          label: const Text('Delete My Account'),
        ),
      ],
    );
  }

  void _openPrivacyPolicyDialog(AppState app) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('MastiPlay Privacy Policy & Data Safety'),
        content: SingleChildScrollView(
          child: Text(
            'MastiPlay uses your Microphone only while seated in a live voice room, and selected media files only when you host a watch party.\n\n'
            'We do not sell personal data to third-party advertisers.\n\n'
            'Public Privacy Policy:\n${app.api.socketOrigin}/privacy-policy\n\n'
            'Web Account Deletion:\n${app.api.socketOrigin}/account-delete',
            style: const TextStyle(fontSize: 13),
          ),
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  void _confirmDeleteAccount(AppState app) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Account Permanently?'),
        content: const Text(
          'This will permanently remove your Masti ID, profile, coins, and personal room from the server. This action cannot be undone.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () async {
              Navigator.pop(ctx);
              final msg = await app.deleteMyAccount();
              _showSnack(msg);
            },
            child: const Text('Delete Forever'),
          ),
        ],
      ),
    );
  }

  void _openServerUrlDialog(AppState app) {
    final urlCtrl = TextEditingController(text: app.api.baseUrl);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('MastiPlay Server URL'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: urlCtrl,
              decoration: const InputDecoration(labelText: 'Server API URL'),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              children: [
                ActionChip(
                  label: const Text('Public Cloud'),
                  onPressed: () => urlCtrl.text = ApiClient.defaultPublicServerUrl,
                ),
                ActionChip(
                  label: const Text('Emulator'),
                  onPressed: () => urlCtrl.text = 'http://10.0.2.2:4000/api',
                ),
                ActionChip(
                  label: const Text('Localhost'),
                  onPressed: () => urlCtrl.text = 'http://127.0.0.1:4000/api',
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final nav = Navigator.of(ctx);
              app.api.baseUrl = urlCtrl.text.trim();
              await app.native.savePref('api_base_url', app.api.baseUrl);
              if (ctx.mounted) nav.pop();
              await app.bootstrap();
              _showSnack(app.backendOnline ? 'Connected to ${app.api.baseUrl}' : 'Could not reach server yet');
            },
            child: const Text('Connect'),
          ),
        ],
      ),
    );
  }

  void _openDeviceMonitorSheet(AppState app) {
    app.refreshDeviceSummary();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: app.activeTheme.surface.withValues(alpha: 0.94),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final state = ctx.watch<AppState>();
          final list = state.deviceSummary;
          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.72,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text('Device IDs & Running Accounts',
                            style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                      ),
                      IconButton(
                        icon: const Icon(Icons.refresh_rounded, color: Colors.white70),
                        onPressed: () async {
                          await state.refreshDeviceSummary();
                          if (ctx.mounted) setSheetState(() {});
                        },
                      ),
                    ],
                  ),
                  Text(
                    'My Device ID: ${state.deviceId} • ${state.deviceProfile['brand'] ?? ''} ${state.deviceProfile['model'] ?? ''} (${state.deviceProfile['abi'] ?? ''})',
                    style: TextStyle(color: state.activeTheme.accent, fontSize: 11.5),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: list.isEmpty
                        ? const Center(child: Text('Syncing device directory from server...', style: TextStyle(color: Colors.white70)))
                        : ListView.builder(
                            itemCount: list.length,
                            itemBuilder: (_, idx) {
                              final d = list[idx];
                              final accs = (d['accounts'] as List?) ?? [];
                              final did = d['deviceId']?.toString() ?? 'unknown';
                              final isMine = did == state.deviceId;
                              return _glassPanel(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.all(12),
                                radius: 14,
                                borderColor: isMine ? Colors.greenAccent.withValues(alpha: 0.7) : Colors.white24,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '${d['deviceModel'] ?? 'Android Device'}${isMine ? ' (This Phone)' : ''}',
                                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: Colors.teal.withValues(alpha: 0.6),
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: Text(
                                            '${d['accountCount'] ?? accs.length}/${d['maxIdsPerDevice'] ?? 4} IDs • ${d['onlineCount'] ?? 0} LIVE',
                                            style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      'Device ID: $did${(d['androidRelease']?.toString().isNotEmpty == true) ? ' • Android ${d['androidRelease']}' : ''}${(d['abi']?.toString().isNotEmpty == true) ? ' • ${d['abi']}' : ''}',
                                      style: const TextStyle(color: Colors.white60, fontSize: 10.5),
                                    ),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: accs.map((a) {
                                        final online = a['isOnline'] == true;
                                        return Chip(
                                          visualDensity: VisualDensity.compact,
                                          backgroundColor: online ? Colors.green.withValues(alpha: 0.28) : Colors.white10,
                                          label: Text(
                                            '${a['displayName']} (${a['mastiId']})${online ? ' • LIVE' : ''}',
                                            style: const TextStyle(color: Colors.white, fontSize: 10.5),
                                          ),
                                        );
                                      }).toList(),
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
          );
        },
      ),
    );
  }

  void _openFeedbackDialog(AppState app) {
    final msgCtrl = TextEditingController();
    String category = 'Bug Report';
    int rating = 5;
    bool attachDiag = true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Send Feedback / Bug Report'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: category,
                  items: const [
                    DropdownMenuItem(value: 'Bug Report', child: Text('Bug Report')),
                    DropdownMenuItem(value: 'Crash / Freeze', child: Text('Crash / Freeze')),
                    DropdownMenuItem(value: 'Feature Request', child: Text('Feature Request')),
                    DropdownMenuItem(value: 'General Review', child: Text('General Review')),
                  ],
                  onChanged: (v) => setDlgState(() => category = v ?? 'Bug Report'),
                  decoration: const InputDecoration(labelText: 'Category'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Text('Rating:', style: TextStyle(fontSize: 13)),
                    const SizedBox(width: 8),
                    for (int s = 1; s <= 5; s++)
                      IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                        icon: Icon(s <= rating ? Icons.star : Icons.star_border, color: Colors.amber, size: 22),
                        onPressed: () => setDlgState(() => rating = s),
                      ),
                  ],
                ),
                TextField(
                  controller: msgCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Describe issue or feedback...',
                    alignLabelWithHint: true,
                  ),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: attachDiag,
                  onChanged: (v) => setDlgState(() => attachDiag = v ?? true),
                  title: const Text('Attach error diagnostics for bug fixes', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (msgCtrl.text.trim().isEmpty) return;
                final ok = await app.submitFeedback(
                  category: category,
                  message: msgCtrl.text,
                  rating: rating,
                  includeDiagnostics: attachDiag,
                );
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                _showSnack(ok ? 'Feedback sent to MastiPlay team!' : 'Saved locally (will sync when online)');
              },
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );
  }

  void _openFeedbackInboxSheet(AppState app) async {
    await app.refreshFeedback();
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Feedback Summary (${app.feedbackReports.length} total)',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            if (app.feedbackSummary.isNotEmpty)
              Wrap(
                spacing: 6,
                children: app.feedbackSummary.entries
                    .map((e) => Chip(label: Text('${e.key}: ${e.value}', style: const TextStyle(fontSize: 11))))
                    .toList(),
              ),
            const SizedBox(height: 8),
            SizedBox(
              height: 260,
              child: app.feedbackReports.isEmpty
                  ? const Center(child: Text('No feedback submitted yet.'))
                  : ListView.builder(
                      itemCount: app.feedbackReports.length,
                      itemBuilder: (_, i) {
                        final fb = app.feedbackReports[i];
                        return ListTile(
                          leading: const Icon(Icons.bug_report_outlined, color: Colors.amber),
                          title: Text('${fb['category']} (${fb['rating'] ?? 5}★)', style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text('${fb['displayName']} (${fb['mastiId']}): ${fb['message']}'),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleDirectUpdateCheck(AppState app) async {
    final info = await app.checkForAppUpdate();
    if (!mounted) return;
    if (info == null) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Update Check'),
          content: const Text('Could not reach update server right now. Check your Server URL in Me -> Settings or try again.'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
        ),
      );
      return;
    }

    final hasUpdate = info['updateAvailable'] == true;
    final verName = info['latestVersionName']?.toString() ?? '1.0.16';
    final installedVer = info['installedVersionName']?.toString() ?? app.deviceProfile['versionName']?.toString() ?? verName;
    final installedCode = info['installedVersionCode']?.toString() ?? app.deviceProfile['versionCode']?.toString() ?? '';
    final sizeLabel = info['apkSizeLabel']?.toString() ?? '';
    final fixes = (info['fixes'] is List)
        ? (info['fixes'] as List).map((e) => e.toString()).toList()
        : <String>[];
    if (!hasUpdate) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Up to Date (v$installedVer)'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (sizeLabel.isNotEmpty)
                  Chip(
                    avatar: const Icon(Icons.sd_storage, size: 16),
                    label: Text('Build Size: $sizeLabel', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                const SizedBox(height: 6),
                Text('Installed: MastiPlay v$installedVer ($installedCode) • Latest on server: v$verName',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
                if (fixes.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  const Text('Latest Fixes Included:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  ...fixes.map((f) => Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Text('• $f', style: const TextStyle(fontSize: 12)),
                      )),
                ],
              ],
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
        ),
      );
      return;
    }

    _showUpdateDialog(app, info);
  }

  void _showUpdateDialog(AppState app, Map<String, dynamic> info) {
    final verName = info['latestVersionName']?.toString() ?? '1.0.16';
    final latestCode = (info['latestVersionCode'] as num?)?.toInt() ?? 0;
    final installedVer = info['installedVersionName']?.toString() ?? 'current';
    final installedCode = info['installedVersionCode']?.toString() ?? '';
    final dev = (info['deviceProfile'] is Map)
        ? Map<String, dynamic>.from(info['deviceProfile'] as Map)
        : app.deviceProfile;
    final devLabel = [
      if ((dev['brand']?.toString() ?? '').isNotEmpty) dev['brand'].toString(),
      if ((dev['model']?.toString() ?? '').isNotEmpty) dev['model'].toString(),
      if ((dev['release']?.toString() ?? '').isNotEmpty) 'Android ${dev['release']}',
      if ((dev['abi']?.toString() ?? '').isNotEmpty) dev['abi'].toString(),
    ].join(' • ');
    final sizeLabel = info['apkSizeLabel']?.toString() ?? '';
    final fixes = (info['fixes'] is List)
        ? (info['fixes'] as List).map((e) => e.toString()).toList()
        : <String>[];
    final notes = info['releaseNotes']?.toString() ?? '';
    final rawPath = info['apkDownloadUrl']?.toString() ?? '/api/app-update/apk';
    final sep = rawPath.contains('?') ? '&' : '?';
    final dlUrl = '${app.api.socketOrigin}$rawPath${sep}t=${DateTime.now().millisecondsSinceEpoch}';

    String? downloadedPath;
    bool downloading = false;
    int downloadPercent = 0;
    String downloadBytesLabel = '';
    StreamSubscription<Map<String, dynamic>>? progSub;
    String statusMsg = 'Auto-configured for your device. Tap Download Update!';

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text('Update Ready: v$verName'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Installed: v$installedVer ($installedCode) → New: v$verName ($latestCode)',
                  style: const TextStyle(fontSize: 11.5, color: Colors.lightBlueAccent, fontWeight: FontWeight.w600),
                ),
                if (devLabel.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text('Auto-Detected: $devLabel', style: const TextStyle(fontSize: 11, color: Colors.greenAccent)),
                ],
                const SizedBox(height: 6),
                if (sizeLabel.isNotEmpty) ...[
                  Chip(
                    avatar: const Icon(Icons.download_for_offline, size: 16),
                    label: Text('Update Size: $sizeLabel', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(height: 8),
                ],
                if (fixes.isNotEmpty) ...[
                  const Text("What's Fixed:", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 4),
                  ...fixes.map((f) => Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Text('• $f', style: const TextStyle(fontSize: 12)),
                      )),
                  const SizedBox(height: 8),
                ] else if (notes.isNotEmpty) ...[
                  Text(notes, style: const TextStyle(fontSize: 12)),
                  const SizedBox(height: 8),
                ],
                Text(statusMsg, style: const TextStyle(fontSize: 12, color: Colors.amberAccent)),
                if (downloading) ...[
                  const SizedBox(height: 12),
                  LinearProgressIndicator(value: downloadPercent > 0 ? downloadPercent / 100.0 : null),
                  const SizedBox(height: 6),
                  Text(
                    downloadBytesLabel.isNotEmpty
                        ? 'Downloading: $downloadPercent% ($downloadBytesLabel)'
                        : 'Downloading: $downloadPercent%',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.greenAccent),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: downloading
                  ? null
                  : () {
                      progSub?.cancel();
                      Navigator.pop(ctx);
                    },
              child: const Text('Later'),
            ),
            if (downloadedPath == null)
              FilledButton.icon(
                icon: const Icon(Icons.download),
                label: Text(downloading ? 'Downloading $downloadPercent%...' : 'Download Update'),
                onPressed: downloading
                    ? null
                    : () async {
                        await progSub?.cancel();
                        progSub = app.native.apkProgressEvents.listen((evt) {
                          if (!ctx.mounted) return;
                          if (evt['type'] == 'download_progress') {
                            final pct = (evt['percent'] as num?)?.toInt() ?? 0;
                            final read = (evt['downloadedBytes'] as num?)?.toDouble() ?? 0.0;
                            final total = (evt['totalBytes'] as num?)?.toDouble() ?? 0.0;
                            final readMb = (read / (1024 * 1024)).toStringAsFixed(1);
                            final totalMb = total > 0 ? (total / (1024 * 1024)).toStringAsFixed(1) : '?';
                            setDlgState(() {
                              downloadPercent = pct.clamp(0, 100);
                              downloadBytesLabel = total > 0 ? '$readMb / $totalMb MB' : '$readMb MB';
                              statusMsg = 'Downloading v$verName... $downloadPercent%';
                            });
                          }
                        });
                        setDlgState(() {
                          downloading = true;
                          downloadPercent = 0;
                          downloadBytesLabel = '';
                          statusMsg = 'Connecting to update server...';
                        });
                        final res = await app.native.downloadUpdateApk(dlUrl);
                        await progSub?.cancel();
                        progSub = null;
                        if (!ctx.mounted) return;
                        if (res['ok'] == true && res['downloadedPath'] != null) {
                          final localApk = res['downloadedPath'].toString();
                          setDlgState(() {
                            downloading = false;
                            downloadPercent = 100;
                            downloadedPath = localApk;
                            statusMsg = 'Download complete (100%)! Launching installer...';
                          });
                          final inst = await app.native.installApkFile(localApk);
                          if (!ctx.mounted) return;
                          if (inst['ok'] == true) {
                            Navigator.pop(ctx);
                            _showSnack('Installing v$verName — MastiPlay will restart automatically!');
                          } else {
                            setDlgState(() {
                              statusMsg = (inst['message'] ?? inst['error'] ?? 'Allow unknown apps permission, then tap Install Update.').toString();
                            });
                          }
                        } else {
                          setDlgState(() {
                            downloading = false;
                            statusMsg = 'Download failed: ${res['error'] ?? 'Check server connection'}';
                          });
                        }
                      },
              )
            else
              FilledButton.icon(
                icon: const Icon(Icons.install_mobile),
                label: const Text('Install Update'),
                onPressed: () async {
                  progSub?.cancel();
                  final inst = await app.native.installApkFile(downloadedPath!);
                  if (!ctx.mounted) return;
                  if (inst['ok'] == true) {
                    Navigator.pop(ctx);
                    _showSnack('Installing v$verName — MastiPlay will restart automatically!');
                  } else {
                    setDlgState(() {
                      statusMsg = (inst['message'] ?? inst['error'] ?? 'Allow install permission in Settings, then tap Install Update again.').toString();
                    });
                  }
                },
              ),
          ],
        ),
      ),
    );
  }

  void _openLaunchEventDialog(AppState app) {
    final titleCtrl = TextEditingController();
    final rewardCtrl = TextEditingController(text: 'Lucky Coins & VIP DP Frame');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Launch New Home Event'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Event Title')),
            TextField(controller: rewardCtrl, decoration: const InputDecoration(labelText: 'Reward / Highlight')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final title = titleCtrl.text.trim().isEmpty ? 'Special Live Watch Party' : titleCtrl.text.trim();
              app.launchEvent(
                title: title,
                time: 'LIVE NOW • Launched by ${app.user?.displayName ?? 'Host'}',
                reward: rewardCtrl.text.trim(),
              );
              Navigator.pop(ctx);
              _showSnack('Event "$title" launched on Home!');
            },
            child: const Text('Publish Event'),
          ),
        ],
      ),
    );
  }

  Future<void> _playGreedy(AppState app) async {
    try {
      final res = await app.api.postJson('/games/greedy/play', {
        'userId': app.user!.id,
        'bets': [
          {'itemId': _selectedGreedyItem, 'amount': _greedyBet}
        ],
      });
      app.user!.coins = (res['balance'] as num).toInt();
      final winName = (res['winningItem'] as Map)['name'];
      setState(() {
        _gameStreaks.insert(0, '$winName ${(res['winningItem'] as Map)['multiplier']}x');
        _gameResultText = 'Greedy #${res['roundNumber']}: $winName | Won ${res['payout']} coins!';
      });
    } catch (e) {
      setState(() => _gameResultText = 'Greedy check connection: $e');
    }
  }

  Future<void> _playCricket(AppState app) async {
    try {
      final res = await app.api.postJson('/games/cricket/play', {
        'userId': app.user!.id,
        'stakeCoins': _greedyBet,
        'prediction': 'boundary',
      });
      app.user!.coins = (res['balance'] as num).toInt();
      final lbl = (res['outcome'] as Map)['label'];
      setState(() {
        _gameStreaks.insert(0, '🏏 $lbl');
        _gameResultText = 'Cricket: $lbl | Won ${res['payout']} coins!';
      });
    } catch (e) {
      setState(() => _gameResultText = 'Cricket check connection: $e');
    }
  }

  Future<void> _playTeenPatti(AppState app) async {
    try {
      final res = await app.api.postJson('/games/teenpatti/play', {
        'userId': app.user!.id,
        'stakeCoins': _greedyBet,
      });
      app.user!.coins = (res['balance'] as num).toInt();
      final cards = (res['cards'] as List).map((c) => c['label']).join(' ');
      final rank = res['handRank']?.toString() ?? 'High Card';
      setState(() {
        _gameStreaks.insert(0, '🃏 $rank');
        _gameResultText = 'Teen Patti [$cards] • $rank (${res['multiplier']}x) • Won ${res['payout']} coins!';
      });
    } catch (e) {
      setState(() => _gameResultText = 'Teen Patti check connection: $e');
    }
  }

  Future<void> _playDragonTiger(AppState app) async {
    try {
      final res = await app.api.postJson('/games/dragon-tiger/play', {
        'userId': app.user!.id,
        'stakeCoins': _greedyBet,
        'side': _dragonSide,
      });
      app.user!.coins = (res['balance'] as num).toInt();
      final d = (res['dragonCard'] as Map)['label'];
      final t = (res['tigerCard'] as Map)['label'];
      final w = res['winner']?.toString().toUpperCase();
      setState(() {
        _gameStreaks.insert(0, '$w ($d vs $t)');
        _gameResultText = 'Dragon $d vs Tiger $t → $w WON! Payout: ${res['payout']} coins';
      });
    } catch (e) {
      setState(() => _gameResultText = 'Dragon Tiger check connection: $e');
    }
  }

  Future<void> _playLucky777(AppState app) async {
    try {
      final res = await app.api.postJson('/games/lucky777/play', {
        'userId': app.user!.id,
        'stakeCoins': _greedyBet,
      });
      app.user!.coins = (res['balance'] as num).toInt();
      final reels = (res['reels'] as List).join(' | ');
      setState(() {
        _gameStreaks.insert(0, reels);
        _gameResultText = '[ $reels ] ${res['label']} • Won ${res['payout']} coins!';
      });
    } catch (e) {
      setState(() => _gameResultText = 'Lucky 777 check connection: $e');
    }
  }

  Widget _buildAppIcon(Map<String, dynamic> item) {
    final raw = item['iconBytes'];
    if (raw is List && raw.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.memory(
          Uint8List.fromList(raw.cast<int>()),
          width: 40,
          height: 40,
          fit: BoxFit.cover,
        ),
      );
    }
    return const CircleAvatar(backgroundColor: Colors.green, child: Icon(Icons.apps, color: Colors.white));
  }

  void _openAllowedAppsSelector(AppState app) async {
    await app.refreshDeviceApks();
    if (!mounted) return;
    String search = '';
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final filtered = app.installedUserApps.where((item) {
            final q = search.trim().toLowerCase();
            return q.isEmpty ||
                (item['name']?.toString().toLowerCase().contains(q) ?? false) ||
                (item['packageName']?.toString().toLowerCase().contains(q) ?? false);
          }).toList();
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.72,
            maxChildSize: 0.9,
            builder: (_, scrollCtrl) => Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Select Allowed Apps for MastiPlay', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  const Text('Only checked apps appear inside Rooms & Gaming.', style: TextStyle(fontSize: 12, color: Colors.grey)),
                  const SizedBox(height: 10),
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search device apps...',
                      prefixIcon: Icon(Icons.search),
                      isDense: true,
                    ),
                    onChanged: (v) => setSheetState(() => search = v),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: filtered.isEmpty
                        ? const Center(child: Text('No matching apps found'))
                        : ListView.builder(
                            controller: scrollCtrl,
                            itemCount: filtered.length,
                            itemBuilder: (_, i) {
                              final item = filtered[i];
                              final pkg = item['packageName']?.toString() ?? '';
                              final checked = app.permittedAppPackages.contains(pkg);
                              return CheckboxListTile(
                                value: checked,
                                onChanged: (_) async {
                                  await app.togglePermittedApp(pkg);
                                  setSheetState(() {});
                                },
                                secondary: _buildAppIcon(item),
                                title: Text(item['name']?.toString() ?? 'App'),
                                subtitle: Text(pkg, style: const TextStyle(fontSize: 11)),
                              );
                            },
                          ),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Done'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _openEditProfileDialog(AppState app, MastiUser user) {
    final nameCtrl = TextEditingController(text: user.displayName);
    final passCtrl = TextEditingController();
    String dob = user.dob;
    String gender = ['Male', 'Female', 'Other'].contains(user.gender) ? user.gender : 'Male';
    String? pickedAvatar = user.localAvatarPath;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text('Edit Profile (${user.mastiId})'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onTap: () async {
                    final path = await app.native.pickLocalImagePath();
                    if (path == null) return;
                    if (path.toLowerCase().endsWith('.gif') && !user.canUseLiveDp) {
                      _showSnack('Live GIF DP unlocks via Owner Grant or Recharge Level 10 after your 7-day free trial!');
                      return;
                    }
                    final safety = await app.native.checkImageSafety(path);
                    if (safety['safe'] == false) {
                      _showSnack(safety['reason']?.toString() ?? 'Blocked by MastiPlay DP Filter: Inappropriate image.');
                      return;
                    }
                    setDlgState(() => pickedAvatar = path);
                  },
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 34,
                        backgroundImage: safeAvatarProvider(user.avatarUrl, localPath: pickedAvatar),
                        child: safeAvatarProvider(user.avatarUrl, localPath: pickedAvatar) != null
                            ? null
                            : const Icon(Icons.camera_alt_rounded, size: 28),
                      ),
                      const SizedBox(height: 6),
                      const Text('Tap to Upload DP Photo', style: TextStyle(fontSize: 11, color: Colors.blueAccent)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Username', prefixIcon: Icon(Icons.person)),
                ),
                const SizedBox(height: 8),
                InkWell(
                  onTap: () async {
                    final now = DateTime.now();
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: DateTime(now.year - 20, 1, 1),
                      firstDate: DateTime(1950),
                      lastDate: now,
                    );
                    if (picked != null) {
                      setDlgState(() {
                        dob = '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
                      });
                    }
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(labelText: 'Date of Birth', prefixIcon: Icon(Icons.cake)),
                    child: Text(dob.isEmpty ? 'Select Date of Birth' : dob),
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: gender,
                  items: const [
                    DropdownMenuItem(value: 'Male', child: Text('Male')),
                    DropdownMenuItem(value: 'Female', child: Text('Female')),
                    DropdownMenuItem(value: 'Other', child: Text('Other')),
                  ],
                  onChanged: (v) => setDlgState(() => gender = v ?? 'Male'),
                  decoration: const InputDecoration(labelText: 'Gender', prefixIcon: Icon(Icons.wc)),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: passCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Set / Change Password (for ID login)',
                    prefixIcon: Icon(Icons.lock_reset),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final err = await app.updateFullProfile(
                  displayName: nameCtrl.text,
                  localAvatarPath: pickedAvatar,
                  dob: dob,
                  gender: gender,
                  newPassword: passCtrl.text,
                );
                if (!ctx.mounted) return;
                if (err != null) {
                  _showSnack(err);
                  return;
                }
                Navigator.pop(ctx);
                await app.refreshRooms();
                await app.refreshLiveUsers();
                _showSnack('Profile updated for ${user.mastiId}!');
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  void _promptLockedRoomPin(RoomSummary room) {
    final pinCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('🔒 Locked Room: ${room.title}'),
        content: TextField(
          controller: pinCtrl,
          keyboardType: TextInputType.number,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Enter Room PIN', prefixIcon: Icon(Icons.lock_outline)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final pin = pinCtrl.text.trim();
              Navigator.pop(ctx);
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => RoomScreen(roomSummary: room, roomPin: pin)),
              );
            },
            child: const Text('Unlock & Enter'),
          ),
        ],
      ),
    );
  }

  void _openCpPairDialog(AppState app) {
    final targetCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Couple (CP) Partnership'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Link with another MastiPlay ID to unlock Couple CP Levels and intimacy perks in rooms!',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: targetCtrl,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Partner Masti ID (e.g. MP-100202)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final nav = Navigator.of(ctx);
              final msg = await app.pairCpPartner(targetCtrl.text);
              if (ctx.mounted) nav.pop();
              _showSnack(msg);
            },
            child: const Text('Link CP'),
          ),
        ],
      ),
    );
  }

  Widget _buildCoinRoleEconomyCard(AppState app, MastiTheme theme, MastiUser user) {
    final isOwner = user.role == 'owner';
    final isSeller = user.role == 'seller';

    return Card(
      color: theme.surface,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  isOwner ? Icons.admin_panel_settings : (isSeller ? Icons.storefront_rounded : Icons.account_balance_wallet),
                  color: isOwner ? Colors.amber : (isSeller ? Colors.greenAccent : theme.accent),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isOwner
                        ? 'App Owner Panel (${user.sellerBadgeId ?? user.mastiId})'
                        : (isSeller
                            ? 'Coin Seller Panel (${user.sellerBadgeId ?? user.mastiId})'
                            : 'Coin Panels (Owner / Seller / User)'),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
                Chip(
                  label: Text(user.role.toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (isSeller) ...[
              Text(
                'Seller Coin Stock: ${app.formatCoins(user.sellerCoins)} coins',
                style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const SizedBox(height: 8),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (isOwner) ...[
                  FilledButton.icon(
                    icon: const Icon(Icons.person_add_alt_1, size: 17),
                    label: const Text('Give Seller Coins'),
                    onPressed: () => _openAssignSellerDialog(app),
                  ),
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.groups, size: 17),
                    label: const Text('Users & Devices (4/ID)'),
                    onPressed: () => _openOwnerDirectorySheet(app),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.lock_reset, size: 17),
                    label: const Text('Reset User Pass'),
                    onPressed: () => _openOwnerResetPasswordDialog(app),
                  ),
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.gif_box_outlined, size: 17),
                    label: const Text('Grant Live DP'),
                    onPressed: () => _openGrantLiveDpDialog(app),
                  ),
                ],
                if (isSeller || isOwner)
                  FilledButton.icon(
                    icon: const Icon(Icons.send_rounded, size: 17),
                    label: const Text('Transfer to User ID'),
                    onPressed: () => _openSellerTransferDialog(app),
                  ),
                if (!isOwner)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.verified_user_outlined, size: 17),
                    label: const Text('Owner Key Login'),
                    onPressed: () => _openClaimOwnerDialog(app),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _openClaimOwnerDialog(AppState app) {
    final pinCtrl = TextEditingController(text: 'MASTI-OWNER-786');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Activate App Owner Panel'),
        content: TextField(
          controller: pinCtrl,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Owner Master Key (MASTI-OWNER-786)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final nav = Navigator.of(ctx);
              final msg = await app.claimOwnerRole(pinCtrl.text);
              if (ctx.mounted) nav.pop();
              if (msg != null) _showSnack(msg);
            },
            child: const Text('Activate'),
          ),
        ],
      ),
    );
  }

  void _openGrantLiveDpDialog(AppState app) {
    final idCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Owner: Grant / Revoke Live GIF DP'),
        content: TextField(
          controller: idCtrl,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'User Masti ID (e.g. MP-100002)',
            prefixIcon: Icon(Icons.badge_outlined),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          OutlinedButton(
            onPressed: () async {
              final nav = Navigator.of(ctx);
              final msg = await app.grantLiveDpToUser(idCtrl.text, granted: false);
              if (ctx.mounted) nav.pop();
              _showSnack(msg);
            },
            child: const Text('Revoke'),
          ),
          FilledButton(
            onPressed: () async {
              final nav = Navigator.of(ctx);
              final msg = await app.grantLiveDpToUser(idCtrl.text, granted: true);
              if (ctx.mounted) nav.pop();
              _showSnack(msg);
            },
            child: const Text('Grant Live DP'),
          ),
        ],
      ),
    );
  }

  void _openAssignSellerDialog(AppState app) {
    final idCtrl = TextEditingController();
    final amtCtrl = TextEditingController(text: '50000');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Assign Coin Seller & Mint Coins'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: idCtrl,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Target Masti ID (e.g. MP-100202)'),
            ),
            TextField(
              controller: amtCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Coins for Seller Stock'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final nav = Navigator.of(ctx);
              final msg = await app.assignSellerCoins(idCtrl.text, int.tryParse(amtCtrl.text.trim()) ?? 0);
              if (ctx.mounted) nav.pop();
              _showSnack(msg);
            },
            child: const Text('Grant Seller Coins'),
          ),
        ],
      ),
    );
  }

  void _openSellerTransferDialog(AppState app) {
    final idCtrl = TextEditingController();
    final amtCtrl = TextEditingController(text: '1000');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Transfer Coins to User ID'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: idCtrl,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Recipient User ID (e.g. MP-...)'),
            ),
            TextField(
              controller: amtCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Coin Amount to Transfer'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final nav = Navigator.of(ctx);
              final msg = await app.transferSellerCoins(idCtrl.text, int.tryParse(amtCtrl.text.trim()) ?? 0);
              if (ctx.mounted) nav.pop();
              _showSnack(msg);
            },
            child: const Text('Send Coins'),
          ),
        ],
      ),
    );
  }

  void _openOwnerResetPasswordDialog(AppState app) {
    final idCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset User Password by ID'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: idCtrl,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'User MastiPlay ID (MP-...)'),
            ),
            TextField(
              controller: passCtrl,
              decoration: const InputDecoration(labelText: 'New Password (min 4 chars)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final nav = Navigator.of(ctx);
              final msg = await app.resetUserPasswordByOwner(idCtrl.text, passCtrl.text);
              if (ctx.mounted) nav.pop();
              _showSnack(msg);
            },
            child: const Text('Reset Password'),
          ),
        ],
      ),
    );
  }

  void _openOwnerDirectorySheet(AppState app) async {
    final err = await app.fetchOwnerDirectory();
    if (!mounted) return;
    if (err != null) {
      _showSnack(err);
      return;
    }
    final dir = app.ownerDirectory;
    final users = (dir?['users'] as List?) ?? [];
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        builder: (_, scrollCtrl) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Owner Directory • ${dir?['totalUsers'] ?? 0} Users across ${dir?['totalDevices'] ?? 0} Devices (Max 4 IDs/device)',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: ListView.builder(
                  controller: scrollCtrl,
                  itemCount: users.length,
                  itemBuilder: (_, i) {
                    final u = Map<String, dynamic>.from(users[i] as Map);
                    return ListTile(
                      leading: CircleAvatar(child: Text('${u['role'] ?? 'U'}'.characters.first.toUpperCase())),
                      title: Text('${u['displayName']} (${u['mastiId']}) • ${u['role']}'),
                      subtitle: Text(
                        'Device: ${u['deviceId']} (${u['deviceAccountCount']}/4 IDs) • R-Lv.${u['rechargeLevel']} • S-Lv.${u['sendingLevel']}',
                        style: const TextStyle(fontSize: 11),
                      ),
                      trailing: Text(app.formatCoins((u['coins'] as num?)?.toInt() ?? 0)),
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

  Widget _buildMinimizedRoomBar(AppState app, MastiTheme theme, RoomSummary room) {
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 4, 10, 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [theme.primary.withValues(alpha: 0.92), theme.secondary.withValues(alpha: 0.92)]),
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 10, offset: Offset(0, 3))],
      ),
      child: Row(
        children: [
          const CircleAvatar(
            radius: 16,
            backgroundColor: Colors.white24,
            child: Icon(Icons.mic, color: Colors.greenAccent, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => RoomScreen(roomSummary: room)),
                );
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    room.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  const Text(
                    'LIVE in Room • Tap to return',
                    style: TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => RoomScreen(roomSummary: room)),
              );
            },
            child: const Text('Open'),
          ),
          IconButton(
            tooltip: 'Exit Room',
            icon: const Icon(Icons.close_rounded, color: Colors.white),
            onPressed: () => app.exitActiveRoom(),
          ),
        ],
      ),
    );
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}
