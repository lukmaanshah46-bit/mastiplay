import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../services/realtime_service.dart';
import '../state/app_state.dart';

/// Opens Pro Carrom Pool & Pro Royal Ludo with Invite -> Join -> Ready -> Auto-Play Matchmaking.
Future<void> openRealBoardGamesSheet(
  BuildContext context,
  AppState app, {
  String initialGame = 'carrom',
  String? roomId,
  RealtimeService? rt,
}) async {
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF0E081C),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (ctx) => SizedBox(
      height: MediaQuery.of(ctx).size.height * 0.92,
      child: _BoardGamesHubSheet(
        app: app,
        initialGame: initialGame,
        roomId: roomId,
        rt: rt,
      ),
    ),
  );
}

class _BoardGamesHubSheet extends StatefulWidget {
  final AppState app;
  final String initialGame;
  final String? roomId;
  final RealtimeService? rt;

  const _BoardGamesHubSheet({
    required this.app,
    required this.initialGame,
    this.roomId,
    this.rt,
  });

  @override
  State<_BoardGamesHubSheet> createState() => _BoardGamesHubSheetState();
}

class _BoardGamesHubSheetState extends State<_BoardGamesHubSheet> {
  late String _activeTab;
  int _stakeCoins = 20;
  String _payoutNotice = '';

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialGame == 'ludo' ? 'ludo' : 'carrom';
  }

  Future<void> _recordMatchResult(String gameId, bool won) async {
    final res = await widget.app.settleBoardGame(
      gameId: gameId,
      roomId: widget.roomId,
      stakeCoins: _stakeCoins,
      won: won,
      multiplier: gameId == 'ludo' ? 2.2 : 1.85,
    );
    if (!mounted) return;
    final payout = (res['payout'] as num?)?.toInt() ?? 0;
    setState(() {
      _payoutNotice = won
          ? '👑 Royal Win! +$payout Coins credited!'
          : 'Match finished (-$_stakeCoins stake). Ready for rematch!';
    });
  }

  @override
  Widget build(BuildContext context) {
    final coins = widget.app.user?.coins ?? 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Column(
        children: [
          Container(
            width: 44,
            height: 4,
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(color: Colors.amberAccent.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(4)),
          ),
          Row(
            children: [
              const Icon(Icons.workspace_premium_rounded, color: Colors.amberAccent, size: 22),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'MastiPlay Royal Board Arena',
                  style: TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.bold),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.55)),
                ),
                child: Text(
                  '🪙 $coins',
                  style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold, fontSize: 12),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded, color: Colors.white70),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: _activeTab == 'carrom' ? Colors.amberAccent : Colors.white12,
                    foregroundColor: _activeTab == 'carrom' ? Colors.black : Colors.white,
                  ),
                  onPressed: () => setState(() => _activeTab = 'carrom'),
                  icon: const Icon(Icons.adjust_rounded, size: 17),
                  label: const Text('Royal Carrom'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: _activeTab == 'ludo' ? Colors.cyanAccent : Colors.white12,
                    foregroundColor: _activeTab == 'ludo' ? Colors.black : Colors.white,
                  ),
                  onPressed: () => setState(() => _activeTab = 'ludo'),
                  icon: const Icon(Icons.casino_rounded, size: 17),
                  label: const Text('Royal Ludo'),
                ),
              ),
              const SizedBox(width: 8),
              DropdownButton<int>(
                value: _stakeCoins,
                dropdownColor: const Color(0xFF1A1233),
                underline: const SizedBox.shrink(),
                style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold, fontSize: 12),
                items: const [10, 20, 50, 100]
                    .map((v) => DropdownMenuItem(value: v, child: Text('🪙 $v')))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _stakeCoins = v);
                },
              ),
            ],
          ),
          if (_payoutNotice.isNotEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.45)),
              ),
              child: Text(
                _payoutNotice,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.amberAccent, fontSize: 11.5, fontWeight: FontWeight.w600),
              ),
            ),
          const SizedBox(height: 6),
          Expanded(
            child: _activeTab == 'carrom'
                ? _RealCarromArena(
                    app: widget.app,
                    roomId: widget.roomId,
                    rt: widget.rt,
                    onMatchFinished: (won) => _recordMatchResult('carrom', won),
                  )
                : _RoyalLudoArena(
                    app: widget.app,
                    roomId: widget.roomId,
                    rt: widget.rt,
                    onMatchFinished: (won) => _recordMatchResult('ludo', won),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Shared Invite / Join / Ready -> Play Together Bar for Carrom & Ludo
class _MultiplayerLobbyStrip extends StatelessWidget {
  final String gameId;
  final Map<String, dynamic> lobby;
  final String myUid;
  final VoidCallback onInvite;
  final void Function(String slot) onJoinSlot;
  final VoidCallback onToggleReady;

  const _MultiplayerLobbyStrip({
    required this.gameId,
    required this.lobby,
    required this.myUid,
    required this.onInvite,
    required this.onJoinSlot,
    required this.onToggleReady,
  });

  @override
  Widget build(BuildContext context) {
    final players = lobby['players'] is Map ? Map<String, dynamic>.from(lobby['players'] as Map) : <String, dynamic>{};
    final p1 = players['p1'] is Map ? Map<String, dynamic>.from(players['p1'] as Map) : null;
    final p2 = players['p2'] is Map ? Map<String, dynamic>.from(players['p2'] as Map) : null;
    final phase = lobby['phase']?.toString() ?? 'idle';
    final amP1 = p1?['userId']?.toString() == myUid && myUid.isNotEmpty;
    final amP2 = p2?['userId']?.toString() == myUid && myUid.isNotEmpty;
    final amSeated = amP1 || amP2;
    final amReady = (amP1 && p1?['ready'] == true) || (amP2 && p2?['ready'] == true);

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: phase == 'playing' ? Colors.greenAccent.withValues(alpha: 0.55) : Colors.amberAccent.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () => onJoinSlot('p1'),
              child: Text(
                p1 != null ? '👑 ${p1['displayName']} ${p1['ready'] == true ? "✓" : ""}' : '+ Join P1',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: amP1 ? Colors.amberAccent : Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const Text(' VS ', style: TextStyle(color: Colors.white54, fontSize: 10, fontWeight: FontWeight.bold)),
          Expanded(
            child: InkWell(
              onTap: () => onJoinSlot('p2'),
              child: Text(
                p2 != null ? '⚔️ ${p2['displayName']} ${p2['ready'] == true ? "✓" : ""}' : '+ Join P2',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(color: amP2 ? Colors.cyanAccent : Colors.orangeAccent, fontSize: 11, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(width: 6),
          InkWell(
            onTap: onInvite,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.purpleAccent.withValues(alpha: 0.28),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.purpleAccent.withValues(alpha: 0.6)),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.person_add_alt_1_rounded, size: 13, color: Colors.white),
                  SizedBox(width: 3),
                  Text('Invite', style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          ),
          if (amSeated && phase != 'playing') ...[
            const SizedBox(width: 4),
            InkWell(
              onTap: onToggleReady,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: amReady ? Colors.green : Colors.amberAccent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  amReady ? 'Ready ✓' : 'Play ▶',
                  style: TextStyle(
                    color: amReady ? Colors.white : Colors.black,
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ============================================================================
// 1. PRO CARROM POOL ARENA (4-Side Baselines, Foul Arrows, Queen Cover Rule, 2P Sync)
// ============================================================================
enum _CarromPieceKind { white, black, queen, striker }

class _CarromDisc {
  final _CarromPieceKind kind;
  double x;
  double y;
  double vx = 0;
  double vy = 0;
  final double radius;
  bool pocketed = false;

  _CarromDisc({
    required this.kind,
    required this.x,
    required this.y,
    required this.radius,
  });

  Map<String, dynamic> toJson() => {'k': kind.name, 'x': x, 'y': y, 'r': radius, 'p': pocketed};
}

class _RealCarromArena extends StatefulWidget {
  final AppState app;
  final String? roomId;
  final RealtimeService? rt;
  final ValueChanged<bool> onMatchFinished;

  const _RealCarromArena({
    required this.app,
    this.roomId,
    this.rt,
    required this.onMatchFinished,
  });

  @override
  State<_RealCarromArena> createState() => _RealCarromArenaState();
}

class _RealCarromArenaState extends State<_RealCarromArena> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final List<_CarromDisc> _discs = [];
  double _strikerX = 0.5;
  Offset? _dragStart;
  Offset? _dragCurrent;
  Offset? _remoteAimDelta;
  bool _moving = false;
  bool _playerTurn = true;
  bool _matchEnded = false;
  int _playerScore = 0;
  int _aiScore = 0;
  bool _pendingQueenCoverByWhite = false;
  bool _pendingQueenCoverByBlack = false;
  String _status = 'Pro Carrom • Invite a friend or shoot vs AI!';

  Map<String, dynamic> _lobby = {};
  int _lastAimSentMs = 0;
  StreamSubscription<Map<String, dynamic>>? _subLobby;
  StreamSubscription<Map<String, dynamic>>? _subStarted;
  StreamSubscription<Map<String, dynamic>>? _subUpdated;
  StreamSubscription<Map<String, dynamic>>? _subAim;
  StreamSubscription<Map<String, dynamic>>? _subShot;

  static const double _pocketR = 0.056;
  static const List<Offset> _pockets = [
    Offset(0.068, 0.068),
    Offset(0.932, 0.068),
    Offset(0.068, 0.932),
    Offset(0.932, 0.932),
  ];

  bool get _hasLiveRoom => widget.rt != null && widget.roomId != null && widget.roomId!.isNotEmpty;
  String get _myUid => widget.app.user?.id ?? '';

  String? get _p1Uid => ((_lobby['players'] as Map?)?['p1'] as Map?)?['userId']?.toString();
  String? get _p2Uid => ((_lobby['players'] as Map?)?['p2'] as Map?)?['userId']?.toString();
  String get _p1Name => ((_lobby['players'] as Map?)?['p1'] as Map?)?['displayName']?.toString() ?? 'Player 1';
  String get _p2Name => ((_lobby['players'] as Map?)?['p2'] as Map?)?['displayName']?.toString() ?? 'AI Bot';

  String get _myRole {
    if (_myUid.isNotEmpty && _p1Uid == _myUid) return 'white';
    if (_myUid.isNotEmpty && _p2Uid == _myUid) return 'black';
    return 'spectator';
  }

  bool get _isTwoPlayerLive => _hasLiveRoom && _p1Uid != null && _p2Uid != null;

  bool get _canLocalShoot {
    if (_moving || _matchEnded) return false;
    if (!_hasLiveRoom || !_isTwoPlayerLive) return _playerTurn;
    return (_playerTurn && _myRole == 'white') || (!_playerTurn && _myRole == 'black');
  }

  @override
  void initState() {
    super.initState();
    _resetLocalDiscs();
    _ticker = createTicker(_onTick)..start();
    if (_hasLiveRoom) _wireRoomSync();
  }

  @override
  void dispose() {
    _subLobby?.cancel();
    _subStarted?.cancel();
    _subUpdated?.cancel();
    _subAim?.cancel();
    _subShot?.cancel();
    _ticker.dispose();
    super.dispose();
  }

  Future<void> _wireRoomSync() async {
    final rt = widget.rt!;
    _subLobby = rt.gameLobbyUpdatedStream.listen((data) {
      final l = data['lobby'];
      if (l is Map && l['gameId'] == 'carrom' && mounted) {
        setState(() {
          _lobby = Map<String, dynamic>.from(l);
          if (l['status'] != null) _status = l['status'].toString();
          if (data['reset'] == true) _resetLocalDiscs();
        });
      }
    });
    _subStarted = rt.gameMatchStartedStream.listen((data) {
      if (data['gameId'] == 'carrom' && mounted) {
        final l = data['lobby'];
        setState(() {
          if (l is Map) _lobby = Map<String, dynamic>.from(l);
          _resetLocalDiscs();
          _status = '🔴 Both Players Ready! $_p1Name (White) Break Shot!';
        });
      }
    });
    _subUpdated = rt.carromUpdatedStream.listen((payload) {
      if (!mounted) return;
      final c = payload['carrom'] is Map ? Map<String, dynamic>.from(payload['carrom'] as Map) : payload;
      setState(() {
        _playerScore = (c['hostScore'] as num?)?.toInt() ?? _playerScore;
        _aiScore = (c['guestScore'] as num?)?.toInt() ?? _aiScore;
        _playerTurn = c['turn']?.toString() != 'black';
        _strikerX = (c['strikerX'] as num?)?.toDouble() ?? _strikerX;
        if (c['status'] != null) _status = c['status'].toString();
        if (payload['reset'] == true) {
          _resetLocalDiscs();
        } else if (!_moving && c['discs'] is List && (c['discs'] as List).isNotEmpty) {
          _discs.clear();
          for (final raw in (c['discs'] as List)) {
            if (raw is! Map) continue;
            final kStr = raw['k']?.toString() ?? 'white';
            final kind = _CarromPieceKind.values.firstWhere((e) => e.name == kStr, orElse: () => _CarromPieceKind.white);
            _discs.add(_CarromDisc(
              kind: kind,
              x: (raw['x'] as num?)?.toDouble() ?? 0.5,
              y: (raw['y'] as num?)?.toDouble() ?? 0.5,
              radius: (raw['r'] as num?)?.toDouble() ?? 0.026,
            )..pocketed = raw['p'] == true);
          }
        }
      });
    });
    _subAim = rt.carromAimStream.listen((data) {
      if (!mounted || data['userId']?.toString() == _myUid) return;
      setState(() {
        _strikerX = (data['strikerX'] as num?)?.toDouble() ?? _strikerX;
        if (!_moving) {
          _striker.x = _strikerX;
          _striker.y = _playerTurn ? 0.825 : 0.175;
        }
        final dx = (data['dragDx'] as num?)?.toDouble();
        final dy = (data['dragDy'] as num?)?.toDouble();
        _remoteAimDelta = (dx != null && dy != null) ? Offset(dx, dy) : null;
      });
    });
    _subShot = rt.carromShotStream.listen((data) {
      if (!mounted || data['userId']?.toString() == _myUid) return;
      final s = _striker;
      s.pocketed = false;
      s.x = (data['strikerX'] as num?)?.toDouble() ?? s.x;
      s.y = (data['strikerY'] as num?)?.toDouble() ?? (_playerTurn ? 0.825 : 0.175);
      s.vx = (data['vx'] as num?)?.toDouble() ?? 0;
      s.vy = (data['vy'] as num?)?.toDouble() ?? 0;
      _remoteAimDelta = null;
      _moving = true;
      setState(() {});
    });

    final ack = await rt.emitWithAck('game:lobby_state', {'roomId': widget.roomId, 'gameId': 'carrom'});
    if (!mounted) return;
    if (ack?['ok'] == true && ack?['lobby'] is Map) {
      setState(() => _lobby = Map<String, dynamic>.from(ack!['lobby'] as Map));
    }
    if (_p1Uid == null && _myUid.isNotEmpty) {
      await _joinSlot('p1');
      await _sendRoomInvite();
    } else if (_p1Uid != null && _p1Uid != _myUid && _p2Uid == null && _myUid.isNotEmpty) {
      await _joinSlot('p2');
    }
  }

  Future<void> _sendRoomInvite() async {
    if (!_hasLiveRoom) return;
    await widget.rt!.emitWithAck('game:invite', {
      'roomId': widget.roomId,
      'gameId': 'carrom',
      'fromUserId': _myUid,
      'fromName': widget.app.user?.displayName ?? 'Player',
    });
    if (mounted) setState(() => _status = '📩 Invitation sent in room chat! Waiting for challenger...');
  }

  Future<void> _joinSlot(String slot) async {
    if (!_hasLiveRoom) return;
    await widget.rt!.emitWithAck('game:join', {
      'roomId': widget.roomId,
      'gameId': 'carrom',
      'userId': _myUid,
      'displayName': widget.app.user?.displayName ?? 'Player',
      'slot': slot,
      'autoReady': true,
    });
  }

  Future<void> _toggleReady() async {
    if (!_hasLiveRoom) return;
    await widget.rt!.emitWithAck('game:ready', {
      'roomId': widget.roomId,
      'gameId': 'carrom',
      'userId': _myUid,
      'ready': true,
    });
  }

  void _resetLocalDiscs() {
    _discs.clear();
    _playerScore = 0;
    _aiScore = 0;
    _pendingQueenCoverByWhite = false;
    _pendingQueenCoverByBlack = false;
    _playerTurn = true;
    _matchEnded = false;
    _moving = false;
    _strikerX = 0.5;
    _remoteAimDelta = null;
    _discs.add(_CarromDisc(kind: _CarromPieceKind.queen, x: 0.5, y: 0.5, radius: 0.027));
    for (int i = 0; i < 6; i++) {
      final a = i * math.pi / 3;
      _discs.add(_CarromDisc(
        kind: i.isEven ? _CarromPieceKind.white : _CarromPieceKind.black,
        x: 0.5 + math.cos(a) * 0.062,
        y: 0.5 + math.sin(a) * 0.062,
        radius: 0.026,
      ));
      final b = a + math.pi / 6;
      _discs.add(_CarromDisc(
        kind: i.isOdd ? _CarromPieceKind.white : _CarromPieceKind.black,
        x: 0.5 + math.cos(b) * 0.118,
        y: 0.5 + math.sin(b) * 0.118,
        radius: 0.026,
      ));
    }
    _discs.add(_CarromDisc(kind: _CarromPieceKind.striker, x: _strikerX, y: 0.825, radius: 0.036));
  }

  _CarromDisc get _striker => _discs.firstWhere((d) => d.kind == _CarromPieceKind.striker);

  void _onTick(Duration _) {
    if (!_moving) return;
    bool anyMoving = false;
    final pocketedKinds = <_CarromPieceKind>[];

    for (int step = 0; step < 3; step++) {
      for (final d in _discs) {
        if (d.pocketed) continue;
        d.x += d.vx / 3.0;
        d.y += d.vy / 3.0;
        final minC = 0.055 + d.radius;
        final maxC = 0.945 - d.radius;
        if (d.x < minC) {
          d.x = minC;
          d.vx = d.vx.abs() * 0.85;
        } else if (d.x > maxC) {
          d.x = maxC;
          d.vx = -d.vx.abs() * 0.85;
        }
        if (d.y < minC) {
          d.y = minC;
          d.vy = d.vy.abs() * 0.85;
        } else if (d.y > maxC) {
          d.y = maxC;
          d.vy = -d.vy.abs() * 0.85;
        }
        for (final p in _pockets) {
          final dx = d.x - p.dx;
          final dy = d.y - p.dy;
          if (dx * dx + dy * dy < (_pocketR * _pocketR)) {
            d.pocketed = true;
            d.vx = 0;
            d.vy = 0;
            pocketedKinds.add(d.kind);
            break;
          }
        }
      }
      for (int i = 0; i < _discs.length; i++) {
        final a = _discs[i];
        if (a.pocketed) continue;
        for (int j = i + 1; j < _discs.length; j++) {
          final b = _discs[j];
          if (b.pocketed) continue;
          final dx = b.x - a.x;
          final dy = b.y - a.y;
          final distSq = dx * dx + dy * dy;
          final minD = a.radius + b.radius;
          if (distSq > 0 && distSq < minD * minD) {
            final dist = math.sqrt(distSq);
            final nx = dx / dist;
            final ny = dy / dist;
            final overlap = (minD - dist) * 0.5;
            a.x -= nx * overlap;
            a.y -= ny * overlap;
            b.x += nx * overlap;
            b.y += ny * overlap;
            final velAlongNormal = (b.vx - a.vx) * nx + (b.vy - a.vy) * ny;
            if (velAlongNormal < 0) {
              const restitution = 0.91;
              final mA = a.kind == _CarromPieceKind.striker ? 1.55 : 1.0;
              final mB = b.kind == _CarromPieceKind.striker ? 1.55 : 1.0;
              final imp = -(1 + restitution) * velAlongNormal / (1 / mA + 1 / mB);
              a.vx -= (imp / mA) * nx;
              a.vy -= (imp / mA) * ny;
              b.vx += (imp / mB) * nx;
              b.vy += (imp / mB) * ny;
            }
          }
        }
      }
    }

    for (final d in _discs) {
      if (d.pocketed) continue;
      d.vx *= 0.972;
      d.vy *= 0.972;
      if (d.vx.abs() < 0.00045 && d.vy.abs() < 0.00045) {
        d.vx = 0;
        d.vy = 0;
      } else {
        anyMoving = true;
      }
    }

    bool scoredOwn = false;
    bool strikerFouled = false;
    for (final pk in pocketedKinds) {
      if (pk == _CarromPieceKind.white) {
        _playerScore += 10;
        if (_playerTurn) scoredOwn = true;
      } else if (pk == _CarromPieceKind.black) {
        _aiScore += 10;
        if (!_playerTurn) scoredOwn = true;
      } else if (pk == _CarromPieceKind.queen) {
        if (_playerTurn) {
          _pendingQueenCoverByWhite = true;
          scoredOwn = true;
          _status = '👑 Queen Pocketed! Cover by sinking a White coin!';
        } else {
          _pendingQueenCoverByBlack = true;
          scoredOwn = true;
          _status = '👑 Queen Pocketed! Cover by sinking a Black coin!';
        }
      } else if (pk == _CarromPieceKind.striker) {
        strikerFouled = true;
        if (_playerTurn) {
          _playerScore = math.max(0, _playerScore - 5);
        } else {
          _aiScore = math.max(0, _aiScore - 5);
        }
      }
    }

    if (!anyMoving) {
      _moving = false;
      // Queen Cover Rule check
      if (_playerTurn && _pendingQueenCoverByWhite) {
        if (pocketedKinds.contains(_CarromPieceKind.white) && !strikerFouled) {
          _playerScore += 25;
          _pendingQueenCoverByWhite = false;
          _status = '👑 Queen Covered! +25 Bonus!';
        } else if (!pocketedKinds.contains(_CarromPieceKind.queen)) {
          _pendingQueenCoverByWhite = false;
          final q = _discs.firstWhere((d) => d.kind == _CarromPieceKind.queen);
          q.pocketed = false;
          q.x = 0.5;
          q.y = 0.5;
          _status = 'Queen not covered — returned to center spot.';
        }
      } else if (!_playerTurn && _pendingQueenCoverByBlack) {
        if (pocketedKinds.contains(_CarromPieceKind.black) && !strikerFouled) {
          _aiScore += 25;
          _pendingQueenCoverByBlack = false;
          _status = '👑 Queen Covered by Black! +25 Bonus!';
        } else if (!pocketedKinds.contains(_CarromPieceKind.queen)) {
          _pendingQueenCoverByBlack = false;
          final q = _discs.firstWhere((d) => d.kind == _CarromPieceKind.queen);
          q.pocketed = false;
          q.x = 0.5;
          q.y = 0.5;
        }
      }

      final whitesLeft = _discs.where((d) => !d.pocketed && d.kind == _CarromPieceKind.white).length;
      final blacksLeft = _discs.where((d) => !d.pocketed && d.kind == _CarromPieceKind.black).length;
      if (whitesLeft == 0 || blacksLeft == 0) {
        _matchEnded = true;
        final whiteWon = whitesLeft == 0 || _playerScore >= _aiScore;
        final iWon = _myRole == 'black' ? !whiteWon : whiteWon;
        _status = whiteWon ? '👑 $_p1Name (White) Won!' : '👑 $_p2Name (Black) Won!';
        if (_myRole != 'spectator' || !_hasLiveRoom) {
          widget.onMatchFinished(iWon);
        }
      } else {
        if (!scoredOwn || strikerFouled) _playerTurn = !_playerTurn;
        final s = _striker;
        s.pocketed = false;
        s.vx = 0;
        s.vy = 0;
        s.x = _strikerX.clamp(0.18, 0.82);
        s.y = _playerTurn ? 0.825 : 0.175;
        if (_isTwoPlayerLive) {
          _status = _playerTurn ? 'White Turn: $_p1Name' : 'Black Turn: $_p2Name';
        } else if (_playerTurn) {
          _status = 'Your Turn (White) • Pull striker back to shoot!';
        } else {
          _status = '🤖 AI Striker aiming...';
          Future.delayed(const Duration(milliseconds: 650), _executeAiShot);
        }
      }
      if (_hasLiveRoom && ((_myRole == 'white') || (_myRole == 'black' && _isTwoPlayerLive))) {
        widget.rt!.emitRaw('carrom:sync_snapshot', {
          'roomId': widget.roomId,
          'discs': _discs.map((d) => d.toJson()).toList(),
          'hostScore': _playerScore,
          'guestScore': _aiScore,
          'turn': _playerTurn ? 'white' : 'black',
          'strikerX': _strikerX,
          'status': _status,
        });
      }
    }
    if (mounted) setState(() {});
  }

  void _executeAiShot() {
    if (!mounted || _matchEnded || _playerTurn || _moving || _isTwoPlayerLive) return;
    final targets = _discs.where((d) => !d.pocketed && (d.kind == _CarromPieceKind.black || d.kind == _CarromPieceKind.queen)).toList();
    if (targets.isEmpty) return;
    final tgt = targets[math.Random().nextInt(targets.length)];
    final s = _striker;
    s.pocketed = false;
    s.x = tgt.x.clamp(0.22, 0.78);
    s.y = 0.175;
    final dx = tgt.x - s.x;
    final dy = tgt.y - s.y;
    final dist = math.max(0.05, math.sqrt(dx * dx + dy * dy));
    final speed = 0.036 + math.Random().nextDouble() * 0.012;
    s.vx = (dx / dist) * speed;
    s.vy = (dy / dist) * speed;
    _moving = true;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (_hasLiveRoom)
          _MultiplayerLobbyStrip(
            gameId: 'carrom',
            lobby: _lobby,
            myUid: _myUid,
            onInvite: _sendRoomInvite,
            onJoinSlot: _joinSlot,
            onToggleReady: _toggleReady,
          ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('⚪ $_p1Name: $_playerScore', style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold)),
            TextButton.icon(
              onPressed: () {
                setState(_resetLocalDiscs);
                if (_hasLiveRoom) {
                  widget.rt!.emitWithAck('carrom:reset', {'roomId': widget.roomId, 'hostScore': 0, 'guestScore': 0});
                }
              },
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              icon: const Icon(Icons.refresh_rounded, size: 15, color: Colors.amberAccent),
              label: const Text('Reset', style: TextStyle(color: Colors.amberAccent, fontSize: 11.5)),
            ),
            Text('⚫ $_p2Name: $_aiScore', style: const TextStyle(color: Colors.orangeAccent, fontSize: 11.5, fontWeight: FontWeight.bold)),
          ],
        ),
        Text(
          _status,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.amberAccent, fontSize: 11, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 5),
        Expanded(
          child: Center(
            child: AspectRatio(
              aspectRatio: 1,
              child: LayoutBuilder(
                builder: (ctx, box) {
                  final boardSide = box.biggest.shortestSide;
                  return GestureDetector(
                    onPanStart: (details) {
                      if (!_canLocalShoot) return;
                      _dragStart = details.localPosition;
                      _dragCurrent = details.localPosition;
                      setState(() {});
                    },
                    onPanUpdate: (details) {
                      if (_dragStart == null) return;
                      _dragCurrent = details.localPosition;
                      if (_hasLiveRoom) {
                        final now = DateTime.now().millisecondsSinceEpoch;
                        if (now - _lastAimSentMs > 55) {
                          _lastAimSentMs = now;
                          widget.rt!.emitRaw('carrom:aim', {
                            'roomId': widget.roomId,
                            'userId': _myUid,
                            'strikerX': _strikerX,
                            'dragDx': (_dragStart!.dx - _dragCurrent!.dx) / boardSide,
                            'dragDy': (_dragStart!.dy - _dragCurrent!.dy) / boardSide,
                          });
                        }
                      }
                      setState(() {});
                    },
                    onPanEnd: (_) {
                      if (_dragStart == null || _dragCurrent == null) return;
                      final dx = (_dragStart!.dx - _dragCurrent!.dx) / boardSide;
                      final dy = (_dragStart!.dy - _dragCurrent!.dy) / boardSide;
                      final mag = math.sqrt(dx * dx + dy * dy);
                      _dragStart = null;
                      _dragCurrent = null;
                      if (mag > 0.03) {
                        final clamped = math.min(mag, 0.34);
                        final scale = (clamped / mag) * 0.165;
                        final s = _striker;
                        s.pocketed = false;
                        s.vx = dx * scale;
                        s.vy = dy * scale;
                        _moving = true;
                        if (_hasLiveRoom) {
                          widget.rt!.emitRaw('carrom:shot', {
                            'roomId': widget.roomId,
                            'userId': _myUid,
                            'byRole': _playerTurn ? 'white' : 'black',
                            'strikerX': s.x,
                            'strikerY': s.y,
                            'vx': s.vx,
                            'vy': s.vy,
                          });
                        }
                      }
                      setState(() {});
                    },
                    child: CustomPaint(
                      painter: _CarromBoardPainter(
                        discs: _discs,
                        pockets: _pockets,
                        pocketRadius: _pocketR,
                        dragStart: _dragStart,
                        dragCurrent: _dragCurrent,
                        remoteAimDelta: _remoteAimDelta,
                        strikerPos: Offset(_striker.x, _striker.y),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        if (_canLocalShoot)
          Row(
            children: [
              const Text('Striker:', style: TextStyle(color: Colors.amberAccent, fontSize: 11.5, fontWeight: FontWeight.w600)),
              Expanded(
                child: Slider(
                  value: _strikerX,
                  min: 0.19,
                  max: 0.81,
                  activeColor: Colors.amberAccent,
                  onChanged: (v) {
                    setState(() {
                      _strikerX = v;
                      _striker.x = v;
                      _striker.y = _playerTurn ? 0.825 : 0.175;
                    });
                    if (_hasLiveRoom) {
                      final now = DateTime.now().millisecondsSinceEpoch;
                      if (now - _lastAimSentMs > 55) {
                        _lastAimSentMs = now;
                        widget.rt!.emitRaw('carrom:aim', {
                          'roomId': widget.roomId,
                          'userId': _myUid,
                          'strikerX': _strikerX,
                        });
                      }
                    }
                  },
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _CarromBoardPainter extends CustomPainter {
  final List<_CarromDisc> discs;
  final List<Offset> pockets;
  final double pocketRadius;
  final Offset? dragStart;
  final Offset? dragCurrent;
  final Offset? remoteAimDelta;
  final Offset strikerPos;

  _CarromBoardPainter({
    required this.discs,
    required this.pockets,
    required this.pocketRadius,
    required this.dragStart,
    required this.dragCurrent,
    this.remoteAimDelta,
    required this.strikerPos,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final rect = Rect.fromLTWH(0, 0, s, s);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(20)),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF3E190A), Color(0xFF6B2D14), Color(0xFF2D1107)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(rect),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(2.5), const Radius.circular(18)),
      Paint()
        ..color = const Color(0xFFFFD54F).withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    final inner = rect.deflate(s * 0.052);
    canvas.drawRRect(
      RRect.fromRectAndRadius(inner, const Radius.circular(11)),
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFFFFF1D0), Color(0xFFF3D5A0), Color(0xFFE0B472)],
          radius: 0.85,
        ).createShader(inner),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(inner, const Radius.circular(11)),
      Paint()
        ..color = const Color(0xFF7B4316)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );

    // Pro 4 Corner Diagonal Foul Arrows + Semi-Circular Arcs
    final foulPaint = Paint()
      ..color = const Color(0xFF5D2A13).withValues(alpha: 0.65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final diagOffsets = [
      const Offset(0.145, 0.145),
      const Offset(0.855, 0.145),
      const Offset(0.145, 0.855),
      const Offset(0.855, 0.855),
    ];
    for (int i = 0; i < 4; i++) {
      final start = Offset(s * 0.5 + (diagOffsets[i].dx - 0.5) * s * 0.45, s * 0.5 + (diagOffsets[i].dy - 0.5) * s * 0.45);
      final end = Offset(diagOffsets[i].dx * s, diagOffsets[i].dy * s);
      canvas.drawLine(start, end, foulPaint);
      canvas.drawCircle(end, s * 0.025, foulPaint);
    }

    // Center Mandala Star
    final center = Offset(s * 0.5, s * 0.5);
    canvas.drawCircle(center, s * 0.148, Paint()..color = const Color(0xFF9E1F28).withValues(alpha: 0.10));
    canvas.drawCircle(
      center,
      s * 0.148,
      Paint()
        ..color = const Color(0xFF9E1F28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
    canvas.drawCircle(
      center,
      s * 0.132,
      Paint()
        ..color = const Color(0xFFD4AF37)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    for (int i = 0; i < 8; i++) {
      final a = i * math.pi / 4;
      final tip = Offset(center.dx + math.cos(a) * s * 0.125, center.dy + math.sin(a) * s * 0.125);
      final left = Offset(center.dx + math.cos(a + 0.22) * s * 0.038, center.dy + math.sin(a + 0.22) * s * 0.038);
      final p = Path()
        ..moveTo(center.dx, center.dy)
        ..lineTo(left.dx, left.dy)
        ..lineTo(tip.dx, tip.dy)
        ..close();
      canvas.drawPath(p, Paint()..color = (i.isEven ? const Color(0xFFB71C1C) : const Color(0xFFD4AF37)).withValues(alpha: 0.72));
    }
    canvas.drawCircle(center, s * 0.030, Paint()..color = const Color(0xFFD4AF37));
    canvas.drawCircle(center, s * 0.022, Paint()..color = const Color(0xFFB71C1C));

    // Official 4-Side Baselines & Red-Gold End Circles
    final linePaint = Paint()
      ..color = const Color(0xFF4A2511)
      ..strokeWidth = 1.5;
    for (final yFrac in [0.175, 0.825]) {
      canvas.drawLine(Offset(s * 0.19, s * yFrac - s * 0.015), Offset(s * 0.81, s * yFrac - s * 0.015), linePaint);
      canvas.drawLine(Offset(s * 0.19, s * yFrac + s * 0.015), Offset(s * 0.81, s * yFrac + s * 0.015), linePaint);
      for (final xFrac in [0.19, 0.81]) {
        canvas.drawCircle(Offset(s * xFrac, s * yFrac), s * 0.017, Paint()..color = const Color(0xFFD4AF37));
        canvas.drawCircle(Offset(s * xFrac, s * yFrac), s * 0.012, Paint()..color = const Color(0xFFB71C1C));
      }
    }
    for (final xFrac in [0.175, 0.825]) {
      canvas.drawLine(Offset(s * xFrac - s * 0.015, s * 0.21), Offset(s * xFrac - s * 0.015, s * 0.79), linePaint);
      canvas.drawLine(Offset(s * xFrac + s * 0.015, s * 0.21), Offset(s * xFrac + s * 0.015, s * 0.79), linePaint);
      for (final yFrac in [0.21, 0.79]) {
        canvas.drawCircle(Offset(s * xFrac, s * yFrac), s * 0.015, Paint()..color = const Color(0xFFD4AF37));
        canvas.drawCircle(Offset(s * xFrac, s * yFrac), s * 0.010, Paint()..color = const Color(0xFFB71C1C));
      }
    }

    // 4 Brass-Rimmed Corner Pockets
    for (final p in pockets) {
      final pc = Offset(p.dx * s, p.dy * s);
      canvas.drawCircle(pc, pocketRadius * s * 1.12, Paint()..color = const Color(0xFFD4AF37));
      canvas.drawCircle(pc, pocketRadius * s, Paint()..color = const Color(0xFF120B12));
    }

    // Aim Laser + Power Halo
    Offset? aimVec;
    if (dragStart != null && dragCurrent != null) {
      aimVec = dragStart! - dragCurrent!;
    } else if (remoteAimDelta != null) {
      aimVec = Offset(remoteAimDelta!.dx * s, remoteAimDelta!.dy * s);
    }
    if (aimVec != null && aimVec.distance > 10) {
      final origin = Offset(strikerPos.dx * s, strikerPos.dy * s);
      final dir = aimVec / aimVec.distance;
      final rayLen = math.min(aimVec.distance * 1.55, s * 0.45);
      final guideEnd = origin + dir * rayLen;
      canvas.drawCircle(
        origin,
        s * 0.055 + math.min(aimVec.distance * 0.18, s * 0.05),
        Paint()
          ..color = const Color(0xFFFFD54F).withValues(alpha: 0.50)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6,
      );
      canvas.drawLine(
        origin,
        guideEnd,
        Paint()
          ..color = const Color(0xFF00E5FF)
          ..strokeWidth = 2.8
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawCircle(guideEnd, 5.0, Paint()..color = const Color(0xFFFFD54F));
    }

    // Coins & Striker
    for (final d in discs) {
      if (d.pocketed) continue;
      final c = Offset(d.x * s, d.y * s);
      final r = d.radius * s;
      canvas.drawCircle(c + const Offset(2, 2.5), r, Paint()..color = Colors.black38);
      Color fill;
      Color ring;
      switch (d.kind) {
        case _CarromPieceKind.white:
          fill = const Color(0xFFFFFAF0);
          ring = const Color(0xFFD7B882);
          break;
        case _CarromPieceKind.black:
          fill = const Color(0xFF1D1B22);
          ring = const Color(0xFFD4AF37);
          break;
        case _CarromPieceKind.queen:
          fill = const Color(0xFFC2185B);
          ring = const Color(0xFFFFD54F);
          break;
        case _CarromPieceKind.striker:
          fill = const Color(0xFF00897B);
          ring = const Color(0xFFFFD54F);
          break;
      }
      canvas.drawCircle(c, r, Paint()..color = fill);
      canvas.drawCircle(
        c,
        r * 0.72,
        Paint()
          ..color = ring
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
      canvas.drawCircle(Offset(c.dx - r * 0.25, c.dy - r * 0.25), r * 0.22, Paint()..color = Colors.white.withValues(alpha: 0.32));
    }
  }

  @override
  bool shouldRepaint(covariant _CarromBoardPainter old) => true;
}

// ============================================================================
// 2. PRO ROYAL LUDO BOARD (Corner Dual 3D Spinning Dice, No Clutter Text, Horse Knights, 2P Sync)
// ============================================================================
class _RoyalLudoArena extends StatefulWidget {
  final AppState app;
  final String? roomId;
  final RealtimeService? rt;
  final ValueChanged<bool> onMatchFinished;

  const _RoyalLudoArena({
    required this.app,
    this.roomId,
    this.rt,
    required this.onMatchFinished,
  });

  @override
  State<_RoyalLudoArena> createState() => _RoyalLudoArenaState();
}

class _RoyalLudoArenaState extends State<_RoyalLudoArena> with SingleTickerProviderStateMixin {
  static const List<Offset> _trackCoords = [
    Offset(6, 13), Offset(6, 12), Offset(6, 11), Offset(6, 10), Offset(6, 9),
    Offset(5, 8), Offset(4, 8), Offset(3, 8), Offset(2, 8), Offset(1, 8), Offset(0, 8),
    Offset(0, 7),
    Offset(0, 6), Offset(1, 6), Offset(2, 6), Offset(3, 6), Offset(4, 6), Offset(5, 6),
    Offset(6, 5), Offset(6, 4), Offset(6, 3), Offset(6, 2), Offset(6, 1), Offset(6, 0),
    Offset(7, 0),
    Offset(8, 0), Offset(8, 1), Offset(8, 2), Offset(8, 3), Offset(8, 4), Offset(8, 5),
    Offset(9, 6), Offset(10, 6), Offset(11, 6), Offset(12, 6), Offset(13, 6), Offset(14, 6),
    Offset(14, 7),
    Offset(14, 8), Offset(13, 8), Offset(12, 8), Offset(11, 8), Offset(10, 8), Offset(9, 8),
    Offset(8, 9), Offset(8, 10), Offset(8, 11), Offset(8, 12), Offset(8, 13), Offset(8, 14),
    Offset(7, 14),
    Offset(6, 14),
  ];

  late final AnimationController _diceCtrl;
  List<int> _redTokens = [-1, -1, -1, -1];
  List<int> _yellowTokens = [-1, -1, -1, -1];
  bool _redTurn = true;
  int? _p1Dice;
  int? _p2Dice;
  bool _p1Rolling = false;
  bool _p2Rolling = false;
  bool _waitingMove = false;
  bool _ended = false;
  Map<String, dynamic> _lobby = {};
  StreamSubscription<Map<String, dynamic>>? _subLobby;
  StreamSubscription<Map<String, dynamic>>? _subStarted;
  StreamSubscription<Map<String, dynamic>>? _subRoll;
  StreamSubscription<Map<String, dynamic>>? _subUpdated;

  static const Set<int> _safeGlobalIndices = {0, 8, 13, 21, 26, 34, 39, 47};

  bool get _hasLiveRoom => widget.rt != null && widget.roomId != null && widget.roomId!.isNotEmpty;
  String get _myUid => widget.app.user?.id ?? '';
  String? get _p1Uid => ((_lobby['players'] as Map?)?['p1'] as Map?)?['userId']?.toString();
  String? get _p2Uid => ((_lobby['players'] as Map?)?['p2'] as Map?)?['userId']?.toString();
  String get _p1Name => ((_lobby['players'] as Map?)?['p1'] as Map?)?['displayName']?.toString() ?? 'You (Red)';
  String get _p2Name => ((_lobby['players'] as Map?)?['p2'] as Map?)?['displayName']?.toString() ?? 'AI (Gold)';
  bool get _isTwoPlayerLive => _hasLiveRoom && _p1Uid != null && _p2Uid != null;
  String get _myRole {
    if (_myUid.isNotEmpty && _p1Uid == _myUid) return 'p1';
    if (_myUid.isNotEmpty && _p2Uid == _myUid) return 'p2';
    return 'spectator';
  }

  bool get _canRollMyDice {
    if (_ended || _waitingMove || _p1Rolling || _p2Rolling) return false;
    if (!_isTwoPlayerLive) return _redTurn;
    return (_redTurn && _myRole == 'p1') || (!_redTurn && _myRole == 'p2');
  }

  @override
  void initState() {
    super.initState();
    _diceCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
    if (_hasLiveRoom) _wireLudoSync();
  }

  @override
  void dispose() {
    _subLobby?.cancel();
    _subStarted?.cancel();
    _subRoll?.cancel();
    _subUpdated?.cancel();
    _diceCtrl.dispose();
    super.dispose();
  }

  Future<void> _wireLudoSync() async {
    final rt = widget.rt!;
    _subLobby = rt.gameLobbyUpdatedStream.listen((data) {
      final l = data['lobby'];
      if (l is Map && l['gameId'] == 'ludo' && mounted) {
        _applyLobbySnapshot(Map<String, dynamic>.from(l));
      }
    });
    _subStarted = rt.gameMatchStartedStream.listen((data) {
      if (data['gameId'] == 'ludo' && mounted) {
        final l = data['lobby'];
        setState(() {
          if (l is Map) _lobby = Map<String, dynamic>.from(l);
          _resetLudoStateOnly();
        });
      }
    });
    _subRoll = rt.ludoRollStream.listen((data) {
      if (!mounted || data['userId']?.toString() == _myUid) return;
      final isP2 = data['byRole']?.toString() == 'p2';
      final isRolling = data['rolling'] == true;
      final rolled = (data['dice'] as num?)?.toInt();
      if (isRolling) {
        setState(() {
          if (isP2) {
            _p2Rolling = true;
          } else {
            _p1Rolling = true;
          }
        });
        _diceCtrl.forward(from: 0);
      } else {
        setState(() {
          _p1Rolling = false;
          _p2Rolling = false;
          if (rolled != null) {
            if (isP2) {
              _p2Dice = rolled;
            } else {
              _p1Dice = rolled;
            }
          }
        });
      }
    });
    _subUpdated = rt.ludoUpdatedStream.listen((data) {
      final l = data['lobby'];
      if (l is Map && mounted) _applyLobbySnapshot(Map<String, dynamic>.from(l));
    });

    final ack = await rt.emitWithAck('game:lobby_state', {'roomId': widget.roomId, 'gameId': 'ludo'});
    if (!mounted) return;
    if (ack?['ok'] == true && ack?['lobby'] is Map) {
      _applyLobbySnapshot(Map<String, dynamic>.from(ack!['lobby'] as Map));
    }
    if (_p1Uid == null && _myUid.isNotEmpty) {
      await rt.emitWithAck('game:join', {
        'roomId': widget.roomId,
        'gameId': 'ludo',
        'userId': _myUid,
        'displayName': widget.app.user?.displayName ?? 'Player',
        'slot': 'p1',
        'autoReady': true,
      });
      await rt.emitWithAck('game:invite', {
        'roomId': widget.roomId,
        'gameId': 'ludo',
        'fromUserId': _myUid,
        'fromName': widget.app.user?.displayName ?? 'Player',
      });
    } else if (_p1Uid != null && _p1Uid != _myUid && _p2Uid == null && _myUid.isNotEmpty) {
      await rt.emitWithAck('game:join', {
        'roomId': widget.roomId,
        'gameId': 'ludo',
        'userId': _myUid,
        'displayName': widget.app.user?.displayName ?? 'Player',
        'slot': 'p2',
        'autoReady': true,
      });
    }
  }

  void _applyLobbySnapshot(Map<String, dynamic> l) {
    setState(() {
      _lobby = l;
      if (l['redTokens'] is List) _redTokens = (l['redTokens'] as List).map((e) => (e as num).toInt()).toList();
      if (l['yellowTokens'] is List) _yellowTokens = (l['yellowTokens'] as List).map((e) => (e as num).toInt()).toList();
      _redTurn = l['turn']?.toString() != 'p2';
      if (l['p1Dice'] is num) _p1Dice = (l['p1Dice'] as num).toInt();
      if (l['p2Dice'] is num) _p2Dice = (l['p2Dice'] as num).toInt();
    });
  }

  void _resetLudoStateOnly() {
    _redTokens = [-1, -1, -1, -1];
    _yellowTokens = [-1, -1, -1, -1];
    _redTurn = true;
    _p1Dice = null;
    _p2Dice = null;
    _p1Rolling = false;
    _p2Rolling = false;
    _waitingMove = false;
    _ended = false;
  }

  void _resetLudo() {
    setState(_resetLudoStateOnly);
    if (_hasLiveRoom) widget.rt!.emitWithAck('game:reset', {'roomId': widget.roomId, 'gameId': 'ludo'});
  }

  List<int> _movableIndices(List<int> tokens, int roll) {
    final res = <int>[];
    for (int i = 0; i < tokens.length; i++) {
      final p = tokens[i];
      if (p == -1 && roll == 6) {
        res.add(i);
      } else if (p >= 0 && p < 56 && p + roll <= 56) {
        res.add(i);
      }
    }
    return res;
  }

  Future<void> _rollActiveDice() async {
    if (!_canRollMyDice) return;
    final myIsP1 = _redTurn;
    setState(() {
      if (myIsP1) {
        _p1Rolling = true;
      } else {
        _p2Rolling = true;
      }
    });
    _diceCtrl.forward(from: 0);
    if (_hasLiveRoom) {
      widget.rt!.emitRaw('ludo:roll', {
        'roomId': widget.roomId,
        'userId': _myUid,
        'byRole': myIsP1 ? 'p1' : 'p2',
        'rolling': true,
      });
    }
    await Future.delayed(const Duration(milliseconds: 380));
    if (!mounted) return;
    final roll = 1 + math.Random().nextInt(6);
    if (_hasLiveRoom) {
      widget.rt!.emitRaw('ludo:roll', {
        'roomId': widget.roomId,
        'userId': _myUid,
        'byRole': myIsP1 ? 'p1' : 'p2',
        'dice': roll,
        'rolling': false,
      });
    }
    final activeTokens = myIsP1 ? _redTokens : _yellowTokens;
    final movable = _movableIndices(activeTokens, roll);
    setState(() {
      _p1Rolling = false;
      _p2Rolling = false;
      if (myIsP1) {
        _p1Dice = roll;
      } else {
        _p2Dice = roll;
      }
      if (movable.isEmpty) {
        _redTurn = !myIsP1;
        _syncLudoRoom();
        if (!_isTwoPlayerLive && !_redTurn) {
          Future.delayed(const Duration(milliseconds: 620), _aiTurn);
        }
      } else if (movable.length == 1) {
        _waitingMove = true;
        _moveToken(myIsP1, movable.first);
      } else {
        _waitingMove = true;
      }
    });
  }

  void _syncLudoRoom() {
    if (!_hasLiveRoom) return;
    widget.rt!.emitRaw('ludo:sync_snapshot', {
      'roomId': widget.roomId,
      'redTokens': _redTokens,
      'yellowTokens': _yellowTokens,
      'turn': _redTurn ? 'p1' : 'p2',
      'p1Dice': _p1Dice,
      'p2Dice': _p2Dice,
    });
  }

  void _moveToken(bool isRed, int idx) {
    if (_ended) return;
    final roll = (isRed ? _p1Dice : _p2Dice) ?? 1;
    final mine = isRed ? _redTokens : _yellowTokens;
    final opp = isRed ? _yellowTokens : _redTokens;
    final startOffset = isRed ? 0 : 26;
    final oppStart = isRed ? 26 : 0;

    final prev = mine[idx];
    final next = prev == -1 ? 0 : prev + roll;
    if (next > 56) return;
    mine[idx] = next;

    bool captured = false;
    if (next >= 0 && next <= 50) {
      final myGlobal = (startOffset + next) % 52;
      if (!_safeGlobalIndices.contains(myGlobal)) {
        for (int j = 0; j < opp.length; j++) {
          if (opp[j] >= 0 && opp[j] <= 50) {
            final oppGlobal = (oppStart + opp[j]) % 52;
            if (oppGlobal == myGlobal) {
              opp[j] = -1;
              captured = true;
            }
          }
        }
      }
    }

    _waitingMove = false;
    final redWon = _redTokens.every((p) => p == 56);
    final yellowWon = _yellowTokens.every((p) => p == 56);
    if (redWon || yellowWon) {
      _ended = true;
      _syncLudoRoom();
      final iWon = _myRole == 'p2' ? yellowWon : redWon;
      widget.onMatchFinished(iWon);
      setState(() {});
      return;
    }

    final bonusTurn = roll == 6 || captured || next == 56;
    if (!bonusTurn) {
      _redTurn = !isRed;
    }
    _syncLudoRoom();
    if (!_isTwoPlayerLive && !_redTurn) {
      Future.delayed(const Duration(milliseconds: 620), _aiTurn);
    }
    setState(() {});
  }

  Future<void> _aiTurn() async {
    if (!mounted || _ended || _redTurn || _isTwoPlayerLive) return;
    setState(() => _p2Rolling = true);
    _diceCtrl.forward(from: 0);
    await Future.delayed(const Duration(milliseconds: 360));
    if (!mounted || _ended || _redTurn) return;
    final roll = 1 + math.Random().nextInt(6);
    final movable = _movableIndices(_yellowTokens, roll);
    setState(() {
      _p2Rolling = false;
      _p2Dice = roll;
    });
    if (movable.isEmpty) {
      _redTurn = true;
      setState(() {});
      return;
    }
    movable.sort((a, b) => _yellowTokens[b].compareTo(_yellowTokens[a]));
    Future.delayed(const Duration(milliseconds: 420), () {
      if (!mounted) return;
      _moveToken(false, movable.first);
    });
  }

  Offset _tokenGridPos(bool isRed, int tokenIdx, int progress) {
    if (progress == -1) {
      final base = isRed
          ? [const Offset(1.8, 10.8), const Offset(3.8, 10.8), const Offset(1.8, 12.8), const Offset(3.8, 12.8)]
          : [const Offset(10.2, 1.8), const Offset(12.2, 1.8), const Offset(10.2, 3.8), const Offset(12.2, 3.8)];
      return base[tokenIdx] + const Offset(0.5, 0.5);
    }
    if (progress == 56) {
      return Offset(7.5, isRed ? 8.15 : 6.85);
    }
    if (progress >= 51) {
      final step = progress - 50;
      return isRed ? Offset(7.5, (14 - step) + 0.5) : Offset(7.5, step + 0.5);
    }
    final globalIdx = ((isRed ? 0 : 26) + progress) % 52;
    return _trackCoords[globalIdx] + const Offset(0.5, 0.5);
  }

  Widget _buildCornerDiceTray({
    required String playerName,
    required Color color,
    required int? diceVal,
    required bool isRolling,
    required bool isTurn,
    required bool canTap,
    required int homeCount,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: isTurn ? color.withValues(alpha: 0.22) : Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isTurn ? Colors.amberAccent : Colors.white24, width: isTurn ? 1.6 : 1.0),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                playerName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 11.5),
              ),
              Text('🐴 $homeCount/4', style: const TextStyle(color: Colors.white70, fontSize: 10)),
            ],
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: canTap ? _rollActiveDice : null,
            child: AnimatedBuilder(
              animation: _diceCtrl,
              builder: (_, _) {
                final t = _diceCtrl.value;
                final angle = isRolling ? math.sin(t * math.pi * 6) * 0.52 : 0.0;
                final sc = isRolling ? (1.0 + math.sin(t * math.pi) * 0.24) : 1.0;
                return Transform.scale(
                  scale: sc,
                  child: Transform.rotate(
                    angle: angle,
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: CustomPaint(
                        painter: _Royal3DDicePainter(
                          value: isRolling ? (1 + (t * 6).floor() % 6) : (diceVal ?? 6),
                          active: isTurn,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final redFinished = _redTokens.where((e) => e == 56).length;
    final yellowFinished = _yellowTokens.where((e) => e == 56).length;
    final redMovable = (_redTurn && _waitingMove && _p1Dice != null && (!_isTwoPlayerLive || _myRole == 'p1'))
        ? _movableIndices(_redTokens, _p1Dice!).toSet()
        : <int>{};
    final yellowMovable = (!_redTurn && _waitingMove && _p2Dice != null && _isTwoPlayerLive && _myRole == 'p2')
        ? _movableIndices(_yellowTokens, _p2Dice!).toSet()
        : <int>{};

    return Column(
      children: [
        if (_hasLiveRoom)
          _MultiplayerLobbyStrip(
            gameId: 'ludo',
            lobby: _lobby,
            myUid: _myUid,
            onInvite: () => widget.rt!.emitWithAck('game:invite', {
              'roomId': widget.roomId,
              'gameId': 'ludo',
              'fromUserId': _myUid,
              'fromName': widget.app.user?.displayName ?? 'Player',
            }),
            onJoinSlot: (slot) => widget.rt!.emitWithAck('game:join', {
              'roomId': widget.roomId,
              'gameId': 'ludo',
              'userId': _myUid,
              'displayName': widget.app.user?.displayName ?? 'Player',
              'slot': slot,
              'autoReady': true,
            }),
            onToggleReady: () => widget.rt!.emitWithAck('game:ready', {
              'roomId': widget.roomId,
              'gameId': 'ludo',
              'userId': _myUid,
              'ready': true,
            }),
          ),
        // Top Corner: Opponent Player 2 Dice Tray + Refresh
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton.icon(
              onPressed: _resetLudo,
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              icon: const Icon(Icons.refresh_rounded, size: 15, color: Colors.amberAccent),
              label: const Text('New', style: TextStyle(color: Colors.amberAccent, fontSize: 11.5)),
            ),
            _buildCornerDiceTray(
              playerName: _p2Name,
              color: Colors.amberAccent,
              diceVal: _p2Dice,
              isRolling: _p2Rolling,
              isTurn: !_redTurn,
              canTap: !_redTurn && _canRollMyDice,
              homeCount: yellowFinished,
            ),
          ],
        ),
        const SizedBox(height: 4),
        Expanded(
          child: Center(
            child: AspectRatio(
              aspectRatio: 1,
              child: LayoutBuilder(
                builder: (ctx, box) {
                  final side = box.biggest.shortestSide;
                  final cell = side / 15.0;
                  return Stack(
                    children: [
                      CustomPaint(
                        size: Size(side, side),
                        painter: _LudoBoardPainter(safeIndices: _safeGlobalIndices, trackCoords: _trackCoords),
                      ),
                      for (int i = 0; i < 4; i++) ...[
                        _buildHorseTokenWidget(isRed: true, idx: i, cell: cell, movable: redMovable.contains(i)),
                        _buildHorseTokenWidget(isRed: false, idx: i, cell: cell, movable: yellowMovable.contains(i)),
                      ],
                    ],
                  );
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        // Bottom Corner: Self / Player 1 Pure Spinning 3D Dice Tray (zero text clutter!)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildCornerDiceTray(
              playerName: _p1Name,
              color: Colors.redAccent,
              diceVal: _p1Dice,
              isRolling: _p1Rolling,
              isTurn: _redTurn,
              canTap: _redTurn && _canRollMyDice,
              homeCount: redFinished,
            ),
            if (_ended)
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Colors.amberAccent, foregroundColor: Colors.black),
                onPressed: _resetLudo,
                child: const Text('Play Again', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildHorseTokenWidget({
    required bool isRed,
    required int idx,
    required double cell,
    required bool movable,
  }) {
    final pos = _tokenGridPos(isRed, idx, isRed ? _redTokens[idx] : _yellowTokens[idx]);
    final tokenSize = cell * 0.96;
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      left: pos.dx * cell - tokenSize * 0.5,
      top: pos.dy * cell - tokenSize * 0.5,
      child: GestureDetector(
        onTap: movable ? () => _moveToken(isRed, idx) : null,
        child: Container(
          width: tokenSize,
          height: tokenSize,
          decoration: movable
              ? BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: Colors.cyanAccent.withValues(alpha: 0.95), blurRadius: 10, spreadRadius: 2)],
                )
              : null,
          child: CustomPaint(
            painter: _RoyalHorseGotiPainter(
              primaryColor: isRed ? const Color(0xFFD32F2F) : const Color(0xFFFFB300),
              highlightColor: isRed ? const Color(0xFFFF8A80) : const Color(0xFFFFF59D),
              movable: movable,
            ),
          ),
        ),
      ),
    );
  }
}

class _RoyalHorseGotiPainter extends CustomPainter {
  final Color primaryColor;
  final Color highlightColor;
  final bool movable;

  _RoyalHorseGotiPainter({
    required this.primaryColor,
    required this.highlightColor,
    required this.movable,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final c = Offset(w * 0.5, h * 0.52);

    canvas.drawCircle(c + const Offset(1, 2), w * 0.42, Paint()..color = Colors.black45);
    canvas.drawCircle(
      c,
      w * 0.42,
      Paint()
        ..shader = RadialGradient(
          colors: [highlightColor, primaryColor, const Color(0xFF1B1026)],
          center: const Alignment(-0.3, -0.4),
        ).createShader(Rect.fromCircle(center: c, radius: w * 0.42)),
    );
    canvas.drawCircle(
      c,
      w * 0.42,
      Paint()
        ..color = movable ? Colors.cyanAccent : const Color(0xFFFFD54F)
        ..style = PaintingStyle.stroke
        ..strokeWidth = movable ? 2.2 : 1.4,
    );

    final horse = Path()
      ..moveTo(w * 0.30, h * 0.76)
      ..lineTo(w * 0.70, h * 0.76)
      ..quadraticBezierTo(w * 0.72, h * 0.54, w * 0.62, h * 0.36)
      ..quadraticBezierTo(w * 0.62, h * 0.22, w * 0.50, h * 0.16)
      ..lineTo(w * 0.43, h * 0.25)
      ..quadraticBezierTo(w * 0.30, h * 0.28, w * 0.24, h * 0.40)
      ..quadraticBezierTo(w * 0.29, h * 0.48, w * 0.40, h * 0.45)
      ..quadraticBezierTo(w * 0.34, h * 0.58, w * 0.30, h * 0.76)
      ..close();

    canvas.drawPath(horse, Paint()..color = Colors.white);
    canvas.drawPath(
      horse,
      Paint()
        ..color = const Color(0xFF21130D)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
    canvas.drawCircle(Offset(w * 0.39, h * 0.34), math.max(1.1, w * 0.04), Paint()..color = const Color(0xFF1A0E0A));
  }

  @override
  bool shouldRepaint(covariant _RoyalHorseGotiPainter old) =>
      old.primaryColor != primaryColor || old.movable != movable;
}

class _Royal3DDicePainter extends CustomPainter {
  final int value;
  final bool active;

  _Royal3DDicePainter({required this.value, required this.active});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final rect = Rect.fromLTWH(2, 2, s - 4, s - 4);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(s * 0.24));

    canvas.drawRRect(rrect.shift(const Offset(2, 3)), Paint()..color = Colors.black45);
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFFFFFF), Color(0xFFFFF3D1), Color(0xFFE6CFA3)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(rect),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = active ? const Color(0xFFFFD54F) : Colors.white30
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );

    const double a = 0.28;
    const double mid = 0.50;
    const double b = 0.72;
    List<Offset> pips;
    switch (value.clamp(1, 6)) {
      case 1:
        pips = const [Offset(mid, mid)];
        break;
      case 2:
        pips = const [Offset(a, a), Offset(b, b)];
        break;
      case 3:
        pips = const [Offset(a, a), Offset(mid, mid), Offset(b, b)];
        break;
      case 4:
        pips = const [Offset(a, a), Offset(b, a), Offset(a, b), Offset(b, b)];
        break;
      case 5:
        pips = const [Offset(a, a), Offset(b, a), Offset(mid, mid), Offset(a, b), Offset(b, b)];
        break;
      default:
        pips = const [Offset(a, a), Offset(b, a), Offset(a, mid), Offset(b, mid), Offset(a, b), Offset(b, b)];
    }

    final pipR = value == 1 ? s * 0.105 : s * 0.075;
    final pipPaint = Paint()..color = value == 1 ? const Color(0xFFD50000) : const Color(0xFF1A237E);
    for (final p in pips) {
      canvas.drawCircle(Offset(rect.left + p.dx * rect.width, rect.top + p.dy * rect.height), pipR, pipPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _Royal3DDicePainter old) => old.value != value || old.active != active;
}

class _LudoBoardPainter extends CustomPainter {
  final Set<int> safeIndices;
  final List<Offset> trackCoords;

  _LudoBoardPainter({required this.safeIndices, required this.trackCoords});

  void _drawStar(Canvas canvas, Offset c, double r, Paint paint) {
    final path = Path();
    for (int i = 0; i < 10; i++) {
      final rad = i.isEven ? r : r * 0.44;
      final a = -math.pi / 2 + i * math.pi / 5;
      final pt = Offset(c.dx + math.cos(a) * rad, c.dy + math.sin(a) * rad);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    final cell = side / 15.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, side, side), const Radius.circular(12)),
      Paint()..color = const Color(0xFFFFFDF7),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, side, side), const Radius.circular(12)),
      Paint()
        ..color = const Color(0xFFD4AF37)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );

    void yard(int gx, int gy, Color color) {
      canvas.drawRect(Rect.fromLTWH(gx * cell, gy * cell, 6 * cell, 6 * cell), Paint()..color = color);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH((gx + 0.75) * cell, (gy + 0.75) * cell, 4.5 * cell, 4.5 * cell),
          const Radius.circular(10),
        ),
        Paint()..color = Colors.white,
      );
      for (final spot in [
        Offset(gx + 1.8, gy + 1.8),
        Offset(gx + 3.8, gy + 1.8),
        Offset(gx + 1.8, gy + 3.8),
        Offset(gx + 3.8, gy + 3.8),
      ]) {
        canvas.drawCircle(
          Offset((spot.dx + 0.2) * cell, (spot.dy + 0.2) * cell),
          cell * 0.48,
          Paint()
            ..color = color.withValues(alpha: 0.45)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      }
    }

    yard(0, 0, const Color(0xFF2E7D32));
    yard(9, 0, const Color(0xFFF9A825));
    yard(0, 9, const Color(0xFFC62828));
    yard(9, 9, const Color(0xFF1565C0));

    for (int i = 1; i <= 5; i++) {
      canvas.drawRect(Rect.fromLTWH(7 * cell, (14 - i) * cell, cell, cell), Paint()..color = const Color(0xFFE53935).withValues(alpha: 0.78));
      canvas.drawRect(Rect.fromLTWH(7 * cell, i * cell, cell, cell), Paint()..color = const Color(0xFFFBC02D).withValues(alpha: 0.78));
      canvas.drawRect(Rect.fromLTWH(i * cell, 7 * cell, cell, cell), Paint()..color = const Color(0xFF43A047).withValues(alpha: 0.78));
      canvas.drawRect(Rect.fromLTWH((14 - i) * cell, 7 * cell, cell, cell), Paint()..color = const Color(0xFF1E88E5).withValues(alpha: 0.78));
    }

    canvas.drawRect(Rect.fromLTWH(6 * cell, 13 * cell, cell, cell), Paint()..color = const Color(0xFFC62828));
    canvas.drawRect(Rect.fromLTWH(8 * cell, 1 * cell, cell, cell), Paint()..color = const Color(0xFFF9A825));
    canvas.drawRect(Rect.fromLTWH(1 * cell, 6 * cell, cell, cell), Paint()..color = const Color(0xFF2E7D32));
    canvas.drawRect(Rect.fromLTWH(13 * cell, 8 * cell, cell, cell), Paint()..color = const Color(0xFF1565C0));

    // Crisp 5-Pointed Gold Safe Stars ★ on Safe Squares
    for (final sIdx in safeIndices) {
      if (sIdx >= 0 && sIdx < trackCoords.length) {
        final sq = trackCoords[sIdx];
        _drawStar(
          canvas,
          Offset((sq.dx + 0.5) * cell, (sq.dy + 0.5) * cell),
          cell * 0.36,
          Paint()..color = const Color(0xFFD4AF37),
        );
      }
    }

    final c = Offset(7.5 * cell, 7.5 * cell);
    void tri(Offset p1, Offset p2, Color col) {
      final path = Path()
        ..moveTo(c.dx, c.dy)
        ..lineTo(p1.dx, p1.dy)
        ..lineTo(p2.dx, p2.dy)
        ..close();
      canvas.drawPath(path, Paint()..color = col);
    }

    tri(Offset(6 * cell, 6 * cell), Offset(9 * cell, 6 * cell), const Color(0xFFFBC02D));
    tri(Offset(6 * cell, 9 * cell), Offset(9 * cell, 9 * cell), const Color(0xFFE53935));
    tri(Offset(6 * cell, 6 * cell), Offset(6 * cell, 9 * cell), const Color(0xFF43A047));
    tri(Offset(9 * cell, 6 * cell), Offset(9 * cell, 9 * cell), const Color(0xFF1E88E5));
    canvas.drawCircle(c, cell * 0.42, Paint()..color = const Color(0xFFFFD54F));

    final gridPaint = Paint()
      ..color = Colors.black26
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    for (int i = 0; i <= 15; i++) {
      if (i >= 6 && i <= 9) {
        canvas.drawLine(Offset(i * cell, 0), Offset(i * cell, side), gridPaint);
        canvas.drawLine(Offset(0, i * cell), Offset(side, i * cell), gridPaint);
      } else {
        canvas.drawLine(Offset(i * cell, 6 * cell), Offset(i * cell, 9 * cell), gridPaint);
        canvas.drawLine(Offset(6 * cell, i * cell), Offset(9 * cell, i * cell), gridPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _LudoBoardPainter old) => false;
}
