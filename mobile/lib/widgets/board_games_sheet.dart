import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../state/app_state.dart';

/// Opens Interactive Masti Carrom (Real Physics) & Royal Ludo Board inside Rooms or Live Gaming tab.
Future<void> openRealBoardGamesSheet(
  BuildContext context,
  AppState app, {
  String initialGame = 'carrom',
  String? roomId,
}) async {
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF0E091E),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => SizedBox(
      height: MediaQuery.of(ctx).size.height * 0.88,
      child: _BoardGamesHubSheet(
        app: app,
        initialGame: initialGame,
        roomId: roomId,
      ),
    ),
  );
}

class _BoardGamesHubSheet extends StatefulWidget {
  final AppState app;
  final String initialGame;
  final String? roomId;

  const _BoardGamesHubSheet({
    required this.app,
    required this.initialGame,
    this.roomId,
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
          ? '🎉 You won +$payout Coins in ${gameId == 'ludo' ? 'Royal Ludo' : 'Masti Carrom'}!'
          : 'Match finished (-$_stakeCoins stake). Play again!';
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
            width: 42,
            height: 4,
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(4)),
          ),
          Row(
            children: [
              const Icon(Icons.sports_esports_rounded, color: Colors.amberAccent, size: 22),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'MastiPlay Real Board Arena',
                  style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.5)),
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
                  label: const Text('Real Carrom'),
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
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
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
                ? _RealCarromArena(onMatchFinished: (won) => _recordMatchResult('carrom', won))
                : _RoyalLudoArena(onMatchFinished: (won) => _recordMatchResult('ludo', won)),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// 1. REAL INTERACTIVE 2D CARROM PHYSICS ARENA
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
}

class _RealCarromArena extends StatefulWidget {
  final ValueChanged<bool> onMatchFinished;

  const _RealCarromArena({required this.onMatchFinished});

  @override
  State<_RealCarromArena> createState() => _RealCarromArenaState();
}

