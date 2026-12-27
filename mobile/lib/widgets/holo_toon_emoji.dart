import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Metadata for all holographic animated Cat & Mouse cartoon reactions.
class HoloToonSpec {
  final String code;
  final String id;
  final String label;
  final String subtitle;
  final Color glowColor;

  const HoloToonSpec({
    required this.code,
    required this.id,
    required this.label,
    required this.subtitle,
    required this.glowColor,
  });
}

const List<HoloToonSpec> kHoloToonSpecs = [
  HoloToonSpec(
    code: 'HOLO:chase',
    id: 'holo_toon_chase',
    label: 'Tom & Jerry',
    subtitle: 'Cheese Chase',
    glowColor: Color(0xFF00E5FF),
  ),
  HoloToonSpec(
    code: 'HOLO:run',
    id: 'holo_toon_run',
    label: 'Running',
    subtitle: 'Turbo Dash',
    glowColor: Color(0xFF18FFFF),
  ),
  HoloToonSpec(
    code: 'HOLO:dance',
    id: 'holo_toon_dance',
    label: 'Dance',
    subtitle: 'Party Groove',
    glowColor: Color(0xFFAA00FF),
  ),
  HoloToonSpec(
    code: 'HOLO:love',
    id: 'holo_toon_love',
    label: 'Love',
    subtitle: 'Heart Eyes',
    glowColor: Color(0xFFFF4081),
  ),
  HoloToonSpec(
    code: 'HOLO:kiss',
    id: 'holo_toon_kiss',
    label: 'Kissing',
    subtitle: 'Flying Kiss',
    glowColor: Color(0xFFFF1744),
  ),
  HoloToonSpec(
    code: 'HOLO:angry',
    id: 'holo_toon_angry',
    label: 'Angry',
    subtitle: 'Ear Steam',
    glowColor: Color(0xFFFF6D00),
  ),
  HoloToonSpec(
    code: 'HOLO:think',
    id: 'holo_toon_think',
    label: 'Thinking',
    subtitle: 'Idea Spark',
    glowColor: Color(0xFF40C4FF),
  ),
  HoloToonSpec(
    code: 'HOLO:laugh',
    id: 'holo_toon_laugh',
    label: 'Haha LOL',
    subtitle: 'Tears Bounce',
    glowColor: Color(0xFFFFD54F),
  ),
  HoloToonSpec(
    code: 'HOLO:bonk',
    id: 'holo_toon_bonk',
    label: 'Dizzy',
    subtitle: 'Orbit Stars',
    glowColor: Color(0xFF64FFDA),
  ),
];

HoloToonSpec resolveHoloToonSpec(String raw) {
  final clean = raw.trim().toLowerCase();
  for (final s in kHoloToonSpecs) {
    if (s.code.toLowerCase() == clean || s.id == clean || s.code.substring(5) == clean) {
      return s;
    }
  }
  return kHoloToonSpecs.first;
}

/// Self-animating 60fps holographic Cat & Mouse widget (for stage or standalone).
class HoloToonEmoji extends StatefulWidget {
  final String code;
  final double size;
  final double zoomScale;
  final Animation<double>? externalProgress;

  const HoloToonEmoji({
    super.key,
    required this.code,
    this.size = 64,
    this.zoomScale = 1.28,
    this.externalProgress,
  });

  @override
  State<HoloToonEmoji> createState() => _HoloToonEmojiState();
}

class _HoloToonEmojiState extends State<HoloToonEmoji> with SingleTickerProviderStateMixin {
  AnimationController? _ownCtrl;

  @override
  void initState() {
    super.initState();
    if (widget.externalProgress == null) {
      _ownCtrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1400),
      )..repeat();
    }
  }

  @override
  void dispose() {
    _ownCtrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spec = resolveHoloToonSpec(widget.code);
    final anim = widget.externalProgress ?? _ownCtrl!;
    return RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: AnimatedBuilder(
          animation: anim,
          builder: (_, _) => CustomPaint(
            painter: _HoloToonPainter(
              kind: spec.code.substring(5),
              glowColor: spec.glowColor,
              t: anim.value,
              zoomScale: widget.zoomScale,
            ),
          ),
        ),
      ),
    );
  }
}

class _HoloToonPainter extends CustomPainter {
  final String kind;
  final Color glowColor;
  final double t;
  final double zoomScale;

