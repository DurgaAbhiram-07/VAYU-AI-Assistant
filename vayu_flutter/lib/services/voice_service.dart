import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

enum VoiceLocaleChoice { autoEnIn, telugu, englishUs }

class WakePhraseMatch {
  final String? inlineCommand;

  const WakePhraseMatch({this.inlineCommand});
}

class VoiceService {
  final FlutterTts _tts = FlutterTts();
  final stt.SpeechToText _stt = stt.SpeechToText();

  bool _sttInitialized = false;
  Future<bool>? _initSttFuture;
  bool isMuted = false;
  double _speechRate = 0.5;
  double _pitch = 1.0;
  VoiceLocaleChoice _localeChoice = VoiceLocaleChoice.autoEnIn;
  String? _resolvedLocaleId;
  List<stt.LocaleName> _availableLocales = const [];
  Timer? _ttsPulseTimer;
  Timer? _wakeRestartTimer;
  Timer? _wakeFlushTimer;

  bool _dictating = false;
  bool _isSpeaking = false;
  bool _wakeModeActive = false;
  bool _wakePaused = false;
  bool _wakeTriggered = false;
  bool _startingWakeSession = false;
  bool _sawWakePhrase = false;
  String? _pendingWakeCommand;
  int _wakeConsecutiveErrors = 0;

  void Function(String? inlineCommand)? _wakeCallback;
  VoidCallback? _activeDictationOnDone;
  void Function(String recognizedWords, bool isFinal)? _activeDictationOnResult;
  String _bestDictationTranscript = '';
  bool _dictationFinalDelivered = false;

  VoidCallback? onSpeakStart;
  VoidCallback? onSpeakComplete;
  void Function(double level)? onSoundLevel;
  void Function(bool listening)? onWakeStateChanged;

  VoiceLocaleChoice get localeChoice => _localeChoice;
  double get speechRate => _speechRate;
  double get pitch => _pitch;
  bool get isWakeModeActive => _wakeModeActive;
  bool get isDictating => _dictating;
  bool get isSpeaking => _isSpeaking;
  bool get isListening => _stt.isListening;

  // True Vayu variants can trigger standalone ("Vayu") or with a greeting ("Hey Vayu").
  // Common English lookalikes ("value", "view", "bayou", "by you", "vau") require a greeting
  // prefix so normal speech doesn't false-trigger wake mode.
  // Also supports Telugu script ("వాయు", "హే వాయు", etc.).
  static final RegExp _wakePhraseRegex = RegExp(
    r'(?:(?:\b(?:hey|hi|hello|ok|okay|yo|a)\b[\s,]*\b(?:vayu|vaayu|vayoo|veyu|wayu|vau|value|bayou|view|by\s+you)\b)|(?:\b(?:vayu|vaayu|vayoo|veyu|wayu)\b)|(?:(?:హే|హాయ్|ఓకే)?\s*(?:వాయు|వాయూ)))[\s,.:!?-]*',
    caseSensitive: false,
  );

  /// Extracts a wake phrase match and any trailing inline command, or null if absent.
  static WakePhraseMatch? matchWakePhrase(String heard) {
    final normalized = heard.trim();
    if (normalized.isEmpty) return null;
    final match = _wakePhraseRegex.firstMatch(normalized);
    if (match == null) return null;
    final remainder = normalized
        .substring(match.end)
        .replaceFirst(RegExp(r'^[,.:!?\-\s]+'), '')
        .trim();
    return WakePhraseMatch(
      inlineCommand: remainder.isEmpty ? null : remainder,
    );
  }

  Future<void> init() async {
    try {
      await _tts.setSpeechRate(_speechRate);
      await _tts.setVolume(1.0);
      await _tts.setPitch(_pitch);

      _tts.setStartHandler(() {
        _isSpeaking = true;
        onSpeakStart?.call();
        _startTtsPulse();
      });
      _tts.setProgressHandler((_, __, ___, ____) {
        onSoundLevel?.call(0.65 + 0.3 * math.Random().nextDouble());
      });
      _tts.setCompletionHandler(() {
        _handleTtsFinished();
      });
      _tts.setCancelHandler(() {
        _handleTtsFinished();
      });
      _tts.setErrorHandler((_) {
        _handleTtsFinished();
      });
    } catch (_) {}

    if (!kIsWeb) {
      try {
        final micStatus = await Permission.microphone.status;
        if (micStatus.isGranted) {
          await _initStt();
        }
      } catch (_) {}
    } else {
      await _initStt();
    }
  }

