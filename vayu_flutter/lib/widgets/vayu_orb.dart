import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../theme/vayu_theme.dart';

/// V.A.Y.U Mascot Orb with smooth spring-damped state transitions, natural eye
/// blinking, 3D glassy highlights, swirling silk wind wisps, and stardust sparkles.
/// Uses cached Paints and optional idle tick gating for silky 60-120fps motion.
class VayuOrb extends StatefulWidget {
  final AiOrbState state;
  final double size;
  final bool isDark;
  final ValueListenable<double>? audioLevelListenable;
  final VoidCallback? onTap;
  final bool showShadow;
  final bool animate;

  const VayuOrb({
    super.key,
    required this.state,
    required this.size,
    required this.isDark,
    this.audioLevelListenable,
    this.onTap,
    this.showShadow = true,
    this.animate = true,
  });

  @override
  State<VayuOrb> createState() => _VayuOrbState();
}

class _VayuOrbState extends State<VayuOrb> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  double _phase = 0.0;
  double _energy = 0.22;
  double _stateBlend = 0.0;
  Duration? _lastTick;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..addListener(_onTick);
    if (widget.animate) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant VayuOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && !_controller.isAnimating) {
      _lastTick = null;
      _controller.repeat();
    } else if (!widget.animate && _controller.isAnimating) {
      _controller.stop();
    }
  }

  void _onTick() {
    final now = _controller.lastElapsedDuration ?? Duration.zero;
    var dt = 1 / 60;
    if (_lastTick != null) {
      final diff = (now - _lastTick!).inMicroseconds / 1000000.0;
      if (diff > 0 && diff < 0.08) dt = diff;
    }
    _lastTick = now;

    final liveLevel = widget.audioLevelListenable?.value ?? 0.0;
    final double targetEnergy = switch (widget.state) {
      AiOrbState.ready => 0.22,
      AiOrbState.listening => math.max(0.52, liveLevel),
      AiOrbState.thinking => 0.76,
      AiOrbState.speaking => math.max(0.60, liveLevel),
    };

    final double speed = switch (widget.state) {
      AiOrbState.ready => 0.88,
      AiOrbState.listening => 1.75,
      AiOrbState.thinking => 2.85,
      AiOrbState.speaking => 2.40,
    };

    final double targetBlend = widget.state == AiOrbState.ready ? 0.0 : 1.0;

    // Frame-rate independent exponential smoothing
    final lerpFactor = 1.0 - math.exp(-dt * 9.0);
    _energy += (targetEnergy - _energy) * lerpFactor;
    _stateBlend += (targetBlend - _stateBlend) * lerpFactor;
    _phase += dt * speed * 1.55;
  }

  @override
  void dispose() {
    _controller.removeListener(_onTick);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: RepaintBoundary(
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              return CustomPaint(
                painter: _VayuMascotOrbPainter(
                  phase: _phase,
                  energy: _energy,
                  stateBlend: _stateBlend,
                  state: widget.state,
                  isDark: widget.isDark,
                  showShadow: widget.showShadow,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _VayuMascotOrbPainter extends CustomPainter {
  final double phase;
  final double energy;
  final double stateBlend;
  final AiOrbState state;
  final bool isDark;
  final bool showShadow;

  _VayuMascotOrbPainter({
    required this.phase,
    required this.energy,
    required this.stateBlend,
    required this.state,
    required this.isDark,
    required this.showShadow,
  });

  static final Paint _eyeFillPaint = Paint()
    ..color = Colors.white
    ..style = PaintingStyle.fill;

  static final Paint _eyeHaloPaint = Paint()
    ..color = Colors.white.withValues(alpha: 0.30)
    ..style = PaintingStyle.fill;

  static final Paint _sparklePaint = Paint()..style = PaintingStyle.fill;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final minDim = math.min(w, h);
    final bobAmp = showShadow ? 0.020 : 0.012;
    final bobY = math.sin(phase * (state == AiOrbState.ready ? 1.05 : 1.9)) *
        minDim *
        bobAmp;

    final centerY = showShadow ? h * 0.45 + bobY : h * 0.5 + bobY;
    final center = Offset(w / 2, centerY);

    final pulseScale = 1.0 +
        (state == AiOrbState.speaking || state == AiOrbState.listening
            ? 0.040 * energy * math.sin(phase * 3.0)
            : 0.015 * math.sin(phase * 1.15));
    final orbR = minDim * (showShadow ? 0.355 : 0.44) * pulseScale;

    // 1. Soft Hovering Floor Shadow
    if (showShadow && minDim >= 68) {
      final shadowRect = Rect.fromCenter(
        center: Offset(w / 2, h * 0.885),
        width: orbR * (1.56 - 0.1 * math.sin(phase)),
        height: orbR * 0.28,
      );
      canvas.drawOval(
        shadowRect,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFDF2B96).withValues(alpha: isDark ? 0.24 : 0.20),
              const Color(0xFF6C40AF).withValues(alpha: isDark ? 0.14 : 0.12),
              Colors.transparent,
            ],
            stops: const [0.0, 0.55, 1.0],
          ).createShader(shadowRect),
      );
    }

    // 2. LISTENING: Smooth Expanding Pastel Sonar Rings
    if (state == AiOrbState.listening) {
      final ringPaint = Paint()..style = PaintingStyle.stroke;
      for (int i = 0; i < 3; i++) {
        final wave = ((phase * 0.44) + i / 3.0) % 1.0;
        final ringR = orbR * (1.04 + wave * (0.44 + 0.14 * energy));
        final c =
            Color.lerp(const Color(0xFFFA65C1), const Color(0xFF6C40AF), wave)!;
        ringPaint
          ..strokeWidth = 2.1 * (1.0 - wave) + 0.6
          ..color = c.withValues(alpha: (1.0 - wave) * 0.56);
        canvas.drawCircle(center, ringR, ringPaint);
      }
    }

    // 3. SPEAKING: Dynamic Radial Vocal Halo
    if (state == AiOrbState.speaking && minDim >= 64) {
      const barCount = 30;
      final barPaint = Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = math.max(1.8, orbR * 0.050);
      for (int i = 0; i < barCount; i++) {
        final angle = (i / barCount) * 2 * math.pi + phase * 0.30;
        final amp = 0.26 +
            0.74 *
                energy *
                (0.5 + 0.5 * math.sin(phase * 4.4 + i * 0.85));
        final r1 = orbR * 1.08;
        final r2 = r1 + orbR * (0.06 + 0.20 * amp);
        final tColor = (math.sin(angle + phase) + 1) / 2;
        barPaint.color =
            Color.lerp(const Color(0xFFF7A889), const Color(0xFFA88DEA), tColor)!
                .withValues(alpha: 0.52 + 0.42 * amp);
        canvas.drawLine(
          Offset(
            center.dx + math.cos(angle) * r1,
            center.dy + math.sin(angle) * r1,
          ),
          Offset(
            center.dx + math.cos(angle) * r2,
            center.dy + math.sin(angle) * r2,
          ),
          barPaint,
        );
      }
    }

    // 4. THINKING: Smooth Rotating Aurora Ring + Orbiting Sparkle
    if (state == AiOrbState.thinking) {
      final ringR = orbR * 1.18;
      final ringRect = Rect.fromCircle(center: center, radius: ringR);
      canvas.drawCircle(
        center,
        ringR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(2.0, orbR * 0.055)
          ..shader = SweepGradient(
            colors: const [
              Color(0xFFF7A889),
              Color(0xFFFA65C1),
              Color(0xFF6C40AF),
              Color(0xFFA88DEA),
              Color(0xFFF7A889),
            ],
            transform: GradientRotation(phase * 1.85),
          ).createShader(ringRect),
      );
      if (orbR >= 18) {
        final cometAngle = phase * 1.85;
        final cometPos = Offset(
          center.dx + math.cos(cometAngle) * ringR,
          center.dy + math.sin(cometAngle) * ringR,
        );
        canvas.drawCircle(
          cometPos,
          math.max(2.5, orbR * 0.075),
          Paint()..color = Colors.white.withValues(alpha: 0.92),
        );
      }
    }

    // 5. Layered Mascot Sphere Gradients & Dimensional Specular Highlights
    canvas.save();
    canvas.clipPath(
      Path()..addOval(Rect.fromCircle(center: center, radius: orbR)),
    );

    final orbRect = Rect.fromCircle(center: center, radius: orbR);
    final driftX = math.cos(phase * 0.58) * orbR * 0.07;
    final driftY = math.sin(phase * 0.76) * orbR * 0.07;

    canvas.drawRect(
      orbRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment(-0.78, -0.78),
          end: Alignment(0.95, 0.45),
          colors: [
            Color(0xFFFF72C6),
            Color(0xFFDF2B96),
            Color(0xFF6C40AF),
            Color(0xFF8B5CF6),
          ],
          stops: [0.0, 0.36, 0.78, 1.0],
        ).createShader(orbRect),
    );

    // Warm sunset peach-orange glow at bottom-left
    final peachCenter = Offset(
      center.dx - orbR * 0.38 + driftX,
      center.dy + orbR * 0.46 + driftY,
    );
    canvas.drawCircle(
      peachCenter,
      orbR * 0.92,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFF9A62),
            const Color(0xFFF7A889).withValues(alpha: 0.72),
            Colors.transparent,
          ],
          stops: const [0.0, 0.46, 1.0],
        ).createShader(Rect.fromCircle(center: peachCenter, radius: orbR * 0.92)),
    );

    // Bottom orchid-violet bounce glow
    final bottomGlow = Offset(
      center.dx + orbR * 0.24,
      center.dy + orbR * 0.68,
    );
    canvas.drawCircle(
      bottomGlow,
      orbR * 0.74,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFE879F9).withValues(alpha: 0.74),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: bottomGlow, radius: orbR * 0.74)),
    );

    // Cool periwinkle-ice specular sheen on upper-right
    final iceCenter = Offset(
      center.dx + orbR * 0.48 - driftX * 0.5,
      center.dy - orbR * 0.42 + driftY * 0.5,
    );
    canvas.drawCircle(
      iceCenter,
      orbR * 0.64,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFD6E6FF).withValues(alpha: 0.88),
            const Color(0xFFA88DEA).withValues(alpha: 0.46),
            Colors.transparent,
          ],
          stops: const [0.0, 0.48, 1.0],
        ).createShader(Rect.fromCircle(center: iceCenter, radius: orbR * 0.64)),
    );

    // Soft top-center frosted dome highlight
    final domeCenter = Offset(center.dx - orbR * 0.12, center.dy - orbR * 0.62);
    canvas.drawCircle(
      domeCenter,
      orbR * 0.64,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.62),
            Colors.white.withValues(alpha: 0.08),
            Colors.transparent,
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(Rect.fromCircle(center: domeCenter, radius: orbR * 0.64)),
    );

    canvas.restore();

    // Inner glass rim border
    canvas.drawCircle(
      center,
      orbR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.0, orbR * 0.026)
        ..color = Colors.white.withValues(alpha: isDark ? 0.28 : 0.48),
    );

    // 6. Expressive High-Set Glowing White Rounded Triangle Eyes with Smooth Blink
    _drawPhotoEyes(canvas, center, orbR);

    // 7. Swirling Translucent Wind Ribbons + Stardust Sparkles
    if (orbR >= 16) {
      _drawWindSwirlsAndSparkles(canvas, center, orbR);
    }
  }

  void _drawPhotoEyes(Canvas canvas, Offset center, double orbR) {
    final eyeSpacing = orbR * 0.25;
    final lookX = state == AiOrbState.thinking
        ? math.sin(phase * 2.2) * orbR * 0.075
        : math.sin(phase * 0.45) * orbR * 0.015;
    final eyeY = center.dy - orbR * 0.16;

    // Smooth cosine blink envelope (~180ms blink every ~4.5s)
    double blinkClose = 0.0;
    if (state == AiOrbState.ready) {
      final cycle = (phase * 0.35) % 4.5;
      if (cycle > 4.22) {
        final t = ((cycle - 4.22) / 0.28).clamp(0.0, 1.0);
        blinkClose = math.sin(t * math.pi);
      }
    }

    final openness = (1.0 - blinkClose * 0.88).clamp(0.12, 1.0);

    for (final side in [-1.0, 1.0]) {
      final ex = center.dx + side * eyeSpacing + lookX;
      final ey = eyeY;

      final exprScale = state == AiOrbState.speaking
          ? 0.94 + 0.15 * energy
          : state == AiOrbState.listening
              ? 1.09
              : 1.0;

      final tilt = side * 0.08;
      final eyeW = orbR * 0.22;
      final eyeH = orbR * 0.255 * exprScale * openness;

      Path buildEyePath(double scale) {
        final w = eyeW * scale;
        final h = eyeH * scale;
        return Path()
          ..moveTo(0, -h * 0.56)
          ..quadraticBezierTo(w * 0.14, -h * 0.56, w * 0.48, h * 0.34)
          ..quadraticBezierTo(w * 0.52, h * 0.50, w * 0.30, h * 0.44)
          ..quadraticBezierTo(0, h * 0.28, -w * 0.30, h * 0.44)
          ..quadraticBezierTo(-w * 0.52, h * 0.50, -w * 0.48, h * 0.34)
          ..quadraticBezierTo(-w * 0.14, -h * 0.56, 0, -h * 0.56)
          ..close();
      }

      canvas.save();
      canvas.translate(ex, ey);
      canvas.rotate(tilt);
      if (orbR >= 18) {
        canvas.drawPath(buildEyePath(1.26), _eyeHaloPaint);
      }
      canvas.drawPath(buildEyePath(1.0), _eyeFillPaint);
      canvas.restore();
    }
  }

  void _drawWindSwirlsAndSparkles(Canvas canvas, Offset center, double orbR) {
    final ribbonRect = Rect.fromCenter(
      center: Offset(center.dx, center.dy + orbR * 0.32),
      width: orbR * 2.4,
      height: orbR * 1.0,
    );
    final ribbonShader = LinearGradient(
      colors: [
        Colors.white.withValues(alpha: 0.0),
        Colors.white.withValues(alpha: isDark ? 0.38 : 0.54),
        Colors.white.withValues(alpha: isDark ? 0.50 : 0.70),
        Colors.white.withValues(alpha: 0.0),
      ],
      stops: const [0.0, 0.25, 0.7, 1.0],
    ).createShader(ribbonRect);

    final swirlPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..shader = ribbonShader;

    // 4 silk-smooth S-curved wind ribbons wrapping cleanly across lower third
    for (int i = 0; i < 4; i++) {
      final path = Path();
      final shift = (i - 1.5) * orbR * 0.105;
      final waveDrift = math.sin(phase * 1.05 + i * 0.88) * orbR * 0.038;

      final p0 = Offset(
        center.dx - orbR * (1.16 - i * 0.05),
        center.dy + orbR * 0.28 + shift + waveDrift,
      );
      final c1 = Offset(
        center.dx - orbR * 0.36,
        center.dy + orbR * 0.66 + shift - waveDrift * 0.7,
      );
      final c2 = Offset(
        center.dx + orbR * 0.38,
        center.dy + orbR * 0.18 + shift + waveDrift,
      );
      final p1 = Offset(
        center.dx + orbR * (1.18 - i * 0.04),
        center.dy + orbR * 0.08 + shift * 0.6 - waveDrift * 0.5,
      );

      path.moveTo(p0.dx, p0.dy);
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p1.dx, p1.dy);

      swirlPaint.strokeWidth = math.max(1.1, orbR * (0.042 - i * 0.005));
      canvas.drawPath(path, swirlPaint);
    }

    // Subtle floating stardust dots + crisp 4-point mini stars
    if (orbR >= 26) {
      const sparkleCount = 12;
      for (int i = 0; i < sparkleCount; i++) {
        final u = ((i / sparkleCount) + phase * 0.038) % 1.0;
        final sx = center.dx + (u - 0.5) * orbR * 2.04;
        final sy = center.dy +
            orbR * (0.48 - u * 0.36) +
            math.sin(u * math.pi * 2.5 + i) * orbR * 0.13;
        final fade = math.sin(u * math.pi).clamp(0.0, 1.0);
        _sparklePaint.color = Colors.white.withValues(alpha: fade * 0.88);
        if (i % 4 == 0 && orbR >= 44) {
          _drawMiniStar(canvas, Offset(sx, sy), orbR * 0.046 * fade, _sparklePaint);
        } else {
          final r = math.max(0.9, orbR * (0.015 + (i % 3) * 0.005));
          canvas.drawCircle(Offset(sx, sy), r, _sparklePaint);
        }
      }
    }
  }

  void _drawMiniStar(Canvas canvas, Offset center, double r, Paint paint) {
    if (r <= 0.6) return;
    final path = Path()
      ..moveTo(center.dx, center.dy - r)
      ..quadraticBezierTo(center.dx, center.dy, center.dx + r, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy + r)
      ..quadraticBezierTo(center.dx, center.dy, center.dx - r, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy - r)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _VayuMascotOrbPainter oldDelegate) =>
      oldDelegate.phase != phase ||
      oldDelegate.energy != energy ||
      oldDelegate.stateBlend != stateBlend ||
      oldDelegate.state != state ||
      oldDelegate.isDark != isDark ||
      oldDelegate.showShadow != showShadow;
}
