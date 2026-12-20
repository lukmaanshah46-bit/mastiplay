import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/app_state.dart';
import '../widgets/masti_ai_sheet.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _animCtrl;
  final _phoneCtrl = TextEditingController(text: '9876543210');
  final _otpCtrl = TextEditingController();
  final _mastiIdCtrl = TextEditingController(text: 'MP-100101');
  final _passwordCtrl = TextEditingController(text: 'masti123');
  final _serverCtrl = TextEditingController();
  String _countryCode = '+91';
  String? _sentDevOtp;
  bool _showMobileForm = false;
  bool _showIdForm = false;

  static const List<Map<String, String>> _countryCodes = [
    {'code': '+91', 'label': 'IN (+91)'},
    {'code': '+1', 'label': 'US/CA (+1)'},
    {'code': '+44', 'label': 'UK (+44)'},
    {'code': '+971', 'label': 'UAE (+971)'},
    {'code': '+966', 'label': 'SA (+966)'},
    {'code': '+92', 'label': 'PK (+92)'},
    {'code': '+880', 'label': 'BD (+880)'},
    {'code': '+65', 'label': 'SG (+65)'},
    {'code': '+61', 'label': 'AU (+61)'},
    {'code': '+49', 'label': 'DE (+49)'},
  ];

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    )..repeat(reverse: true);
    _serverCtrl.text = context.read<AppState>().api.baseUrl;
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    _phoneCtrl.dispose();
    _otpCtrl.dispose();
    _mastiIdCtrl.dispose();
    _passwordCtrl.dispose();
    _serverCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final theme = app.activeTheme;

    return Scaffold(
      backgroundColor: theme.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Animated Stylish Couple & TV/Voice Hero Banner
                  AnimatedBuilder(
                    animation: _animCtrl,
                    builder: (_, _) {
                      final wave = math.sin(_animCtrl.value * math.pi * 2);
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [theme.primary, theme.secondary, const Color(0xFF1F1442)],
                          ),
                          borderRadius: BorderRadius.circular(28),
                          boxShadow: [
                            BoxShadow(
                              color: theme.primary.withValues(alpha: 0.35),
                              blurRadius: 24,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            SizedBox(
                              height: 150,
                              width: double.infinity,
                              child: RepaintBoundary(
                                child: CustomPaint(
                                  painter: _CoupleVibePainter(
                                    progress: _animCtrl.value,
                                    floatOffset: wave * 6,
                                    accent: theme.accent,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.tv, color: Colors.white, size: 24),
                                const SizedBox(width: 6),
                                Text(
                                  app.appName,
                                  style: const TextStyle(
                                    fontSize: 28,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              app.tagline,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white70, fontSize: 13),
                            ),
                            const SizedBox(height: 10),
                            ActionChip(
                              avatar: Icon(Icons.auto_awesome, size: 15, color: theme.accent),
                              label: Text(
                                app.backendOnline ? 'Masti AI Ready • Privacy Shield ON' : 'Masti AI • Offline Guide',
                                style: const TextStyle(fontSize: 11, color: Colors.white),
                              ),
                              backgroundColor: Colors.black.withValues(alpha: 0.25),
                              onPressed: () => showMastiAiSheet(context, initialTab: 3),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 22),
                  // Clean Icon-First Sign In Section
                  Card(
                    color: theme.surface,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Quick Sign In',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              _buildAuthIconButton(
                                icon: Icons.phone_android_rounded,
                                label: 'Mobile',
                                color: theme.primary,
                                active: _showMobileForm,
                                onTap: () => setState(() {
                                  _showMobileForm = !_showMobileForm;
                                  if (_showMobileForm) _showIdForm = false;
                                }),
                              ),
                              _buildAuthIconButton(
                                icon: Icons.badge_outlined,
                                label: 'ID / Pass',
                                color: theme.accent,
                                active: _showIdForm,
                                onTap: () => setState(() {
                                  _showIdForm = !_showIdForm;
                                  if (_showIdForm) _showMobileForm = false;
                                }),
                              ),
                              _buildAuthIconButton(
                                icon: Icons.g_mobiledata_rounded,
                                label: 'Gmail',
                                color: const Color(0xFFEA4335),
                                onTap: () => app.loginOAuth('gmail', 'MastiPlayer', 'player@gmail.com'),
                              ),
                              _buildAuthIconButton(
                                icon: Icons.facebook_rounded,
                                label: 'Facebook',
                                color: const Color(0xFF1877F2),
                                onTap: () => app.loginOAuth('facebook', 'MastiPlayer', 'player@fb.com'),
                              ),
                            ],
                          ),
                          if (app.errorMessage != null) ...[
                            const SizedBox(height: 10),
                            Text(
                              app.errorMessage!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                            ),
                          ],
                          AnimatedCrossFade(
                            duration: const Duration(milliseconds: 280),
                            crossFadeState: _showIdForm ? CrossFadeState.showSecond : CrossFadeState.showFirst,
                            firstChild: const SizedBox.shrink(),
                            secondChild: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const SizedBox(height: 18),
                                TextField(
                                  controller: _mastiIdCtrl,
                                  textCapitalization: TextCapitalization.characters,
                                  style: const TextStyle(color: Colors.white),
                                  decoration: const InputDecoration(
                                    labelText: 'MastiPlay User ID (e.g. MP-100101)',
                                    prefixIcon: Icon(Icons.badge_outlined),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                TextField(
                                  controller: _passwordCtrl,
                                  obscureText: true,
                                  style: const TextStyle(color: Colors.white),
                                  decoration: const InputDecoration(
                                    labelText: 'Password',
                                    prefixIcon: Icon(Icons.password_outlined),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                FilledButton(
                                  onPressed: app.loading
                                      ? null
                                      : () => app.loginWithId(_mastiIdCtrl.text, _passwordCtrl.text),
                                  child: const Text('Login with User ID'),
                                ),
                              ],
                            ),
                          ),
                          AnimatedCrossFade(
                            duration: const Duration(milliseconds: 280),
                            crossFadeState: _showMobileForm ? CrossFadeState.showSecond : CrossFadeState.showFirst,
                            firstChild: const SizedBox.shrink(),
                            secondChild: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const SizedBox(height: 18),
                                Row(
                                  children: [
                                    SizedBox(
                                      width: 122,
                                      child: DropdownButtonFormField<String>(
                                        initialValue: _countryCode,
                                        isExpanded: true,
                                        dropdownColor: theme.surface,
                                        style: const TextStyle(color: Colors.white, fontSize: 13),
                                        items: _countryCodes
                                            .map((c) => DropdownMenuItem(value: c['code'], child: Text(c['label']!)))
                                            .toList(),
                                        onChanged: (v) => setState(() => _countryCode = v ?? '+91'),
                                        decoration: const InputDecoration(labelText: 'Country'),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: TextField(
                                        controller: _phoneCtrl,
                                        keyboardType: TextInputType.phone,
                                        style: const TextStyle(color: Colors.white),
                                        decoration: const InputDecoration(
                                          labelText: 'Mobile Number',
                                          prefixIcon: Icon(Icons.dialpad),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: _otpCtrl,
                                        keyboardType: TextInputType.number,
                                        style: const TextStyle(color: Colors.white),
                                        decoration: const InputDecoration(
                                          labelText: 'OTP Code',
                                          prefixIcon: Icon(Icons.lock_outline),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    ElevatedButton(
                                      onPressed: () async {
                                        final fullPhone = '$_countryCode${_phoneCtrl.text.trim().replaceFirst(RegExp(r'^\+'), '')}';
                                        final code = await app.requestOtp(fullPhone);
                                        if (!mounted) return;
                                        setState(() {
                                          _sentDevOtp = code;
                                          if (code != null) _otpCtrl.text = code;
                                        });
                                      },
                                      child: const Text('Get OTP'),
                                    ),
                                  ],
                                ),
                                if (_sentDevOtp != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Text(
                                      'Instant Global OTP ($_countryCode): $_sentDevOtp',
                                      style: TextStyle(color: theme.accent, fontSize: 12),
                                    ),
                                  ),
                                const SizedBox(height: 14),
                                FilledButton.icon(
                                  icon: const Icon(Icons.bolt_rounded),
                                  onPressed: app.loading
                                      ? null
                                      : () async {
                                          final fullPhone = '$_countryCode${_phoneCtrl.text.trim().replaceFirst(RegExp(r'^\+'), '')}';
                                          var otpToUse = _otpCtrl.text.trim();
                                          if (otpToUse.isEmpty) {
                                            final autoCode = await app.requestOtp(fullPhone);
                                            otpToUse = autoCode ?? '123456';
                                            if (mounted) {
                                              setState(() {
                                                _sentDevOtp = otpToUse;
                                                _otpCtrl.text = otpToUse;
                                              });
                                            }
                                          }
                                          await app.verifyOtp(fullPhone, otpToUse, '');
                                        },
                                  label: const Text('Instant Auto-OTP Enter'),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ExpansionTile(
                    title: Text(
                      app.backendOnline ? 'Server Connected' : 'Server Settings',
                      style: const TextStyle(color: Colors.white60, fontSize: 12),
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _serverCtrl,
                                    style: const TextStyle(color: Colors.white, fontSize: 12),
                                    decoration: const InputDecoration(labelText: 'Server URL'),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () {
                                    app.api.baseUrl = _serverCtrl.text.trim();
                                    app.bootstrap();
                                  },
                                  child: const Text('Connect'),
                                ),
                              ],
                            ),
                            Wrap(
                              spacing: 8,
                              children: [
                                ActionChip(
                                  label: const Text('Local Emulator'),
                                  onPressed: () {
                                    _serverCtrl.text = 'http://10.0.2.2:4000/api';
                                    app.api.baseUrl = _serverCtrl.text;
                                    app.bootstrap();
                                  },
                                ),
                                ActionChip(
                                  label: const Text('Localhost'),
                                  onPressed: () {
                                    _serverCtrl.text = 'http://127.0.0.1:4000/api';
                                    app.api.baseUrl = _serverCtrl.text;
                                    app.bootstrap();
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      )
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAuthIconButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
    bool active = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: active ? color : color.withValues(alpha: 0.2),
              border: Border.all(color: color, width: active ? 2.5 : 1.5),
              boxShadow: active ? [BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 12)] : null,
            ),
            child: Icon(icon, color: Colors.white, size: 32),
          ),
          const SizedBox(height: 6),
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}

/// Custom animated illustration of a happy boy & girl watching & chatting together with floating hearts.
class _CoupleVibePainter extends CustomPainter {
  final double progress;
  final double floatOffset;
  final Color accent;

  _CoupleVibePainter({
    required this.progress,
    required this.floatOffset,
    required this.accent,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2 + 12;

    // Soft glowing stage aura
    final auraPaint = Paint()
      ..color = accent.withValues(alpha: 0.16)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18);
    canvas.drawCircle(Offset(cx, cy), 68, auraPaint);

    // Floating hearts & music sparkles
    final heartPaint = Paint()..color = const Color(0xFFFF6B9D);
    final starPaint = Paint()..color = accent;
    for (int i = 0; i < 4; i++) {
      final phase = (progress + i * 0.25) % 1.0;
      final hx = cx - 70 + i * 48 + math.sin(phase * math.pi * 2) * 8;
      final hy = 28 + (1 - phase) * 35;
      if (i % 2 == 0) {
        _drawHeart(canvas, Offset(hx, hy), 7.5, heartPaint..color = const Color(0xFFFF6B9D).withValues(alpha: 0.85 - phase * 0.5));
      } else {
        canvas.drawCircle(Offset(hx, hy), 3.5, starPaint..color = accent.withValues(alpha: 0.9 - phase * 0.5));
      }
    }

    // Boy avatar (left)
    _drawPerson(
      canvas,
      Offset(cx - 38, cy + floatOffset * 0.5),
      shirtColor: const Color(0xFF00B4D8),
      hairColor: const Color(0xFF1B1932),
      isGirl: false,
    );

    // Girl avatar (right)
    _drawPerson(
      canvas,
      Offset(cx + 38, cy - floatOffset * 0.5),
      shirtColor: const Color(0xFFFF4D8D),
      hairColor: const Color(0xFF2B1B2E),
      isGirl: true,
    );

    // Central pulsing heart connecting them
    final pulse = 1.0 + math.sin(progress * math.pi * 2) * 0.15;
    _drawHeart(canvas, Offset(cx, cy - 16), 11 * pulse, Paint()..color = const Color(0xFFFF2E63));
  }

  void _drawPerson(
    Canvas canvas,
    Offset center, {
    required Color shirtColor,
    required Color hairColor,
    required bool isGirl,
  }) {
    final skin = Paint()..color = const Color(0xFFFFD6BA);
    final hair = Paint()..color = hairColor;
    final shirt = Paint()..color = shirtColor;
    final eye = Paint()
      ..color = const Color(0xFF1B1932)
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // Shoulders
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(center.dx, center.dy + 30), width: 52, height: 34), const Radius.circular(18)),
      shirt,
    );

    if (isGirl) {
      canvas.drawCircle(Offset(center.dx, center.dy - 4), 25, hair);
    }

    // Head
    canvas.drawCircle(Offset(center.dx, center.dy - 6), 21, skin);

    // Hair top
    final topHair = Path()
      ..addArc(Rect.fromCircle(center: Offset(center.dx, center.dy - 10), radius: 22), math.pi, math.pi);
    canvas.drawPath(topHair, hair);

    // Happy laughing curved eyes
    canvas.drawArc(Rect.fromCenter(center: Offset(center.dx - 7, center.dy - 8), width: 6, height: 4), math.pi, math.pi, false, eye);
    canvas.drawArc(Rect.fromCenter(center: Offset(center.dx + 7, center.dy - 8), width: 6, height: 4), math.pi, math.pi, false, eye);

    // Big joyful smile
    final smile = Paint()
      ..color = const Color(0xFFD62828)
      ..strokeWidth = 2.4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Rect.fromCenter(center: Offset(center.dx, center.dy - 1), width: 12, height: 8), 0.1, math.pi - 0.2, false, smile);
  }

  void _drawHeart(Canvas canvas, Offset center, double r, Paint paint) {
    final path = Path()
      ..moveTo(center.dx, center.dy + r * 0.65)
      ..cubicTo(center.dx - r * 1.4, center.dy - r * 0.2, center.dx - r * 0.7, center.dy - r * 1.1, center.dx, center.dy - r * 0.35)
      ..cubicTo(center.dx + r * 0.7, center.dy - r * 1.1, center.dx + r * 1.4, center.dy - r * 0.2, center.dx, center.dy + r * 0.65);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _CoupleVibePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.floatOffset != floatOffset;
}