  const _HoloToonPainter({
    required this.kind,
    required this.glowColor,
    required this.t,
    this.zoomScale = 1.28,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final phase = t * math.pi * 2;
    final floatY = math.sin(phase) * (h * 0.032);

    // 1. Volumetric Hologram Emitter Base + Upward Beam Cone
    _drawHologramProjector(canvas, size, phase);

    // 2. Character Scene zoomed cleanly inside the DP frame with 3D holographic bobbing
    canvas.save();
    canvas.translate(w * 0.5, h * 0.50 + floatY);
    canvas.scale(zoomScale);
    canvas.translate(-w * 0.5, -h * 0.50);
    switch (kind) {
      case 'chase':
        _paintChaseScene(canvas, size, phase);
        break;
      case 'run':
        _paintTurboRunScene(canvas, size, phase);
        break;
      case 'dance':
        _paintDanceScene(canvas, size, phase);
        break;
      case 'angry':
        _paintAngryScene(canvas, size, phase);
        break;
      case 'think':
        _paintThinkingScene(canvas, size, phase);
        break;
      case 'love':
        _paintLoveScene(canvas, size, phase);
        break;
      case 'kiss':
        _paintKissScene(canvas, size, phase);
        break;
      case 'laugh':
        _paintLaughScene(canvas, size, phase);
        break;
      case 'bonk':
      default:
        _paintDizzyScene(canvas, size, phase);
        break;
    }
    canvas.restore();

    // 3. Animated Hologram Scanline Sweep + Orbiting Light Particles
    _drawHologramScanSweep(canvas, size, phase, w, h);
  }

  void _drawHologramProjector(Canvas canvas, Size size, double phase) {
    final w = size.width;
    final h = size.height;
    final baseCenter = Offset(w * 0.5, h * 0.90);

    // Cone rising from projector disc
    final conePath = Path()
      ..moveTo(w * 0.24, h * 0.90)
      ..lineTo(w * 0.07, h * 0.14)
      ..lineTo(w * 0.93, h * 0.14)
      ..lineTo(w * 0.76, h * 0.90)
      ..close();
    final conePaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [
          glowColor.withValues(alpha: 0.34),
          glowColor.withValues(alpha: 0.10),
          glowColor.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawPath(conePath, conePaint);

    // Double glowing holo emitter ring at feet
    final outerRect = Rect.fromCenter(center: baseCenter, width: w * 0.68, height: h * 0.14);
    final pulse = 0.75 + 0.25 * math.sin(phase * 2);
    canvas.drawOval(
      outerRect,
      Paint()
        ..color = glowColor.withValues(alpha: 0.24 * pulse)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.06),
    );
    canvas.drawOval(
      outerRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.2, w * 0.022)
        ..color = glowColor.withValues(alpha: 0.85 * pulse),
    );
    final innerRect = Rect.fromCenter(center: baseCenter, width: w * 0.44, height: h * 0.08);
    canvas.drawOval(
      innerRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.9, w * 0.014)
        ..color = Colors.white.withValues(alpha: 0.75 * pulse),
    );
  }

  void _drawHologramScanSweep(Canvas canvas, Size size, double phase, double w, double h) {
    final sweepY = h * (0.14 + 0.74 * ((math.sin(phase) * 0.5) + 0.5));
    final band = Rect.fromLTWH(w * 0.08, sweepY - h * 0.04, w * 0.84, h * 0.08);
    canvas.drawRect(
      band,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            glowColor.withValues(alpha: 0.0),
            Colors.white.withValues(alpha: 0.26),
            glowColor.withValues(alpha: 0.0),
          ],
        ).createShader(band),
    );

    // Subtle crisp horizontal holo scanlines
    final linePaint = Paint()
      ..color = glowColor.withValues(alpha: 0.14)
      ..strokeWidth = math.max(0.6, h * 0.008);
    for (var i = 1; i <= 7; i++) {
      final y = h * (0.16 + i * 0.095);
      canvas.drawLine(Offset(w * 0.12, y), Offset(w * 0.88, y), linePaint);
    }

    // Orbiting hologram sparkles
    for (var i = 0; i < 4; i++) {
      final a = phase + i * (math.pi / 2);
      final px = w * 0.5 + math.cos(a) * w * 0.36;
      final py = h * 0.50 + math.sin(a * 1.3) * h * 0.26;
      canvas.drawCircle(
        Offset(px, py),
        math.max(1.2, w * 0.02),
        Paint()..color = (i.isEven ? Colors.white : glowColor).withValues(alpha: 0.85),
      );
    }
  }

  // --- Shared Painterly Cel-Shaded Cat Head & Body Helper ---
  void _drawCatHead(
    Canvas canvas,
    Offset center,
    double r, {
    double tilt = 0.0,
    String expr = 'happy',
    double phase = 0.0,
    Color coatLight = const Color(0xFF8AA4C8),
    Color coatDark = const Color(0xFF3E5577),
  }) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(tilt);

    final earFlutter = expr == 'angry' ? math.sin(phase * 4) * 0.08 : math.sin(phase * 2) * 0.04;

    // Left & Right pointed ears
    for (final side in [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(side * r * 0.54, -r * 0.62);
      canvas.rotate(side * (0.34 + earFlutter));
      final earOuter = Path()
        ..moveTo(-r * 0.26, r * 0.18)
        ..quadraticBezierTo(0, -r * 0.66, r * 0.26, r * 0.18)
        ..close();
      canvas.drawPath(earOuter, Paint()..color = coatDark);
      final earInner = Path()
        ..moveTo(-r * 0.13, r * 0.10)
        ..quadraticBezierTo(0, -r * 0.42, r * 0.13, r * 0.10)
        ..close();
      canvas.drawPath(earInner, Paint()..color = const Color(0xFFF48FB1));
      canvas.restore();
    }

    // Cheek fur tufts + round head with 3D radial shading
    final headPath = Path()
      ..addOval(Rect.fromCenter(center: Offset.zero, width: r * 2.08, height: r * 1.84));
    canvas.drawPath(
      headPath,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.32, -0.38),
          radius: 1.0,
          colors: [coatLight, const Color(0xFF5D7699), coatDark],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: r * 1.1)),
    );
    // Holographic rim highlight
    canvas.drawPath(
      headPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.0, r * 0.05)
        ..color = glowColor.withValues(alpha: 0.72),
    );

    // Cheek fur points
    for (final side in [-1.0, 1.0]) {
      final tuft = Path()
        ..moveTo(side * r * 0.94, r * 0.02)
        ..lineTo(side * r * 1.18, r * 0.14)
        ..lineTo(side * r * 0.96, r * 0.30)
        ..close();
      canvas.drawPath(tuft, Paint()..color = coatDark);
    }

    // Cream-white muzzle & forehead blaze
    canvas.drawOval(
      Rect.fromCenter(center: Offset(0, r * 0.32), width: r * 1.38, height: r * 0.86),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white, Color(0xFFE3EAF4)],
        ).createShader(Rect.fromCircle(center: Offset(0, r * 0.3), radius: r * 0.7)),
    );

    // Expressive eyes
    _drawCatEyes(canvas, r, expr, phase);

    // Glossy pink/red cartoon nose
    canvas.drawOval(
      Rect.fromCenter(center: Offset(0, r * 0.18), width: r * 0.30, height: r * 0.21),
      Paint()..color = expr == 'angry' ? const Color(0xFFFF1744) : const Color(0xFFFF5277),
    );
    canvas.drawCircle(Offset(-r * 0.05, r * 0.14), r * 0.05, Paint()..color = Colors.white.withValues(alpha: 0.85));

    // Mouth by expression
    final mouthPaint = Paint()
      ..color = const Color(0xFF2B1B2E)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.1, r * 0.06)
      ..strokeCap = StrokeCap.round;

    if (expr == 'laugh' || expr == 'dance') {
      final openMouth = Path()
        ..moveTo(-r * 0.38, r * 0.38)
        ..quadraticBezierTo(0, r * 0.92, r * 0.38, r * 0.38)
        ..close();
      canvas.drawPath(openMouth, Paint()..color = const Color(0xFF7B112C));
      canvas.drawOval(
        Rect.fromCenter(center: Offset(0, r * 0.56), width: r * 0.32, height: r * 0.16),
        Paint()..color = const Color(0xFFFF6E8C),
      );
      canvas.drawPath(openMouth, mouthPaint);
    } else if (expr == 'angry') {
      final gritted = Path()
        ..addRRect(RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(0, r * 0.46), width: r * 0.62, height: r * 0.24),
          Radius.circular(r * 0.09),
        ));
      canvas.drawPath(gritted, Paint()..color = Colors.white);
      canvas.drawPath(gritted, mouthPaint);
      canvas.drawLine(Offset(-r * 0.15, r * 0.34), Offset(-r * 0.15, r * 0.58), mouthPaint);
      canvas.drawLine(Offset(r * 0.15, r * 0.34), Offset(r * 0.15, r * 0.58), mouthPaint);
    } else if (expr == 'kiss') {
      // Puckered cartoon kiss lips
      canvas.drawOval(
        Rect.fromCenter(center: Offset(r * 0.08, r * 0.42), width: r * 0.26, height: r * 0.22),
        Paint()..color = const Color(0xFFFF1744),
      );
      canvas.drawCircle(Offset(r * 0.04, r * 0.38), r * 0.04, Paint()..color = Colors.white);
    } else {
      // Classic curved "w" cat smile
      final smile = Path()
        ..moveTo(-r * 0.28, r * 0.36)
        ..quadraticBezierTo(-r * 0.14, r * 0.50, 0, r * 0.36)
        ..quadraticBezierTo(r * 0.14, r * 0.50, r * 0.28, r * 0.36);
      canvas.drawPath(smile, mouthPaint);
    }

    // Animated whiskers
    final whiskWiggle = math.sin(phase * 3) * r * 0.06;
    final whiskPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.92)
      ..strokeWidth = math.max(0.8, r * 0.032)
      ..strokeCap = StrokeCap.round;
    for (final side in [-1.0, 1.0]) {
      for (var j = -1; j <= 1; j++) {
        canvas.drawLine(
          Offset(side * r * 0.42, r * (0.24 + j * 0.10)),
          Offset(side * r * 1.18, r * (0.18 + j * 0.15) + whiskWiggle * j),
          whiskPaint,
        );
      }
    }

    canvas.restore();
  }

  void _drawCatEyes(Canvas canvas, double r, String expr, double phase) {
    final eyeY = -r * 0.14;
    final eyeX = r * 0.34;
    final eyeW = r * 0.44;
    final eyeH = r * 0.56;

    if (expr == 'love') {
      final beat = 1.0 + 0.18 * math.sin(phase * 2).abs();
      for (final side in [-1.0, 1.0]) {
        _drawMiniHeart(canvas, Offset(side * eyeX, eyeY), r * 0.26 * beat, const Color(0xFFFF1744));
      }
      return;
    }

    if (expr == 'laugh') {
      final archPaint = Paint()
        ..color = const Color(0xFF1A2233)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.4, r * 0.08)
        ..strokeCap = StrokeCap.round;
      for (final side in [-1.0, 1.0]) {
        final p = Path()
          ..moveTo(side * eyeX - r * 0.18, eyeY + r * 0.04)
          ..quadraticBezierTo(side * eyeX, eyeY - r * 0.20, side * eyeX + r * 0.18, eyeY + r * 0.04);
        canvas.drawPath(p, archPaint);
      }
      return;
    }

    for (final side in [-1.0, 1.0]) {
      final center = Offset(side * eyeX, eyeY);
      if (expr == 'kiss' && side > 0) {
        // Playful wink eye
        final wink = Path()
          ..moveTo(center.dx - r * 0.16, center.dy)
          ..quadraticBezierTo(center.dx, center.dy - r * 0.16, center.dx + r * 0.16, center.dy);
        canvas.drawPath(
          wink,
          Paint()
            ..color = const Color(0xFF1A2233)
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1.4, r * 0.08)
            ..strokeCap = StrokeCap.round,
        );
        continue;
      }

      // Glossy yellow-green classic cat sclera + dark pupil
      final rect = Rect.fromCenter(center: center, width: eyeW, height: eyeH);
      canvas.drawOval(rect, Paint()..color = const Color(0xFFFFF59D));
      canvas.drawOval(
        rect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.9, r * 0.04)
          ..color = const Color(0xFF1C2838),
      );

      if (expr == 'bonk') {
        // Dizzy rotating swirl pupils
        final sw = Offset(math.cos(phase * 3) * r * 0.07, math.sin(phase * 3) * r * 0.07);
        canvas.drawCircle(center + sw, r * 0.09, Paint()..color = const Color(0xFF151922));
      } else {
        final lookShift = expr == 'think'
            ? Offset(r * 0.05, -r * 0.10 + math.sin(phase) * r * 0.03)
            : Offset(math.sin(phase) * r * 0.05, expr == 'angry' ? r * 0.04 : 0.0);
        canvas.drawOval(
          Rect.fromCenter(center: center + lookShift, width: r * 0.18, height: r * 0.28),
          Paint()..color = const Color(0xFF101824),
        );
        canvas.drawCircle(
          center + lookShift + Offset(-r * 0.04, -r * 0.07),
          r * 0.055,
          Paint()..color = Colors.white,
        );
      }

      if (expr == 'angry') {
        // Sharp furrowed angry brow
        canvas.drawLine(
          Offset(center.dx - side * r * 0.22, eyeY - r * 0.34),
          Offset(center.dx + side * r * 0.20, eyeY - r * 0.16),
          Paint()
            ..color = const Color(0xFF1B2432)
            ..strokeWidth = math.max(1.8, r * 0.10)
            ..strokeCap = StrokeCap.round,
        );
      } else if (expr == 'think') {
        // Curious raised arch on left brow + flat squinting right brow
        canvas.drawLine(
          Offset(center.dx - r * 0.18, side < 0 ? eyeY - r * 0.36 : eyeY - r * 0.26),
          Offset(center.dx + r * 0.18, side < 0 ? eyeY - r * 0.40 : eyeY - r * 0.28),
          Paint()
            ..color = const Color(0xFF1B2432)
            ..strokeWidth = math.max(1.5, r * 0.08)
            ..strokeCap = StrokeCap.round,
        );
      }
    }
  }

  // --- Shared Painterly Chestnut Mouse Character ---
  void _drawMouse(Canvas canvas, Offset center, double r, double phase, {bool holdingCheese = false, double tilt = 0.0}) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(tilt);

    // Wiggling pink-tan curly tail behind
    final tailSwing = math.sin(phase * 3) * r * 0.28;
    final tail = Path()
      ..moveTo(-r * 0.55, r * 0.25)
      ..quadraticBezierTo(-r * 1.15, r * 0.05 + tailSwing, -r * 1.05, -r * 0.45 + tailSwing);
    canvas.drawPath(
      tail,
      Paint()
        ..color = const Color(0xFFF48FB1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.4, r * 0.10)
        ..strokeCap = StrokeCap.round,
    );

    // Round oversized mouse ears
    for (final side in [-1.0, 1.0]) {
      final ec = Offset(side * r * 0.56, -r * 0.56);
      canvas.drawCircle(ec, r * 0.42, Paint()..color = const Color(0xFF8D4E27));
      canvas.drawCircle(ec, r * 0.27, Paint()..color = const Color(0xFFF8BBD0));
    }

    // Chestnut head + tan muzzle
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: r * 1.56, height: r * 1.38),
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.3, -0.35),
          colors: [Color(0xFFD68D58), Color(0xFFA05B2E), Color(0xFF6B3919)],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: r)),
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(r * 0.14, r * 0.24), width: r * 1.04, height: r * 0.66),
      Paint()..color = const Color(0xFFFFE0B2),
    );

    // Sparkling eyes + cheeky smile + button nose
    for (final x in [-r * 0.16, r * 0.26]) {
      canvas.drawOval(Rect.fromCenter(center: Offset(x, -r * 0.10), width: r * 0.26, height: r * 0.34), Paint()..color = Colors.white);
      canvas.drawCircle(Offset(x + r * 0.03, -r * 0.08), r * 0.09, Paint()..color = Colors.black);
      canvas.drawCircle(Offset(x, -r * 0.13), r * 0.035, Paint()..color = Colors.white);
    }
    canvas.drawCircle(Offset(r * 0.48, r * 0.10), r * 0.13, Paint()..color = const Color(0xFF3E2723));
    canvas.drawArc(
      Rect.fromCenter(center: Offset(r * 0.14, r * 0.26), width: r * 0.46, height: r * 0.26),
      0.1,
      2.6,
      false,
      Paint()
        ..color = const Color(0xFF4E260E)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.0, r * 0.06),
    );

    if (holdingCheese) {
      final cheese = Path()
        ..moveTo(r * 0.42, r * 0.52)
        ..lineTo(r * 1.24, r * 0.22)
        ..lineTo(r * 1.12, r * 0.80)
        ..close();
      canvas.drawPath(cheese, Paint()..color = const Color(0xFFFFD54F));
      canvas.drawPath(
        cheese,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.8, r * 0.05)
          ..color = const Color(0xFFFF8F00),
      );
      canvas.drawCircle(Offset(r * 0.88, r * 0.50), r * 0.08, Paint()..color = const Color(0xFFFFA000));
    }
    canvas.restore();
  }

  // --- 8 Distinct Animated Scenes ---
  void _paintChaseScene(Canvas canvas, Size size, double phase) {
    final w = size.width;
    final h = size.height;
    final dash = math.sin(phase) * w * 0.07;

    // Motion wind streaks
    final wind = Paint()
      ..color = Colors.white.withValues(alpha: 0.48)
      ..strokeWidth = math.max(1.0, w * 0.018)
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 3; i++) {
      final sx = ((t * 1.4 + i * 0.33) % 1.0) * w * 0.45;
      final sy = h * (0.34 + i * 0.14);
      canvas.drawLine(Offset(w * 0.10 + sx * 0.4, sy), Offset(w * 0.28 + sx * 0.4, sy), wind);
    }

    // Cycling spinning legs behind Cat
    _drawSpinningRunLegs(canvas, Offset(w * 0.32 + dash, h * 0.72), w * 0.12, phase * 2);
    // Outstretched white-gloved paw reaching for Mouse
    canvas.drawLine(
      Offset(w * 0.38 + dash, h * 0.50),
      Offset(w * 0.55 + dash, h * 0.47 + math.sin(phase * 2) * h * 0.03),
      Paint()
        ..color = const Color(0xFF5D7699)
        ..strokeWidth = math.max(3.0, w * 0.065)
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(Offset(w * 0.56 + dash, h * 0.47 + math.sin(phase * 2) * h * 0.03), w * 0.055, Paint()..color = Colors.white);

    // Chasing Cat on left + Dashing Mouse with Cheese on right
    _drawCatHead(canvas, Offset(w * 0.30 + dash, h * 0.44 + (math.sin(phase * 2) * h * 0.04)), w * 0.19, tilt: 0.18, expr: 'angry', phase: phase);
    _drawSpinningRunLegs(canvas, Offset(w * 0.71 + dash * 1.2, h * 0.73), w * 0.08, phase * 2.5);
    _drawMouse(canvas, Offset(w * 0.71 + dash * 1.2, h * 0.54 - (math.cos(phase * 2) * h * 0.05)), w * 0.135, phase, holdingCheese: true, tilt: 0.16);
  }

  void _paintTurboRunScene(Canvas canvas, Size size, double phase) {
    final w = size.width;
    final h = size.height;
    final bob = math.sin(phase * 3).abs() * -h * 0.06;

    // Speed lines
    final sp = Paint()
      ..color = glowColor.withValues(alpha: 0.7)
      ..strokeWidth = math.max(1.2, w * 0.022)
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 4; i++) {
      final lx = w * (0.08 + ((t * 2 + i * 0.25) % 1.0) * 0.35);
      final ly = h * (0.28 + i * 0.14);
      canvas.drawLine(Offset(lx, ly), Offset(lx + w * 0.18, ly), sp);
    }

    _drawSpinningRunLegs(canvas, Offset(w * 0.52, h * 0.72), w * 0.16, phase * 3);
    _drawCatHead(canvas, Offset(w * 0.54, h * 0.45 + bob), w * 0.23, tilt: 0.22, expr: 'happy', phase: phase * 1.8);
  }

  void _paintDanceScene(Canvas canvas, Size size, double phase) {
    final w = size.width;
    final h = size.height;
    final sway = math.sin(phase) * 0.18;
    final hop = -math.sin(phase * 2).abs() * h * 0.08;

    // Disco arms waving
    final armPaint = Paint()
      ..color = const Color(0xFF5D7699)
      ..strokeWidth = math.max(3.0, w * 0.07)
      ..strokeCap = StrokeCap.round;
    final lHand = Offset(w * 0.22, h * 0.36 + math.sin(phase) * h * 0.10);
    final rHand = Offset(w * 0.78, h * 0.36 - math.sin(phase) * h * 0.10);
    canvas.drawLine(Offset(w * 0.42, h * 0.56 + hop), lHand, armPaint);
    canvas.drawLine(Offset(w * 0.58, h * 0.56 + hop), rHand, armPaint);
    canvas.drawCircle(lHand, w * 0.055, Paint()..color = Colors.white);
    canvas.drawCircle(rHand, w * 0.055, Paint()..color = Colors.white);

    // Grooving Cat torso + head
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.5, h * 0.65 + hop), width: w * 0.28, height: h * 0.26),
      Paint()..color = const Color(0xFF5D7699),
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.5, h * 0.66 + hop), width: w * 0.17, height: h * 0.20),
      Paint()..color = Colors.white,
    );
    _drawCatHead(canvas, Offset(w * 0.5, h * 0.42 + hop), w * 0.21, tilt: sway, expr: 'dance', phase: phase);

    // Sidekick Mouse dancing + floating music notes
    _drawMouse(canvas, Offset(w * 0.79, h * 0.65 - hop * 0.7), w * 0.10, phase, tilt: -sway);
    _drawMusicNote(canvas, Offset(w * 0.20, h * (0.24 - (t * 0.12))), w * 0.09, const Color(0xFFFFD54F));
    _drawMusicNote(canvas, Offset(w * 0.80, h * (0.22 - ((t + 0.5) % 1.0) * 0.12)), w * 0.08, glowColor);
  }

  void _paintAngryScene(Canvas canvas, Size size, double phase) {
    final w = size.width;
    final h = size.height;
    final shakeX = math.sin(phase * 6) * w * 0.028;

    // White cartoon steam clouds puffing out of both ears
    for (final side in [-1.0, 1.0]) {
      final puffT = (t * 1.8 + (side > 0 ? 0.5 : 0.0)) % 1.0;
      final px = w * 0.5 + side * w * (0.24 + puffT * 0.18);
      final py = h * (0.30 - puffT * 0.18);
      final rad = w * (0.045 + puffT * 0.06);
      canvas.drawCircle(
        Offset(px, py),
        rad,
        Paint()..color = Colors.white.withValues(alpha: (1.0 - puffT) * 0.88),
      );
      canvas.drawCircle(
        Offset(px + side * w * 0.04, py - h * 0.03),
        rad * 0.72,
        Paint()..color = const Color(0xFFFF8A65).withValues(alpha: (1.0 - puffT) * 0.7),
      );
    }

    _drawCatHead(
      canvas,
      Offset(w * 0.5 + shakeX, h * 0.50),
      w * 0.25,
      tilt: math.sin(phase * 4) * 0.08,
      expr: 'angry',
      phase: phase,
      coatLight: const Color(0xFFFF7043),
      coatDark: const Color(0xFFB71C1C),
    );
  }

  void _paintThinkingScene(Canvas canvas, Size size, double phase) {
    final w = size.width;
    final h = size.height;
    final headTilt = -0.10 + math.sin(phase) * 0.05;

    // Animated rising thought circles leading to pulsing golden lightbulb
    final bulbPulse = 0.72 + 0.28 * math.sin(phase * 2).abs();
    canvas.drawCircle(Offset(w * 0.70, h * 0.34), w * 0.026, Paint()..color = Colors.white.withValues(alpha: 0.75));
    canvas.drawCircle(Offset(w * 0.76, h * 0.26), w * 0.036, Paint()..color = Colors.white.withValues(alpha: 0.85));
    final bulbCenter = Offset(w * 0.79, h * 0.16);
    canvas.drawCircle(
      bulbCenter,
      w * 0.12 * bulbPulse,
      Paint()
        ..color = const Color(0xFFFFD54F).withValues(alpha: 0.45 * bulbPulse)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.05),
    );
    canvas.drawCircle(bulbCenter, w * 0.068, Paint()..color = const Color(0xFFFFEB3B));
    canvas.drawRect(
      Rect.fromCenter(center: bulbCenter + Offset(0, w * 0.072), width: w * 0.052, height: w * 0.036),
      Paint()..color = const Color(0xFFCFD8DC),
    );

    _drawCatHead(canvas, Offset(w * 0.46, h * 0.50), w * 0.23, tilt: headTilt, expr: 'think', phase: phase);

    // Gloved paw raised touching chin in thinking pose
    final tapChin = math.sin(phase * 2) * h * 0.015;
    canvas.drawLine(
      Offset(w * 0.34, h * 0.76),
      Offset(w * 0.46, h * 0.65 + tapChin),
      Paint()
        ..color = const Color(0xFF5D7699)
        ..strokeWidth = math.max(2.6, w * 0.065)
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(Offset(w * 0.47, h * 0.64 + tapChin), w * 0.055, Paint()..color = Colors.white);
  }

  void _paintLoveScene(Canvas canvas, Size size, double phase) {
    final w = size.width;
    final h = size.height;
    final tilt = math.sin(phase) * 0.12;

    // Floating holographic hearts rising around character
    for (var i = 0; i < 3; i++) {
      final ht = (t + i * 0.33) % 1.0;
      final hx = w * (0.20 + i * 0.30) + math.sin(ht * math.pi * 2) * w * 0.05;
      final hy = h * (0.65 - ht * 0.52);
      _drawMiniHeart(canvas, Offset(hx, hy), w * 0.065, const Color(0xFFFF4081).withValues(alpha: 1.0 - ht * 0.7));
    }

    _drawCatHead(canvas, Offset(w * 0.5, h * 0.50), w * 0.24, tilt: tilt, expr: 'love', phase: phase);
  }

  void _paintKissScene(Canvas canvas, Size size, double phase) {
    final w = size.width;
    final h = size.height;
    final lean = math.sin(phase).clamp(-0.2, 1.0) * 0.10;

    _drawCatHead(canvas, Offset(w * 0.42, h * 0.52), w * 0.23, tilt: lean, expr: 'kiss', phase: phase);

    // Soaring flying kiss hearts/lips trajectory
    for (var i = 0; i < 2; i++) {
      final ft = (t + i * 0.45) % 1.0;
      final kx = w * (0.56 + ft * 0.32);
      final ky = h * (0.54 - math.sin(ft * math.pi) * 0.24);
      final ks = w * (0.065 + ft * 0.045);
      _drawMiniHeart(canvas, Offset(kx, ky), ks, const Color(0xFFFF1744).withValues(alpha: 1.0 - ft * 0.45));
    }
  }

  void _paintLaughScene(Canvas canvas, Size size, double phase) {
    final w = size.width;
    final h = size.height;
    final bounce = math.sin(phase * 3).abs() * -h * 0.07;

    _drawCatHead(canvas, Offset(w * 0.5, h * 0.50 + bounce), w * 0.24, tilt: -0.10 + math.sin(phase * 2) * 0.08, expr: 'laugh', phase: phase);
    // Laughing tear drops splashing
    for (final side in [-1.0, 1.0]) {
      final tt = (t * 2) % 1.0;
      final tx = w * (0.5 + side * (0.20 + tt * 0.18));
      final ty = h * (0.44 + tt * 0.20);
      canvas.drawOval(
        Rect.fromCenter(center: Offset(tx, ty), width: w * 0.045, height: w * 0.075),
        Paint()..color = const Color(0xFF40C4FF).withValues(alpha: 1.0 - tt * 0.6),
      );
    }
  }

  void _paintDizzyScene(Canvas canvas, Size size, double phase) {
    final w = size.width;
    final h = size.height;
    final wobble = math.sin(phase * 2) * 0.16;

    _drawCatHead(canvas, Offset(w * 0.5, h * 0.54), w * 0.22, tilt: wobble, expr: 'bonk', phase: phase);
    // 3 Orbiting 3D Golden Stars above head
    for (var i = 0; i < 3; i++) {
      final a = phase + i * (math.pi * 2 / 3);
      final sx = w * 0.5 + math.cos(a) * w * 0.27;
      final sy = h * 0.23 + math.sin(a) * h * 0.06;
      final scale = 0.8 + 0.35 * math.sin(a);
      _drawStar(canvas, Offset(sx, sy), w * 0.065 * scale, const Color(0xFFFFD54F));
    }
  }

  void _drawSpinningRunLegs(Canvas canvas, Offset center, double r, double phase) {
    final blurPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(2.0, r * 0.22)
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Rect.fromCircle(center: center, radius: r), phase, math.pi * 0.85, false, blurPaint);
    canvas.drawArc(Rect.fromCircle(center: center, radius: r * 0.78), phase + math.pi, math.pi * 0.85, false, blurPaint..color = glowColor.withValues(alpha: 0.78));
  }

  void _drawMiniHeart(Canvas canvas, Offset c, double r, Color color) {
    final p = Path()
      ..moveTo(c.dx, c.dy + r * 0.85)
      ..cubicTo(c.dx - r * 1.4, c.dy + r * 0.1, c.dx - r * 0.9, c.dy - r * 0.95, c.dx, c.dy - r * 0.28)
      ..cubicTo(c.dx + r * 0.9, c.dy - r * 0.95, c.dx + r * 1.4, c.dy + r * 0.1, c.dx, c.dy + r * 0.85)
      ..close();
    canvas.drawPath(p, Paint()..color = color);
    canvas.drawCircle(Offset(c.dx - r * 0.28, c.dy - r * 0.22), r * 0.18, Paint()..color = Colors.white.withValues(alpha: 0.65));
  }

  void _drawStar(Canvas canvas, Offset c, double r, Color color) {
    final p = Path();
    for (var i = 0; i < 10; i++) {
      final rad = i.isEven ? r : r * 0.45;
      final a = -math.pi / 2 + i * (math.pi / 5);
      final pt = Offset(c.dx + math.cos(a) * rad, c.dy + math.sin(a) * rad);
      if (i == 0) {
        p.moveTo(pt.dx, pt.dy);
      } else {
        p.lineTo(pt.dx, pt.dy);
      }
    }
    p.close();
    canvas.drawPath(p, Paint()..color = color);
  }

  void _drawMusicNote(Canvas canvas, Offset c, double r, Color color) {
    final p = Paint()..color = color;
    canvas.drawOval(Rect.fromCenter(center: c, width: r * 0.9, height: r * 0.65), p);
    canvas.drawLine(
      Offset(c.dx + r * 0.38, c.dy),
      Offset(c.dx + r * 0.38, c.dy - r * 1.4),
      Paint()
        ..color = color
        ..strokeWidth = math.max(1.2, r * 0.22),
    );
    canvas.drawLine(
      Offset(c.dx + r * 0.38, c.dy - r * 1.4),
      Offset(c.dx + r * 0.95, c.dy - r * 1.15),
      Paint()
        ..color = color
        ..strokeWidth = math.max(1.5, r * 0.28)
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _HoloToonPainter old) =>
      old.t != t || old.kind != kind || old.glowColor != glowColor || old.zoomScale != zoomScale;
}

