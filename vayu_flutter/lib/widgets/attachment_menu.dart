import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import '../theme/vayu_theme.dart';

enum AttachmentMenuAction { camera, photos, files, plugins, thinkHarder }

class PendingAttachment {
  final String name;
  final Uint8List? imageBytes;
  final Uint8List? fileBytes;
  final String? mimeType;
  final String? textSnippet;
  final int? sizeBytes;

  const PendingAttachment({
    required this.name,
    this.imageBytes,
    this.fileBytes,
    this.mimeType,
    this.textSnippet,
    this.sizeBytes,
  });

  bool get isImage => imageBytes != null;
  bool get isPdf =>
      fileBytes != null &&
      ((mimeType ?? '').toLowerCase().contains('pdf') ||
          name.toLowerCase().endsWith('.pdf'));
}

/// Shows the compact, bottom-left floating white popover card matching the
/// exact clean layout & icon pill rows from the reference UI.
Future<AttachmentMenuAction?> showReferenceAttachmentMenu({
  required BuildContext context,
  required bool isDark,
  required bool thinkHarderActive,
}) {
  HapticFeedback.lightImpact();
  return showGeneralDialog<AttachmentMenuAction>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close attachment menu',
    barrierColor: Colors.black.withValues(alpha: isDark ? 0.35 : 0.14),
    transitionDuration: const Duration(milliseconds: 190),
    pageBuilder: (dialogCtx, _, __) {
      return SafeArea(
        child: Align(
          alignment: Alignment.bottomLeft,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 86),
            child: Material(
              color: Colors.transparent,
              child: _AttachmentMenuCard(
                isDark: isDark,
                thinkHarderActive: thinkHarderActive,
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (_, anim, __, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.90, end: 1.0).animate(curved),
          alignment: Alignment.bottomLeft,
          child: child,
        ),
      );
    },
  );
}

class _AttachmentMenuCard extends StatelessWidget {
  final bool isDark;
  final bool thinkHarderActive;

  const _AttachmentMenuCard({
    required this.isDark,
    required this.thinkHarderActive,
  });

  @override
  Widget build(BuildContext context) {
    final cardColor = isDark ? VayuColors.darkSurface : Colors.white;
    final circleBg =
        isDark ? VayuColors.darkSurfaceElevated : const Color(0xFFF3F4F6);
    final labelColor = isDark ? VayuColors.darkText : const Color(0xFF1A1B22);
    final accent = isDark ? VayuColors.darkAccent : VayuColors.lightAccent;
    final border = isDark ? VayuColors.darkBorder : const Color(0xFFEDEEF3);

    return Container(
      width: 236,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.36 : 0.10),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _MenuRow(
            icon: Icons.camera_alt_outlined,
            label: 'Camera',
            circleBg: circleBg,
            textColor: labelColor,
            onTap: () => Navigator.of(context).pop(AttachmentMenuAction.camera),
          ),
          _MenuRow(
            icon: Icons.photo_library_outlined,
            label: 'Photos',
            circleBg: circleBg,
            textColor: labelColor,
            onTap: () => Navigator.of(context).pop(AttachmentMenuAction.photos),
          ),
          _MenuRow(
            icon: Icons.attach_file_rounded,
            label: 'Files',
            circleBg: circleBg,
            textColor: labelColor,
            onTap: () => Navigator.of(context).pop(AttachmentMenuAction.files),
          ),
          _MenuRow(
            icon: Icons.alternate_email_rounded,
            label: 'Plugins',
            circleBg: circleBg,
            textColor: labelColor,
            onTap: () => Navigator.of(context).pop(AttachmentMenuAction.plugins),
          ),
          _MenuRow(
            icon: Icons.speed_rounded,
            label: 'Think harder',
            circleBg:
                thinkHarderActive ? accent.withValues(alpha: 0.14) : circleBg,
            iconColor: thinkHarderActive ? accent : labelColor,
            textColor: thinkHarderActive ? accent : labelColor,
            trailing: thinkHarderActive
                ? Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'ON',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  )
                : null,
            onTap: () =>
                Navigator.of(context).pop(AttachmentMenuAction.thinkHarder),
          ),
        ],
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color circleBg;
  final Color? iconColor;
  final Color textColor;
  final Widget? trailing;
  final VoidCallback onTap;

  const _MenuRow({
    required this.icon,
    required this.label,
    required this.circleBg,
    this.iconColor,
    required this.textColor,
    this.trailing,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: circleBg,
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 19,
                color: iconColor ?? textColor,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: textColor,
                ),
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}

/// Helper to pick from Camera or Gallery cleanly, or native SAF document picker.
class AttachmentPickerHelper {
  static const MethodChannel _nativeChannel =
      MethodChannel('com.vayu.assistant/device');

