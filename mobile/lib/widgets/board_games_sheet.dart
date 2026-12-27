import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../services/realtime_service.dart';
import '../state/app_state.dart';

/// Opens Royal 2-Player Room Multiplayer Carrom & Custom Horse-Knight Royal Ludo.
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
      height: MediaQuery.of(ctx).size.height * 0.90,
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
          ? '👑 Royal Win! +$payout Coins credited in ${gameId == 'ludo' ? 'Royal Ludo' : 'Royal Carrom'}!'
          : 'Match finished (-$_stakeCoins stake). Ready for next round!';
    });
  }

  @override
  Widget build(BuildContext context) {
    final coins = widget.app.user?.coins ?? 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Column(
        children: [
          Container(
            width: 44,
            height: 4,
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(color: Colors.amberAccent.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(4)),
          ),
          Row(
            children: [
              const Icon(Icons.workspace_premium_rounded, color: Colors.amberAccent, size: 22),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'MastiPlay Royal Board Arena',
                  style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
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
              const SizedBox(width: 4),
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
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
          const SizedBox(height: 8),
          Expanded(
            child: _activeTab == 'carrom'
                ? _RealCarromArena(
                    app: widget.app,
                    roomId: widget.roomId,
                    rt: widget.rt,
                    onMatchFinished: (won) => _recordMatchResult('carrom', won),
                  )
                : _RoyalLudoArena(onMatchFinished: (won) => _recordMatchResult('ludo', won)),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// 1. ROYAL 2-PLAYER ROOM MULTIPLAYER CARROM PHYSICS ARENA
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

  Map<String, dynamic> toJson() => {
        'k': kind.name,
        'x': x,
        'y': y,
        'r': radius,
        'p': pocketed,
      };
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
  bool _playerTurn = true; // true = White (Host/P1), false = Black (P2 or AI)
  bool _matchEnded = false;
  int _playerScore = 0;
  int _aiScore = 0;
  String _status = 'Royal Table Ready • Join White or Black!';

  // 2-Player Room Sync State
  String? _hostUserId;
  String _hostName = 'Player 1';
  String? _guestUserId;
  String _guestName = 'Join Black';
  int _lastAimSentMs = 0;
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
  String get _myRole {
    if (_myUid.isNotEmpty && _hostUserId == _myUid) return 'white';
    if (_myUid.isNotEmpty && _guestUserId == _myUid) return 'black';
    return 'spectator';
  }
  bool get _isTwoPlayerLive => _hasLiveRoom && _hostUserId != null && _guestUserId != null;

  bool get _canLocalShoot {
    if (_moving || _matchEnded) return false;
    if (!_hasLiveRoom) return _playerTurn;
    if (_isTwoPlayerLive) {
      return (_playerTurn && _myRole == 'white') || (!_playerTurn && _myRole == 'black');
    }
    if (_myRole == 'black') return !_playerTurn;
    if (_myRole == 'white') return _playerTurn;
    return _playerTurn && _hostUserId == null;
  }

  @override
  void initState() {
    super.initState();
    _resetLocalDiscs();
    _ticker = createTicker(_onTick)..start();
    if (_hasLiveRoom) {
      _wireRoomCarromSync();
    }
  }

  @override
  void dispose() {
    _subUpdated?.cancel();
    _subAim?.cancel();
    _subShot?.cancel();
    _ticker.dispose();
    super.dispose();
  }

  Future<void> _wireRoomCarromSync() async {
    final rt = widget.rt!;
    _subUpdated = rt.carromUpdatedStream.listen((payload) {
      if (!mounted) return;
      final c = payload['carrom'] is Map ? Map<String, dynamic>.from(payload['carrom'] as Map) : payload;
      _applyServerCarromState(c, forceReset: payload['reset'] == true);
    });
    _subAim = rt.carromAimStream.listen((data) {
      if (!mounted) return;
      if (data['userId']?.toString() == _myUid) return;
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
      if (!mounted) return;
      if (data['userId']?.toString() == _myUid) return;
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

    final ack = await rt.emitWithAck('carrom:state', {'roomId': widget.roomId});
    if (mounted && ack?['ok'] == true && ack?['carrom'] is Map) {
      _applyServerCarromState(Map<String, dynamic>.from(ack!['carrom'] as Map));
    }
  }

  void _applyServerCarromState(Map<String, dynamic> c, {bool forceReset = false}) {
    setState(() {
      _hostUserId = c['hostUserId']?.toString();
      _hostName = c['hostName']?.toString() ?? 'Player 1';
      _guestUserId = c['guestUserId']?.toString();
      _guestName = c['guestName']?.toString() ?? 'Join Black';
      _playerScore = (c['hostScore'] as num?)?.toInt() ?? _playerScore;
      _aiScore = (c['guestScore'] as num?)?.toInt() ?? _aiScore;
      _playerTurn = c['turn']?.toString() != 'black';
      _strikerX = (c['strikerX'] as num?)?.toDouble() ?? _strikerX;
      if (c['status'] != null) _status = c['status'].toString();
      if (forceReset) {
        _resetLocalDiscs();
      } else if (!_moving && c['discs'] is List && (c['discs'] as List).isNotEmpty) {
        _discs.clear();
        for (final raw in (c['discs'] as List)) {
          if (raw is! Map) continue;
          final kStr = raw['k']?.toString() ?? 'white';
          final kind = _CarromPieceKind.values.firstWhere((e) => e.name == kStr, orElse: () => _CarromPieceKind.white);
          final disc = _CarromDisc(
            kind: kind,
            x: (raw['x'] as num?)?.toDouble() ?? 0.5,
            y: (raw['y'] as num?)?.toDouble() ?? 0.5,
            radius: (raw['r'] as num?)?.toDouble() ?? 0.026,
          )..pocketed = raw['p'] == true;
          _discs.add(disc);
        }
      }
    });
  }

  Future<void> _joinRole(String role) async {
    if (!_hasLiveRoom) return;
    final ack = await widget.rt!.emitWithAck('carrom:join', {
      'roomId': widget.roomId,
      'userId': _myUid,
      'displayName': widget.app.user?.displayName ?? 'Player',
      'preferredRole': role,
    });
    if (mounted && ack?['ok'] == true && ack?['carrom'] is Map) {
      _applyServerCarromState(Map<String, dynamic>.from(ack!['carrom'] as Map));
    }
  }

  void _resetLocalDiscs() {
    _discs.clear();
    _playerScore = 0;
    _aiScore = 0;
    _playerTurn = true;
    _matchEnded = false;
    _moving = false;
    _strikerX = 0.5;
    _remoteAimDelta = null;
    _status = _isTwoPlayerLive
        ? 'LIVE 2P Match • $_hostName (White) Turn!'
        : 'Royal Match • Slide striker & pull back to shoot!';
    // Ruby Crown Queen in dead center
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
    if (mounted) setState(() {});
  }

  Future<void> _resetBoard() async {
    _resetLocalDiscs();
    if (_hasLiveRoom) {
      await widget.rt!.emitWithAck('carrom:reset', {
        'roomId': widget.roomId,
        'hostScore': 0,
        'guestScore': 0,
      });
    }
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

            final rvx = b.vx - a.vx;
            final rvy = b.vy - a.vy;
            final velAlongNormal = rvx * nx + rvy * ny;
            if (velAlongNormal < 0) {
              const restitution = 0.91;
              final massA = a.kind == _CarromPieceKind.striker ? 1.55 : 1.0;
              final massB = b.kind == _CarromPieceKind.striker ? 1.55 : 1.0;
              final impulse = -(1 + restitution) * velAlongNormal / (1 / massA + 1 / massB);
              a.vx -= (impulse / massA) * nx;
              a.vy -= (impulse / massA) * ny;
              b.vx += (impulse / massB) * nx;
              b.vy += (impulse / massB) * ny;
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
    for (final pk in pocketedKinds) {
      if (pk == _CarromPieceKind.white) {
        _playerScore += 10;
        if (_playerTurn) scoredOwn = true;
      } else if (pk == _CarromPieceKind.black) {
        _aiScore += 10;
        if (!_playerTurn) scoredOwn = true;
      } else if (pk == _CarromPieceKind.queen) {
        if (_playerTurn) {
          _playerScore += 25;
        } else {
          _aiScore += 25;
        }
        scoredOwn = true;
      } else if (pk == _CarromPieceKind.striker) {
        if (_playerTurn) {
          _playerScore = math.max(0, _playerScore - 5);
        } else {
          _aiScore = math.max(0, _aiScore - 5);
        }
      }
    }

    if (!anyMoving) {
      _moving = false;
      final whitesLeft = _discs.where((d) => !d.pocketed && d.kind == _CarromPieceKind.white).length;
      final blacksLeft = _discs.where((d) => !d.pocketed && d.kind == _CarromPieceKind.black).length;
      if (whitesLeft == 0 || blacksLeft == 0) {
        _matchEnded = true;
        final whiteWon = whitesLeft == 0 || _playerScore >= _aiScore;
        final iWon = _myRole == 'black' ? !whiteWon : whiteWon;
        _status = whiteWon ? '👑 $_hostName (White) Crowned Winner!' : '👑 ${_isTwoPlayerLive ? _guestName : "AI"} (Black) Won!';
        if (_myRole != 'spectator' || !_hasLiveRoom) {
          widget.onMatchFinished(iWon);
        }
      } else {
        if (!scoredOwn) {
          _playerTurn = !_playerTurn;
        }
        final s = _striker;
        s.pocketed = false;
        s.vx = 0;
        s.vy = 0;
        s.x = _strikerX.clamp(0.18, 0.82);
        s.y = _playerTurn ? 0.825 : 0.175;
        if (_isTwoPlayerLive) {
          _status = _playerTurn ? 'White Turn: $_hostName' : 'Black Turn: $_guestName';
        } else if (_playerTurn) {
          _status = 'Your Turn (White) • Aim & strike!';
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
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _joinRole('white'),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                      decoration: BoxDecoration(
                        color: _myRole == 'white' ? Colors.amber.withValues(alpha: 0.24) : Colors.white.withValues(alpha: 0.07),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _playerTurn ? Colors.amberAccent : Colors.white24),
                      ),
                      child: Text(
                        '👑 ${_hostUserId != null ? _hostName : "Join White"} ($_playerScore)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: _resetBoard,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  constraints: const BoxConstraints(),
                  tooltip: 'Reset Match',
                  icon: const Icon(Icons.refresh_rounded, size: 18, color: Colors.amberAccent),
                ),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _joinRole('black'),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                      decoration: BoxDecoration(
                        color: _myRole == 'black' ? Colors.cyan.withValues(alpha: 0.24) : Colors.white.withValues(alpha: 0.07),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: !_playerTurn ? Colors.cyanAccent : Colors.white24),
                      ),
                      child: Text(
                        '⚔️ ${_guestUserId != null ? _guestName : "Challenge P2"} ($_aiScore)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.orangeAccent, fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _scorePill('You (White)', _playerScore, Colors.white),
              TextButton.icon(
                onPressed: _resetBoard,
                icon: const Icon(Icons.refresh_rounded, size: 16, color: Colors.amberAccent),
                label: const Text('Reset', style: TextStyle(color: Colors.amberAccent, fontSize: 12)),
              ),
              _scorePill('AI (Black)', _aiScore, Colors.orangeAccent),
            ],
          ),
        Text(
          _status,
          textAlign: TextAlign.center,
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

  Widget _scorePill(String title, int score, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.45)),
        ),
        child: Text(
          '$title: $score',
          style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.bold),
        ),
      );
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
    // Royal Rosewood Carved Frame with Metallic Gold Bevel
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

    // Satin Hand-Polished Royal Playing Wood Surface with Radial Glow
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

    // Ornate Royal Mandala Center Star & Circles
    final center = Offset(s * 0.5, s * 0.5);
    canvas.drawCircle(center, s * 0.15, Paint()..color = const Color(0xFF9E1F28).withValues(alpha: 0.10));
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
    // 8-Point Royal Starburst
    for (int i = 0; i < 8; i++) {
      final a = i * math.pi / 4;
      final tip = Offset(center.dx + math.cos(a) * s * 0.125, center.dy + math.sin(a) * s * 0.125);
      final left = Offset(center.dx + math.cos(a + 0.22) * s * 0.038, center.dy + math.sin(a + 0.22) * s * 0.038);
      final right = Offset(center.dx + math.cos(a - 0.22) * s * 0.038, center.dy + math.sin(a - 0.22) * s * 0.038);
      final p = Path()
        ..moveTo(center.dx, center.dy)
        ..lineTo(left.dx, left.dy)
        ..lineTo(tip.dx, tip.dy)
        ..close();
      canvas.drawPath(p, Paint()..color = (i.isEven ? const Color(0xFFB71C1C) : const Color(0xFFD4AF37)).withValues(alpha: 0.72));
      final p2 = Path()
        ..moveTo(center.dx, center.dy)
        ..lineTo(right.dx, right.dy)
        ..lineTo(tip.dx, tip.dy)
        ..close();
      canvas.drawPath(p2, Paint()..color = const Color(0xFF4A180D).withValues(alpha: 0.25));
    }
    canvas.drawCircle(center, s * 0.030, Paint()..color = const Color(0xFFD4AF37));
    canvas.drawCircle(center, s * 0.022, Paint()..color = const Color(0xFFB71C1C));

    // Gold & Rosewood Royal Baselines + Corner Diagonal Foul Arrows
    final linePaint = Paint()
      ..color = const Color(0xFF4A2511)
      ..strokeWidth = 1.6;
    for (final yFrac in [0.175, 0.825]) {
      canvas.drawLine(Offset(s * 0.19, s * yFrac - s * 0.015), Offset(s * 0.81, s * yFrac - s * 0.015), linePaint);
      canvas.drawLine(Offset(s * 0.19, s * yFrac + s * 0.015), Offset(s * 0.81, s * yFrac + s * 0.015), linePaint);
      for (final xFrac in [0.19, 0.81]) {
        canvas.drawCircle(Offset(s * xFrac, s * yFrac), s * 0.017, Paint()..color = const Color(0xFFD4AF37));
        canvas.drawCircle(Offset(s * xFrac, s * yFrac), s * 0.012, Paint()..color = const Color(0xFFB71C1C));
      }
    }

    // 4 Brass-Rimmed Recessed Corner Pockets
    for (final p in pockets) {
      final pc = Offset(p.dx * s, p.dy * s);
      canvas.drawCircle(pc, pocketRadius * s * 1.12, Paint()..color = const Color(0xFFD4AF37));
      canvas.drawCircle(pc, pocketRadius * s, Paint()..color = const Color(0xFF120B12));
    }

    // Aim Laser Sight + Power Ring (Local Drag OR Remote Challenger Aim)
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
          ..color = const Color(0xFFFFD54F).withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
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

    // Glossy Carved Coins & Striker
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
      // Specular metallic highlight arc
      canvas.drawCircle(Offset(c.dx - r * 0.25, c.dy - r * 0.25), r * 0.22, Paint()..color = Colors.white.withValues(alpha: 0.32));
    }
  }

  @override
  bool shouldRepaint(covariant _CarromBoardPainter old) => true;
}

// ============================================================================
// 2. ROYAL LUDO BOARD WITH SCULPTED HORSE KNIGHT GOTI + 3D ANIMATED DICE
// ============================================================================
class _RoyalLudoArena extends StatefulWidget {
  final ValueChanged<bool> onMatchFinished;

  const _RoyalLudoArena({required this.onMatchFinished});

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
  int? _dice;
  bool _rollingDice = false;
  bool _waitingMove = false;
  bool _ended = false;
  String _status = 'Royal Ludo • Tap 3D Dice to start your Knights!';

  static const Set<int> _safeGlobalIndices = {0, 8, 13, 21, 26, 34, 39, 47};

  @override
  void initState() {
    super.initState();
    _diceCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));
  }

  @override
  void dispose() {
    _diceCtrl.dispose();
    super.dispose();
  }

  void _resetLudo() {
    setState(() {
      _redTokens = [-1, -1, -1, -1];
      _yellowTokens = [-1, -1, -1, -1];
      _redTurn = true;
      _dice = null;
      _rollingDice = false;
      _waitingMove = false;
      _ended = false;
      _status = 'Royal Ludo • Roll the 3D Dice!';
    });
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

  Future<void> _rollDice() async {
    if (_ended || _waitingMove || !_redTurn || _rollingDice) return;
    setState(() => _rollingDice = true);
    _diceCtrl.forward(from: 0);
    await Future.delayed(const Duration(milliseconds: 340));
    if (!mounted) return;
    final roll = 1 + math.Random().nextInt(6);
    final movable = _movableIndices(_redTokens, roll);
    setState(() {
      _rollingDice = false;
      _dice = roll;
      if (movable.isEmpty) {
        _status = 'Rolled $roll • No moves. Switching to Royal AI...';
        _redTurn = false;
        Future.delayed(const Duration(milliseconds: 650), _aiTurn);
      } else if (movable.length == 1) {
        _waitingMove = true;
        _moveToken(true, movable.first);
      } else {
        _waitingMove = true;
        _status = 'Rolled $roll! Tap a glowing Horse Knight to gallop!';
      }
    });
  }

  void _moveToken(bool isRed, int idx) {
    if (_ended) return;
    final roll = _dice ?? 1;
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
      _status = redWon ? '👑 Your Red Horse Knights Won!' : '🤖 Golden AI Knights reached Home!';
      widget.onMatchFinished(redWon);
      setState(() {});
      return;
    }

    final bonusTurn = roll == 6 || captured || next == 56;
    if (isRed) {
      if (bonusTurn) {
        _redTurn = true;
        _status = captured
            ? '💥 Knight Captured AI! Bonus Dice Roll!'
            : '🎯 Bonus Roll (${roll == 6 ? "Rolled 6" : "Knight Home!"})!';
      } else {
        _redTurn = false;
        _status = '🤖 Golden AI Knights rolling...';
        Future.delayed(const Duration(milliseconds: 650), _aiTurn);
      }
    } else {
      if (bonusTurn) {
        Future.delayed(const Duration(milliseconds: 650), _aiTurn);
      } else {
        _redTurn = true;
        _status = 'Your Turn (Red Knights) • Roll 3D Dice!';
      }
    }
    setState(() {});
  }

  Future<void> _aiTurn() async {
    if (!mounted || _ended || _redTurn) return;
    setState(() => _rollingDice = true);
    _diceCtrl.forward(from: 0);
    await Future.delayed(const Duration(milliseconds: 300));
    if (!mounted || _ended || _redTurn) return;
    final roll = 1 + math.Random().nextInt(6);
    final movable = _movableIndices(_yellowTokens, roll);
    setState(() {
      _rollingDice = false;
      _dice = roll;
    });
    if (movable.isEmpty) {
      _redTurn = true;
      _status = 'AI rolled $roll (No move). Your Turn!';
      setState(() {});
      return;
    }
    movable.sort((a, b) => _yellowTokens[b].compareTo(_yellowTokens[a]));
    Future.delayed(const Duration(milliseconds: 450), () {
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

  @override
  Widget build(BuildContext context) {
    final redFinished = _redTokens.where((e) => e == 56).length;
    final yellowFinished = _yellowTokens.where((e) => e == 56).length;
    final redMovable = (_redTurn && _waitingMove && _dice != null) ? _movableIndices(_redTokens, _dice!).toSet() : <int>{};
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('🐴 Red Knights: $redFinished/4', style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 12)),
            TextButton.icon(
              onPressed: _resetLudo,
              icon: const Icon(Icons.refresh_rounded, size: 16, color: Colors.amberAccent),
              label: const Text('New Match', style: TextStyle(color: Colors.amberAccent, fontSize: 12)),
            ),
            Text('🐴 Gold AI: $yellowFinished/4', style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold, fontSize: 12)),
          ],
        ),
        Text(_status, style: const TextStyle(color: Colors.amberAccent, fontSize: 11.5, fontWeight: FontWeight.w600), textAlign: TextAlign.center),
        const SizedBox(height: 6),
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
                        _buildHorseTokenWidget(isRed: false, idx: i, cell: cell, movable: false),
                      ],
                    ],
                  );
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            GestureDetector(
              onTap: (_redTurn && !_waitingMove && !_ended && !_rollingDice) ? _rollDice : null,
              child: AnimatedBuilder(
                animation: _diceCtrl,
                builder: (_, _) {
                  final t = _diceCtrl.value;
                  final angle = _rollingDice ? math.sin(t * math.pi * 6) * 0.45 : 0.0;
                  final sc = _rollingDice ? (1.0 + math.sin(t * math.pi) * 0.22) : 1.0;
                  return Transform.scale(
                    scale: sc,
                    child: Transform.rotate(
                      angle: angle,
                      child: Row(
                        children: [
                          SizedBox(
                            width: 52,
                            height: 52,
                            child: CustomPaint(
                              painter: _Royal3DDicePainter(
                                value: _rollingDice ? (1 + (t * 6).floor() % 6) : (_dice ?? 6),
                                active: _redTurn && !_waitingMove && !_ended,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: (_redTurn && !_waitingMove && !_ended)
                                    ? [const Color(0xFFFFD54F), const Color(0xFFFF8F00)]
                                    : [Colors.white12, Colors.white10],
                              ),
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: (_redTurn && !_waitingMove)
                                  ? [BoxShadow(color: Colors.amberAccent.withValues(alpha: 0.45), blurRadius: 10)]
                                  : null,
                            ),
                            child: Text(
                              _rollingDice
                                  ? 'Rolling...'
                                  : (_dice == null ? 'Tap to Roll 3D Dice' : 'Rolled: $_dice • ${_redTurn ? "Your Turn" : "AI Turn"}'),
                              style: TextStyle(
                                color: (_redTurn && !_waitingMove && !_ended) ? Colors.black : Colors.white70,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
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
        onTap: movable ? () => _moveToken(true, idx) : null,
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

/// Sculpted Royal Horse Knight Chess Piece (घोड़ा गोटी) Painter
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

    // Pedestal Shadow + Gold Medallion Rim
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

    // Horse Knight Silhouette facing Left-Up inside Medallion
    final horse = Path()
      ..moveTo(w * 0.30, h * 0.76)
      ..lineTo(w * 0.70, h * 0.76)
      ..quadraticBezierTo(w * 0.72, h * 0.54, w * 0.62, h * 0.36) // arched neck & mane
      ..quadraticBezierTo(w * 0.62, h * 0.22, w * 0.50, h * 0.16) // pointed ear tip
      ..lineTo(w * 0.43, h * 0.25)
      ..quadraticBezierTo(w * 0.30, h * 0.28, w * 0.24, h * 0.40) // stallion snout
      ..quadraticBezierTo(w * 0.29, h * 0.48, w * 0.40, h * 0.45) // jawline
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
    // Horse Eye + Golden Crown Crest Accent
    canvas.drawCircle(Offset(w * 0.39, h * 0.34), math.max(1.1, w * 0.04), Paint()..color = const Color(0xFF1A0E0A));
  }

  @override
  bool shouldRepaint(covariant _RoyalHorseGotiPainter old) =>
      old.primaryColor != primaryColor || old.movable != movable;
}

/// Beveled 3D Ivory-Gold Royal Dice Painter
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

    final pipR = value == 1 ? s * 0.10 : s * 0.072;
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

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    final cell = side / 15.0;
    // Outer Gold-Trimmed Board Base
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

    yard(0, 0, const Color(0xFF2E7D32)); // Royal Emerald Green
    yard(9, 0, const Color(0xFFF9A825)); // Sovereign Gold Yellow
    yard(0, 9, const Color(0xFFC62828)); // Royal Ruby Red
    yard(9, 9, const Color(0xFF1565C0)); // Sapphire Blue

    // Home Stretch Lanes
    for (int i = 1; i <= 5; i++) {
      canvas.drawRect(Rect.fromLTWH(7 * cell, (14 - i) * cell, cell, cell), Paint()..color = const Color(0xFFE53935).withValues(alpha: 0.78));
      canvas.drawRect(Rect.fromLTWH(7 * cell, i * cell, cell, cell), Paint()..color = const Color(0xFFFBC02D).withValues(alpha: 0.78));
      canvas.drawRect(Rect.fromLTWH(i * cell, 7 * cell, cell, cell), Paint()..color = const Color(0xFF43A047).withValues(alpha: 0.78));
      canvas.drawRect(Rect.fromLTWH((14 - i) * cell, 7 * cell, cell, cell), Paint()..color = const Color(0xFF1E88E5).withValues(alpha: 0.78));
    }

    // Colored Start Squares
    canvas.drawRect(Rect.fromLTWH(6 * cell, 13 * cell, cell, cell), Paint()..color = const Color(0xFFC62828));
    canvas.drawRect(Rect.fromLTWH(8 * cell, 1 * cell, cell, cell), Paint()..color = const Color(0xFFF9A825));
    canvas.drawRect(Rect.fromLTWH(1 * cell, 6 * cell, cell, cell), Paint()..color = const Color(0xFF2E7D32));
    canvas.drawRect(Rect.fromLTWH(13 * cell, 8 * cell, cell, cell), Paint()..color = const Color(0xFF1565C0));

    // Safe Stars on Safe Squares
    for (final sIdx in safeIndices) {
      if (sIdx >= 0 && sIdx < trackCoords.length) {
        final sq = trackCoords[sIdx];
        canvas.drawCircle(
          Offset((sq.dx + 0.5) * cell, (sq.dy + 0.5) * cell),
          cell * 0.28,
          Paint()..color = const Color(0xFFD4AF37).withValues(alpha: 0.85),
        );
      }
    }

    // Center 4-Color Crown Home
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
