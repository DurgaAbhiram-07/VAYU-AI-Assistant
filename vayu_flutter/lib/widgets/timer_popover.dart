import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/vayu_theme.dart';

class TimerDialog extends StatefulWidget {
  final bool isDark;
  final int remainingSeconds;
  final void Function(int minutes) onStart;
  final VoidCallback onCancel;

  const TimerDialog({
    super.key,
    required this.isDark,
    required this.remainingSeconds,
    required this.onStart,
    required this.onCancel,
  });

  @override
  State<TimerDialog> createState() => _TimerDialogState();
}

class _TimerDialogState extends State<TimerDialog> {
  final TextEditingController _customController = TextEditingController();

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  String _format(int secs) {
    final m = (secs ~/ 60).toString().padLeft(2, '0');
    final s = (secs % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final bg = widget.isDark ? VayuColors.darkSurface : VayuColors.lightSurface;
    final border =
        widget.isDark ? VayuColors.darkBorder : VayuColors.lightBorder;
    final accent =
        widget.isDark ? VayuColors.darkAccent : VayuColors.lightAccent;
    const onAccent = Colors.white;
    final muted = widget.isDark ? VayuColors.darkMuted : VayuColors.lightMuted;

    return Dialog(
      backgroundColor: bg,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: border),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.timer_outlined, size: 18, color: accent),
                const SizedBox(width: 8),
                Text(
                  'COUNTDOWN TIMER',
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 12,
                    letterSpacing: 1.4,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                if (widget.remainingSeconds > 0)
                  Text(
                    _format(widget.remainingSeconds),
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 14,
                      color: accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [1, 5, 10].map((m) {
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () {
                        widget.onStart(m);
                        Navigator.pop(context);
                      },
                      child: Text('${m}m'),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _customController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      hintText: 'Custom minutes (1-180)',
                      hintStyle: TextStyle(color: muted, fontSize: 13),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: border),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: onAccent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () {
                    final parsed = int.tryParse(_customController.text.trim());
                    if (parsed != null && parsed > 0) {
                      widget.onStart(parsed.clamp(1, 180));
                      Navigator.pop(context);
                    }
                  },
                  child: const Text('Start'),
                ),
              ],
            ),
            if (widget.remainingSeconds > 0) ...[
              const SizedBox(height: 10),
              TextButton(
                onPressed: () {
                  widget.onCancel();
                  Navigator.pop(context);
                },
                child: const Text('Stop Timer'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
