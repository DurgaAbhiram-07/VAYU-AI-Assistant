import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../theme/vayu_theme.dart';
import '../controllers/image_studio_controller.dart';
import '../models/image_generation_record.dart';
import '../widgets/background_studio_tab.dart';
import '../widgets/create_image_tab.dart';
import '../widgets/edit_image_tab.dart';
import '../widgets/enhance_image_tab.dart';
import '../widgets/my_creations_tab.dart';

class ImageStudioScreen extends StatefulWidget {
  final bool isDark;
  final ImageStudioController? controller;
  final int initialSectionIndex;

  const ImageStudioScreen({
    super.key,
    required this.isDark,
    this.controller,
    this.initialSectionIndex = 0,
  });

  @override
  State<ImageStudioScreen> createState() => _ImageStudioScreenState();
}

class _ImageStudioScreenState extends State<ImageStudioScreen> {
  late final ImageStudioController _controller;
  late final bool _ownsController;
  late int _sectionIndex;
  Uint8List? _editSeedBytes;

  static const List<({IconData icon, String label})> _sections = [
    (icon: Icons.auto_awesome_rounded, label: 'Create'),
    (icon: Icons.auto_fix_high_rounded, label: 'Edit'),
    (icon: Icons.high_quality_rounded, label: 'Enhance'),
    (icon: Icons.layers_outlined, label: 'Background'),
    (icon: Icons.collections_outlined, label: 'My Creations'),
  ];

  @override
  void initState() {
    super.initState();
    _sectionIndex = widget.initialSectionIndex.clamp(0, _sections.length - 1);
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? ImageStudioController();
    _controller.addListener(_onControllerUpdate);
    _controller.initialize();
  }

  void _onControllerUpdate() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerUpdate);
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  Future<void> _sendRecordToEdit(ImageGenerationRecord record) async {
    if (!record.hasOutput) return;
    try {
      final bytes = await _controller.exportService
          .downloadImageBytes(record.signedOutputUrl!);
      if (!mounted) return;
      setState(() {
        _editSeedBytes = bytes;
        _sectionIndex = 1;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open image for editing: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final surface = isDark ? VayuColors.darkSurface : VayuColors.lightSurface;
    final border = isDark ? VayuColors.darkBorder : VayuColors.lightBorder;
    final accent = isDark ? VayuColors.darkAccent : VayuColors.lightAccent;
    final muted = isDark ? VayuColors.darkMuted : VayuColors.lightMuted;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    onPressed: () => Navigator.of(context).pop(),
                    style: IconButton.styleFrom(
                      backgroundColor: surface,
                      side: BorderSide(color: border),
                    ),
                    icon: const Icon(Icons.arrow_back_rounded, size: 19),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'AI Image Studio',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 17.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          _controller.registry.hasAnyConfiguredModel
                              ? 'Free no-billing AI models ready'
                              : 'Configure a provider secret to begin',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: muted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh models & history',
                    onPressed: _controller.isBusy
                        ? null
                        : () => _controller.initialize(),
                    style: IconButton.styleFrom(
                      backgroundColor: surface,
                      side: BorderSide(color: border),
                    ),
                    icon: Icon(Icons.refresh_rounded, size: 19, color: accent),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 40,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                scrollDirection: Axis.horizontal,
                itemCount: _sections.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final s = _sections[i];
                  final active = _sectionIndex == i;
                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _sectionIndex = i);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: active && !isDark
                            ? accent
                            : (!active ? surface : null),
                        gradient: active && isDark
                            ? VayuColors.darkPillGradient
                            : null,
                        borderRadius: BorderRadius.circular(999),
                        border: active
                            ? null
                            : Border.all(color: border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            s.icon,
                            size: 15,
                            color: active ? Colors.white : muted,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            s.label,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: active ? Colors.white : muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: IndexedStack(
                index: _sectionIndex,
                children: [
                  TickerMode(
                    enabled: _sectionIndex == 0,
                    child: CreateImageTab(
                      isDark: isDark,
                      controller: _controller,
                      onSendToEdit: _sendRecordToEdit,
                    ),
                  ),
                  TickerMode(
                    enabled: _sectionIndex == 1,
                    child: EditImageTab(
                      isDark: isDark,
                      controller: _controller,
                      initialBytes: _editSeedBytes,
                    ),
                  ),
                  TickerMode(
                    enabled: _sectionIndex == 2,
                    child: EnhanceImageTab(
                      isDark: isDark,
                      controller: _controller,
                    ),
                  ),
                  TickerMode(
                    enabled: _sectionIndex == 3,
                    child: BackgroundStudioTab(
                      isDark: isDark,
                      controller: _controller,
                    ),
                  ),
                  TickerMode(
                    enabled: _sectionIndex == 4,
                    child: MyCreationsTab(
                      isDark: isDark,
                      controller: _controller,
                      onSendToEdit: _sendRecordToEdit,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