  static Future<PendingAttachment?> pickImage(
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
                content: Text('Camera permission is required to take a photo.'),
              ),
            );
          }
          return null;
        }
      }

      final picker = ImagePicker();
      final xFile = await picker.pickImage(
        source: source,
        maxWidth: 1280,
        imageQuality: 85,
      );
      if (xFile == null) return null;
      final bytes = await xFile.readAsBytes();
      return PendingAttachment(
        name: xFile.name.isEmpty ? 'Photo' : xFile.name,
        imageBytes: bytes,
        sizeBytes: bytes.length,
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not pick image: $e')),
        );
      }
      return null;
    }
  }

  static Future<PendingAttachment?> pickDocument(BuildContext context) async {
    try {
      final raw = await _nativeChannel.invokeMethod<Map<Object?, Object?>>(
        'pickDocument',
      );
      if (raw == null) return null;
      final name = (raw['name'] ?? 'Document').toString();
      final mime = raw['mime']?.toString();
      final size = (raw['size'] as num?)?.toInt();
      final img = raw['imageBytes'] as Uint8List?;
      final file = raw['fileBytes'] as Uint8List?;
      final txt = raw['textContent']?.toString();
      return PendingAttachment(
        name: name,
        imageBytes: img,
        fileBytes: file,
        mimeType: mime,
        textSnippet: txt,
        sizeBytes: size,
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not attach file: $e')),
        );
      }
      return null;
    }
  }
}

/// Shows available Android device control plugins when "Plugins" is chosen.
void showVayuPluginsSheet({
  required BuildContext context,
  required bool isDark,
  required void Function(String prompt) onSelectPluginPrompt,
  VoidCallback? onOpenImageStudio,
}) {
  final bg = isDark ? VayuColors.darkBg : VayuColors.lightBg;
  final border = isDark ? VayuColors.darkBorder : VayuColors.lightBorder;
  final muted = isDark ? VayuColors.darkMuted : VayuColors.lightMuted;
  final accent = isDark ? VayuColors.darkAccent : VayuColors.lightAccent;

  final plugins = <({IconData icon, String title, String subtitle, String prompt})>[
    (
      icon: Icons.play_circle_outline_rounded,
      title: 'YouTube Play & Search',
      subtitle: 'Play songs or videos directly on YouTube',
      prompt: 'Open YouTube and play ',
    ),
    (
      icon: Icons.chat_outlined,
      title: 'WhatsApp Message',
      subtitle: 'Pre-fill a WhatsApp message to any contact',
      prompt: 'Open WhatsApp and send hi to ',
    ),
    (
      icon: Icons.flashlight_on_outlined,
      title: 'Flashlight Control',
      subtitle: 'Turn phone torch ON or OFF immediately',
      prompt: 'Toggle flashlight',
    ),
    (
      icon: Icons.alarm_outlined,
      title: 'System Alarm',
      subtitle: 'Schedule a native Android alarm',
      prompt: 'Morning 6:30 alarm pettu',
    ),
    (
      icon: Icons.timer_outlined,
      title: 'Countdown Timer',
      subtitle: 'Start an in-app timer cleanly',
      prompt: '5 min timer pettu',
    ),
    (
      icon: Icons.location_on_outlined,
      title: 'Google Maps Search',
      subtitle: 'Search places or directions on Maps',
      prompt: 'Open Maps and search ',
    ),
  ];

  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) {
      return Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(color: border),
        ),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: SafeArea(
          top: false,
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
              Row(
                children: [
                  Text(
                    'V.A.Y.U Plugins',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(sheetCtx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (onOpenImageStudio != null) ...[
                InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    onOpenImageStudio();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: VayuDecorations.card(isDark, radius: 18),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: VayuColors.pink.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.auto_awesome_rounded,
                            color: VayuColors.pink,
                            size: 19,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'AI Image Studio',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Create, edit, enhance & remove backgrounds',
                                style: TextStyle(fontSize: 12, color: muted),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded, color: muted),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: plugins.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final item = plugins[i];
                    return InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        onSelectPluginPrompt(item.prompt);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: VayuDecorations.card(isDark, radius: 18),
                        child: Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.12),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(item.icon, color: accent, size: 19),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    item.subtitle,
                                    style: TextStyle(fontSize: 12, color: muted),
                                  ),
                                ],
                              ),
                            ),
                            Icon(Icons.chevron_right_rounded, color: muted),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class AttachmentPreviewPill extends StatelessWidget {
  final bool isDark;
  final PendingAttachment attachment;
  final VoidCallback onClear;

  const AttachmentPreviewPill({
    super.key,
    required this.isDark,
    required this.attachment,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final muted = isDark ? VayuColors.darkMuted : VayuColors.lightMuted;
    final accent = isDark ? VayuColors.darkAccent : VayuColors.lightAccent;

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: VayuDecorations.card(isDark, radius: 18),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (attachment.imageBytes != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.memory(
                attachment.imageBytes!,
                width: 36,
                height: 36,
                fit: BoxFit.cover,
              ),
            )
          else
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.description_outlined, size: 18, color: accent),
            ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              attachment.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 6),
          InkWell(
            onTap: onClear,
            borderRadius: BorderRadius.circular(999),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(Icons.close_rounded, size: 16, color: muted),
            ),
          ),
        ],
      ),
    );
  }
}