  void _handleTtsFinished() {
    final wasSpeaking = _isSpeaking;
    _isSpeaking = false;
    _stopTtsPulse();
    if (wasSpeaking) {
      onSpeakComplete?.call();
    }
  }

  void _startTtsPulse() {
    _ttsPulseTimer?.cancel();
    var tick = 0;
    _ttsPulseTimer = Timer.periodic(const Duration(milliseconds: 90), (_) {
      tick++;
      final wave = 0.45 + 0.45 * math.sin(tick * 0.7).abs();
      onSoundLevel?.call(wave);
    });
  }

  void _stopTtsPulse() {
    _ttsPulseTimer?.cancel();
    _ttsPulseTimer = null;
    onSoundLevel?.call(0.0);
  }

  Future<void> setLocaleChoice(VoiceLocaleChoice choice) async {
    _localeChoice = choice;
    _resolvePreferredLocale();
  }

  Future<void> setSpeechRate(double rate) async {
    _speechRate = rate.clamp(0.3, 0.9);
    try {
      await _tts.setSpeechRate(_speechRate);
    } catch (_) {}
  }

  Future<void> setPitch(double pitch) async {
    _pitch = pitch.clamp(0.7, 1.4);
    try {
      await _tts.setPitch(_pitch);
    } catch (_) {}
  }

  void _resolvePreferredLocale() {
    if (_availableLocales.isEmpty) {
      _resolvedLocaleId = null;
      return;
    }

    String target;
    switch (_localeChoice) {
      case VoiceLocaleChoice.telugu:
        target = 'te_IN';
        break;
      case VoiceLocaleChoice.englishUs:
        target = 'en_US';
        break;
      case VoiceLocaleChoice.autoEnIn:
        target = 'en_IN';
        break;
    }

    final exact = _availableLocales.where(
      (l) => l.localeId.toLowerCase() == target.toLowerCase(),
    );
    if (exact.isNotEmpty) {
      _resolvedLocaleId = exact.first.localeId;
      return;
    }

    final prefix = target.split('_').first.toLowerCase();
    final loose = _availableLocales.where(
      (l) => l.localeId.toLowerCase().startsWith(prefix),
    );
    _resolvedLocaleId = loose.isNotEmpty ? loose.first.localeId : null;
  }

  void _handleSttStatus(String status) {
    final normalized = status.toLowerCase();
    if (normalized == 'done' || normalized == 'notlistening') {
      if (_dictating) {
        _finalizeDictationFallback();
        return;
      }
      if (_wakeModeActive && !_wakePaused && !_wakeTriggered) {
        // If Android ended the session after a partial wake match without
        // emitting finalResult, fire the pending wake trigger immediately.
        if (_sawWakePhrase) {
          _wakeFlushTimer?.cancel();
          unawaited(_fireWakeTrigger(_pendingWakeCommand));
          return;
        }
        _scheduleWakeRestart(delayMs: 550);
      }
    }
  }

  void _handleSttError(dynamic error) {
    final msg = error.toString().toLowerCase();
    if (_dictating) {
      _finalizeDictationFallback();
      return;
    }
    if (!_wakeModeActive || _wakePaused || _wakeTriggered) return;

    // If the wake phrase was already heard before timeout/no-match, honor it.
    if (_sawWakePhrase) {
      _wakeFlushTimer?.cancel();
      unawaited(_fireWakeTrigger(_pendingWakeCommand));
      return;
    }

    if (msg.contains('permission')) {
      _wakeModeActive = false;
      onWakeStateChanged?.call(false);
      return;
    }

    _wakeConsecutiveErrors++;
    final isBusyOrClient = msg.contains('busy') || msg.contains('client');
    final isNoSpeech =
        msg.contains('no_match') || msg.contains('speech_timeout');

    if (isBusyOrClient) {
      // Reset a wedged Android SpeechRecognizer before retrying.
      unawaited(_stt.cancel().catchError((_) {}));
      _scheduleWakeRestart(delayMs: 1400);
      return;
    }

    if (isNoSpeech) {
      _wakeConsecutiveErrors = 0;
      _scheduleWakeRestart(delayMs: 400);
      return;
    }

    final backoffMs = math.min(1000 + (_wakeConsecutiveErrors * 400), 3000);
    _scheduleWakeRestart(delayMs: backoffMs);
  }

