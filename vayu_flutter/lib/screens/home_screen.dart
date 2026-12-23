import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../features/image_studio/screens/image_studio_screen.dart';
import '../models/chat_message.dart';
import '../models/chat_session.dart';
import '../services/auth_service.dart';
import '../services/device_action_service.dart';
import '../services/gemini_service.dart';
import '../services/history_service.dart';
import '../services/memory_service.dart';
import '../services/productivity_service.dart';
import '../services/reminder_automation_service.dart';
import '../services/quota_service.dart';
import '../services/voice_service.dart';
import '../theme/vayu_theme.dart';
import '../widgets/attachment_menu.dart';
import '../widgets/chat_view.dart';
import '../widgets/history_sheet.dart';
import '../widgets/home_dashboard_view.dart';
import '../widgets/settings_view.dart';
import '../widgets/timer_popover.dart';
import '../widgets/vayu_orb.dart';
import '../widgets/voice_studio_view.dart';

class HomeScreen extends StatefulWidget {
  final bool isDark;
  final VoidCallback onToggleTheme;
  final Future<void> Function() onLogout;

  const HomeScreen({
    super.key,
    required this.isDark,
    required this.onToggleTheme,
    required this.onLogout,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _tabIndex = 0; // 0: Home, 1: Chat, 2: Voice, 3: Settings

  final List<ChatSession> _sessions = [];
  String? _activeSessionId;
  final List<ChatMessage> _messages = [];

  final TextEditingController _inputCtrl = TextEditingController();
  final TextEditingController _quickInputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  late final VoiceService _voice;
  late final DeviceActionService _deviceActions;
  late final GeminiService _gemini;
  final DailyQuotaService _quota = DailyQuotaService();
  final ValueNotifier<double> _audioLevel = ValueNotifier<double>(0.0);
  late final String _userStorageKey;

  AiOrbState _orbState = AiOrbState.ready;
  String _liveTranscript = '';
  bool _isMuted = false;
  bool _isSending = false;
  bool _finalHandledForListen = false;
  bool _wakeWordEnabled = false;
  bool _autoListenEnabled = false;
  bool _keepAwake = false;
  double _speechRate = 0.5;
  double _speechPitch = 1.0;
  bool _lastTurnWasVoice = false;
  VoiceLocaleChoice _voiceLocale = VoiceLocaleChoice.autoEnIn;
  PendingAttachment? _pendingAttachment;
  bool _disposed = false;

  Timer? _countdownTimer;
  int _remainingSeconds = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _userStorageKey = AuthService.instance.storageUserKey;
    _deviceActions = DeviceActionService(onStartTimer: _startTimer);
    _gemini = GeminiService(deviceActions: _deviceActions);
    _quota.init().then((_) {
      if (mounted && !_disposed) setState(() {});
    });
    _loadSavedState();
    _voice = VoiceService()
      ..onWakeStateChanged = (active) {
        if (!mounted || _disposed) return;
        if (!active && _wakeWordEnabled) {
          setState(() => _wakeWordEnabled = false);
        }
      }
      ..onSpeakStart = () {
        unawaited(_voice.pauseWakeTemporarily());
        if (mounted && !_disposed) {
          setState(() => _orbState = AiOrbState.speaking);
        }
      }
      ..onSpeakComplete = () {
        if (mounted && !_disposed && _orbState == AiOrbState.speaking) {
          _audioLevel.value = 0.0;
          setState(() => _orbState = AiOrbState.ready);
        }
        if (!_disposed && mounted) {
          if (_autoListenEnabled && _lastTurnWasVoice && !_isSending) {
            _lastTurnWasVoice = false;
            unawaited(_toggleListening(stayInCurrentTab: _tabIndex == 2));
          } else if (_wakeWordEnabled) {
            unawaited(_voice.resumeWakeIfActive());
          }
        }
      }
      ..onSoundLevel = (level) {
        if (!_disposed) {
          _audioLevel.value = level;
        }
      };
    _voice.init();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_disposed) return;
    switch (state) {
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        if (_wakeWordEnabled) {
          unawaited(_voice.pauseWakeTemporarily());
        }
        unawaited(_deviceActions.setKeepScreenOn(false));
        break;
      case AppLifecycleState.resumed:
        unawaited(_checkPendingLaunchAction());
        unawaited(_deviceActions.setKeepScreenOn(_keepAwake && _wakeWordEnabled));
        if (_wakeWordEnabled &&
            !_voice.isDictating &&
            !_voice.isSpeaking &&
            !_isSending) {
          unawaited(_voice.resumeWakeIfActive());
        }
        break;
    }
  }

  Future<void> _checkPendingLaunchAction() async {
    final action = await _deviceActions.consumePendingLaunchAction();
    if (!mounted || _disposed || action == null) return;
    if (action == 'voice') {
      setState(() => _tabIndex = 2);
      if (!_voice.isDictating && !_isSending) {
        unawaited(_toggleListening(stayInCurrentTab: true));
      }
    } else if (action == 'chat') {
      setState(() => _tabIndex = 1);
    } else if (action == 'reminders') {
      await _openNotesSheet();
    }
  }

