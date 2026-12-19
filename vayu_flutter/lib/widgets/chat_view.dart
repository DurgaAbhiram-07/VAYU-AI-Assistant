import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/chat_message.dart';
import '../theme/vayu_theme.dart';
import 'attachment_menu.dart';
import 'audio_waveform.dart';
import 'vayu_orb.dart';

class ChatView extends StatelessWidget {
  final bool isDark;
  final String chatTitle;
  final List<ChatMessage> messages;
  final AiOrbState orbState;
  final ValueListenable<double> audioLevelListenable;
  final int remainingQuota;
  final bool isMuted;
  final bool isSending;
  final int remainingTimerSeconds;
  final PendingAttachment? pendingAttachment;
  final TextEditingController inputController;
  final ScrollController scrollController;
  final VoidCallback onBack;
  final VoidCallback onSend;
  final void Function(String prompt) onQuickSend;
  final VoidCallback onToggleListening;
  final VoidCallback onToggleMute;
  final VoidCallback onOpenOpticalScan;
  final VoidCallback? onClearAttachment;
  final VoidCallback onOpenTimer;
  final VoidCallback onNewChat;
  final void Function(String text) onSpeakMessage;
  final void Function(String text) onShareMessage;
  final void Function(int assistantMsgIndex) onRegenerate;
  final void Function(int assistantMsgIndex, bool helpful)? onFeedback;

  const ChatView({
    super.key,
    required this.isDark,
    required this.chatTitle,
    required this.messages,
    required this.orbState,
    required this.audioLevelListenable,
    required this.remainingQuota,
    required this.isMuted,
    required this.isSending,
    required this.remainingTimerSeconds,
    this.pendingAttachment,
    required this.inputController,
    required this.scrollController,
    required this.onBack,
    required this.onSend,
    required this.onQuickSend,
    required this.onToggleListening,
    required this.onToggleMute,
    required this.onOpenOpticalScan,
    this.onClearAttachment,
    required this.onOpenTimer,
    required this.onNewChat,
    required this.onSpeakMessage,
    required this.onShareMessage,
    required this.onRegenerate,
    this.onFeedback,
  });

