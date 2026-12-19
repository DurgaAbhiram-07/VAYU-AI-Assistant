import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../../theme/vayu_theme.dart';
import '../controllers/image_studio_controller.dart';
import '../models/image_generation_record.dart';
import '../models/image_model_info.dart';

class StudioImageNetworkView extends StatelessWidget {
  final String url;
  final String? cacheKey;
  final BoxFit fit;
  final double borderRadius;

  const StudioImageNetworkView({
    super.key,
    required this.url,
    this.cacheKey,
    this.fit = BoxFit.cover,
    this.borderRadius = 16,
  });

  @override
  Widget build(BuildContext context) {
    Widget child;
    if (url.startsWith('data:image/')) {
      final b64 = url.split(',').last;
      child = Image.memory(
        base64Decode(b64),
        fit: fit,
        errorBuilder: (_, __, ___) => const Center(
          child: Icon(Icons.broken_image_outlined, size: 28),
        ),
      );
    } else if (!kIsWeb &&
        !url.startsWith('http://') &&
        !url.startsWith('https://')) {
      child = Image.file(
        File(url),
        fit: fit,
        errorBuilder: (_, __, ___) => const Center(
          child: Icon(Icons.broken_image_outlined, size: 28),
        ),
      );
    } else {
      child = CachedNetworkImage(
        imageUrl: url,
        cacheKey: (cacheKey != null && cacheKey!.isNotEmpty) ? cacheKey : url,
        fit: fit,
        placeholder: (_, __) => Container(
          color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.6),
          child: const Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ),
        errorWidget: (_, __, ___) => Container(
          color: Theme.of(context).colorScheme.surface,
          child: const Center(
            child: Icon(Icons.broken_image_outlined, size: 28),
          ),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: child,
    );
  }
}

class StudioFeedbackBanner extends StatelessWidget {
  final bool isDark;
  final String? errorMessage;
  final String? statusMessage;
  final bool isBusy;
  final VoidCallback? onDismiss;
  final VoidCallback? onRetryModels;

  const StudioFeedbackBanner({
    super.key,
    required this.isDark,
    this.errorMessage,
    this.statusMessage,
    this.isBusy = false,
    this.onDismiss,
    this.onRetryModels,
  });

  @override
  Widget build(BuildContext context) {
    if (!isBusy &&
        (errorMessage == null || errorMessage!.isEmpty) &&
        (statusMessage == null || statusMessage!.isEmpty)) {
      return const SizedBox.shrink();
    }

    final isErr = (errorMessage ?? '').isNotEmpty;
    final accent = isDark ? VayuColors.darkAccent : VayuColors.lightAccent;
    final borderColor = isErr
        ? VayuColors.pink.withValues(alpha: 0.45)
        : accent.withValues(alpha: 0.35);
    final bgColor = isErr
        ? VayuColors.pink.withValues(alpha: isDark ? 0.14 : 0.08)
        : accent.withValues(alpha: isDark ? 0.14 : 0.08);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isBusy)
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            Icon(
              isErr ? Icons.info_outline_rounded : Icons.check_circle_outline_rounded,
              size: 18,
              color: isErr ? VayuColors.pink : accent,
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isErr ? errorMessage! : (statusMessage ?? ''),
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    color: isDark ? VayuColors.darkText : VayuColors.lightText,
                  ),
                ),
                if (isErr &&
                    onRetryModels != null &&
                    errorMessage!.toLowerCase().contains('edge function'))
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: InkWell(
                      onTap: onRetryModels,
                      child: Text(
                        'Retry connection',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: accent,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (!isBusy && onDismiss != null)
            GestureDetector(
              onTap: onDismiss,
              child: const Padding(
                padding: EdgeInsets.only(left: 6),
                child: Icon(Icons.close_rounded, size: 17),
              ),
            ),
        ],
      ),
    );
  }
}

class PickedPhotoResult {
  final Uint8List bytes;
  final String name;
  const PickedPhotoResult({required this.bytes, required this.name});
}

