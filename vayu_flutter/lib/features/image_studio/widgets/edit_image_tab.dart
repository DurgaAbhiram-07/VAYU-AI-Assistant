import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../theme/vayu_theme.dart';
import '../controllers/image_studio_controller.dart';
import '../models/image_model_info.dart';
import '../models/image_requests.dart';
import 'studio_common_widgets.dart';

class EditImageTab extends StatefulWidget {
  final bool isDark;
  final ImageStudioController controller;
  final Uint8List? initialBytes;

  const EditImageTab({
    super.key,
    required this.isDark,
    required this.controller,
    this.initialBytes,
  });

  @override
  State<EditImageTab> createState() => _EditImageTabState();
}

class _EditImageTabState extends State<EditImageTab> {
  final TextEditingController _instructionCtrl = TextEditingController();
  Uint8List? _sourceBytes;
  String? _sourceName;
  Uint8List? _maskBytes;
  ImageEditMode _mode = ImageEditMode.generalEdit;
  String _selectedModelId = 'auto';

  static const List<ImageEditMode> _editModes = [
    ImageEditMode.generalEdit,
    ImageEditMode.inpaint,
    ImageEditMode.objectRemove,
    ImageEditMode.lightingColor,
    ImageEditMode.portraitRetouch,
    ImageEditMode.transform,
    ImageEditMode.bgBlur,
    ImageEditMode.bgReplace,
  ];

  @override
  void initState() {
    super.initState();
    _sourceBytes = widget.initialBytes;
  }

  @override
  void didUpdateWidget(covariant EditImageTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialBytes != null &&
        widget.initialBytes != oldWidget.initialBytes) {
      setState(() {
        _sourceBytes = widget.initialBytes;
        _maskBytes = null;
      });
    }
  }

  @override
  void dispose() {
    _instructionCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final muted = isDark ? VayuColors.darkMuted : VayuColors.lightMuted;
    final accent = isDark ? VayuColors.darkAccent : VayuColors.lightAccent;
    final border = isDark ? VayuColors.darkBorder : VayuColors.lightBorder;
    final ctrl = widget.controller;
    final latest = ctrl.latestBeforeAfterRecord;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StudioFeedbackBanner(
            isDark: isDark,
            errorMessage: ctrl.errorMessage,
            statusMessage: ctrl.statusMessage,
            isBusy: ctrl.isBusy,
            onDismiss: ctrl.clearFeedback,
            onRetryModels: ctrl.refreshModels,
          ),
          SourcePhotoPickerCard(
            isDark: isDark,
            selectedBytes: _sourceBytes,
            emptyTitle: 'Select a photo to edit',
            emptySubtitle:
                'Face identity preservation is active by default — facial features and proportions stay intact unless explicitly requested.',
            onPicked: (picked) => setState(() {
              _sourceBytes = picked.bytes;
              _sourceName = picked.name;
              _maskBytes = null;
            }),
            onClear: () => setState(() {
              _sourceBytes = null;
              _maskBytes = null;
            }),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: accent.withValues(alpha: 0.25)),
            ),
            child: Row(
              children: [
                Icon(Icons.verified_user_outlined, size: 17, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Identity Lock Guard: Facial structure, eyes, skin texture, and hair remain preserved; no AI model can guarantee 100% invariance on heavy full-scene transforms.',
                    style: TextStyle(fontSize: 11.5, color: muted, height: 1.35),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _editModes.map((m) {
              return ChoiceChip(
                selected: _mode == m,
                label: Text(m.label, style: const TextStyle(fontSize: 12)),
                selectedColor: accent.withValues(alpha: 0.16),
                onSelected: (_) => setState(() => _mode = m),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          if (_sourceBytes != null)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final mask = await showMaskPainterDialog(
                        context: context,
                        isDark: isDark,
                        imageBytes: _sourceBytes!,
                      );
                      if (mask != null && mounted) {
                        setState(() => _maskBytes = mask);
                      }
                    },
                    icon: const Icon(Icons.brush_outlined, size: 17),
                    label: Text(
                      _maskBytes == null
                          ? 'Draw Mask (Optional)'
                          : 'Mask Ready (Edit)',
                    ),
                  ),
                ),
                if (_maskBytes != null) ...[
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Clear mask',
                    icon: const Icon(Icons.close_rounded, color: VayuColors.pink),
                    onPressed: () => setState(() => _maskBytes = null),
                  ),
                ],
              ],
            ),
          const SizedBox(height: 12),
          TextField(
            controller: _instructionCtrl,
            minLines: 2,
            maxLines: 4,
            decoration: InputDecoration(
              labelText: 'Editing instruction',
              hintText: _mode == ImageEditMode.objectRemove
                  ? 'Describe the object to remove (e.g., person in background)'
                  : 'e.g., Soften evening shadows and make backdrop cinematic warm bokeh',
              hintStyle: TextStyle(fontSize: 12.5, color: muted),
              filled: true,
              fillColor:
                  isDark ? VayuColors.darkSurface : VayuColors.lightSurface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: border),
              ),
            ),
          ),
          const SizedBox(height: 12),
          ModelPickerButton(
            isDark: isDark,
            operation: ImageOperationType.edit,
            selectedModelId: _selectedModelId,
            controller: ctrl,
            onChanged: (id) => setState(() => _selectedModelId = id),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 50,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: isDark
                    ? VayuColors.darkCtaGradient
                    : VayuColors.buttonGradient,
                borderRadius: BorderRadius.circular(18),
              ),
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  foregroundColor: Colors.white,
                ),
                onPressed: ctrl.isBusy
                    ? null
                    : () {
                        if (_sourceBytes == null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Please upload or capture a photo first.'),
                            ),
                          );
                          return;
                        }
                        final prompt = _instructionCtrl.text.trim();
                        if (prompt.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Please enter editing instructions.'),
                            ),
                          );
                          return;
                        }
                        ctrl.runEdit(
                          sourceBytes: _sourceBytes!,
                          sourceFileName: _sourceName,
                          maskBytes: _maskBytes,
                          prompt: prompt,
                          mode: _mode,
                          modelId: _selectedModelId,
                        );
                      },
                icon: const Icon(Icons.auto_fix_high_rounded, size: 19),
                label: Text(
                  ctrl.isBusy ? 'Processing Edit...' : 'Apply AI Edit',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                  ),
                ),
              ),
            ),
          ),
          if (latest != null &&
              latest.operationType == ImageOperationType.edit &&
              latest.hasOutput) ...[
            const SizedBox(height: 20),
            Text(
              'BEFORE / AFTER COMPARISON',
              style: GoogleFonts.jetBrainsMono(
                fontSize: 10.5,
                color: muted,
                letterSpacing: 1.1,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            BeforeAfterComparisonView(
              isDark: isDark,
              beforeBytes: _sourceBytes,
              beforeUrl: latest.signedSourceUrl,
              afterUrl: latest.signedOutputUrl!,
              afterCacheKey: latest.outputPath ?? latest.id,
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => showCreationDetailModal(
                context: context,
                isDark: isDark,
                record: latest,
                controller: ctrl,
              ),
              icon: const Icon(Icons.open_in_full_rounded, size: 17),
              label: const Text('Preview, Save or Share'),
            ),
          ],
        ],
      ),
    );
  }
}