  String _formatTime(DateTime dt) {
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    final ap = dt.hour >= 12 ? 'pm' : 'am';
    return '$h:$m$ap';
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
    final surface = isDark ? VayuColors.darkSurface : VayuColors.lightSurface;
    final border = isDark ? VayuColors.darkBorder : VayuColors.lightBorder;
    final accent = isDark ? VayuColors.darkAccent : VayuColors.lightAccent;
    final muted = isDark ? VayuColors.darkMuted : VayuColors.lightMuted;

    return Column(
      children: [
        // Reference-style Chat Header (Back | Title | Bookmark/New Chat)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Back to Home',
                onPressed: onBack,
                style: IconButton.styleFrom(
                  backgroundColor: surface,
                  side: BorderSide(color: border),
                ),
                icon: const Icon(Icons.arrow_back_rounded, size: 19),
              ),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      chatTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (orbState != AiOrbState.ready)
                      Text(
                        orbState == AiOrbState.listening
                            ? 'Listening...'
                            : orbState == AiOrbState.thinking
                                ? 'Thinking...'
                                : 'Speaking...',
                        style: TextStyle(fontSize: 11, color: accent),
                      ),
                  ],
                ),
              ),
              if (remainingTimerSeconds > 0) ...[
                GestureDetector(
                  onTap: onOpenTimer,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: accent.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.timer_rounded, size: 14, color: accent),
                        const SizedBox(width: 4),
                        Text(
                          '${(remainingTimerSeconds ~/ 60).toString().padLeft(2, '0')}:${(remainingTimerSeconds % 60).toString().padLeft(2, '0')}',
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              IconButton(
                tooltip: isMuted ? 'Unmute Voice' : 'Mute Voice',
                onPressed: onToggleMute,
                style: IconButton.styleFrom(
                  backgroundColor: surface,
                  side: BorderSide(color: border),
                ),
                icon: Icon(
                  isMuted ? Icons.volume_off_outlined : Icons.volume_up_outlined,
                  size: 18,
                  color: isMuted ? muted : accent,
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                tooltip: 'New Chat',
                onPressed: onNewChat,
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFFFFF4D6),
                ),
                icon: const Icon(
                  Icons.bookmark_add_rounded,
                  size: 18,
                  color: Color(0xFFD97706),
                ),
              ),
            ],
          ),
        ),

        // Conversation
        Expanded(
          child: messages.isEmpty
              ? _buildEmptyChat(context, accent, muted, border, surface)
              : ListView.builder(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  itemCount: messages.length,
                  itemBuilder: (context, index) => _buildMessageItem(
                    context,
                    messages[index],
                    index,
                    index == messages.length - 1,
                  ),
                ),
        ),

        // Active Voice Recording / Thinking Bar
        if (orbState == AiOrbState.listening || orbState == AiOrbState.thinking)
          Container(
            margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: VayuDecorations.card(isDark, radius: 22),
            child: Row(
              children: [
                VayuOrb(
                  state: orbState,
                  size: 32,
                  isDark: isDark,
                  audioLevelListenable: audioLevelListenable,
                  showShadow: false,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: VayuAudioWaveform(
                    state: orbState,
                    width: double.infinity,
                    height: 28,
                    audioLevelListenable: audioLevelListenable,
                    isDark: isDark,
                  ),
                ),
                if (orbState == AiOrbState.listening) ...[
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: onToggleListening,
                    child: Text(
                      'Stop',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: VayuColors.pink,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

        // Reference-style Bottom Pill Input Dock
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (pendingAttachment != null) ...[
                AttachmentPreviewPill(
                  isDark: isDark,
                  attachment: pendingAttachment!,
                  onClear: onClearAttachment ?? () {},
                ),
                if (pendingAttachment!.isImage)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final mode in const [
                          (
                            label: 'Extract Text (OCR)',
                            prompt: 'Extract all text cleanly from this image.'
                          ),
                          (
                            label: 'Translate',
                            prompt:
                                'Translate any text in this image into English and Telugu.'
                          ),
                          (
                            label: 'Solve / Explain',
                            prompt:
                                'Explain or solve what is shown in this image step by step.'
                          ),
                        ])
                          ActionChip(
                            label: Text(
                              mode.label,
                              style: const TextStyle(fontSize: 11),
                            ),
                            visualDensity: VisualDensity.compact,
                            onPressed: () {
                              inputController.text = mode.prompt;
                              onSend();
                            },
                          ),
                      ],
                    ),
                  ),
              ],
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: VayuDecorations.card(isDark, radius: 30),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Attach',
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints.tightFor(width: 36, height: 36),
                      icon: Icon(Icons.attach_file_rounded, color: muted, size: 20),
                      onPressed: onOpenOpticalScan,
                    ),
                Expanded(
                  child: TextField(
                    controller: inputController,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => onSend(),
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
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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
                        size: 11,
                        color: isDark ? const Color(0xFFC4B5FD) : accent,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        _formatQuota(remainingQuota),
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: isDark ? const Color(0xFFC4B5FD) : accent,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: onToggleListening,
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: orbState == AiOrbState.listening
                          ? VayuColors.pink
                          : (isDark ? null : accent),
                      gradient: (orbState != AiOrbState.listening && isDark)
                          ? VayuColors.darkPillGradient
                          : null,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      orbState == AiOrbState.listening
                          ? Icons.stop_rounded
                          : Icons.mic_none_rounded,
                      color: Colors.white,
                      size: 19,
                    ),
                  ),
                ),
                const SizedBox(width: 5),
                GestureDetector(
                  onTap: isSending ? null : onSend,
                  child: Opacity(
                    opacity: isSending ? 0.45 : 1.0,
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: isDark
                            ? VayuColors.darkSurfaceElevated
                            : VayuColors.lightSurfaceElevated,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.arrow_upward_rounded,
                        size: 18,
                        color: accent,
                      ),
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

  Widget _buildEmptyChat(
    BuildContext context,
    Color accent,
    Color muted,
    Color border,
    Color surface,
  ) {
    final prompts = [
      'Flashlight on cheyi',
      'YouTube open cheyi',
      '5 min timer pettu',
      'Suggest a quick healthy dinner',
    ];
    final compact = MediaQuery.sizeOf(context).height < 700;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(compact ? 14 : 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            VayuOrb(
              state: orbState,
              size: compact ? 112 : 145,
              isDark: isDark,
              audioLevelListenable: audioLevelListenable,
              onTap: onToggleListening,
            ),
            const SizedBox(height: 10),
            Text(
              'Ask V.A.Y.U anything',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Superfast replies, Telugu/English voice, and Android controls.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: muted),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: prompts.map((p) {
                return ActionChip(
                  backgroundColor: surface,
                  side: BorderSide(color: border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  label: Text(p, style: const TextStyle(fontSize: 12)),
                  onPressed: () => onQuickSend(p),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageItem(
    BuildContext context,
    ChatMessage msg,
    int index,
    bool isLatest,
  ) {
    final isUser = msg.role == MessageRole.user;
    final accent = isDark ? VayuColors.darkAccent : VayuColors.lightAccent;
    final muted = isDark ? VayuColors.darkMuted : VayuColors.lightMuted;
    final maxW = MediaQuery.sizeOf(context).width * 0.85;

    if (isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: BoxConstraints(maxWidth: maxW),
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: VayuDecorations.card(isDark, radius: 18).copyWith(
            color: isDark ? VayuColors.darkSurfaceElevated : Colors.white,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (msg.imageBytes != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(
                    msg.imageBytes!,
                    height: 150,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Text(
                msg.text,
                style: const TextStyle(fontSize: 14, height: 1.45),
              ),
            ],
          ),
        ),
      );
    }

    final isCurrentlySpeaking = isLatest && orbState == AiOrbState.speaking;

    // Reference-style Assistant Message: Small Orb avatar + timestamp + V.A.Y.U. + clean text + Waveform player card
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              VayuOrb(
                state: isCurrentlySpeaking ? AiOrbState.speaking : AiOrbState.ready,
                size: 30,
                isDark: isDark,
                audioLevelListenable: audioLevelListenable,
                showShadow: false,
                animate: isCurrentlySpeaking,
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _formatTime(msg.timestamp),
                    style: TextStyle(fontSize: 10.5, color: muted),
                  ),
                  Text(
                    'V.A.Y.U',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (msg.actionChips.isNotEmpty) ...[
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: msg.actionChips.map((chip) {
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.11),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    chip,
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 10.5,
                      color: accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 8),
          ],
          MarkdownBody(
            data: msg.text,
            selectable: true,
            styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
              p: const TextStyle(fontSize: 14.5, height: 1.5),
            ),
          ),
          const SizedBox(height: 10),

          // Embedded Audio Waveform Player Card matching Reference Right Phone
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: VayuDecorations.card(isDark, radius: 18),
            child: Row(
              children: [
                GestureDetector(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    if (isCurrentlySpeaking) {
                      onToggleListening();
                    } else {
                      onSpeakMessage(msg.text);
                    }
                  },
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: isCurrentlySpeaking
                          ? VayuColors.pink
                          : (isDark
                              ? VayuColors.darkSurfaceElevated
                              : VayuColors.lightText),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      isCurrentlySpeaking
                          ? Icons.stop_rounded
                          : Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: VayuAudioWaveform(
                    state: isCurrentlySpeaking
                        ? AiOrbState.speaking
                        : AiOrbState.ready,
                    width: double.infinity,
                    height: 26,
                    audioLevelListenable: audioLevelListenable,
                    isDark: isDark,
                    animate: isCurrentlySpeaking,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  isCurrentlySpeaking ? 'Live' : 'Audio',
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 10.5,
                    color: muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),

          // Copy / Regenerate / Share / Verified Feedback Actions
          Wrap(
            spacing: 4,
            children: [
              _BubbleAction(
                icon: Icons.copy_rounded,
                label: 'Copy',
                color: muted,
                onTap: () {
                  Clipboard.setData(ClipboardData(text: msg.text));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Copied to clipboard'),
                      duration: Duration(seconds: 1),
                    ),
                  );
                },
              ),
              _BubbleAction(
                icon: Icons.refresh_rounded,
                label: 'Regenerate',
                color: muted,
                onTap: () => onRegenerate(index),
              ),
              _BubbleAction(
                icon: Icons.share_outlined,
                label: 'Share',
                color: muted,
                onTap: () => onShareMessage(msg.text),
              ),
              if (onFeedback != null) ...[
                _BubbleAction(
                  icon: msg.feedback == 'up'
                      ? Icons.thumb_up_alt_rounded
                      : Icons.thumb_up_alt_outlined,
                  label: '',
                  color: msg.feedback == 'up' ? accent : muted,
                  onTap: () => onFeedback!(index, true),
                ),
                _BubbleAction(
                  icon: msg.feedback == 'down'
                      ? Icons.thumb_down_alt_rounded
                      : Icons.thumb_down_alt_outlined,
                  label: '',
                  color: msg.feedback == 'down' ? VayuColors.pink : muted,
                  onTap: () => onFeedback!(index, false),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _BubbleAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _BubbleAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
            Text(label, style: TextStyle(fontSize: 11, color: color)),
          ],
        ),
      ),
    );
  }
}
