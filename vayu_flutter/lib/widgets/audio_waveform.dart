import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../theme/vayu_theme.dart';

/// Clean bar-style audio waveform matching the reference chat player card,
/// driven via ValueListenable so parent widgets do not rebuild every tick.
class VayuAudioWaveform extends StatefulWidget {
  final AiOrbState state;
  final double width;
  final double height;
  final ValueListenable<double>? audioLevelListenable;
  final bool isDark;
  final bool animate;

  const VayuAudioWaveform({
    super.key,
    required this.state,
    required this.width,
    required this.height,
    this.audioLevelListenable,
    required this.isDark,
    this.animate = true,
  });

  @override
  State<VayuAudioWaveform> createState() => _VayuAudioWaveformState();
}

class _VayuAudioWaveformState extends State<VayuAudioWaveform>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  double _phase = 0.0;
  double _amp = 0.35;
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
  void didUpdateWidget(covariant VayuAudioWaveform oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && !_controller.isAnimating) {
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
      if (diff > 0 && diff < 0.1) dt = diff;
    }
    _lastTick = now;

    final live = widget.audioLevelListenable?.value ?? 0.0;
    final targetAmp = switch (widget.state) {
      AiOrbState.ready => 0.32,
      AiOrbState.listening => math.max(0.55, live),
      AiOrbState.thinking => 0.62,
      AiOrbState.speaking => math.max(0.65, live),
    };
    final speed = switch (widget.state) {
      AiOrbState.ready => 1.0,
      AiOrbState.listening => 3.0,
      AiOrbState.thinking => 3.8,
      AiOrbState.speaking => 3.2,
    };

    _amp += (targetAmp - _amp) * 0.18;
    _phase += dt * speed * 2.4;
  }

  @override
  void dispose() {
    _controller.removeListener(_onTick);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return CustomPaint(
            painter: _BarWaveformPainter(
              phase: _phase,
              amplitude: widget.animate ? _amp : 0.45,
              state: widget.state,
              isDark: widget.isDark,
            ),
          );
        },
      ),
    );
  }
}

class _BarWaveformPainter extends CustomPainter {
  final double phase;
  final double amplitude;
  final AiOrbState state;
  final bool isDark;

  _BarWaveformPainter({
    required this.phase,
    required this.amplitude,
    required this.state,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final midY = size.height / 2;
    const barCount = 34;
    final step = w / barCount;
    final barWidth = math.max(2.0, step * 0.48);

    final activePaint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = barWidth;

    final inactiveColor = isDark
        ? VayuColors.darkMuted.withValues(alpha: 0.35)
        : const Color(0xFFD6DAE8);

    for (int i = 0; i < barCount; i++) {
      final u = i / (barCount - 1);
      final env = math.pow(math.sin(math.pi * u), 0.7).toDouble();
      final wave = 0.25 +
          0.75 *
              (0.5 +
                  0.5 *
                      math.sin(i * 0.75 + phase * 1.4) *
                      math.cos(i * 0.35 - phase * 0.9));
      final barH = math.max(
        3.5,
        size.height * 0.85 * amplitude * wave * (0.4 + 0.6 * env),
      );
      final x = i * step + step / 2;

      final isLit = state == AiOrbState.ready
          ? i < barCount * 0.45
          : true;
      activePaint.color = isLit
          ? Color.lerp(VayuColors.lavender, VayuColors.pink, u)!
          : inactiveColor;

      canvas.drawLine(
        Offset(x, midY - barH / 2),
        Offset(x, midY + barH / 2),
        activePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BarWaveformPainter oldDelegate) =>
      oldDelegate.phase != phase ||
      oldDelegate.amplitude != amplitude ||
      oldDelegate.state != state ||
      oldDelegate.isDark != isDark;
}
