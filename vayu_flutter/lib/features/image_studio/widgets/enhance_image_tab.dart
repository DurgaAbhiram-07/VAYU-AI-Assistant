import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../theme/vayu_theme.dart';
import '../controllers/image_studio_controller.dart';
import '../models/image_model_info.dart';
import '../models/image_requests.dart';
import 'studio_common_widgets.dart';

class EnhanceImageTab extends StatefulWidget {
  final bool isDark;
  final ImageStudioController controller;

  const EnhanceImageTab({
    super.key,
    required this.isDark,
    required this.controller,
  });

  @override
  State<EnhanceImageTab> createState() => _EnhanceImageTabState();
}

class _EnhanceImageTabState extends State<EnhanceImageTab> {
  Uint8List? _sourceBytes;
  String? _sourceName;
  ImageEnhanceMode _mode = ImageEnhanceMode.detail;
  String _selectedModelId = 'auto';

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final muted = isDark ? VayuColors.darkMuted : VayuColors.lightMuted;
    final accent = isDark ? VayuColors.darkAccent : VayuColors.lightAccent;
    final ctrl = widget.controller;
    final latest = ctrl.latestBeforeAfterRecord;

    final routePreview = ctrl.router.resolve(
      operation: ImageOperationType.enhance,
      requestedModelId: _selectedModelId,
      requiresUpscale: _mode.requiresUpscale,
    );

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
            emptyTitle: 'Upload a photo to enhance',
            emptySubtitle:
                'Sharpen clarity, balance lighting & color, reduce noise, or upscale resolution cleanly.',
            onPicked: (picked) => setState(() {
              _sourceBytes = picked.bytes;
              _sourceName = picked.name;
            }),
            onClear: () => setState(() => _sourceBytes = null),
          ),
          const SizedBox(height: 14),
          Text(
            'ENHANCEMENT PIPELINE',
            style: GoogleFonts.jetBrainsMono(
              fontSize: 10.5,
              color: muted,
              letterSpacing: 1.1,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: ImageEnhanceMode.values.map((m) {
              return ChoiceChip(
                selected: _mode == m,
                label: Text(m.label, style: const TextStyle(fontSize: 12)),
                selectedColor: accent.withValues(alpha: 0.16),
                onSelected: (_) => setState(() => _mode = m),
              );
            }).toList(),
          ),
          if (!routePreview.isSupported) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: VayuColors.peach.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: VayuColors.peach.withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                routePreview.reason,
                style: TextStyle(fontSize: 12, color: muted, height: 1.35),
              ),
            ),
          ],
          const SizedBox(height: 12),
          ModelPickerButton(
            isDark: isDark,
            operation: ImageOperationType.enhance,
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
                              content: Text('Please select a photo first.'),
                            ),
                          );
                          return;
                        }
                        ctrl.runEnhance(
                          sourceBytes: _sourceBytes!,
                          sourceFileName: _sourceName,
                          mode: _mode,
                          modelId: _selectedModelId,
                        );
                      },
                icon: const Icon(Icons.high_quality_rounded, size: 19),
                label: Text(
                  ctrl.isBusy ? 'Enhancing...' : 'Enhance Photo',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                  ),
                ),
              ),
            ),
          ),
          if (latest != null &&
              latest.operationType == ImageOperationType.enhance &&
              latest.hasOutput) ...[
            const SizedBox(height: 20),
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
