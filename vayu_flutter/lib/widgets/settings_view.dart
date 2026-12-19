import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/gemini_service.dart';
import '../services/quota_service.dart';
import '../services/voice_service.dart';
import '../theme/vayu_theme.dart';

class SettingsView extends StatelessWidget {
  final bool isDark;
  final bool isMuted;
  final bool wakeWordEnabled;
  final bool autoListenEnabled;
  final bool keepAwake;
  final double speechRate;
  final double speechPitch;
  final VoiceLocaleChoice voiceLocale;
  final String userName;
  final String userEmail;
  final AiProfile aiProfile;
  final int usedToday;
  final int remainingToday;
  final int remainingTimerSeconds;
  final VoidCallback onToggleTheme;
  final VoidCallback onToggleMute;
  final void Function(bool enabled)? onToggleWakeWord;
  final void Function(bool enabled)? onToggleAutoListen;
  final void Function(bool enabled)? onToggleKeepAwake;
  final void Function(double rate)? onChangeSpeechRate;
  final void Function(double pitch)? onChangeSpeechPitch;
  final void Function(VoiceLocaleChoice choice)? onChangeVoiceLocale;
  final VoidCallback onOpenTimer;
  final void Function(AiProfile profile) onChangeProfile;
  final VoidCallback? onOpenMemories;
  final VoidCallback? onOpenNotes;
  final VoidCallback? onCheckUpdates;
  final VoidCallback onLogout;
  final VoidCallback onClearAllChats;

  const SettingsView({
    super.key,
    required this.isDark,
    required this.isMuted,
    this.wakeWordEnabled = false,
    this.autoListenEnabled = false,
    this.keepAwake = false,
    this.speechRate = 0.5,
    this.speechPitch = 1.0,
    this.voiceLocale = VoiceLocaleChoice.autoEnIn,
    required this.userName,
    required this.userEmail,
    required this.aiProfile,
    required this.usedToday,
    required this.remainingToday,
    required this.remainingTimerSeconds,
    required this.onToggleTheme,
    required this.onToggleMute,
    this.onToggleWakeWord,
    this.onToggleAutoListen,
    this.onToggleKeepAwake,
    this.onChangeSpeechRate,
    this.onChangeSpeechPitch,
    this.onChangeVoiceLocale,
    required this.onOpenTimer,
    required this.onChangeProfile,
    this.onOpenMemories,
    this.onOpenNotes,
    this.onCheckUpdates,
    required this.onLogout,
    required this.onClearAllChats,
  });

