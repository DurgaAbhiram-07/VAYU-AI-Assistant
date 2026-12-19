import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/voice_service.dart';
import '../theme/vayu_theme.dart';
import 'audio_waveform.dart';
import 'vayu_orb.dart';

class VoiceStudioView extends StatelessWidget {
  final bool isDark;
  final AiOrbState orbState;
  final ValueListenable<double> audioLevelListenable;
  final String liveTranscript;
  final String lastAssistantReply;
  final bool wakeWordEnabled;
  final bool autoListenEnabled;
  final VoiceLocaleChoice voiceLocale;
  final VoidCallback onTapOrb;
  final void Function(AiOrbState state) onPreviewState;
  final void Function(bool enabled)? onToggleWakeWord;
  final void Function(bool enabled)? onToggleAutoListen;
  final void Function(VoiceLocaleChoice choice)? onChangeVoiceLocale;

  const VoiceStudioView({
    super.key,
    required this.isDark,
    required this.orbState,
    required this.audioLevelListenable,
    required this.liveTranscript,
    required this.lastAssistantReply,
    this.wakeWordEnabled = false,
    this.autoListenEnabled = false,
    this.voiceLocale = VoiceLocaleChoice.autoEnIn,
    required this.onTapOrb,
    required this.onPreviewState,
    this.onToggleWakeWord,
    this.onToggleAutoListen,
    this.onChangeVoiceLocale,
  });

  @override
  Widget build(BuildContext context) {
    final muted = isDark ? VayuColors.darkMuted : VayuColors.lightMuted;
    final accent = isDark ? VayuColors.darkAccent : VayuColors.lightAccent;

    final subtitle = switch (orbState) {
      AiOrbState.ready => wakeWordEnabled
          ? 'Say "Hey Vayu" anytime, or tap the orb to speak'
          : 'Tap the orb to start speaking',
      AiOrbState.listening => liveTranscript.isEmpty
          ? 'Listening... speak full sentences naturally'
          : '"$liveTranscript"',
      AiOrbState.thinking => 'Processing your request...',
      AiOrbState.speaking => lastAssistantReply.isEmpty
          ? 'V.A.Y.U is speaking...'
          : lastAssistantReply,
    };

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      child: Column(
        children: [
          Text(
            'Voice Companion',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Hands-free voice activation & natural conversation.',
            style: TextStyle(fontSize: 13, color: muted),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          VayuOrb(
            state: orbState,
            size: 210,
            isDark: isDark,
            audioLevelListenable: audioLevelListenable,
            onTap: onTapOrb,
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: VayuDecorations.card(isDark, radius: 22),
            child: Column(
              children: [
                VayuAudioWaveform(
                  state: orbState,
                  width: double.infinity,
                  height: 40,
                  audioLevelListenable: audioLevelListenable,
                  isDark: isDark,
                  animate: orbState != AiOrbState.ready,
                ),
                const SizedBox(height: 12),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, height: 1.45),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            decoration: VayuDecorations.card(isDark, radius: 20),
            clipBehavior: Clip.antiAlias,
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                children: [
                  SwitchListTile.adaptive(
                    value: wakeWordEnabled,
                    onChanged: onToggleWakeWord,
                    secondary: Icon(
                      Icons.hearing_rounded,
                      color: wakeWordEnabled ? accent : muted,
                    ),
                    title: const Text(
                      'Voice Activation ("Hey Vayu")',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                    subtitle: Text(
                      wakeWordEnabled
                          ? 'Listening for "Hey Vayu" or "Vayu"'
                          : 'Enable hands-free wake phrase detection',
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                  ),
                  Divider(
                    height: 1,
                    color: isDark ? VayuColors.darkBorder : VayuColors.lightBorder,
                  ),
                  SwitchListTile.adaptive(
                    value: autoListenEnabled,
                    onChanged: onToggleAutoListen,
                    secondary: Icon(
                      Icons.repeat_rounded,
                      color: autoListenEnabled ? accent : muted,
                    ),
                    title: const Text(
                      'Continuous Conversation',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                    subtitle: Text(
                      'Auto-listen after V.A.Y.U finishes replying',
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              _localeChip('Auto (EN-IN)', VoiceLocaleChoice.autoEnIn, accent),
              _localeChip('తెలుగు (TE)', VoiceLocaleChoice.telugu, accent),
              _localeChip('English (US)', VoiceLocaleChoice.englishUs, accent),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            'AI STATES',
            style: GoogleFonts.jetBrainsMono(
              fontSize: 10.5,
              color: muted,
              letterSpacing: 1.2,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: AiOrbState.values.map((s) {
              final selected = s == orbState;
              final label = s.name[0].toUpperCase() + s.name.substring(1);
              return ChoiceChip(
                selected: selected,
                label: Text(label),
                selectedColor: accent.withValues(alpha: 0.16),
                onSelected: (_) => onPreviewState(s),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _localeChip(String label, VoiceLocaleChoice choice, Color accent) {
    return ChoiceChip(
      selected: voiceLocale == choice,
      label: Text(label, style: const TextStyle(fontSize: 12.5)),
      selectedColor: accent.withValues(alpha: 0.16),
      onSelected: (_) => onChangeVoiceLocale?.call(choice),
    );
  }
}