  Future<void> _loadSavedState() async {
    final loaded =
        await HistoryService.instance.loadSessions(userKey: _userStorageKey);
    final prefs = await SharedPreferences.getInstance();
    final wake = prefs.getBool('vayu_wake_word') ?? false;
    final autoListen = prefs.getBool('vayu_auto_listen') ?? false;
    final keepAwake = prefs.getBool('vayu_keep_awake') ?? false;
    final speechRate = (prefs.getDouble('vayu_tts_rate') ?? 0.5).clamp(0.3, 0.9);
    final speechPitch = (prefs.getDouble('vayu_tts_pitch') ?? 1.0).clamp(0.7, 1.4);
    final localeIdx = prefs.getInt('vayu_voice_locale') ?? 0;
    final locale = VoiceLocaleChoice
        .values[localeIdx.clamp(0, VoiceLocaleChoice.values.length - 1)];

    await _voice.setLocaleChoice(locale);
    if (!mounted || _disposed) return;

    setState(() {
      if (loaded.isNotEmpty) {
        _sessions
          ..clear()
          ..addAll(loaded);
      }
      _wakeWordEnabled = wake;
      _autoListenEnabled = autoListen;
      _keepAwake = keepAwake;
      _speechRate = speechRate;
      _speechPitch = speechPitch;
      _voiceLocale = locale;
    });

    unawaited(_voice.setSpeechRate(speechRate));
    unawaited(_voice.setPitch(speechPitch));
    unawaited(_deviceActions.setKeepScreenOn(keepAwake && wake));
    unawaited(_checkPendingLaunchAction());

    if (wake) {
      final ok = await _voice.startWakeWordListening(
        onWakeDetected: _handleWakeDetected,
      );
      if (!ok && mounted && !_disposed) {
        setState(() => _wakeWordEnabled = false);
      }
    }
  }

  Future<void> _persistSessions() async {
    await HistoryService.instance.saveSessions(
      _sessions,
      userKey: _userStorageKey,
    );
  }

  Future<void> _handleWakeDetected(String? inlineCommand) async {
    if (!mounted || _disposed) return;
    if (_isSending) {
      if (_wakeWordEnabled) {
        unawaited(_voice.resumeWakeIfActive());
      }
      return;
    }
    HapticFeedback.heavyImpact();
    if (inlineCommand != null && inlineCommand.trim().isNotEmpty) {
      await _handleSend(
        inlineCommand.trim(),
        null,
        'Voice',
        _tabIndex == 0,
        true,
      );
      return;
    }
    if (_orbState == AiOrbState.speaking) {
      await _voice.stopSpeaking();
      _audioLevel.value = 0.0;
      if (mounted && !_disposed) {
        setState(() => _orbState = AiOrbState.ready);
      }
    }
    await _toggleListening(stayInCurrentTab: _tabIndex == 2);
  }