Future<PickedPhotoResult?> pickStudioPhoto(
  BuildContext context,
  ImageSource source,
) async {
  try {
    if (source == ImageSource.camera && !kIsWeb) {
      final status = await Permission.camera.request();
      if (!status.isGranted) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Camera permission is required to capture photos.'),
            ),
          );
        }
        return null;
      }
    }

    final picker = ImagePicker();
    final xFile = await picker.pickImage(
      source: source,
      maxWidth: 1600,
      imageQuality: 88,
    );
    if (xFile == null) return null;
    final bytes = await xFile.readAsBytes();
    if (bytes.length > 12 * 1024 * 1024) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Photo is over 12 MB. Please choose a smaller image.'),
          ),
        );
      }
      return null;
    }
    return PickedPhotoResult(
      bytes: bytes,
      name: xFile.name.isEmpty ? 'photo.jpg' : xFile.name,
    );
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not select photo: $e')),
      );
    }
    return null;
  }
}

class SourcePhotoPickerCard extends StatelessWidget {
  final bool isDark;
  final Uint8List? selectedBytes;
  final String emptyTitle;
  final String emptySubtitle;
  final void Function(PickedPhotoResult picked) onPicked;
  final VoidCallback? onClear;

  const SourcePhotoPickerCard({
    super.key,
    required this.isDark,
    required this.selectedBytes,
    required this.emptyTitle,
    required this.emptySubtitle,
    required this.onPicked,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final border = isDark ? VayuColors.darkBorder : VayuColors.lightBorder;
    final muted = isDark ? VayuColors.darkMuted : VayuColors.lightMuted;
    final accent = isDark ? VayuColors.darkAccent : VayuColors.lightAccent;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: VayuDecorations.card(isDark, radius: 22),
      child: Column(
        children: [
          if (selectedBytes != null) ...[
            Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.memory(
                    selectedBytes!,
                    width: double.infinity,
                    height: 200,
                    fit: BoxFit.contain,
                  ),
                ),
                if (onClear != null)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Material(
                      color: Colors.black.withValues(alpha: 0.6),
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: onClear,
                        child: const Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ] else ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: border),
                color: isDark
                    ? VayuColors.darkSurfaceElevated
                    : VayuColors.lightSurfaceElevated,
              ),
              child: Column(
                children: [
                  Icon(Icons.add_photo_alternate_outlined, size: 34, color: accent),
                  const SizedBox(height: 8),
                  Text(
                    emptyTitle,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    emptySubtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final picked =
                        await pickStudioPhoto(context, ImageSource.gallery);
                    if (picked != null) onPicked(picked);
                  },
                  icon: const Icon(Icons.photo_library_outlined, size: 17),
                  label: const Text('Gallery'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final picked =
                        await pickStudioPhoto(context, ImageSource.camera);
                    if (picked != null) onPicked(picked);
                  },
                  icon: const Icon(Icons.camera_alt_outlined, size: 17),
                  label: const Text('Camera'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class BeforeAfterComparisonView extends StatefulWidget {
  final bool isDark;
  final Uint8List? beforeBytes;
  final String? beforeUrl;
  final String afterUrl;
  final String afterCacheKey;

  const BeforeAfterComparisonView({
    super.key,
    required this.isDark,
    this.beforeBytes,
    this.beforeUrl,
    required this.afterUrl,
    required this.afterCacheKey,
  });

  @override
  State<BeforeAfterComparisonView> createState() =>
      _BeforeAfterComparisonViewState();
}

class _BeforeAfterComparisonViewState extends State<BeforeAfterComparisonView> {
  double _split = 0.5;

  Widget _buildBefore() {
    if (widget.beforeBytes != null) {
      return Image.memory(widget.beforeBytes!, fit: BoxFit.contain);
    }
    if ((widget.beforeUrl ?? '').isNotEmpty) {
      return StudioImageNetworkView(
        url: widget.beforeUrl!,
        fit: BoxFit.contain,
        borderRadius: 0,
      );
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final hasBefore =
        widget.beforeBytes != null || (widget.beforeUrl ?? '').isNotEmpty;
    if (!hasBefore) {
      return AspectRatio(
        aspectRatio: 1,
        child: StudioImageNetworkView(
          url: widget.afterUrl,
          cacheKey: widget.afterCacheKey,
          fit: BoxFit.contain,
          borderRadius: 18,
        ),
      );
    }

    return AspectRatio(
      aspectRatio: 1,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: LayoutBuilder(
          builder: (ctx, constraints) {
            final width = constraints.maxWidth;
            final dividerX = width * _split;
            return GestureDetector(
              onHorizontalDragUpdate: (d) {
                setState(() {
                  _split = (_split + d.delta.dx / width).clamp(0.05, 0.95);
                });
              },
              onTapDown: (d) {
                setState(() {
                  _split = (d.localPosition.dx / width).clamp(0.05, 0.95);
                });
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  StudioImageNetworkView(
                    url: widget.afterUrl,
                    cacheKey: widget.afterCacheKey,
                    fit: BoxFit.contain,
                    borderRadius: 0,
                  ),
                  ClipRect(
                    clipper: _LeftClipper(dividerX),
                    child: _buildBefore(),
                  ),
                  Positioned(
                    left: dividerX - 1,
                    top: 0,
                    bottom: 0,
                    child: Container(
                      width: 2,
                      color: Colors.white.withValues(alpha: 0.9),
                    ),
                  ),
                  Positioned(
                    left: dividerX - 16,
                    top: constraints.maxHeight / 2 - 16,
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.72),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                      child: const Icon(
                        Icons.compare_arrows_rounded,
                        size: 18,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  Positioned(
                    left: 10,
                    bottom: 10,
                    child: _badge('BEFORE'),
                  ),
                  Positioned(
                    right: 10,
                    bottom: 10,
                    child: _badge('AFTER'),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _badge(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: GoogleFonts.jetBrainsMono(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}

class _LeftClipper extends CustomClipper<Rect> {
  final double width;
  const _LeftClipper(this.width);

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, width, size.height);

  @override
  bool shouldReclip(_LeftClipper oldClipper) => oldClipper.width != width;
}

class _MaskStroke {
  final List<Offset> points;
  final double strokeWidth;
  _MaskStroke({required this.points, required this.strokeWidth});
}

Future<Uint8List?> showMaskPainterDialog({
  required BuildContext context,
  required bool isDark,
  required Uint8List imageBytes,
}) {
  return showDialog<Uint8List?>(
    context: context,
    builder: (_) => _MaskPainterDialog(
      isDark: isDark,
      imageBytes: imageBytes,
    ),
  );
}

class _MaskPainterDialog extends StatefulWidget {
  final bool isDark;
  final Uint8List imageBytes;
  const _MaskPainterDialog({required this.isDark, required this.imageBytes});

  @override
  State<_MaskPainterDialog> createState() => _MaskPainterDialogState();
}

class _MaskPainterDialogState extends State<_MaskPainterDialog> {
  final List<_MaskStroke> _strokes = [];
  double _brushWidth = 26;
  Size _canvasSize = const Size(300, 300);

  Future<void> _exportMask() async {
    if (_strokes.isEmpty) {
      Navigator.of(context).pop(null);
      return;
    }
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final w = _canvasSize.width.round().clamp(64, 1024);
    final h = _canvasSize.height.round().clamp(64, 1024);

    canvas.drawRect(
      Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      Paint()..color = Colors.black,
    );

    for (final s in _strokes) {
      final paint = Paint()
        ..color = Colors.white
        ..strokeWidth = s.strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      if (s.points.length == 1) {
        canvas.drawCircle(s.points.first, s.strokeWidth / 2, paint..style = PaintingStyle.fill);
      } else {
        final path = Path()..moveTo(s.points.first.dx, s.points.first.dy);
        for (int i = 1; i < s.points.length; i++) {
          path.lineTo(s.points[i].dx, s.points[i].dy);
        }
        canvas.drawPath(path, paint);
      }
    }

    final picture = recorder.endRecording();
    final img = await picture.toImage(w, h);
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    if (!mounted) return;
    Navigator.of(context).pop(byteData?.buffer.asUint8List());
  }

  @override
  Widget build(BuildContext context) {
    final bg = widget.isDark ? VayuColors.darkSurface : VayuColors.lightSurface;
    final accent = widget.isDark ? VayuColors.darkAccent : VayuColors.lightAccent;

    return Dialog(
      backgroundColor: bg,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text(
                  'Paint Edit Mask',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Undo',
                  icon: const Icon(Icons.undo_rounded),
                  onPressed: _strokes.isEmpty
                      ? null
                      : () => setState(() => _strokes.removeLast()),
                ),
                IconButton(
                  tooltip: 'Clear',
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: _strokes.isEmpty
                      ? null
                      : () => setState(() => _strokes.clear()),
                ),
              ],
            ),
            const Text(
              'Highlight ONLY the area to change. Unpainted regions stay protected.',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            AspectRatio(
              aspectRatio: 1,
              child: LayoutBuilder(
                builder: (_, box) {
                  _canvasSize = Size(box.maxWidth, box.maxHeight);
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: GestureDetector(
                      onPanStart: (d) {
                        setState(() {
                          _strokes.add(_MaskStroke(
                            points: [d.localPosition],
                            strokeWidth: _brushWidth,
                          ));
                        });
                      },
                      onPanUpdate: (d) {
                        setState(() {
                          _strokes.last.points.add(d.localPosition);
                        });
                      },
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.memory(widget.imageBytes, fit: BoxFit.contain),
                          CustomPaint(painter: _MaskOverlayPainter(_strokes)),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Text('Brush', style: TextStyle(fontSize: 12)),
                Expanded(
                  child: Slider(
                    value: _brushWidth,
                    min: 10,
                    max: 56,
                    activeColor: accent,
                    onChanged: (v) => setState(() => _brushWidth = v),
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(null),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: _exportMask,
                    child: const Text('Apply Mask'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MaskOverlayPainter extends CustomPainter {
  final List<_MaskStroke> strokes;
  const _MaskOverlayPainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in strokes) {
      final paint = Paint()
        ..color = VayuColors.pink.withValues(alpha: 0.55)
        ..strokeWidth = s.strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      if (s.points.length == 1) {
        canvas.drawCircle(
          s.points.first,
          s.strokeWidth / 2,
          paint..style = PaintingStyle.fill,
        );
      } else {
        final p = Path()..moveTo(s.points.first.dx, s.points.first.dy);
        for (int i = 1; i < s.points.length; i++) {
          p.lineTo(s.points[i].dx, s.points[i].dy);
        }
        canvas.drawPath(p, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_MaskOverlayPainter oldDelegate) => true;
}

class ModelPickerButton extends StatelessWidget {
  final bool isDark;
  final ImageOperationType operation;
  final String selectedModelId;
  final ImageStudioController controller;
  final void Function(String modelId) onChanged;

  const ModelPickerButton({
    super.key,
    required this.isDark,
    required this.operation,
    required this.selectedModelId,
    required this.controller,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final surface = isDark ? VayuColors.darkSurface : VayuColors.lightSurface;
    final border = isDark ? VayuColors.darkBorder : VayuColors.lightBorder;
    final muted = isDark ? VayuColors.darkMuted : VayuColors.lightMuted;
    final accent = isDark ? VayuColors.darkAccent : VayuColors.lightAccent;

    final selectedModel = selectedModelId == 'auto'
        ? null
        : controller.registry.findById(selectedModelId);

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _openModelSheet(context),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border),
        ),
        child: Row(
          children: [
            Icon(Icons.auto_awesome_rounded, size: 18, color: accent),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    selectedModel == null
                        ? 'Auto Model Router'
                        : selectedModel.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    selectedModel == null
                        ? 'Automatically picks the best configured provider'
                        : '${selectedModel.provider.label} • ${selectedModel.available ? 'Ready' : 'Needs Edge Secret'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: muted),
                  ),
                ],
              ),
            ),
            Icon(Icons.expand_more_rounded, color: muted),
          ],
        ),
      ),
    );
  }

  void _openModelSheet(BuildContext context) {
    final models = controller.registry.modelsFor(operation);
    final bg = isDark ? VayuColors.darkBg : VayuColors.lightBg;
    final border = isDark ? VayuColors.darkBorder : VayuColors.lightBorder;
    final muted = isDark ? VayuColors.darkMuted : VayuColors.lightMuted;
    final accent = isDark ? VayuColors.darkAccent : VayuColors.lightAccent;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.72,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            border: Border.all(color: border),
          ),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Select Model (${operation.label})',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    ListTile(
                      leading: Icon(Icons.bolt_rounded, color: accent),
                      title: const Text('Auto Model Router'),
                      subtitle: Text(
                        'Routes automatically by task, quality, and configured keys',
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                      trailing: selectedModelId == 'auto'
                          ? Icon(Icons.check_circle_rounded, color: accent)
                          : null,
                      onTap: () {
                        Navigator.of(ctx).pop();
                        onChanged('auto');
                      },
                    ),
                    Divider(color: border, height: 1),
                    ...models.map((m) {
                      final active = m.id == selectedModelId;
                      return ListTile(
                        leading: Icon(
                          m.available
                              ? Icons.check_circle_outline_rounded
                              : Icons.vpn_key_outlined,
                          color: m.available ? accent : muted,
                        ),
                        title: Text(m.displayName),
                        subtitle: Text(
                          '${m.provider.label} • ${m.available ? m.description : 'Requires Edge Function secret'}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: muted),
                        ),
                        trailing: active
                            ? Icon(Icons.check_circle_rounded, color: accent)
                            : null,
                        onTap: () {
                          Navigator.of(ctx).pop();
                          onChanged(m.id);
                        },
                      );
                    }),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

void showCreationDetailModal({
  required BuildContext context,
  required bool isDark,
  required ImageGenerationRecord record,
  required ImageStudioController controller,
  void Function(ImageGenerationRecord record)? onSendToEdit,
  bool allowDelete = false,
}) {
  final bg = isDark ? VayuColors.darkBg : VayuColors.lightBg;
  final border = isDark ? VayuColors.darkBorder : VayuColors.lightBorder;
  final muted = isDark ? VayuColors.darkMuted : VayuColors.lightMuted;
  final accent = isDark ? VayuColors.darkAccent : VayuColors.lightAccent;

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(ctx).height * 0.90,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(color: border),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Text(
                    '${record.operationType.label} Output',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              if (record.hasOutput)
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: InteractiveViewer(
                      maxScale: 4.0,
                      child: StudioImageNetworkView(
                        url: record.signedOutputUrl!,
                        cacheKey: record.outputPath,
                        fit: BoxFit.contain,
                        borderRadius: 0,
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: VayuDecorations.card(isDark, radius: 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      record.prompt,
                      style: const TextStyle(fontSize: 13.5, height: 1.4),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _metaChip(record.model, accent),
                        _metaChip(record.operationType.label, muted),
                        if ((record.aspectRatio ?? '').isNotEmpty)
                          _metaChip(record.aspectRatio!, muted),
                        _metaChip(
                          '${record.createdAt.year}-${record.createdAt.month.toString().padLeft(2, '0')}-${record.createdAt.day.toString().padLeft(2, '0')}',
                          muted,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (record.hasOutput)
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: () async {
                          HapticFeedback.lightImpact();
                          try {
                            final msg = await controller.exportService
                                .saveToDevice(record.signedOutputUrl!);
                            if (ctx.mounted) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(content: Text(msg)),
                              );
                            }
                          } catch (e) {
                            if (ctx.mounted) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(content: Text('Save failed: $e')),
                              );
                            }
                          }
                        },
                        icon: const Icon(Icons.download_rounded, size: 18),
                        label: const Text('Save'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: () async {
                          HapticFeedback.lightImpact();
                          try {
                            await controller.exportService.shareImage(
                              record.signedOutputUrl!,
                              caption: 'Created with V.A.Y.U AI Image Studio',
                            );
                          } catch (e) {
                            if (ctx.mounted) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(content: Text('Share failed: $e')),
                              );
                            }
                          }
                        },
                        icon: const Icon(Icons.share_outlined, size: 18),
                        label: const Text('Share'),
                      ),
                    ),
                  ],
                ),
              if (onSendToEdit != null && record.hasOutput) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    onSendToEdit(record);
                  },
                  icon: const Icon(Icons.auto_fix_high_outlined, size: 18),
                  label: const Text('Edit This Image'),
                ),
              ],
              if (!kIsWeb && Platform.isAndroid && record.hasOutput) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    HapticFeedback.lightImpact();
                    try {
                      final ok = await controller.exportService
                          .setAsWallpaper(record.signedOutputUrl!);
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(
                            content: Text(
                              ok
                                  ? 'Wallpaper updated!'
                                  : 'Could not set wallpaper.',
                            ),
                          ),
                        );
                      }
                    } catch (e) {
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(content: Text('Wallpaper failed: $e')),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.wallpaper_rounded, size: 18),
                  label: const Text('Set as Wallpaper'),
                ),
              ],
              if (allowDelete) ...[
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () async {
                    await controller.deleteCreation(record);
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  },
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: VayuColors.pink,
                    size: 18,
                  ),
                  label: const Text(
                    'Delete Creation',
                    style: TextStyle(color: VayuColors.pink),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

Widget _metaChip(String label, Color color) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      label,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: color,
      ),
    ),
  );
}