  @override
  Widget build(BuildContext context) {
    final muted = isDark ? VayuColors.darkMuted : VayuColors.lightMuted;
    final accent = isDark ? VayuColors.darkAccent : VayuColors.lightAccent;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Settings',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 23,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Manage your account, voice, and AI preferences.',
            style: TextStyle(fontSize: 13, color: muted),
          ),
          const SizedBox(height: 18),
          _SettingsSection(
            isDark: isDark,
            title: 'ACCOUNT',
            children: [
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: accent.withValues(alpha: 0.14),
                  child: Icon(Icons.person_rounded, color: accent, size: 20),
                ),
                title: Text(
                  userName.isEmpty || userName == 'there'
                      ? 'V.A.Y.U Member'
                      : userName,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  userEmail.isEmpty ? 'Signed in' : userEmail,
                  style: TextStyle(fontSize: 12, color: muted),
                ),
              ),
              Divider(
                height: 1,
                color: isDark ? VayuColors.darkBorder : VayuColors.lightBorder,
              ),
              ListTile(
                leading: const Icon(Icons.logout_rounded, color: VayuColors.pink),
                title: const Text(
                  'Log Out',
                  style: TextStyle(
                    color: VayuColors.pink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: onLogout,
              ),
            ],
          ),
          const SizedBox(height: 16),
          _SettingsSection(
            isDark: isDark,
            title: 'APPEARANCE & VOICE',
            children: [
              SwitchListTile.adaptive(
                value: isDark,
                onChanged: (_) => onToggleTheme(),
                secondary: Icon(
                  isDark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
                  color: accent,
                ),
                title: const Text('Dark Mode'),
                subtitle: Text(
                  isDark ? 'Dark mode active' : 'Premium Light active (default)',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
              ),
              Divider(
                height: 1,
                color: isDark ? VayuColors.darkBorder : VayuColors.lightBorder,
              ),
              SwitchListTile.adaptive(
                value: !isMuted,
                onChanged: (_) => onToggleMute(),
                secondary: Icon(
                  isMuted ? Icons.volume_off_outlined : Icons.volume_up_outlined,
                  color: accent,
                ),
                title: const Text('Spoken AI Replies'),
                subtitle: Text(
                  isMuted
                      ? 'Voice output muted'
                      : 'Auto-speaks replies in English/Telugu',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
              ),
              Divider(
                height: 1,
                color: isDark ? VayuColors.darkBorder : VayuColors.lightBorder,
              ),
              SwitchListTile.adaptive(
                value: wakeWordEnabled,
                onChanged: onToggleWakeWord,
                secondary: Icon(Icons.hearing_rounded, color: accent),
                title: const Text('Hey Vayu Voice Activation'),
                subtitle: Text(
                  wakeWordEnabled
                      ? 'Hands-free wake word active'
                      : 'Tap to enable hands-free wake phrase',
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
                secondary: Icon(Icons.repeat_rounded, color: accent),
                title: const Text('Continuous Auto-Listen'),
                subtitle: Text(
                  'Automatically listen after voice replies',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
              ),
              Divider(
                height: 1,
                color: isDark ? VayuColors.darkBorder : VayuColors.lightBorder,
              ),
              ListTile(
                leading: Icon(Icons.translate_rounded, color: accent),
                title: const Text('Voice Recognition Language'),
                trailing: DropdownButton<VoiceLocaleChoice>(
                  value: voiceLocale,
                  underline: const SizedBox.shrink(),
                  items: const [
                    DropdownMenuItem(
                      value: VoiceLocaleChoice.autoEnIn,
                      child: Text('Auto EN-IN'),
                    ),
                    DropdownMenuItem(
                      value: VoiceLocaleChoice.telugu,
                      child: Text('Telugu'),
                    ),
                    DropdownMenuItem(
                      value: VoiceLocaleChoice.englishUs,
                      child: Text('English US'),
                    ),
                  ],
                  onChanged: (val) {
                    if (val != null) onChangeVoiceLocale?.call(val);
                  },
                ),
              ),
              Divider(
                height: 1,
                color: isDark ? VayuColors.darkBorder : VayuColors.lightBorder,
              ),
              ListTile(
                leading: Icon(Icons.timer_outlined, color: accent),
                title: const Text('Countdown Timer'),
                subtitle: Text(
                  remainingTimerSeconds > 0
                      ? 'Active (${remainingTimerSeconds ~/ 60}m ${remainingTimerSeconds % 60}s left)'
                      : 'Set a quick timer',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: onOpenTimer,
              ),
              if (onToggleKeepAwake != null) ...[
                Divider(
                  height: 1,
                  color: isDark ? VayuColors.darkBorder : VayuColors.lightBorder,
                ),
                SwitchListTile.adaptive(
                  value: keepAwake,
                  onChanged: onToggleKeepAwake,
                  secondary: Icon(Icons.screen_lock_portrait_rounded, color: accent),
                  title: const Text('Keep Screen Awake (Hands-Free)'),
                  subtitle: Text(
                    'Prevents sleep while Hey Vayu wake mode is active',
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                ),
              ],
              if (onChangeSpeechRate != null) ...[
                Divider(
                  height: 1,
                  color: isDark ? VayuColors.darkBorder : VayuColors.lightBorder,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Voice Speed (${speechRate.toStringAsFixed(2)}x)',
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
                      ),
                      Slider(
                        value: speechRate.clamp(0.3, 0.9),
                        min: 0.3,
                        max: 0.9,
                        divisions: 6,
                        onChanged: onChangeSpeechRate,
                      ),
                    ],
                  ),
                ),
              ],
              if (onChangeSpeechPitch != null) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Voice Pitch (${speechPitch.toStringAsFixed(2)})',
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
                      ),
                      Slider(
                        value: speechPitch.clamp(0.7, 1.4),
                        min: 0.7,
                        max: 1.4,
                        divisions: 7,
                        onChanged: onChangeSpeechPitch,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          _SettingsSection(
            isDark: isDark,
            title: 'AI PERFORMANCE & QUOTA',
            children: [
              ListTile(
                leading: Icon(Icons.bolt_rounded, color: accent),
                title: const Text('Response Mode'),
                subtitle: Text(
                  aiProfile == AiProfile.turbo
                      ? 'Turbo — Ultra-fast sub-second responses'
                      : 'Balanced — Deeper reasoning for complex tasks',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                trailing: DropdownButton<AiProfile>(
                  value: aiProfile,
                  underline: const SizedBox.shrink(),
                  items: const [
                    DropdownMenuItem(
                      value: AiProfile.turbo,
                      child: Text('Turbo'),
                    ),
                    DropdownMenuItem(
                      value: AiProfile.smart,
                      child: Text('Balanced'),
                    ),
                  ],
                  onChanged: (val) {
                    if (val != null) onChangeProfile(val);
                  },
                ),
              ),
              Divider(
                height: 1,
                color: isDark ? VayuColors.darkBorder : VayuColors.lightBorder,
              ),
              ListTile(
                leading: Icon(Icons.auto_awesome_rounded, color: accent),
                title: const Text('Daily Message Allowance'),
                subtitle: Text(
                  '$remainingToday of ${DailyQuotaService.dailyLimit} messages remaining today ($usedToday used)',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _SettingsSection(
            isDark: isDark,
            title: 'DATA & MEMORY',
            children: [
              if (onOpenMemories != null) ...[
                ListTile(
                  leading: Icon(Icons.psychology_alt_outlined, color: accent),
                  title: const Text('Long-Term Memory'),
                  subtitle: Text(
                    'View or manage facts V.A.Y.U remembers',
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: onOpenMemories,
                ),
                Divider(
                  height: 1,
                  color: isDark ? VayuColors.darkBorder : VayuColors.lightBorder,
                ),
              ],
              if (onOpenNotes != null) ...[
                ListTile(
                  leading: Icon(Icons.checklist_rounded, color: accent),
                  title: const Text('Saved Notes & Reminders'),
                  subtitle: Text(
                    'Manage voice notes and to-do items',
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: onOpenNotes,
                ),
                Divider(
                  height: 1,
                  color: isDark ? VayuColors.darkBorder : VayuColors.lightBorder,
                ),
              ],
              if (onCheckUpdates != null) ...[
                ListTile(
                  leading: Icon(Icons.system_update_rounded, color: accent),
                  title: const Text('App Version & Updates'),
                  subtitle: Text(
                    'V.A.Y.U v1.1.0+2',
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: onCheckUpdates,
                ),
                Divider(
                  height: 1,
                  color: isDark ? VayuColors.darkBorder : VayuColors.lightBorder,
                ),
              ],
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded, color: VayuColors.pink),
                title: const Text('Clear Chat History'),
                onTap: onClearAllChats,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SettingsSection extends StatelessWidget {
  final bool isDark;
  final String title;
  final List<Widget> children;

  const _SettingsSection({
    required this.isDark,
    required this.title,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final muted = isDark ? VayuColors.darkMuted : VayuColors.lightMuted;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            title,
            style: GoogleFonts.jetBrainsMono(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: muted,
              letterSpacing: 1.1,
            ),
          ),
        ),
        Container(
          decoration: VayuDecorations.card(isDark, radius: 20),
          clipBehavior: Clip.antiAlias,
          child: Material(
            type: MaterialType.transparency,
            child: Column(children: children),
          ),
        ),
      ],
    );
  }
}