  Future<void> _setWakeWordEnabled(bool enable) async {
    final prefs = await SharedPreferences.getInstance();
    if (enable) {
      final ok = await _voice.startWakeWordListening(
        onWakeDetected: _handleWakeDetected,
      );
      if (!mounted || _disposed) return;
      if (!ok) {
        await prefs.setBool('vayu_wake_word', false);
        setState(() => _wakeWordEnabled = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'Microphone permission required for "Hey Vayu" wake activation.'),
          ),
        );
        return;
      }
      await prefs.setBool('vayu_wake_word', true);
      setState(() => _wakeWordEnabled = true);
      unawaited(_deviceActions.setKeepScreenOn(_keepAwake));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Voice activation ON — say "Hey Vayu" anytime.'),
          duration: Duration(seconds: 2),
        ),
      );
    } else {
      await _voice.stopWakeWordListening();
      await prefs.setBool('vayu_wake_word', false);
      unawaited(_deviceActions.setKeepScreenOn(false));
      if (mounted && !_disposed) {
        setState(() => _wakeWordEnabled = false);
      }
    }
  }

  Future<void> _setKeepAwake(bool enable) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('vayu_keep_awake', enable);
    if (mounted && !_disposed) {
      setState(() => _keepAwake = enable);
    }
    unawaited(_deviceActions.setKeepScreenOn(enable && _wakeWordEnabled));
  }

  Future<void> _setSpeechRate(double rate) async {
    final clamped = rate.clamp(0.3, 0.9);
    if (mounted && !_disposed) setState(() => _speechRate = clamped);
    await _voice.setSpeechRate(clamped);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('vayu_tts_rate', clamped);
  }

  Future<void> _setSpeechPitch(double pitch) async {
    final clamped = pitch.clamp(0.7, 1.4);
    if (mounted && !_disposed) setState(() => _speechPitch = clamped);
    await _voice.setPitch(clamped);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('vayu_tts_pitch', clamped);
  }

  Future<void> _openMemoriesSheet() async {
    var items = await MemoryService.instance.loadMemories(userKey: _userStorageKey);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Long-Term Memory (${items.length})',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                if (items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Text('No saved memories yet. Tell V.A.Y.U "Remember that..." anytime.'),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 340),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: items.length,
                      itemBuilder: (_, i) {
                        final m = items[i];
                        return ListTile(
                          dense: true,
                          title: Text(m.fact),
                          subtitle: Text(m.category),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline_rounded),
                            onPressed: () async {
                              await MemoryService.instance.removeMemory(
                                m.id,
                                userKey: _userStorageKey,
                              );
                              items = await MemoryService.instance.loadMemories(
                                userKey: _userStorageKey,
                              );
                              setSheetState(() {});
                            },
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openNotesSheet() async {
    var notes = await ProductivityService.instance.loadNotes(
      userKey: _userStorageKey,
    );
    var cloudStatus = await ReminderAutomationService.instance
        .loadCloudStatus();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Saved Notes & Reminders (${notes.length})',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                if (notes.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      'No saved notes yet. Ask V.A.Y.U to add a note or reminder.',
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 340),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: notes.length,
                      itemBuilder: (_, i) {
                        final n = notes[i];
                        final detail = <String>[
                          if (n.content.isNotEmpty) n.content,
                          if (n.remindAt != null)
                            'Due: ${n.remindAt!.toLocal()}',
                          if (cloudStatus.containsKey(n.id))
                            cloudStatus[n.id] == null
                                ? 'Cloud: registered'
                                : 'Cloud run: ${cloudStatus[n.id]}'
                          else if (n.remindAt != null)
                            'Cloud status unavailable',
                        ];
                        return CheckboxListTile(
                          dense: true,
                          value: n.isCompleted,
                          title: Text(
                            n.title,
                            style: TextStyle(
                              decoration: n.isCompleted
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                          subtitle: detail.isNotEmpty
                              ? Text(detail.join('\n'))
                              : null,
                          secondary: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!n.isCompleted &&
                                  n.remindAt != null &&
                                  n.remindAt!.isAfter(DateTime.now()))
                                IconButton(
                                  tooltip: 'Enable or retry reminder',
                                  icon: const Icon(
                                    Icons.notifications_active_outlined,
                                  ),
                                  onPressed: () async {
                                    final result = await ProductivityService
                                        .instance
                                        .enableReminder(
                                          n,
                                          userKey: _userStorageKey,
                                        );
                                    cloudStatus =
                                        await ReminderAutomationService.instance
                                            .loadCloudStatus();
                                    if (ctx.mounted) {
                                      setSheetState(() {});
                                      ScaffoldMessenger.maybeOf(
                                        ctx,
                                      )?.showSnackBar(
                                        SnackBar(content: Text(result.summary)),
                                      );
                                    }
                                  },
                                ),
                              IconButton(
                                tooltip: 'Delete note',
                                icon: const Icon(Icons.delete_outline_rounded),
                                onPressed: () async {
                                  await ProductivityService.instance.deleteNote(
                                    n.id,
                                    userKey: _userStorageKey,
                                  );
                                  notes = await ProductivityService.instance
                                      .loadNotes(userKey: _userStorageKey);
                                  cloudStatus = await ReminderAutomationService
                                      .instance
                                      .loadCloudStatus();
                                  if (ctx.mounted) setSheetState(() {});
                                },
                              ),
                            ],
                          ),
                          onChanged: (_) async {
                            await ProductivityService.instance.toggleNote(
                              n.id,
                              userKey: _userStorageKey,
                            );
                            notes = await ProductivityService.instance
                                .loadNotes(userKey: _userStorageKey);
                            cloudStatus = await ReminderAutomationService
                                .instance
                                .loadCloudStatus();
                            if (ctx.mounted) setSheetState(() {});
                          },
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _checkForUpdates() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('V.A.Y.U v1.1.0+2'),
        content: const Text(
          'You are running the latest build with:\n'
          '• Streaming AI replies & PDF analysis\n'
          '• Cloud chat, memory & notes sync\n'
          '• Live web grounding & Calendar/Settings tools\n'
          '• Reliable Hey Vayu wake detection & Home Widget\n'
          '• Image Studio wallpaper & Smart Camera OCR modes',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _setAutoListenEnabled(bool enable) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('vayu_auto_listen', enable);
    if (mounted && !_disposed) {
      setState(() => _autoListenEnabled = enable);
    }
  }

  Future<void> _setVoiceLocale(VoiceLocaleChoice choice) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('vayu_voice_locale', choice.index);
    await _voice.setLocaleChoice(choice);
    if (mounted && !_disposed) {
      setState(() => _voiceLocale = choice);
    }
    if (_wakeWordEnabled && !_voice.isDictating) {
      await _voice.pauseWakeTemporarily();
      await _voice.resumeWakeIfActive();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _countdownTimer?.cancel();
    _voice.dispose();
    _gemini.dispose();
    _audioLevel.dispose();
    _inputCtrl.dispose();
    _quickInputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _startTimer(int minutes) {
    _countdownTimer?.cancel();
    setState(() => _remainingSeconds = minutes * 60);
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_remainingSeconds <= 1) {
        timer.cancel();
        setState(() => _remainingSeconds = 0);
        HapticFeedback.heavyImpact();
        _voice.speak('Timer complete.');
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Countdown timer complete!'),
            duration: Duration(seconds: 4),
          ),
        );
      } else {
        setState(() => _remainingSeconds--);
      }
    });
  }

  void _cancelTimer() {
    _countdownTimer?.cancel();
    setState(() => _remainingSeconds = 0);
  }

  String _activeChatTitle() {
    if (_activeSessionId != null) {
      final match = _sessions.where((s) => s.id == _activeSessionId);
      if (match.isNotEmpty) return match.first.title;
    }
    return 'V.A.Y.U';
  }

  void _syncActiveSession({String? category}) {
    if (_messages.isEmpty) return;
    final firstUser = _messages.firstWhere(
      (m) => m.role == MessageRole.user,
      orElse: () => _messages.first,
    );
    final rawTitle = firstUser.text.replaceAll('\n', ' ').trim();
    final title =
        rawTitle.length > 32 ? '${rawTitle.substring(0, 32)}...' : rawTitle;

    final now = DateTime.now();
    if (_activeSessionId == null) {
      _activeSessionId = now.microsecondsSinceEpoch.toString();
      _sessions.insert(
        0,
        ChatSession(
          id: _activeSessionId!,
          title: title.isEmpty ? 'V.A.Y.U Chat' : title,
          category: category ?? 'Assistant',
          updatedAt: now,
          messages: List<ChatMessage>.from(_messages),
        ),
      );
    } else {
      final idx = _sessions.indexWhere((s) => s.id == _activeSessionId);
      if (idx >= 0) {
        final existing = _sessions[idx];
        _sessions[idx] = existing.copyWith(
          title: existing.title == 'V.A.Y.U Chat' && title.isNotEmpty
              ? title
              : existing.title,
          category: category ?? existing.category,
          updatedAt: now,
          messages: List<ChatMessage>.from(_messages),
        );
      }
    }
    unawaited(_persistSessions());
  }

  Future<void> _handleSend([
    String? overrideText,
    Uint8List? imageBytes,
    String? category,
    bool switchToChat = true,
    bool fromVoice = false,
  ]) async {
    if (_isSending) return;
    final rawText = (overrideText ?? _inputCtrl.text).trim();
    final attachment = imageBytes == null ? _pendingAttachment : null;
    final effectiveBytes = imageBytes ?? attachment?.imageBytes;
    final attachedFileBytes = attachment?.fileBytes;
    final attachedMimeType = attachment?.mimeType;
    if (rawText.isEmpty && effectiveBytes == null && attachment == null) return;

    if (!_quota.canSend) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('Daily limit of 50,000 messages reached. Resets tomorrow.'),
        ),
      );
      if (_wakeWordEnabled) {
        unawaited(_voice.resumeWakeIfActive());
      }
      return;
    }

    final displayLabel = rawText.isNotEmpty
        ? (attachment != null && effectiveBytes == null
            ? '$rawText\n[File: ${attachment.name}]'
            : rawText)
        : (effectiveBytes != null
            ? 'Analyze ${attachment?.name ?? 'photo'}'
            : 'Analyze file: ${attachment!.name}');

    var aiPrompt = rawText;
    if (attachment != null && effectiveBytes == null) {
      final header = rawText.isEmpty
          ? 'Summarize and analyze this attached file (${attachment.name}).'
          : rawText;
      final body = attachment.textSnippet?.trim();
      aiPrompt = (body != null && body.isNotEmpty)
          ? '$header\n\n[Attached file: ${attachment.name}]\n$body'
          : '$header\n\n[Attached file: ${attachment.name}]';
    }

    _isSending = true;
    _lastTurnWasVoice = fromVoice;
    _inputCtrl.clear();
    _quickInputCtrl.clear();
    HapticFeedback.lightImpact();

    setState(() {
      _pendingAttachment = null;
      if (switchToChat && _tabIndex == 0) {
        _tabIndex = 1;
      }
      _messages.add(ChatMessage(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        role: MessageRole.user,
        text: displayLabel,
        imageBytes: effectiveBytes,
      ));
      _orbState = AiOrbState.thinking;
      _syncActiveSession(category: category);
    });
    _scrollToBottom();
    unawaited(_quota.recordMessage());

    final assistantMsgId =
        '${DateTime.now().microsecondsSinceEpoch}_assistant';
    int? streamingIdx;
    GeminiReply? finalReply;

    try {
      await for (final update in _gemini.sendMessageStream(
        aiPrompt,
        imageBytes: effectiveBytes,
        fileBytes: attachedFileBytes,
        fileMimeType: attachedMimeType,
        threadId: _activeSessionId,
      )) {
        if (!mounted || _disposed) return;
        final textToShow = update.partialText;
        if (streamingIdx == null) {
          setState(() {
            _messages.add(ChatMessage(
              id: assistantMsgId,
              role: MessageRole.assistant,
              text: textToShow,
              actionChips: update.finalReply?.actionChips ?? const [],
              traceId: update.finalReply?.traceId,
            ));
            streamingIdx = _messages.length - 1;
            if (update.finalReply != null) {
              _orbState = AiOrbState.ready;
              _syncActiveSession(category: category);
            }
          });
        } else {
          setState(() {
            _messages[streamingIdx!] = _messages[streamingIdx!].copyWith(
              text: textToShow,
              actionChips: update.finalReply?.actionChips,
              traceId: update.finalReply?.traceId,
            );
            if (update.finalReply != null) {
              _orbState = AiOrbState.ready;
              _syncActiveSession(category: category);
            }
          });
        }
        _scrollToBottom();
        if (update.finalReply != null) {
          finalReply = update.finalReply;
        }
      }

      if (!mounted || _disposed || finalReply == null) return;
      final spokenReply = finalReply;
      // Speak asynchronously so UI updates immediately with zero lag;
      // if TTS is muted, empty, or fails, resume wake/auto-listen directly.
      unawaited(
        _voice.speak(spokenReply.text).then((spoke) {
          if (!spoke && _wakeWordEnabled && mounted && !_disposed) {
            if (_autoListenEnabled && _lastTurnWasVoice && !_isSending) {
              _lastTurnWasVoice = false;
              unawaited(_toggleListening(stayInCurrentTab: _tabIndex == 2));
            } else {
              unawaited(_voice.resumeWakeIfActive());
            }
          }
        }),
      );
    } catch (e) {
      if (!mounted || _disposed) return;
      setState(() {
        if (streamingIdx != null && streamingIdx! < _messages.length) {
          _messages[streamingIdx!] = _messages[streamingIdx!].copyWith(
            text: 'Unable to connect right now. Please try again.',
          );
        } else {
          _messages.add(ChatMessage(
            id: DateTime.now().microsecondsSinceEpoch.toString(),
            role: MessageRole.assistant,
            text: 'Unable to connect right now. Please try again.',
          ));
        }
        _orbState = AiOrbState.ready;
        _syncActiveSession(category: category);
      });
      _scrollToBottom();
      if (_wakeWordEnabled) {
        unawaited(_voice.resumeWakeIfActive());
      }
    } finally {
      _isSending = false;
    }
  }

  Future<void> _handleRegenerate(int assistantIndex) async {
    if (_isSending ||
        assistantIndex <= 0 ||
        assistantIndex >= _messages.length) {
      return;
    }
    if (!_quota.canSend) return;

    ChatMessage? userPrompt;
    for (int i = assistantIndex - 1; i >= 0; i--) {
      if (_messages[i].role == MessageRole.user) {
        userPrompt = _messages[i];
        break;
      }
    }
    if (userPrompt == null) return;

    _isSending = true;
    _lastTurnWasVoice = false;
    HapticFeedback.lightImpact();
    setState(() => _orbState = AiOrbState.thinking);
    unawaited(_quota.recordMessage());

    try {
      final isLatestAssistant = assistantIndex == _messages.length - 1;
      final reply = (isLatestAssistant && userPrompt.imageBytes == null)
          ? await _gemini.regenerateLastReply(
              userPrompt.text,
              threadId: _activeSessionId,
            )
          : await _gemini.sendMessage(
              userPrompt.text,
              imageBytes: userPrompt.imageBytes,
              threadId: _activeSessionId,
            );
      if (!mounted || _disposed) return;
      setState(() {
        _messages[assistantIndex] = ChatMessage(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          role: MessageRole.assistant,
          text: reply.text,
          actionChips: reply.actionChips,
          traceId: reply.traceId,
        );
        _orbState = AiOrbState.ready;
        _syncActiveSession();
      });
      unawaited(_voice.speak(reply.text));
    } catch (_) {
      if (!mounted || _disposed) return;
      setState(() => _orbState = AiOrbState.ready);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not regenerate response.')),
      );
    } finally {
      _isSending = false;
    }
  }

  Future<void> _handleShare(String text) async {
    final launchedSheet = await _deviceActions.shareText(text);
    if (!launchedSheet && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Copied response to clipboard for sharing.'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  void _handleFeedback(int assistantIndex, bool helpful) {
    if (assistantIndex < 0 || assistantIndex >= _messages.length) return;
    final msg = _messages[assistantIndex];
    if (msg.role != MessageRole.assistant) return;
    final nextFeedback = helpful ? 'up' : 'down';
    setState(() {
      _messages[assistantIndex] = msg.copyWith(feedback: nextFeedback);
      _syncActiveSession();
    });
    if (msg.traceId != null && msg.traceId!.isNotEmpty) {
      unawaited(
        _gemini.sendUserFeedback(traceId: msg.traceId!, helpful: helpful),
      );
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          helpful
              ? 'Thanks for the feedback!'
              : 'Feedback noted — we will improve this.',
        ),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  Future<void> _toggleListening({bool stayInCurrentTab = true}) async {
    HapticFeedback.mediumImpact();
    if (_orbState == AiOrbState.speaking) {
      await _voice.stopSpeaking();
      _audioLevel.value = 0.0;
      setState(() => _orbState = AiOrbState.ready);
      return;
    }

    if (_voice.isDictating) {
      await _voice.stopListening();
      _audioLevel.value = 0.0;
      setState(() => _orbState = AiOrbState.ready);
      if (_wakeWordEnabled) {
        unawaited(_voice.resumeWakeIfActive());
      }
      return;
    }

    _finalHandledForListen = false;
    setState(() {
      _orbState = AiOrbState.listening;
      _liveTranscript = '';
    });

    final started = await _voice.startListening(
      onResult: (words, isFinal) async {
        if (!mounted || _disposed) return;
        _inputCtrl.text = words;
        if (_tabIndex == 2 && _liveTranscript != words) {
          setState(() => _liveTranscript = words);
        }
        if (isFinal && words.trim().isNotEmpty && !_finalHandledForListen) {
          _finalHandledForListen = true;
          await _voice.stopListening();
          _handleSend(
            words,
            null,
            'Voice',
            !stayInCurrentTab,
            true,
          );
        }
      },
      onDone: () {
        if (mounted && !_disposed && _orbState == AiOrbState.listening) {
          _audioLevel.value = 0.0;
          setState(() => _orbState = AiOrbState.ready);
          if (_wakeWordEnabled && !_finalHandledForListen) {
            unawaited(_voice.resumeWakeIfActive());
          }
        }
      },
    );

    if (!started && mounted) {
      setState(() => _orbState = AiOrbState.ready);
      if (_wakeWordEnabled) {
        unawaited(_voice.resumeWakeIfActive());
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Microphone permission required for voice input.'),
        ),
      );
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent + 140,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _startNewChat() {
    HapticFeedback.lightImpact();
    _voice.stopSpeaking();
    _gemini.resetChat();
    setState(() {
      _activeSessionId = null;
      _messages.clear();
      _orbState = AiOrbState.ready;
      _tabIndex = 1;
    });
  }

  void _openSession(ChatSession session) {
    HapticFeedback.lightImpact();
    _voice.stopSpeaking();
    _gemini.restoreHistoryFromMessages(session.messages);
    setState(() {
      _activeSessionId = session.id;
      _messages
        ..clear()
        ..addAll(session.messages);
      _tabIndex = 1;
    });
    _scrollToBottom();
  }

  void _deleteSession(String sessionId) {
    setState(() {
      _sessions.removeWhere((s) => s.id == sessionId);
      if (_activeSessionId == sessionId) {
        _activeSessionId = null;
        _messages.clear();
        _gemini.resetChat();
      }
    });
    unawaited(_persistSessions());
  }

  void _openHistorySheet() {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => HistorySheet(
        isDark: widget.isDark,
        sessions: _sessions,
        onSelectSession: _openSession,
        onDeleteSession: _deleteSession,
        onClearAll: () {
          _voice.stopSpeaking();
          _gemini.resetChat();
          setState(() {
            _sessions.clear();
            _messages.clear();
            _activeSessionId = null;
          });
          unawaited(
            HistoryService.instance.clearAll(userKey: _userStorageKey),
          );
        },
      ),
    );
  }

  Future<void> _openAttachmentMenu() async {
    final action = await showReferenceAttachmentMenu(
      context: context,
      isDark: widget.isDark,
      thinkHarderActive: _gemini.profile == AiProfile.smart,
    );
    if (!mounted || _disposed || action == null) return;

    switch (action) {
      case AttachmentMenuAction.camera:
        final picked =
            await AttachmentPickerHelper.pickImage(context, ImageSource.camera);
        if (picked != null && mounted && !_disposed) {
          setState(() => _pendingAttachment = picked);
        }
        break;
      case AttachmentMenuAction.photos:
        final picked = await AttachmentPickerHelper.pickImage(
            context, ImageSource.gallery);
        if (picked != null && mounted && !_disposed) {
          setState(() => _pendingAttachment = picked);
        }
        break;
      case AttachmentMenuAction.files:
        final picked = await AttachmentPickerHelper.pickDocument(context);
        if (picked != null && mounted && !_disposed) {
          setState(() => _pendingAttachment = picked);
        }
        break;
      case AttachmentMenuAction.plugins:
        showVayuPluginsSheet(
          context: context,
          isDark: widget.isDark,
          onOpenImageStudio: () => _openImageStudio(0),
          onSelectPluginPrompt: (prompt) {
            if (prompt.endsWith(' ')) {
              setState(() {
                _tabIndex = 1;
                _inputCtrl.text = prompt;
                _inputCtrl.selection = TextSelection.collapsed(
                  offset: prompt.length,
                );
              });
            } else {
              _handleSend(prompt, null, 'Productivity', true);
            }
          },
        );
        break;
      case AttachmentMenuAction.thinkHarder:
        final next = _gemini.profile == AiProfile.smart
            ? AiProfile.turbo
            : AiProfile.smart;
        setState(() => _gemini.setProfile(next));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              next == AiProfile.smart
                  ? 'Think harder mode ON — deeper reasoning enabled.'
                  : 'Fast Turbo mode ON — instant responses.',
            ),
            duration: const Duration(seconds: 2),
          ),
        );
        break;
    }
  }

  void _openImageStudio([int initialSectionIndex = 0]) {
    HapticFeedback.lightImpact();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ImageStudioScreen(
          isDark: widget.isDark,
          initialSectionIndex: initialSectionIndex,
        ),
      ),
    );
  }

  void _openTimerDialog() {
    HapticFeedback.lightImpact();
    showDialog(
      context: context,
      builder: (_) => TimerDialog(
        isDark: widget.isDark,
        remainingSeconds: _remainingSeconds,
        onStart: _startTimer,
        onCancel: _cancelTimer,
      ),
    );
  }

  String _lastAssistantText() {
    for (int i = _messages.length - 1; i >= 0; i--) {
      if (_messages[i].role == MessageRole.assistant) {
        return _messages[i].text;
      }
    }
    return '';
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
        child: IndexedStack(
          index: _tabIndex,
          children: [
            TickerMode(
              enabled: _tabIndex == 0,
              child: RepaintBoundary(
                child: AnimatedOpacity(
                  opacity: _tabIndex == 0 ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOutCubic,
                  child: HomeDashboardView(
                    isDark: isDark,
                    userName: AuthService.instance.displayName,
                    orbState: _orbState,
                    audioLevelListenable: _audioLevel,
                    remainingQuota: _quota.remainingToday,
                    remainingTimerSeconds: _remainingSeconds,
                    isTorchOn: _deviceActions.isTorchEnabled,
                    wakeWordEnabled: _wakeWordEnabled,
                    pendingAttachment: _pendingAttachment,
                    recentSessions: _sessions,
                    quickInputController: _quickInputCtrl,
                    onTapOrb: () => _toggleListening(stayInCurrentTab: false),
                    onOpenChat: () => setState(() => _tabIndex = 1),
                    onOpenImageStudio: () => _openImageStudio(0),
                    onViewAllHistory: _openHistorySheet,
                    onOpenTimer: _openTimerDialog,
                    onOpenOpticalScan: _openAttachmentMenu,
                    onClearAttachment: () =>
                        setState(() => _pendingAttachment = null),
                    onSendQuickInput: () {
                      final text = _quickInputCtrl.text.trim();
                      if (text.isEmpty && _pendingAttachment == null) {
                        setState(() => _tabIndex = 1);
                      } else {
                        _handleSend(text, null, 'Assistant', true);
                      }
                    },
                    onQuickPrompt: (prompt, {category}) => _handleSend(
                      prompt,
                      null,
                      category ?? 'Assistant',
                      true,
                    ),
                    onSelectSession: _openSession,
                  ),
                ),
              ),
            ),
            TickerMode(
              enabled: _tabIndex == 1,
              child: RepaintBoundary(
                child: AnimatedOpacity(
                  opacity: _tabIndex == 1 ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOutCubic,
                  child: ChatView(
                    isDark: isDark,
                    chatTitle: _activeChatTitle(),
                    messages: _messages,
                    orbState: _orbState,
                    audioLevelListenable: _audioLevel,
                    remainingQuota: _quota.remainingToday,
                    isMuted: _isMuted,
                    isSending: _isSending,
                    remainingTimerSeconds: _remainingSeconds,
                    pendingAttachment: _pendingAttachment,
                    inputController: _inputCtrl,
                    scrollController: _scrollCtrl,
                    onBack: () => setState(() => _tabIndex = 0),
                    onSend: () => _handleSend(null, null, null, false),
                    onQuickSend: (p) => _handleSend(p, null, null, false),
                    onToggleListening: () =>
                        _toggleListening(stayInCurrentTab: true),
                    onToggleMute: () {
                      HapticFeedback.lightImpact();
                      setState(() {
                        _isMuted = !_isMuted;
                        _voice.isMuted = _isMuted;
                        if (_isMuted) _voice.stopSpeaking();
                      });
                    },
                    onOpenOpticalScan: _openAttachmentMenu,
                    onClearAttachment: () =>
                        setState(() => _pendingAttachment = null),
                    onOpenTimer: _openTimerDialog,
                    onNewChat: _startNewChat,
                    onSpeakMessage: (text) => _voice.speak(text, force: true),
                    onShareMessage: _handleShare,
                    onRegenerate: _handleRegenerate,
                    onFeedback: _handleFeedback,
                  ),
                ),
              ),
            ),
            TickerMode(
              enabled: _tabIndex == 2,
              child: RepaintBoundary(
                child: AnimatedOpacity(
                  opacity: _tabIndex == 2 ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOutCubic,
                  child: VoiceStudioView(
                    isDark: isDark,
                    orbState: _orbState,
                    audioLevelListenable: _audioLevel,
                    liveTranscript: _liveTranscript,
                    lastAssistantReply: _lastAssistantText(),
                    wakeWordEnabled: _wakeWordEnabled,
                    autoListenEnabled: _autoListenEnabled,
                    voiceLocale: _voiceLocale,
                    onTapOrb: () => _toggleListening(stayInCurrentTab: true),
                    onToggleWakeWord: _setWakeWordEnabled,
                    onToggleAutoListen: _setAutoListenEnabled,
                    onChangeVoiceLocale: _setVoiceLocale,
                    onPreviewState: (s) {
                      _audioLevel.value =
                          s == AiOrbState.speaking || s == AiOrbState.listening
                              ? 0.75
                              : 0.0;
                      setState(() => _orbState = s);
                    },
                  ),
                ),
              ),
            ),
            TickerMode(
              enabled: _tabIndex == 3,
              child: RepaintBoundary(
                child: AnimatedOpacity(
                  opacity: _tabIndex == 3 ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOutCubic,
                  child: SettingsView(
                    isDark: isDark,
                    isMuted: _isMuted,
                    wakeWordEnabled: _wakeWordEnabled,
                    autoListenEnabled: _autoListenEnabled,
                    keepAwake: _keepAwake,
                    speechRate: _speechRate,
                    speechPitch: _speechPitch,
                    voiceLocale: _voiceLocale,
                    userName: AuthService.instance.displayName,
                    userEmail: AuthService.instance.email,
                    aiProfile: _gemini.profile,
                    usedToday: _quota.usedToday,
                    remainingToday: _quota.remainingToday,
                    remainingTimerSeconds: _remainingSeconds,
                    onToggleTheme: widget.onToggleTheme,
                    onToggleMute: () {
                      setState(() {
                        _isMuted = !_isMuted;
                        _voice.isMuted = _isMuted;
                        if (_isMuted) _voice.stopSpeaking();
                      });
                    },
                    onToggleWakeWord: _setWakeWordEnabled,
                    onToggleAutoListen: _setAutoListenEnabled,
                    onToggleKeepAwake: _setKeepAwake,
                    onChangeSpeechRate: _setSpeechRate,
                    onChangeSpeechPitch: _setSpeechPitch,
                    onChangeVoiceLocale: _setVoiceLocale,
                    onOpenTimer: _openTimerDialog,
                    onChangeProfile: (p) {
                      setState(() => _gemini.setProfile(p));
                    },
                    onOpenMemories: _openMemoriesSheet,
                    onOpenNotes: _openNotesSheet,
                    onCheckUpdates: _checkForUpdates,
                    onLogout: () async {
                      unawaited(_voice.stopWakeWordListening());
                      unawaited(_voice.stopListening());
                      unawaited(_voice.stopSpeaking());
                      _gemini.resetChat();
                      if (_sessions.isNotEmpty) {
                        await HistoryService.instance.saveSessions(
                          _sessions,
                          userKey: _userStorageKey,
                        );
                      }
                      if (mounted && !_disposed) {
                        setState(() {
                          _wakeWordEnabled = false;
                          _sessions.clear();
                          _messages.clear();
                          _activeSessionId = null;
                        });
                      }
                      await widget.onLogout();
                    },
                    onClearAllChats: () {
                      _voice.stopSpeaking();
                      _gemini.resetChat();
                      unawaited(
                        HistoryService.instance
                            .clearAll(userKey: _userStorageKey),
                      );
                      setState(() {
                        _sessions.clear();
                        _messages.clear();
                        _activeSessionId = null;
                      });
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Chat history cleared.')),
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      // Reference-style Bottom Navigation with Center Glowing Voice Orb
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF08080D) : surface,
          border: Border(
            top: BorderSide(
              color: isDark ? const Color(0xFF1D1C28) : border,
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.04),
              blurRadius: 16,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 66,
            child: Row(
              children: [
                _NavItem(
                  icon: Icons.home_outlined,
                  activeIcon: Icons.home_rounded,
                  label: 'Home',
                  selected: _tabIndex == 0,
                  accent: accent,
                  muted: muted,
                  onTap: () => setState(() => _tabIndex = 0),
                ),
                _NavItem(
                  icon: Icons.chat_bubble_outline_rounded,
                  activeIcon: Icons.chat_bubble_rounded,
                  label: 'Chat',
                  selected: _tabIndex == 1,
                  accent: accent,
                  muted: muted,
                  onTap: () => setState(() => _tabIndex = 1),
                ),
                Expanded(
                  child: Center(
                    child: GestureDetector(
                      onTap: () {
                        setState(() => _tabIndex = 2);
                        _toggleListening(stayInCurrentTab: true);
                      },
                      child: SizedBox(
                        width: 56,
                        height: 56,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            VayuOrb(
                              state: _orbState,
                              size: 56,
                              isDark: isDark,
                              audioLevelListenable: _audioLevel,
                              showShadow: false,
                              animate: _orbState != AiOrbState.ready,
                            ),
                            if (_orbState == AiOrbState.listening)
                              const Icon(
                                Icons.mic_rounded,
                                size: 20,
                                color: Colors.white,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                _NavItem(
                  icon: Icons.graphic_eq_rounded,
                  activeIcon: Icons.graphic_eq_rounded,
                  label: 'Voice',
                  selected: _tabIndex == 2,
                  accent: accent,
                  muted: muted,
                  onTap: () => setState(() => _tabIndex = 2),
                ),
                _NavItem(
                  icon: Icons.person_outline_rounded,
                  activeIcon: Icons.person_rounded,
                  label: 'Settings',
                  selected: _tabIndex == 3,
                  accent: accent,
                  muted: muted,
                  onTap: () => setState(() => _tabIndex = 3),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final Color accent;
  final Color muted;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.accent,
    required this.muted,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              selected ? activeIcon : icon,
              size: 22,
              color: selected ? accent : muted,
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? accent : muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
