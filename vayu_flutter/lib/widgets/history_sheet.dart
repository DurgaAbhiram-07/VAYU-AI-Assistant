import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/chat_session.dart';
import '../theme/vayu_theme.dart';

class HistorySheet extends StatefulWidget {
  final bool isDark;
  final List<ChatSession> sessions;
  final void Function(ChatSession session) onSelectSession;
  final void Function(String sessionId) onDeleteSession;
  final VoidCallback onClearAll;

  const HistorySheet({
    super.key,
    required this.isDark,
    required this.sessions,
    required this.onSelectSession,
    required this.onDeleteSession,
    required this.onClearAll,
  });

  @override
  State<HistorySheet> createState() => _HistorySheetState();
}

class _HistorySheetState extends State<HistorySheet> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  String _category = 'All';

  static const List<String> _categories = [
    'All',
    'Translation',
    'Coding',
    'Search',
    'Productivity',
    'Voice',
    'Assistant',
  ];

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final surface = isDark ? VayuColors.darkSurface : VayuColors.lightSurface;
    final bg = isDark ? VayuColors.darkBg : VayuColors.lightBg;
    final border = isDark ? VayuColors.darkBorder : VayuColors.lightBorder;
    final muted = isDark ? VayuColors.darkMuted : VayuColors.lightMuted;
    final accent = isDark ? VayuColors.darkAccent : VayuColors.lightAccent;

    final q = _query.trim().toLowerCase();
    final filtered = widget.sessions.where((s) {
      final catMatch = _category == 'All' ||
          s.category.toLowerCase() == _category.toLowerCase();
      if (!catMatch) return false;
      if (q.isEmpty) return true;
      return s.title.toLowerCase().contains(q) ||
          s.preview.toLowerCase().contains(q) ||
          s.category.toLowerCase().contains(q);
    }).toList();

    return Container(
      height: MediaQuery.sizeOf(context).height * 0.82,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: border),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: border,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 14, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'All Conversations',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (widget.sessions.isNotEmpty)
                  TextButton.icon(
                    onPressed: () {
                      widget.onClearAll();
                      Navigator.of(context).pop();
                    },
                    icon: const Icon(
                      Icons.delete_sweep_outlined,
                      size: 18,
                      color: VayuColors.pink,
                    ),
                    label: const Text(
                      'Clear',
                      style: TextStyle(color: VayuColors.pink),
                    ),
                  ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: 'Search chats...',
                hintStyle: TextStyle(color: muted, fontSize: 13.5),
                prefixIcon: Icon(Icons.search_rounded, color: muted, size: 20),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                      ),
                filled: true,
                fillColor: surface,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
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
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 36,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemBuilder: (_, i) {
                final cat = _categories[i];
                final active = cat == _category;
                return GestureDetector(
                  onTap: () => setState(() => _category = cat),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: active ? accent : surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: active ? accent : border),
                    ),
                    child: Text(
                      cat,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: active ? Colors.white : muted,
                      ),
                    ),
                  ),
                );
              },
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemCount: _categories.length,
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      widget.sessions.isEmpty
                          ? 'No saved conversations yet.'
                          : 'No matching conversations found.',
                      style: TextStyle(fontSize: 13.5, color: muted),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final session = filtered[i];
                      return InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () {
                          Navigator.of(context).pop();
                          widget.onSelectSession(session);
                        },
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: VayuDecorations.card(isDark, radius: 18),
                          child: Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  color: accent,
                                  size: 18,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      session.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      session.preview,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Delete conversation',
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  size: 19,
                                  color: muted,
                                ),
                                onPressed: () =>
                                    widget.onDeleteSession(session.id),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
