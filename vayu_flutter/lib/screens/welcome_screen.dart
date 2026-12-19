import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/vayu_theme.dart';
import '../widgets/vayu_orb.dart';

class WelcomeScreen extends StatelessWidget {
  final bool isDark;
  final VoidCallback onToggleTheme;
  final VoidCallback onGetStarted;

  const WelcomeScreen({
    super.key,
    required this.isDark,
    required this.onToggleTheme,
    required this.onGetStarted,
  });

  @override
  Widget build(BuildContext context) {
    final bg = isDark ? VayuColors.darkBg : VayuColors.lightBg;
    final surface = isDark ? VayuColors.darkSurface : VayuColors.lightSurface;
    final border = isDark ? VayuColors.darkBorder : VayuColors.lightBorder;
    final text = isDark ? VayuColors.darkText : VayuColors.lightText;
    final muted = isDark ? VayuColors.darkMuted : VayuColors.lightMuted;
    final accent = isDark ? VayuColors.darkAccent : VayuColors.lightAccent;
    final size = MediaQuery.sizeOf(context);
    final orbSize = math
        .min(230.0, math.min(size.width * 0.56, size.height * 0.30))
        .clamp(155.0, 230.0);

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
          child: Column(
            children: [
              // Subtle top bar
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'V.A.Y.U',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.8,
                      color: muted,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Switch Theme',
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      onToggleTheme();
                    },
                    style: IconButton.styleFrom(
                      backgroundColor: surface,
                      side: BorderSide(color: border),
                    ),
                    icon: Icon(
                      isDark
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined,
                      size: 19,
                    ),
                  ),
                ],
              ),
              const Spacer(),

              // Reference-style two-tone headline
              RichText(
                textAlign: TextAlign.center,
                text: TextSpan(
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: size.width < 360 ? 25 : 29,
                    fontWeight: FontWeight.w700,
                    height: 1.18,
                    color: text,
                    letterSpacing: -0.5,
                  ),
                  children: [
                    const TextSpan(text: 'Your '),
                    TextSpan(
                      text: 'Smart\nAssistant',
                      style: TextStyle(color: accent),
                    ),
                    const TextSpan(text: ' for\nEverything'),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // Floating "Hello!" speech bubble + Pastel Aurora Orb
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.0, end: 1.0),
                duration: const Duration(milliseconds: 550),
                curve: Curves.easeOutCubic,
                builder: (context, t, child) {
                  return Opacity(
                    opacity: t,
                    child: Transform.translate(
                      offset: Offset(0, (1 - t) * 14),
                      child: child,
                    ),
                  );
                },
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    VayuOrb(
                      state: AiOrbState.ready,
                      size: orbSize,
                      isDark: isDark,
                    ),
                    Positioned(
                      top: -2,
                      left: orbSize * 0.04,
                      child: _HelloSpeechBubble(
                        surface: surface,
                        border: border,
                        textColor: text,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 10),
              Text(
                'Meet V.A.Y.U – Your personal AI companion',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: muted,
                  height: 1.4,
                ),
              ),
              const Spacer(),

              // Clean White Pill CTA matching reference ("Get started ->")
              SizedBox(
                width: double.infinity,
                height: 56,
                child: Material(
                  color: surface,
                  borderRadius: BorderRadius.circular(28),
                  elevation: isDark ? 0 : 2,
                  shadowColor: accent.withValues(alpha: 0.12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(28),
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      onGetStarted();
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(color: border),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Get started',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w600,
                              color: text,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 19,
                            color: text,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}

class _HelloSpeechBubble extends StatelessWidget {
  final Color surface;
  final Color border;
  final Color textColor;

  const _HelloSpeechBubble({
    required this.surface,
    required this.border,
    required this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border),
            boxShadow: [
              BoxShadow(
                color: VayuColors.lavender.withValues(alpha: 0.10),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Text(
            'Hello!',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 14),
          child: CustomPaint(
            size: const Size(12, 7),
            painter: _BubbleTailPainter(color: surface),
          ),
        ),
      ],
    );
  }
}

class _BubbleTailPainter extends CustomPainter {
  final Color color;

  _BubbleTailPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width * 0.85, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _BubbleTailPainter oldDelegate) =>
      oldDelegate.color != color;
}
