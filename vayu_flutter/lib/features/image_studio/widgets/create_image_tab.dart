import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../theme/vayu_theme.dart';
import '../controllers/image_studio_controller.dart';
import '../models/image_generation_record.dart';
import '../models/image_model_info.dart';
import '../models/image_requests.dart';
import 'studio_common_widgets.dart';

class CreateImageTab extends StatefulWidget {
  final bool isDark;
  final ImageStudioController controller;
  final void Function(ImageGenerationRecord record) onSendToEdit;

  const CreateImageTab({
    super.key,
    required this.isDark,
    required this.controller,
    required this.onSendToEdit,
  });

  @override
  State<CreateImageTab> createState() => _CreateImageTabState();
}

class _CreateImageTabState extends State<CreateImageTab> {
  final TextEditingController _promptCtrl = TextEditingController();
  final TextEditingController _negativeCtrl = TextEditingController();

  String _aspectRatio = '1:1';
  String _quality = 'standard';
  String _stylePreset = 'Photorealistic';
  String _selectedModelId = 'auto';
  int _outputCount = 1;

  @override
  void dispose() {
    _promptCtrl.dispose();
    _negativeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final surface = isDark ? VayuColors.darkSurface : VayuColors.lightSurface;
    final border = isDark ? VayuColors.darkBorder : VayuColors.lightBorder;
    final muted = isDark ? VayuColors.darkMuted : VayuColors.lightMuted;
    final accent = isDark ? VayuColors.darkAccent : VayuColors.lightAccent;

    final ctrl = widget.controller;
    final manualModel = _selectedModelId == 'auto'
        ? null
        : ctrl.registry.findById(_selectedModelId);
    final supportsNegative = manualModel == null || manualModel.supportsNegativePrompt;
    final maxOutputs = manualModel?.maxOutputs ?? 1;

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
          Container(
            padding: const EdgeInsets.all(14),
            decoration: VayuDecorations.card(isDark, radius: 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Prompt',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _promptCtrl,
                  minLines: 3,
                  maxLines: 5,
                  textInputAction: TextInputAction.newline,
                  decoration: InputDecoration(
                    hintText:
                        'Describe your scene, subject, camera lens, and lighting...',
                    hintStyle: TextStyle(fontSize: 13.5, color: muted),
                    filled: true,
                    fillColor: isDark
                        ? VayuColors.darkSurfaceElevated
                        : VayuColors.lightSurfaceElevated,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: border),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (supportsNegative)
                  TextField(
                    controller: _negativeCtrl,
                    decoration: InputDecoration(
                      labelText: 'Negative prompt (optional)',
                      hintText: 'blurry, extra fingers, watermark, low contrast',
                      hintStyle: TextStyle(fontSize: 12.5, color: muted),
                      isDense: true,
                      filled: true,
                      fillColor: surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: border),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _sectionLabel('STYLE PRESET', muted),
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: StylePresetOption.all.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final style = StylePresetOption.all[i];
                final active = _stylePreset == style;
                return ChoiceChip(
                  selected: active,
                  label: Text(style, style: const TextStyle(fontSize: 12)),
                  selectedColor: accent.withValues(alpha: 0.16),
                  onSelected: (_) => setState(() => _stylePreset = style),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          _sectionLabel('ASPECT RATIO', muted),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: AspectRatioOption.defaults.map((opt) {
              final active = _aspectRatio == opt.value;
              return ChoiceChip(
                selected: active,
                label: Text(opt.value, style: const TextStyle(fontSize: 12)),
                selectedColor: accent.withValues(alpha: 0.16),
                onSelected: (_) => setState(() => _aspectRatio = opt.value),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: border),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _quality,
                      isExpanded: true,
                      items: const [
                        DropdownMenuItem(
                          value: 'standard',
                          child: Text('Standard Quality', style: TextStyle(fontSize: 13)),
                        ),
                        DropdownMenuItem(
                          value: 'high',
                          child: Text('High Detail (2K)', style: TextStyle(fontSize: 13)),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _quality = v);
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: border),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      value: _outputCount.clamp(1, maxOutputs > 1 ? 4 : 1),
                      isExpanded: true,
                      items: [1, if (maxOutputs > 1) 2, if (maxOutputs >= 4) 4]
                          .map(
                            (count) => DropdownMenuItem(
                              value: count,
                              child: Text(
                                '$count ${count == 1 ? 'Image' : 'Images'}',
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _outputCount = v);
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ModelPickerButton(
            isDark: isDark,
            operation: ImageOperationType.generate,
            selectedModelId: _selectedModelId,
            controller: ctrl,
            onChanged: (id) => setState(() {
              _selectedModelId = id;
              _outputCount = 1;
            }),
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
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                onPressed: ctrl.isBusy
                    ? null
                    : () {
                        final p = _promptCtrl.text.trim();
                        if (p.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Please enter a prompt to generate an image.'),
                            ),
                          );
                          return;
                        }
                        ctrl.generateImage(
                          ImageGenerateRequest(
                            prompt: p,
                            negativePrompt: _negativeCtrl.text.trim(),
                            modelId: _selectedModelId,
                            aspectRatio: _aspectRatio,
                            quality: _quality,
                            stylePreset: _stylePreset,
                            outputCount: _outputCount,
                          ),
                        );
                      },
                icon: ctrl.isBusy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.auto_awesome_rounded, size: 19),
                label: Text(
                  ctrl.isBusy ? 'Generating...' : 'Generate Image',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                  ),
                ),
              ),
            ),
          ),
          if (ctrl.latestOutputs.isNotEmpty) ...[
            const SizedBox(height: 20),
            _sectionLabel('LATEST RESULTS', muted),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: ctrl.latestOutputs.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: ctrl.latestOutputs.length > 1 ? 2 : 1,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 0.9,
              ),
              itemBuilder: (_, i) {
                final rec = ctrl.latestOutputs[i];
                return InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => showCreationDetailModal(
                    context: context,
                    isDark: isDark,
                    record: rec,
                    controller: ctrl,
                    onSendToEdit: widget.onSendToEdit,
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: VayuDecorations.card(isDark, radius: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: rec.hasOutput
                              ? StudioImageNetworkView(
                                  url: rec.signedOutputUrl!,
                                  cacheKey: rec.outputPath,
                                  borderRadius: 14,
                                )
                              : const Center(child: Icon(Icons.image_outlined)),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          rec.model,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: muted),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _sectionLabel(String title, Color muted) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, left: 2),
      child: Text(
        title,
        style: GoogleFonts.jetBrainsMono(
          fontSize: 10.5,
          letterSpacing: 1.1,
          fontWeight: FontWeight.w600,
          color: muted,
        ),
      ),
    );
  }
}
