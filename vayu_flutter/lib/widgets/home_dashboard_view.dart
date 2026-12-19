import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/chat_session.dart';
import '../theme/vayu_theme.dart';
import '../widgets/vayu_orb.dart';
import 'attachment_menu.dart';

class HomeDashboardView extends StatefulWidget {
  final bool isDark;
  final String userName;
  final AiOrbState orbState;
  final ValueListenable<double> audioLevelListenable;
  final int remainingQuota;
  final int remainingTimerSeconds;
  final bool isTorchOn;
  final bool wakeWordEnabled;
  final PendingAttachment? pendingAttachment;
  final List<ChatSession> recentSessions;
  final TextEditingController quickInputController;
  final VoidCallback onTapOrb;
  final VoidCallback onOpenChat;
  final VoidCallback? onOpenImageStudio;
  final VoidCallback? onViewAllHistory;
  final VoidCallback onOpenTimer;
  final VoidCallback onOpenOpticalScan;
  final VoidCallback? onClearAttachment;
  final VoidCallback onSendQuickInput;
  final void Function(String prompt, {String? category}) onQuickPrompt;
  final void Function(ChatSession session) onSelectSession;

  const HomeDashboardView({
    super.key,
    required this.isDark,
    required this.userName,
    required this.orbState,
    required this.audioLevelListenable,
    required this.remainingQuota,
    required this.remainingTimerSeconds,
    this.isTorchOn = false,
    this.wakeWordEnabled = false,
    this.pendingAttachment,
    required this.recentSessions,
    required this.quickInputController,
    required this.onTapOrb,
    required this.onOpenChat,
    this.onOpenImageStudio,
    this.onViewAllHistory,
    required this.onOpenTimer,
    required this.onOpenOpticalScan,
    this.onClearAttachment,
    required this.onSendQuickInput,
    required this.onQuickPrompt,
    required this.onSelectSession,
  });

  @override
  State<HomeDashboardView> createState() => _HomeDashboardViewState();
}

class _HomeDashboardViewState extends State<HomeDashboardView> {
  String _selectedFilter = 'All';

  static const List<String> _filters = [
    'All',
    'Translation',
    'Coding',
    'Search',
    'Productivity',
  ];

  String _greeting() {
    final name = widget.userName.trim();
    if (name.isNotEmpty && name != 'there') {
      return 'Hi, $name';
    }
    final h = DateTime.now().hour;
    if (h < 12) return 'Good Morning!';
    if (h < 17) return 'Good Afternoon!';
    return 'Good Evening!';
  }