  void _finalizeDictationFallback() {
    if (!_dictating) return;
    _dictating = false;
    onSoundLevel?.call(0.0);
    if (!_dictationFinalDelivered &&
        _bestDictationTranscript.trim().isNotEmpty) {
      _dictationFinalDelivered = true;
      _activeDictationOnResult?.call(_bestDictationTranscript.trim(), true);
    }
    final done = _activeDictationOnDone;
    _activeDictationOnDone = null;
    _activeDictationOnResult = null;
    done?.call();
  }

  Future<bool> _initStt() {
    if (_sttInitialized) return Future.value(true);
    if (_initSttFuture != null) return _initSttFuture!;

    final future = () async {
      try {
        _sttInitialized = await _stt.initialize(
          onStatus: _handleSttStatus,
          onError: _handleSttError,
        );
        if (_sttInitialized) {
          _availableLocales = await _stt.locales();
          _resolvePreferredLocale();
        }
      } catch (_) {
        _sttInitialized = false;
      } finally {
        if (!_sttInitialized) {
          _initSttFuture = null;
        }
      }
      return _sttInitialized;
    }();

    _initSttFuture = future;
    return future;
  }

  Future<bool> _ensureMicReady() async {
    if (!kIsWeb) {
      final status = await Permission.microphone.request();
      if (!status.isGranted) {
        return false;
      }
    }
    return _initStt();
  }