class _RealCarromArenaState extends State<_RealCarromArena> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final List<_CarromDisc> _discs = [];
  double _strikerX = 0.5;
  Offset? _dragStart;
  Offset? _dragCurrent;
  bool _moving = false;
  bool _playerTurn = true;
  bool _matchEnded = false;
  int _playerScore = 0;
  int _aiScore = 0;
  String _status = 'Slide striker below, then pull back & release to shoot!';

  static const double _pocketR = 0.056;
  static const List<Offset> _pockets = [
    Offset(0.068, 0.068),
    Offset(0.932, 0.068),
    Offset(0.068, 0.932),
    Offset(0.932, 0.932),
  ];

  @override
  void initState() {
    super.initState();
    _resetBoard();
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _resetBoard() {
    _discs.clear();
    _playerScore = 0;
    _aiScore = 0;
    _playerTurn = true;
    _matchEnded = false;
    _moving = false;
    _strikerX = 0.5;
    _status = 'Your Turn (White Coins) • Pull striker backward to shoot!';
    // Queen in dead center
    _discs.add(_CarromDisc(kind: _CarromPieceKind.queen, x: 0.5, y: 0.5, radius: 0.027));
    // Inner & outer hexagonal pack (6 White, 6 Black)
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

  _CarromDisc get _striker => _discs.firstWhere((d) => d.kind == _CarromPieceKind.striker);

  void _onTick(Duration _) {
    if (!_moving) return;
    bool anyMoving = false;
    final pocketedKinds = <_CarromPieceKind>[];

    // Substep physics 3x per frame for clean, non-tunneling carrom collisions
    for (int step = 0; step < 3; step++) {
      for (final d in _discs) {
        if (d.pocketed) continue;
        d.x += d.vx / 3.0;
        d.y += d.vy / 3.0;

        // Cushion bounce
        final minC = 0.055 + d.radius;
        final maxC = 0.945 - d.radius;
        if (d.x < minC) {
          d.x = minC;
          d.vx = d.vx.abs() * 0.84;
        } else if (d.x > maxC) {
          d.x = maxC;
          d.vx = -d.vx.abs() * 0.84;
        }
        if (d.y < minC) {
          d.y = minC;
          d.vy = d.vy.abs() * 0.84;
        } else if (d.y > maxC) {
          d.y = maxC;
          d.vy = -d.vy.abs() * 0.84;
        }

        // Pocket check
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

      // Elastic disc-to-disc collisions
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
              const restitution = 0.90;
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

    // Apply powder-board friction & check stops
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
        final won = whitesLeft == 0 || _playerScore >= _aiScore;
        _status = won ? '🏆 You cleared the board & Won!' : '🤖 AI cleared Black coins!';
        widget.onMatchFinished(won);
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
        if (_playerTurn) {
          _status = 'Your Turn (White) • Aim & pull back to strike!';
        } else {
          _status = '🤖 AI Striker aiming...';
          Future.delayed(const Duration(milliseconds: 650), _executeAiShot);
        }
      }
    }
    if (mounted) setState(() {});
  }

  void _executeAiShot() {
    if (!mounted || _matchEnded || _playerTurn || _moving) return;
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
          style: const TextStyle(color: Colors.white70, fontSize: 11.5, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: Center(
            child: AspectRatio(
              aspectRatio: 1,
              child: LayoutBuilder(
                builder: (ctx, box) {
                  final boardSide = box.biggest.shortestSide;
                  return GestureDetector(
                    onPanStart: (details) {
                      if (_moving || !_playerTurn || _matchEnded) return;
                      _dragStart = details.localPosition;
                      _dragCurrent = details.localPosition;
                      setState(() {});
                    },
                    onPanUpdate: (details) {
                      if (_dragStart == null) return;
                      _dragCurrent = details.localPosition;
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
                        strikerPos: Offset(_striker.x, _striker.y),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        if (_playerTurn && !_moving && !_matchEnded)
          Row(
            children: [
              const Text('Striker:', style: TextStyle(color: Colors.white70, fontSize: 11.5)),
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
                      _striker.y = 0.825;
                    });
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
  final Offset strikerPos;

  _CarromBoardPainter({
    required this.discs,
    required this.pockets,
    required this.pocketRadius,
    required this.dragStart,
    required this.dragCurrent,
    required this.strikerPos,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final rect = Rect.fromLTWH(0, 0, s, s);
    // Rosewood Outer Frame
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(18)),
      Paint()..color = const Color(0xFF4A2511),
    );
    // Cream Birch Playing Surface
    final inner = rect.deflate(s * 0.052);
    canvas.drawRRect(
      RRect.fromRectAndRadius(inner, const Radius.circular(10)),
      Paint()..color = const Color(0xFFF3DCB3),
    );
    // Center Circle
    final center = Offset(s * 0.5, s * 0.5);
    canvas.drawCircle(
      center,
      s * 0.145,
      Paint()
        ..color = const Color(0xFF9E2B25).withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );
    canvas.drawCircle(
      center,
      s * 0.032,
      Paint()..color = const Color(0xFF9E2B25).withValues(alpha: 0.35),
    );
    // Baselines
    final linePaint = Paint()
      ..color = const Color(0xFF5D3A1A).withValues(alpha: 0.65)
      ..strokeWidth = 1.4;
    for (final yFrac in [0.175, 0.825]) {
      canvas.drawLine(Offset(s * 0.19, s * yFrac - s * 0.014), Offset(s * 0.81, s * yFrac - s * 0.014), linePaint);
      canvas.drawLine(Offset(s * 0.19, s * yFrac + s * 0.014), Offset(s * 0.81, s * yFrac + s * 0.014), linePaint);
      for (final xFrac in [0.19, 0.81]) {
        canvas.drawCircle(Offset(s * xFrac, s * yFrac), s * 0.015, Paint()..color = const Color(0xFFC62828));
      }
    }
    // 4 Corner Pockets
    for (final p in pockets) {
      canvas.drawCircle(Offset(p.dx * s, p.dy * s), pocketRadius * s, Paint()..color = const Color(0xFF141010));
    }

    // Pull-Back Aim Trajectory Guide
    if (dragStart != null && dragCurrent != null) {
      final vec = dragStart! - dragCurrent!;
      if (vec.distance > 12) {
        final origin = Offset(strikerPos.dx * s, strikerPos.dy * s);
        final dir = vec / vec.distance;
        final guideEnd = origin + dir * math.min(vec.distance * 1.45, s * 0.42);
        canvas.drawLine(
          origin,
          guideEnd,
          Paint()
            ..color = const Color(0xFF00B0FF)
            ..strokeWidth = 2.6
            ..strokeCap = StrokeCap.round,
        );
        canvas.drawCircle(guideEnd, 4.5, Paint()..color = const Color(0xFF00E5FF));
      }
    }

    // Discs & Striker
    for (final d in discs) {
      if (d.pocketed) continue;
      final c = Offset(d.x * s, d.y * s);
      final r = d.radius * s;
      canvas.drawCircle(c + const Offset(1.5, 2), r, Paint()..color = Colors.black26);
      Color fill;
      Color ring;
      switch (d.kind) {
        case _CarromPieceKind.white:
          fill = const Color(0xFFFFF8E1);
          ring = const Color(0xFFD7CCC8);
          break;
        case _CarromPieceKind.black:
          fill = const Color(0xFF212121);
          ring = const Color(0xFF616161);
          break;
        case _CarromPieceKind.queen:
          fill = const Color(0xFFD81B60);
          ring = const Color(0xFFFFD54F);
          break;
        case _CarromPieceKind.striker:
          fill = const Color(0xFF00BFA5);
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
    }
  }

  @override
  bool shouldRepaint(covariant _CarromBoardPainter old) => true;
}

// ============================================================================
// 2. ROYAL LUDO BOARD (4-COLOR TRACK + DICE + AI BOT)
// ============================================================================
class _RoyalLudoArena extends StatefulWidget {
  final ValueChanged<bool> onMatchFinished;

  const _RoyalLudoArena({required this.onMatchFinished});

  @override
  State<_RoyalLudoArena> createState() => _RoyalLudoArenaState();
}

class _RoyalLudoArenaState extends State<_RoyalLudoArena> {
  // 52 outer clockwise squares mapped in 15x15 grid coordinates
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

  // Progress index -1 = yard, 0..50 = outer track relative to player start, 51..55 = home lane, 56 = finished home
  List<int> _redTokens = [-1, -1, -1, -1];
  List<int> _yellowTokens = [-1, -1, -1, -1];
  bool _redTurn = true;
  int? _dice;
  bool _waitingMove = false;
  bool _ended = false;
  String _status = 'Your Turn (Red) • Roll Dice! 🎲';

  static const Set<int> _safeGlobalIndices = {0, 8, 13, 21, 26, 34, 39, 47};

  void _resetLudo() {
    setState(() {
      _redTokens = [-1, -1, -1, -1];
      _yellowTokens = [-1, -1, -1, -1];
      _redTurn = true;
      _dice = null;
      _waitingMove = false;
      _ended = false;
      _status = 'Your Turn (Red) • Roll Dice! 🎲';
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

  void _rollDice() {
    if (_ended || _waitingMove || !_redTurn) return;
    final roll = 1 + math.Random().nextInt(6);
    final movable = _movableIndices(_redTokens, roll);
    setState(() {
      _dice = roll;
      if (movable.isEmpty) {
        _status = 'Rolled $roll • No moves. Switching to AI...';
        _redTurn = false;
        Future.delayed(const Duration(milliseconds: 700), _aiTurn);
      } else if (movable.length == 1) {
        _waitingMove = true;
        _moveToken(true, movable.first);
      } else {
        _waitingMove = true;
        _status = 'Rolled $roll! Tap a highlighted Red token to move.';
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
      _status = redWon ? '🏆 Red Crowned Royal Ludo Champion!' : '🤖 AI (Yellow) reached Home first!';
      widget.onMatchFinished(redWon);
      setState(() {});
      return;
    }

    final bonusTurn = roll == 6 || captured || next == 56;
    if (isRed) {
      if (bonusTurn) {
        _redTurn = true;
        _status = captured
            ? '💥 Captured AI token! Bonus Dice Roll!'
            : '🎯 Bonus Roll (${roll == 6 ? "Rolled 6" : "Home!"})!';
      } else {
        _redTurn = false;
        _status = '🤖 AI (Yellow) rolling...';
        Future.delayed(const Duration(milliseconds: 700), _aiTurn);
      }
    } else {
      if (bonusTurn) {
        Future.delayed(const Duration(milliseconds: 700), _aiTurn);
      } else {
        _redTurn = true;
        _status = 'Your Turn (Red) • Roll Dice!';
      }
    }
    setState(() {});
  }

  void _aiTurn() {
    if (!mounted || _ended || _redTurn) return;
    final roll = 1 + math.Random().nextInt(6);
    final movable = _movableIndices(_yellowTokens, roll);
    setState(() => _dice = roll);
    if (movable.isEmpty) {
      _redTurn = true;
      _status = 'AI rolled $roll (No move). Your Turn!';
      setState(() {});
      return;
    }
    // Prefer furthest token or entering board
    movable.sort((a, b) => _yellowTokens[b].compareTo(_yellowTokens[a]));
    Future.delayed(const Duration(milliseconds: 520), () {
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
      return Offset(isRed ? 7.5 : 7.5, isRed ? 8.1 : 6.9);
    }
    if (progress >= 51) {
      final step = progress - 50; // 1..5
      return isRed
          ? Offset(7.5, (14 - step) + 0.5)
          : Offset(7.5, step + 0.5);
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
            Text('🔴 You Home: $redFinished/4', style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 12)),
            TextButton.icon(
              onPressed: _resetLudo,
              icon: const Icon(Icons.refresh_rounded, size: 16, color: Colors.cyanAccent),
              label: const Text('New Match', style: TextStyle(color: Colors.cyanAccent, fontSize: 12)),
            ),
            Text('🟡 AI Home: $yellowFinished/4', style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold, fontSize: 12)),
          ],
        ),
        Text(_status, style: const TextStyle(color: Colors.white70, fontSize: 11.5), textAlign: TextAlign.center),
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
                        painter: _LudoBoardPainter(),
                      ),
                      for (int i = 0; i < 4; i++) ...[
                        _buildTokenWidget(isRed: true, idx: i, cell: cell, movable: redMovable.contains(i)),
                        _buildTokenWidget(isRed: false, idx: i, cell: cell, movable: false),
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
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: _redTurn && !_waitingMove ? Colors.redAccent : Colors.white12,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              ),
              onPressed: (_redTurn && !_waitingMove && !_ended) ? _rollDice : null,
              icon: const Icon(Icons.casino_rounded),
              label: Text(
                _dice == null ? 'Roll Dice' : 'Dice: 🎲 $_dice',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTokenWidget({
    required bool isRed,
    required int idx,
    required double cell,
    required bool movable,
  }) {
    final pos = _tokenGridPos(isRed, idx, isRed ? _redTokens[idx] : _yellowTokens[idx]);
    final tokenSize = cell * 0.78;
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
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isRed ? const Color(0xFFE53935) : const Color(0xFFFBC02D),
            border: Border.all(
              color: movable ? Colors.cyanAccent : Colors.white,
              width: movable ? 2.6 : 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: movable ? Colors.cyanAccent : Colors.black54,
                blurRadius: movable ? 8 : 3,
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Text(
            '${idx + 1}',
            style: TextStyle(
              color: isRed ? Colors.white : Colors.black,
              fontSize: tokenSize * 0.44,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }
}

class _LudoBoardPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    final cell = side / 15.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, side, side), const Radius.circular(10)),
      Paint()..color = const Color(0xFFFDFBF7),
    );
    // 4 Corner Yards
    void yard(int gx, int gy, Color color) {
      canvas.drawRect(Rect.fromLTWH(gx * cell, gy * cell, 6 * cell, 6 * cell), Paint()..color = color);
      canvas.drawRect(
        Rect.fromLTWH((gx + 0.8) * cell, (gy + 0.8) * cell, 4.4 * cell, 4.4 * cell),
        Paint()..color = Colors.white,
      );
    }

    yard(0, 0, const Color(0xFF43A047)); // Green
    yard(9, 0, const Color(0xFFFBC02D)); // Yellow
    yard(0, 9, const Color(0xFFE53935)); // Red
    yard(9, 9, const Color(0xFF1E88E5)); // Blue

    // Home Stretch Lanes
    for (int i = 1; i <= 5; i++) {
      canvas.drawRect(Rect.fromLTWH(7 * cell, (14 - i) * cell, cell, cell), Paint()..color = const Color(0xFFE53935).withValues(alpha: 0.72));
      canvas.drawRect(Rect.fromLTWH(7 * cell, i * cell, cell, cell), Paint()..color = const Color(0xFFFBC02D).withValues(alpha: 0.72));
      canvas.drawRect(Rect.fromLTWH(i * cell, 7 * cell, cell, cell), Paint()..color = const Color(0xFF43A047).withValues(alpha: 0.72));
      canvas.drawRect(Rect.fromLTWH((14 - i) * cell, 7 * cell, cell, cell), Paint()..color = const Color(0xFF1E88E5).withValues(alpha: 0.72));
    }

    // Start Squares
    canvas.drawRect(Rect.fromLTWH(6 * cell, 13 * cell, cell, cell), Paint()..color = const Color(0xFFE53935));
    canvas.drawRect(Rect.fromLTWH(8 * cell, 1 * cell, cell, cell), Paint()..color = const Color(0xFFFBC02D));
    canvas.drawRect(Rect.fromLTWH(1 * cell, 6 * cell, cell, cell), Paint()..color = const Color(0xFF43A047));
    canvas.drawRect(Rect.fromLTWH(13 * cell, 8 * cell, cell, cell), Paint()..color = const Color(0xFF1E88E5));

    // Center 4-color Finish Home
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

    // Crisp grid lines on track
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
