import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../theme/vayu_theme.dart';
import '../controllers/image_studio_controller.dart';
import '../models/image_model_info.dart';
import '../models/image_requests.dart';
import 'studio_common_widgets.dart';

enum _BgAction { remove, blur, preset, customUpload }

class BackgroundStudioTab extends StatefulWidget {
  final bool isDark;
  final ImageStudioController controller;

  const BackgroundStudioTab({
    super.key,
    required this.isDark,
    required this.controller,
  });

  @override
  State<BackgroundStudioTab> createState() => _BackgroundStudioTabState();
}

class _BackgroundStudioTabState extends State<BackgroundStudioTab> {
  final TextEditingController _customSceneCtrl = TextEditingController();
  Uint8List? _subjectBytes;
  String? _subjectName;
  Uint8List? _customBgBytes;
  _BgAction _action = _BgAction.blur;
  String _selectedPreset = 'Minimal Studio';
  String _selectedModelId = 'auto';

  static const List<({String name, String prompt})> _presets = [
    (
      name: 'Minimal Studio',
      prompt: 'Clean minimalist warm neutral photography studio backdrop with soft diffused key lighting',
    ),
    (
      name: 'Soft Daylight',
      prompt: 'Bright airy sunlit architectural interior backdrop with natural soft shadows',
    ),
    (
      name: 'Warm Bokeh',
      prompt: 'Creamy golden hour outdoor bokeh lights background with shallow depth of field',
    ),
    (
      name: 'Modern Office',
      prompt: 'Contemporary clean glass and wood minimalist workspace background softly out of focus',
    ),
    (
      name: 'Neon Night',
      prompt: 'Moody urban twilight cityscape background with subtle blurred neon reflections',
    ),
    (
      name: 'Golden Hour',
      prompt: 'Scenic mountain horizon at golden sunset with warm ambient rim lighting',
    ),
  ];

  @override
  void dispose() {
    _customSceneCtrl.dispose();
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
            selectedBytes: _subjectBytes,
            emptyTitle: 'Select subject photo',
            emptySubtitle:
                'Natural edge refinement keeps hair, glasses, and facial identity intact while modifying the background.',
            onPicked: (picked) => setState(() {
              _subjectBytes = picked.bytes;
              _subjectName = picked.name;
            }),
            onClear: () => setState(() => _subjectBytes = null),
          ),
          const SizedBox(height: 14),
          Text(
            'BACKGROUND ACTION',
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
            children: [
              _modeChip('Portrait Blur', _BgAction.blur, accent),
              _modeChip('Remove Background', _BgAction.remove, accent),
              _modeChip('Preset Scene', _BgAction.preset, accent),
              _modeChip('Custom BG Upload', _BgAction.customUpload, accent),
            ],
          ),
          if (_action == _BgAction.preset) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _presets.map((p) {
                return ChoiceChip(
                  selected: _selectedPreset == p.name,
                  label: Text(p.name, style: const TextStyle(fontSize: 12)),
                  selectedColor: accent.withValues(alpha: 0.16),
                  onSelected: (_) => setState(() => _selectedPreset = p.name),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _customSceneCtrl,
              decoration: InputDecoration(
                labelText: 'Optional custom background prompt',
                hintText: 'Overrides or refines the preset scene...',
                isDense: true,
                filled: true,
                fillColor:
                    isDark ? VayuColors.darkSurface : VayuColors.lightSurface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: border),
                ),
              ),
            ),
          ],
          if (_action == _BgAction.customUpload) ...[
            const SizedBox(height: 12),
            SourcePhotoPickerCard(
              isDark: isDark,
              selectedBytes: _customBgBytes,
              emptyTitle: 'Upload Custom Background',
              emptySubtitle: 'Select your target background image from gallery or camera.',
              onPicked: (picked) =>
                  setState(() => _customBgBytes = picked.bytes),
              onClear: () => setState(() => _customBgBytes = null),
            ),
          ],
          const SizedBox(height: 12),
          ModelPickerButton(
            isDark: isDark,
            operation: ImageOperationType.background,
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
                        if (_subjectBytes == null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Please select a subject photo first.'),
                            ),
                          );
                          return;
                        }
                        if (_action == _BgAction.customUpload &&
                            _customBgBytes == null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Please upload your custom background image.'),
                            ),
                          );
                          return;
                        }

                        final mode = switch (_action) {
                          _BgAction.remove => ImageEditMode.bgRemove,
                          _BgAction.blur => ImageEditMode.bgBlur,
                          _BgAction.preset || _BgAction.customUpload =>
                            ImageEditMode.bgReplace,
                        };

                        final presetPrompt = _presets
                            .firstWhere((p) => p.name == _selectedPreset)
                            .prompt;
                        final prompt = switch (_action) {
                          _BgAction.remove => 'Remove background',
                          _BgAction.blur =>
                            'Natural portrait background blur keeping crisp hair & subject edges.',
                          _BgAction.preset => _customSceneCtrl.text.trim().isNotEmpty
                              ? _customSceneCtrl.text.trim()
                              : presetPrompt,
                          _BgAction.customUpload =>
                            'Seamlessly blend subject into uploaded background with natural edge light wrap.',
                        };

                        ctrl.runEdit(
                          sourceBytes: _subjectBytes!,
                          sourceFileName: _subjectName,
                          backgroundBytes:
                              _action == _BgAction.customUpload ? _customBgBytes : null,
                          prompt: prompt,
                          mode: mode,
                          modelId: _selectedModelId,
                        );
                      },
                icon: const Icon(Icons.layers_outlined, size: 19),
                label: Text(
                  ctrl.isBusy ? 'Processing Background...' : 'Apply Background Tool',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                  ),
                ),
              ),
            ),
          ),
          if (latest != null &&
              latest.operationType == ImageOperationType.background &&
              latest.hasOutput) ...[
            const SizedBox(height: 20),
            BeforeAfterComparisonView(
              isDark: isDark,
              beforeBytes: _subjectBytes,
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

  Widget _modeChip(String label, _BgAction action, Color accent) {
    return ChoiceChip(
      selected: _action == action,
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selectedColor: accent.withValues(alpha: 0.16),
      onSelected: (_) => setState(() => _action = action),
    );
  }
}
