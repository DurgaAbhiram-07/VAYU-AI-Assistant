import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vayu_flutter/services/voice_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('VoiceService.matchWakePhrase', () {
    test('matches standalone and greeting-prefixed variants', () {
      for (final phrase in [
        'Hey Vayu',
        'hey vayu',
        'Ok Vayu',
        'Hi Vayoo',
        'vayu',
        'vaayu',
        'Hey value',
        'Hey bayou',
        'Hey by you',
        'హే వాయు',
        'వాయు',
      ]) {
        final m = VoiceService.matchWakePhrase(phrase);
        expect(m, isNotNull, reason: 'Expected "$phrase" to match wake phrase');
        expect(m!.inlineCommand, isNull);
      }
    });

    test('extracts inline commands cleanly', () {
      final m1 = VoiceService.matchWakePhrase(
        'Hey Vayu, open YouTube and play lo-fi beats',
      );
      expect(m1, isNotNull);
      expect(m1!.inlineCommand, 'open YouTube and play lo-fi beats');

      final m2 = VoiceService.matchWakePhrase('vayu 5 min timer pettu');
      expect(m2, isNotNull);
      expect(m2!.inlineCommand, '5 min timer pettu');

      final m3 = VoiceService.matchWakePhrase('హే వాయు టైమర్ పెట్టు');
      expect(m3, isNotNull);
      expect(m3!.inlineCommand, 'టైమర్ పెట్టు');
    });

    test('avoids false positives on common English lookalike words', () {
      for (final sentence in [
        'what is the value of pi',
        'switch to a different view',
        'stand by you forever',
        'hello world',
        '   ',
      ]) {
        expect(
          VoiceService.matchWakePhrase(sentence),
          isNull,
          reason: 'Did not expect "$sentence" to trigger wake phrase',
        );
      }
    });
  });

  group('VoiceService TTS & wake lifecycle', () {
    const sttChannel = MethodChannel('plugin.csdcorp.com/speech_to_text');
    const permChannel = MethodChannel('flutter.baseflow.com/permissions/methods');
    const ttsChannel = MethodChannel('flutter_tts');

    late int initCalls;
    late int listenCalls;
    late int cancelCalls;

    Future<void> emitSttCallback(String method, dynamic arguments) async {
      const codec = StandardMethodCodec();
      final data = codec.encodeMethodCall(MethodCall(method, arguments));
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(sttChannel.name, data, (_) {});
    }

    setUp(() {
      initCalls = 0;
      listenCalls = 0;
      cancelCalls = 0;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(permChannel, (call) async {
        if (call.method == 'checkPermissionStatus') {
          return 1; // granted
        }
        if (call.method == 'requestPermissions') {
          final list = (call.arguments as List).cast<int>();
          return {for (final p in list) p: 1};
        }
        return null;
      });

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ttsChannel, (call) async => 1);

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(sttChannel, (call) async {
        switch (call.method) {
          case 'initialize':
            initCalls++;
            return true;
          case 'locales':
            return ['en_IN:English India', 'en_US:English US'];
          case 'listen':
            listenCalls++;
            unawaitedFuture(() => emitSttCallback('notifyStatus', 'listening'));
            return true;
          case 'cancel':
            cancelCalls++;
            unawaitedFuture(
              () => emitSttCallback('notifyStatus', 'notListening'),
            );
            return true;
          case 'stop':
            unawaitedFuture(
              () => emitSttCallback('notifyStatus', 'notListening'),
            );
            return true;
        }
        return null;
      });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(permChannel, null);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ttsChannel, null);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(sttChannel, null);
    });

    test('stopSpeaking does not emit onSpeakComplete when silent', () async {
      final voice = VoiceService();
      var completed = 0;
      voice.onSpeakComplete = () => completed++;

      await voice.stopSpeaking();
      expect(completed, 0);

      expect(await voice.speak('***'), isFalse);
      voice.isMuted = true;
      expect(await voice.speak('Hello'), isFalse);
      expect(completed, 0);

      voice.dispose();
    });

    test(
      'wake mode handles partial "Hey Vayu" without finalResult, recovers from error_busy, and stops on permission error',
      () async {
        final voice = VoiceService();
        String? detectedCmd = 'UNSET';
        var wakeTriggers = 0;
        final states = <bool>[];
        voice.onWakeStateChanged = states.add;

        // Concurrent init + startWakeWordListening should only initialize once.
        await Future.wait([
          voice.init(),
          voice.startWakeWordListening(
            onWakeDetected: (cmd) {
              wakeTriggers++;
              detectedCmd = cmd;
            },
          ),
        ]);

        expect(initCalls, 1);
        expect(voice.isWakeModeActive, isTrue);
        expect(listenCalls, 1);

        // 1. Simulate Android partial result "hey vayu" followed by silence (no finalResult).
        await emitSttCallback(
          'textRecognition',
          jsonEncode({
            'alternates': [
              {'recognizedWords': 'hey vayu', 'confidence': 0.9},
            ],
            'resultType': 1, // partial
          }),
        );

        await Future<void>.delayed(const Duration(milliseconds: 950));
        expect(wakeTriggers, 1);
        expect(detectedCmd, isNull);
        expect(cancelCalls, greaterThanOrEqualTo(1));

        // Wait for recovery restart after callback returned without dictating.
        await Future<void>.delayed(const Duration(milliseconds: 950));
        expect(listenCalls, greaterThanOrEqualTo(2));

        // 2. Simulate Android error_busy; wake mode must stay active and retry.
        final listensBeforeBusy = listenCalls;
        await emitSttCallback(
          'notifyError',
          jsonEncode({'errorMsg': 'error_busy', 'permanent': true}),
        );
        expect(voice.isWakeModeActive, isTrue);
        await Future<void>.delayed(const Duration(milliseconds: 1700));
        expect(listenCalls, greaterThan(listensBeforeBusy));

        // 3. Simulate permission revocation; wake mode must turn off cleanly.
        await emitSttCallback(
          'notifyError',
          jsonEncode({'errorMsg': 'error_permission', 'permanent': true}),
        );
        expect(voice.isWakeModeActive, isFalse);
        expect(states.last, isFalse);

        voice.dispose();
      },
    );
  });
}

void unawaitedFuture(Future<void> Function() fn) {
  Future<void>.microtask(fn);
}
