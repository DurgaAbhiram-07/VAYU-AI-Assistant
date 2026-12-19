import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../theme/vayu_theme.dart';
import '../controllers/image_studio_controller.dart';
import '../models/image_generation_record.dart';
import '../models/image_model_info.dart';
import 'studio_common_widgets.dart';

class MyCreationsTab extends StatelessWidget {
  final bool isDark;
  final ImageStudioController controller;
  final void Function(ImageGenerationRecord record) onSendToEdit;

  const MyCreationsTab({
    super.key,
    required this.isDark,
    required this.controller,
    required this.onSendToEdit,
  });

  @override
  Widget build(BuildContext context) {
    final muted = isDark ? VayuColors.darkMuted : VayuColors.lightMuted;
    final accent = isDark ? VayuColors.darkAccent : VayuColors.lightAccent;
    final activeFilter = controller.historyFilter;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _filterChip('All', null, activeFilter == null, accent),
                const SizedBox(width: 8),
                ...ImageOperationType.values.map((op) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _filterChip(
                      op.label,
                      op,
                      activeFilter == op,
                      accent,
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => controller.loadHistory(
              reset: true,
              filter: controller.historyFilter,
            ),
            child: _buildBody(context, muted, accent),
          ),
        ),
      ],
    );
  }

  Widget _filterChip(
    String label,
    ImageOperationType? op,
    bool active,
    Color accent,
  ) {
    return ChoiceChip(
      selected: active,
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selectedColor: accent.withValues(alpha: 0.16),
      onSelected: (_) => controller.loadHistory(reset: true, filter: op),
    );
  }

  Widget _buildBody(BuildContext context, Color muted, Color accent) {
    if (controller.historyLoading && controller.history.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (controller.history.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(28),
        children: [
          const SizedBox(height: 40),
          Icon(Icons.collections_outlined, size: 46, color: muted),
          const SizedBox(height: 12),
          Text(
            'No creations saved yet',
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Generated, edited, and enhanced images are stored securely in your private Supabase bucket and appear here automatically.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: muted, height: 1.4),
          ),
        ],
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
      itemCount:
          controller.history.length + (controller.historyHasMore ? 1 : 0),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 0.82,
      ),
      itemBuilder: (ctx, i) {
        if (i >= controller.history.length) {
          return Center(
            child: OutlinedButton(
              onPressed: controller.historyLoading
                  ? null
                  : () => controller.loadHistory(reset: false),
              child: controller.historyLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Load More'),
            ),
          );
        }

        final rec = controller.history[i];
        return InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => showCreationDetailModal(
            context: context,
            isDark: isDark,
            record: rec,
            controller: controller,
            onSendToEdit: onSendToEdit,
            allowDelete: true,
          ),
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: VayuDecorations.card(isDark, radius: 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: rec.hasOutput
                      ? StudioImageNetworkView(
                          url: rec.signedOutputUrl!,
                          cacheKey: rec.outputPath,
                          borderRadius: 12,
                        )
                      : Container(
                          decoration: BoxDecoration(
                            color: muted.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            rec.isFailed
                                ? Icons.error_outline_rounded
                                : Icons.hourglass_bottom_rounded,
                            color: rec.isFailed ? VayuColors.pink : accent,
                          ),
                        ),
                ),
                const SizedBox(height: 6),
                Text(
                  rec.prompt,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${rec.operationType.label} • ${rec.model}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: muted),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