/// Smooth single-ticker live animated Cat & Mouse Hologram Grid inside the Emoji Picker.
class HoloToonPickerSection extends StatefulWidget {
  final void Function(HoloToonSpec spec) onSelected;

  const HoloToonPickerSection({super.key, required this.onSelected});

  @override
  State<HoloToonPickerSection> createState() => _HoloToonPickerSectionState();
}

class _HoloToonPickerSectionState extends State<HoloToonPickerSection> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: kHoloToonSpecs.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 0.94,
      ),
      itemBuilder: (_, i) {
        final spec = kHoloToonSpecs[i];
        return InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => widget.onSelected(spec),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  spec.glowColor.withValues(alpha: 0.16),
                  const Color(0xFF0E0820),
                ],
              ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: spec.glowColor.withValues(alpha: 0.55)),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                HoloToonEmoji(
                  code: spec.code,
                  size: 62,
                  zoomScale: 1.24,
                  externalProgress: _ctrl,
                ),
                const SizedBox(height: 3),
                Text(
                  spec.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold),
                ),
                Text(
                  spec.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: spec.glowColor, fontSize: 8.5, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 60fps Live Moving Animated Reaction Widget for every Classic Emoji inside Seat DP or Picker Tiles.
class AnimatedReactionGlyph extends StatefulWidget {
  final String emoji;
  final String label;
  final double size;
  final Animation<double>? externalProgress;
  final bool showAura;

  const AnimatedReactionGlyph({
    super.key,
    required this.emoji,
    this.label = '',
    this.size = 34,
    this.externalProgress,
    this.showAura = true,
  });

  @override
  State<AnimatedReactionGlyph> createState() => _AnimatedReactionGlyphState();
}

class _AnimatedReactionGlyphState extends State<AnimatedReactionGlyph> with SingleTickerProviderStateMixin {
  AnimationController? _ownCtrl;

  @override
  void initState() {
    super.initState();
    if (widget.externalProgress == null) {
      _ownCtrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1100),
      )..repeat();
    }
  }

  @override
  void dispose() {
    _ownCtrl?.dispose();
    super.dispose();
  }

  Color _accentForEmoji(String e) {
    switch (e) {
      case '😍':
      case '💋':
      case '🌹':
      case '💔':
        return Colors.pinkAccent;
      case '🔥':
      case '🏏':
        return Colors.deepOrangeAccent;
      case '👑':
      case '👸':
      case '🏆':
      case '🤑':
        return Colors.amberAccent;
      case '🥳':
      case '💃':
      case '🎤':
      case '🎉':
        return Colors.purpleAccent;
      case '😭':
      case '😱':
      case '😴':
        return Colors.lightBlueAccent;
      default:
        return Colors.cyanAccent;
    }
  }

  @override
  Widget build(BuildContext context) {
    final anim = widget.externalProgress ?? _ownCtrl!;
    final accent = _accentForEmoji(widget.emoji);
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: anim,
        builder: (_, _) {
          final ph = anim.value * math.pi * 2;
          double dx = 0;
          double dy = math.sin(ph) * (widget.size * 0.09);
          double scale = 1.0 + math.sin(ph * 2).abs() * 0.14;
          double rot = math.sin(ph) * 0.16;

          switch (widget.emoji) {
            case '🤣':
            case '😜':
              rot = math.sin(ph * 2) * 0.28;
              dy = -math.sin(ph * 2).abs() * (widget.size * 0.15);
              scale = 1.08 + math.sin(ph * 2).abs() * 0.16;
              break;
            case '😍':
            case '💋':
            case '🌹':
            case '💔':
              final beat = math.pow(math.max(0.0, math.sin(ph * 2)), 2).toDouble();
              scale = 0.96 + beat * 0.28;
              rot = math.sin(ph) * 0.10;
              dy = -beat * (widget.size * 0.10);
              break;
            case '🔥':
            case '🏏':
              scale = 1.0 + (math.sin(ph * 3) * 0.14);
              rot = math.cos(ph * 2) * 0.15;
              dy = -math.sin(ph * 2).abs() * (widget.size * 0.13);
              break;
            case '💃':
            case '🎤':
            case '🥳':
            case '🎉':
              dx = math.sin(ph) * (widget.size * 0.11);
              dy = -math.cos(ph * 2).abs() * (widget.size * 0.13);
              rot = math.sin(ph) * 0.24;
              scale = 1.04 + math.sin(ph * 2).abs() * 0.18;
              break;
            case '😭':
            case '😱':
              dx = math.sin(ph * 4) * (widget.size * 0.09);
              dy = math.cos(ph * 2) * (widget.size * 0.06);
              rot = math.sin(ph * 3) * 0.14;
              scale = 1.05 + math.sin(ph * 2).abs() * 0.10;
              break;
            case '👑':
            case '👸':
            case '🏆':
            case '🤑':
              dy = math.sin(ph) * (widget.size * 0.11);
              scale = 1.06 + math.sin(ph * 2) * 0.12;
              rot = math.sin(ph) * 0.12;
              break;
            case '😴':
              scale = 0.92 + (math.sin(ph) + 1) * 0.12;
              rot = -0.10 + math.sin(ph) * 0.08;
              dy = math.sin(ph) * (widget.size * 0.07);
              break;
            default:
              dy = -math.sin(ph * 2).abs() * (widget.size * 0.13);
              rot = math.sin(ph) * 0.18;
              scale = 1.02 + math.sin(ph * 2).abs() * 0.14;
          }

          return Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              if (widget.showAura)
                Container(
                  width: widget.size * 1.16,
                  height: widget.size * 1.16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        accent.withValues(alpha: 0.42),
                        accent.withValues(alpha: 0.06),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              Transform.translate(
                offset: Offset(dx, dy),
                child: Transform.rotate(
                  angle: rot,
                  child: Transform.scale(
                    scale: scale,
                    child: Text(
                      widget.emoji,
                      style: TextStyle(
                        fontSize: widget.size,
                        height: 1.05,
                        shadows: [
                          Shadow(color: accent.withValues(alpha: 0.78), blurRadius: 10),
                          const Shadow(color: Colors.black87, blurRadius: 4),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (widget.showAura) ...[
                Transform.translate(
                  offset: Offset(
                    math.cos(ph) * widget.size * 0.46,
                    math.sin(ph * 2) * widget.size * 0.34 - widget.size * 0.18,
                  ),
                  child: Container(
                    width: 4.5,
                    height: 4.5,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.85),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                Transform.translate(
                  offset: Offset(
                    -math.cos(ph + 1.4) * widget.size * 0.42,
                    -math.sin(ph * 2) * widget.size * 0.32 - widget.size * 0.12,
                  ),
                  child: Container(
                    width: 3.5,
                    height: 3.5,
                    decoration: const BoxDecoration(
                      color: Colors.white70,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Shared 60fps ticker grid for all 24 Classic Seat Reaction Emojis.
class ClassicEmojiPickerGrid extends StatefulWidget {
  final List<Map<String, String>> emojis;
  final Color borderColor;
  final void Function(Map<String, String> item) onSelected;

  const ClassicEmojiPickerGrid({
    super.key,
    required this.emojis,
    required this.borderColor,
    required this.onSelected,
  });

  @override
  State<ClassicEmojiPickerGrid> createState() => _ClassicEmojiPickerGridState();
}

class _ClassicEmojiPickerGridState extends State<ClassicEmojiPickerGrid> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: widget.emojis.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.0,
      ),
      itemBuilder: (_, i) {
        final item = widget.emojis[i];
        return InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => widget.onSelected(item),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: widget.borderColor.withValues(alpha: 0.35)),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedReactionGlyph(
                  emoji: item['emoji'] ?? '✨',
                  label: item['label'] ?? '',
                  size: 27,
                  externalProgress: _ctrl,
                  showAura: true,
                ),
                const SizedBox(height: 3),
                Text(
                  item['label'] ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 10),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