  String _cleanForSpeech(String text) {
    return text
        .replaceAll(RegExp(r'```[\s\S]*?```'), ' code snippet ')
        .replaceAll(RegExp(r'[*_`#>-]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  bool _containsTeluguScript(String text) {
    return RegExp(r'[\u0C00-\u0C7F]').hasMatch(text);
  }

  /// Speaks [rawText]. Returns true if TTS playback was initiated, false if skipped/failed.
  Future<bool> speak(String rawText, {bool force = false}) async {
    if (isMuted && !force) return false;
    final clean = _cleanForSpeech(rawText);
    if (clean.isEmpty) return false;

    try {
      _isSpeaking = false;
      await _tts.stop();
      String lang;
      if (_containsTeluguScript(clean) ||
          _localeChoice == VoiceLocaleChoice.telugu) {
        lang = _containsTeluguScript(clean) ? 'te-IN' : 'en-IN';
      } else if (_localeChoice == VoiceLocaleChoice.englishUs) {
        lang = 'en-US';
      } else {
        lang = 'en-IN';
      }
      try {
        await _tts.setLanguage(lang);
      } catch (_) {
        await _tts.setLanguage('en-US');
      }
      _isSpeaking = true;
      await _tts.speak(clean);
      return true;
    } catch (_) {
      _isSpeaking = false;
      _stopTtsPulse();
      return false;
    }
  }

  Future<void> stopSpeaking() async {
    final wasSpeaking = _isSpeaking;
    _isSpeaking = false;
    _stopTtsPulse();
    try {
      await _tts.stop();
    } catch (_) {}
    if (wasSpeaking) {
      onSpeakComplete?.call();
    }
  }

  Future<void> _abortActiveSttForTransition() async {
    if (!_stt.isListening) return;
    try {
      await _stt.cancel();
    } catch (_) {
      try {
        await _stt.stop();
      } catch (_) {}
    }
    // Give Android SpeechRecognizer time to tear down before re-binding.
    await Future<void>.delayed(const Duration(milliseconds: 180));
  }

  /// Starts full-sentence dictation recognition with generous pause tolerance
  /// so longer natural prompts are not cut off prematurely.
  Future<bool> startListening({
    required void Function(String recognizedWords, bool isFinal) onResult,
    VoidCallback? onDone,
  }) async {
    if (!await _ensureMicReady()) return false;

    _wakeRestartTimer?.cancel();
    _wakeFlushTimer?.cancel();
    _sawWakePhrase = false;
    _pendingWakeCommand = null;

    await _abortActiveSttForTransition();
    await stopSpeaking();

    _dictating = true;
    _dictationFinalDelivered = false;
    _bestDictationTranscript = '';
    _activeDictationOnResult = onResult;
    _activeDictationOnDone = onDone;

    try {
      await _stt.listen(
        onResult: (res) {
          final words = res.recognizedWords.trim();
          if (words.isNotEmpty) {
            // Preserve the longest stable phrase when Android resets partials.
            if (words.length >= _bestDictationTranscript.length ||
                res.finalResult) {
              _bestDictationTranscript = words;
            }
          }

          if (res.finalResult) {
            final finalText =
                words.isNotEmpty ? words : _bestDictationTranscript.trim();
            _dictationFinalDelivered = true;
            _dictating = false;
            onSoundLevel?.call(0.0);
            if (finalText.isNotEmpty) {
              onResult(finalText, true);
            } else {
              onResult('', true);
            }
            final done = _activeDictationOnDone;
            _activeDictationOnDone = null;
            _activeDictationOnResult = null;
            done?.call();
          } else {
            onResult(_bestDictationTranscript, false);
          }
        },
        onSoundLevelChange: (db) {
          final norm = ((db + 2.0) / 12.0).clamp(0.1, 1.0);
          onSoundLevel?.call(norm);
        },
        listenOptions: stt.SpeechListenOptions(
          listenFor: const Duration(seconds: 45),
          pauseFor: const Duration(seconds: 4),
          localeId: _resolvedLocaleId,
          partialResults: true,
          cancelOnError: false,
          listenMode: stt.ListenMode.dictation,
        ),
      );
      return true;
    } catch (_) {
      _dictating = false;
      _activeDictationOnDone = null;
      _activeDictationOnResult = null;
      return false;
    }
  }

  Future<void> stopListening() async {
    onSoundLevel?.call(0.0);
    if (_stt.isListening) {
      try {
        await _stt.stop();
      } catch (_) {}
    }
    _finalizeDictationFallback();
  }

  /// Starts hands-free wake-word detection listening for "Hey Vayu" or "Vayu".
  Future<bool> startWakeWordListening({
    required void Function(String? inlineCommand) onWakeDetected,
  }) async {
    _wakeCallback = onWakeDetected;
    if (!await _ensureMicReady()) {
      _wakeModeActive = false;
      onWakeStateChanged?.call(false);
      return false;
    }

    _wakeModeActive = true;
    _wakePaused = false;
    _wakeConsecutiveErrors = 0;
    onWakeStateChanged?.call(true);
    return _beginWakeSession();
  }

  Future<void> _fireWakeTrigger(String? inlineCommand) async {
    if (!_wakeModeActive || _wakeTriggered || _dictating) return;
    _wakeTriggered = true;
    _sawWakePhrase = false;
    _pendingWakeCommand = null;
    _wakeRestartTimer?.cancel();
    _wakeFlushTimer?.cancel();

    // Properly stop/cancel STT and wait for recognizer release BEFORE
    // handing off to _wakeCallback (which often calls startListening()).
    await _abortActiveSttForTransition();
    onSoundLevel?.call(0.0);

    try {
      await Future.sync(() => _wakeCallback?.call(inlineCommand));
    } finally {
      // If callback bailed out without starting dictation or TTS (e.g. busy sending),
      // recover wake mode instead of leaving _wakeTriggered stuck true.
      if (_wakeModeActive && !_wakePaused && !_dictating && !_isSpeaking) {
        _wakeTriggered = false;
        _scheduleWakeRestart(delayMs: 650);
      }
    }
  }

  Future<bool> _beginWakeSession() async {
    if (!_wakeModeActive || _wakePaused || _dictating || _isSpeaking) {
      return false;
    }
    if (_startingWakeSession) return false;
    _startingWakeSession = true;

    _wakeRestartTimer?.cancel();
    _wakeFlushTimer?.cancel();
    _wakeTriggered = false;
    _sawWakePhrase = false;
    _pendingWakeCommand = null;

    try {
      await _abortActiveSttForTransition();
      if (!_wakeModeActive || _wakePaused || _dictating || _isSpeaking) {
        return false;
      }

      await _stt.listen(
        onResult: (res) {
          if (!_wakeModeActive || _wakePaused || _wakeTriggered || _dictating) {
            return;
          }
          final heard = res.recognizedWords.trim();
          if (heard.isEmpty) return;

          final match = matchWakePhrase(heard);
          if (match == null) return;

          _wakeConsecutiveErrors = 0;
          _sawWakePhrase = true;
          _pendingWakeCommand = match.inlineCommand;
          _wakeFlushTimer?.cancel();

          if (res.finalResult) {
            unawaited(_fireWakeTrigger(match.inlineCommand));
            return;
          }

          // Debounce partial results: fire quickly if user only said "Hey Vayu",
          // or wait slightly longer while they finish an inline command.
          final waitMs = match.inlineCommand == null ? 650 : 1050;
          _wakeFlushTimer = Timer(Duration(milliseconds: waitMs), () {
            if (_wakeModeActive &&
                !_wakePaused &&
                !_wakeTriggered &&
                !_dictating &&
                _sawWakePhrase) {
              unawaited(_fireWakeTrigger(_pendingWakeCommand));
            }
          });
        },
        listenOptions: stt.SpeechListenOptions(
          listenFor: const Duration(seconds: 30),
          pauseFor: const Duration(milliseconds: 2200),
          localeId: _resolvedLocaleId,
          partialResults: true,
          cancelOnError: false,
          listenMode: stt.ListenMode.dictation,
        ),
      );
      return true;
    } catch (_) {
      _scheduleWakeRestart(delayMs: 1400);
      return false;
    } finally {
      _startingWakeSession = false;
    }
  }

  void _scheduleWakeRestart({required int delayMs}) {
    _wakeRestartTimer?.cancel();
    if (!_wakeModeActive || _wakePaused || _dictating || _isSpeaking) return;
    _wakeRestartTimer = Timer(Duration(milliseconds: delayMs), () {
      if (_wakeModeActive && !_wakePaused && !_dictating && !_isSpeaking) {
        _beginWakeSession();
      }
    });
  }

  Future<void> stopWakeWordListening() async {
    _wakeModeActive = false;
    _wakePaused = false;
    _wakeTriggered = false;
    _sawWakePhrase = false;
    _pendingWakeCommand = null;
    _wakeRestartTimer?.cancel();
    _wakeFlushTimer?.cancel();
    onWakeStateChanged?.call(false);
    if (!_dictating && _stt.isListening) {
      try {
        await _stt.cancel();
      } catch (_) {}
    }
  }

  Future<void> pauseWakeTemporarily() async {
    _wakePaused = true;
    _wakeRestartTimer?.cancel();
    _wakeFlushTimer?.cancel();
    _sawWakePhrase = false;
    _pendingWakeCommand = null;
    if (!_dictating && _stt.isListening) {
      try {
        await _stt.cancel();
      } catch (_) {}
    }
  }

  Future<void> resumeWakeIfActive() async {
    _wakePaused = false;
    _wakeTriggered = false;
    if (_wakeModeActive && !_dictating && !_isSpeaking) {
      _scheduleWakeRestart(delayMs: 450);
    }
  }

  void dispose() {
    onSpeakStart = null;
    onSpeakComplete = null;
    onSoundLevel = null;
    onWakeStateChanged = null;
    _wakeModeActive = false;
    _wakePaused = false;
    _wakeRestartTimer?.cancel();
    _wakeFlushTimer?.cancel();
    _stopTtsPulse();
    unawaited(_tts.stop().catchError((_) {}));
    unawaited(_stt.cancel().catchError((_) {}));
  }
}