  String _formatTimer(int secs) {
    final m = (secs ~/ 60).toString().padLeft(2, '0');
    final s = (secs % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  String _formatQuota(int q) {
    if (q >= 1000) {
      final k = (q / 1000).toStringAsFixed(q % 1000 == 0 ? 0 : 1);
      return '${k}k';
    }
    return q.toString();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final surface = isDark ? VayuColors.darkSurface : VayuColors.lightSurface;
    final border = isDark ? VayuColors.darkBorder : VayuColors.lightBorder;
    final muted = isDark ? VayuColors.darkMuted : VayuColors.lightMuted;
    final accent = isDark ? VayuColors.darkAccent : VayuColors.lightAccent;
    final text = isDark ? VayuColors.darkText : VayuColors.lightText;

    final filteredSessions = _selectedFilter == 'All'
        ? widget.recentSessions
        : widget.recentSessions
            .where((s) => s.category.toLowerCase() == _selectedFilter.toLowerCase())
            .toList();

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Greeting Header
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _greeting(),
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 21,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'How may I help you today?',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 13, color: muted),
                          ),
                        ],
                      ),
                    ),
                    if (widget.remainingTimerSeconds > 0)
                      GestureDetector(
                        onTap: widget.onOpenTimer,
                        child: Container(
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            _formatTimer(widget.remainingTimerSeconds),
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: accent,
                            ),
                          ),
                        ),
                      ),
                    IconButton(
                      tooltip: 'Timer',
                      onPressed: widget.onOpenTimer,
                      style: IconButton.styleFrom(
                        backgroundColor: surface,
                        side: BorderSide(color: border),
                      ),
                      icon: Icon(
                        Icons.notifications_none_rounded,
                        size: 20,
                        color: text,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Hero Card matching Reference Middle Phone
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.14)
                          : border,
                    ),
                    gradient: isDark
                        ? VayuColors.darkHeroGradient
                        : const LinearGradient(
                            begin: Alignment.bottomLeft,
                            end: Alignment.topRight,
                            colors: [
                              VayuColors.pastelPeach,
                              VayuColors.pastelLavender,
                              Colors.white,
                            ],
                            stops: [0.0, 0.45, 1.0],
                          ),
                    boxShadow: [
                      BoxShadow(
                        color: isDark
                            ? const Color(0xFF8B5CF6).withValues(alpha: 0.12)
                            : VayuColors.lavender.withValues(alpha: 0.08),
                        blurRadius: 22,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      VayuOrb(
                        state: widget.orbState,
                        size: MediaQuery.sizeOf(context).width < 360 ? 78 : 98,
                        isDark: isDark,
                        audioLevelListenable: widget.audioLevelListenable,
                        showShadow: false,
                        onTap: widget.onTapOrb,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF191624).withValues(alpha: 0.85)
                                    : surface.withValues(alpha: 0.92),
                                borderRadius: BorderRadius.circular(999),
                                border: isDark
                                    ? Border.all(
                                        color: Colors.white.withValues(alpha: 0.12),
                                      )
                                    : null,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.auto_awesome_rounded,
                                    size: 12,
                                    color: accent,
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      '${widget.remainingQuota} left today',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        color: text,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Use V.A.Y.U AI at full power',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                height: 1.2,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Material(
                                  color: Colors.transparent,
                                  borderRadius: BorderRadius.circular(999),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(999),
                                    onTap: widget.onOpenChat,
                                    child: Ink(
                                      decoration: BoxDecoration(
                                        color: isDark ? null : surface,
                                        gradient: isDark
                                            ? VayuColors.darkCtaGradient
                                            : null,
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 15,
                                          vertical: 8,
                                        ),
                                        child: Text(
                                          'Ask anything',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: isDark ? Colors.white : text,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                if (widget.wakeWordEnabled)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: accent.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.hearing_rounded,
                                          size: 12,
                                          color: accent,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Hey Vayu',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: accent,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Horizontal Feature Cards (Translation, Coding, Search, Productivity)
                SizedBox(
                  height: 112,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      if (widget.onOpenImageStudio != null) ...[
                        _FeatureTile(
                          isDark: isDark,
                          title: 'Image Studio',
                          icon: Icons.auto_awesome_rounded,
                          bgTint: VayuColors.pastelPink,
                          iconColor: VayuColors.pink,
                          onTap: widget.onOpenImageStudio!,
                        ),
                        const SizedBox(width: 10),
                      ],
                      _FeatureTile(
                        isDark: isDark,
                        title: 'Translation',
                        icon: Icons.translate_rounded,
                        bgTint: VayuColors.pastelLavender,
                        iconColor: VayuColors.lavender,
                        onTap: () => widget.onQuickPrompt(
                          'Translate "How are you doing today?" into natural Telugu and Tenglish.',
                          category: 'Translation',
                        ),
                      ),
                      const SizedBox(width: 10),
                      _FeatureTile(
                        isDark: isDark,
                        title: 'Coding',
                        icon: Icons.code_rounded,
                        bgTint: VayuColors.pastelCyan,
                        iconColor: VayuColors.blue,
                        onTap: () => widget.onQuickPrompt(
                          'Help me write a clean, fast Python or Dart helper function.',
                          category: 'Coding',
                        ),
                      ),
                      const SizedBox(width: 10),
                      _FeatureTile(
                        isDark: isDark,
                        title: 'Search',
                        icon: Icons.travel_explore_rounded,
                        bgTint: VayuColors.pastelPeach,
                        iconColor: VayuColors.peach,
                        onTap: () => widget.onQuickPrompt(
                          'Give me 3 concise facts about modern AI voice assistants.',
                          category: 'Search',
                        ),
                      ),
                      const SizedBox(width: 10),
                      _FeatureTile(
                        isDark: isDark,
                        title: 'Productivity',
                        icon: Icons.bolt_rounded,
                        bgTint: VayuColors.pastelPink,
                        iconColor: VayuColors.pink,
                        onTap: () => widget.onQuickPrompt(
                          'Create a crisp 3-step productivity plan for today.',
                          category: 'Productivity',
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Quick Android Actions
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _QuickActionPill(
                        isDark: isDark,
                        icon: widget.isTorchOn
                            ? Icons.flashlight_off_outlined
                            : Icons.flashlight_on_outlined,
                        label: widget.isTorchOn ? 'Flashlight OFF' : 'Flashlight ON',
                        onTap: () => widget.onQuickPrompt(
                          widget.isTorchOn
                              ? 'Flashlight off cheyi'
                              : 'Flashlight on cheyi',
                          category: 'Productivity',
                        ),
                      ),
                      const SizedBox(width: 8),
                      _QuickActionPill(
                        isDark: isDark,
                        icon: Icons.play_circle_outline_rounded,
                        label: 'YouTube',
                        onTap: () => widget.onQuickPrompt(
                          'YouTube open cheyi',
                          category: 'Search',
                        ),
                      ),
                      const SizedBox(width: 8),
                      _QuickActionPill(
                        isDark: isDark,
                        icon: Icons.timer_outlined,
                        label: '5m Timer',
                        onTap: () => widget.onQuickPrompt(
                          '5 min timer pettu',
                          category: 'Productivity',
                        ),
                      ),
                      const SizedBox(width: 8),
                      _QuickActionPill(
                        isDark: isDark,
                        icon: Icons.alarm_outlined,
                        label: '6:30 Alarm',
                        onTap: () => widget.onQuickPrompt(
                          'Morning 6:30 alarm pettu',
                          category: 'Productivity',
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // History Section + Filter Pills matching Reference
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'History',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: widget.onViewAllHistory ?? widget.onOpenChat,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'View all',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight:
                                  isDark ? FontWeight.w600 : FontWeight.w500,
                              color: isDark ? accent : muted,
                            ),
                          ),
                          if (isDark) ...[
                            const SizedBox(width: 3),
                            Icon(
                              Icons.arrow_forward_rounded,
                              size: 14,
                              color: accent,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _filters.map((filter) {
                      final active = _selectedFilter == filter;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _selectedFilter = filter);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: active && !isDark
                                  ? accent
                                  : (!active ? surface : null),
                              gradient:
                                  active && isDark ? VayuColors.darkPillGradient : null,
                              borderRadius: BorderRadius.circular(999),
                              border: active && isDark
                                  ? null
                                  : Border.all(
                                      color: active ? accent : border,
                                    ),
                            ),
                            child: Text(
                              filter,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: active ? Colors.white : text,
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 12),

                if (filteredSessions.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: VayuDecorations.card(isDark, radius: 18),
                    child: Text(
                      'No recent chats yet. Ask a question below or tap a feature card.',
                      style: TextStyle(fontSize: 13, color: muted),
                    ),
                  )
                else
                  ...filteredSessions.take(4).map((session) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: InkWell(
                        onTap: () => widget.onSelectSession(session),
                        borderRadius: BorderRadius.circular(18),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: VayuDecorations.card(isDark, radius: 18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                session.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                session.preview,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12.5, color: muted),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),

        // Reference-style Floating Message Bar above Bottom Nav
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.pendingAttachment != null)
                AttachmentPreviewPill(
                  isDark: isDark,
                  attachment: widget.pendingAttachment!,
                  onClear: widget.onClearAttachment ?? () {},
                ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: VayuDecorations.card(isDark, radius: 28),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Attach',
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints.tightFor(width: 36, height: 36),
                      icon: Icon(Icons.attach_file_rounded, color: muted, size: 19),
                      onPressed: widget.onOpenOpticalScan,
                    ),
                Expanded(
                  child: TextField(
                    controller: widget.quickInputController,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => widget.onSendQuickInput(),
                    decoration: InputDecoration(
                      hintText: 'Message',
                      hintStyle: TextStyle(color: muted, fontSize: 14),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 8,
                      ),
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF23193B)
                        : accent.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.auto_awesome_rounded,
                        size: 12,
                        color: isDark ? const Color(0xFFC4B5FD) : accent,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        _formatQuota(widget.remainingQuota),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isDark ? const Color(0xFFC4B5FD) : accent,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                GestureDetector(
                  onTap: widget.onSendQuickInput,
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: isDark ? null : accent,
                      gradient: isDark ? VayuColors.darkPillGradient : null,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.arrow_upward_rounded,
                      size: 17,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FeatureTile extends StatelessWidget {
  final bool isDark;
  final String title;
  final IconData icon;
  final Color bgTint;
  final Color iconColor;
  final VoidCallback onTap;

  const _FeatureTile({
    required this.isDark,
    required this.title,
    required this.icon,
    required this.bgTint,
    required this.iconColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: 112,
        padding: const EdgeInsets.all(14),
        decoration: VayuDecorations.card(isDark, radius: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: isDark ? iconColor.withValues(alpha: 0.2) : bgTint,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickActionPill extends StatelessWidget {
  final bool isDark;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickActionPill({
    required this.isDark,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final surface = isDark ? VayuColors.darkSurface : VayuColors.lightSurface;
    final border = isDark ? VayuColors.darkBorder : VayuColors.lightBorder;
    final accent = isDark ? VayuColors.darkAccent : VayuColors.lightAccent;

    return InkWell(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: accent),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
    );
  }
}
