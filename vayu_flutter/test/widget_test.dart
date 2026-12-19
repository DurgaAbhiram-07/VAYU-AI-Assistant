import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vayu_flutter/main.dart';
import 'package:vayu_flutter/models/chat_message.dart';
import 'package:vayu_flutter/models/chat_session.dart';
import 'package:vayu_flutter/services/device_action_service.dart';
import 'package:vayu_flutter/services/gemini_service.dart';
import 'package:vayu_flutter/services/history_service.dart';
import 'package:vayu_flutter/widgets/audio_waveform.dart';
import 'package:vayu_flutter/widgets/vayu_orb.dart';

class _RecordingDeviceActionService extends DeviceActionService {
  String? lastMediaApp;
  String? lastMediaQuery;
  String? lastMsgApp;
  String? lastMsgContact;
  String? lastMsgBody;

  _RecordingDeviceActionService({required super.onStartTimer});

  @override
  Future<ActionResult> playOrSearchMedia({
    required String appName,
    required String query,
  }) async {
    lastMediaApp = appName;
    lastMediaQuery = query;
    return ActionResult(
      success: true,
      summary: 'Playing "$query" on $appName.',
      chipLabel: '$appName: $query',
    );
  }

  @override
  Future<ActionResult> sendMessageToContact({
    String appName = 'whatsapp',
    String? contactName,
    String? phoneNumber,
    required String message,
  }) async {
    lastMsgApp = appName;
    lastMsgContact = contactName;
    lastMsgBody = message;
    return ActionResult(
      success: true,
      summary: 'Opened $contactName on $appName with "$message".',
      chipLabel: '$appName: $contactName',
    );
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('HistoryService scopes per user and preserves chats across logout/relogin',
      () async {
    final userASession = ChatSession(
      id: 'sess-1',
      title: 'Timer check',
      category: 'Productivity',
      updatedAt: DateTime(2026, 12, 3, 10, 30),
      messages: [
        ChatMessage(
          id: 'm1',
          role: MessageRole.user,
          text: '5 min timer pettu',
        ),
        ChatMessage(
          id: 'm2',
          role: MessageRole.assistant,
          text: 'Started a 5 minute countdown timer.',
          actionChips: const ['Timer 5m'],
        ),
      ],
    );

    await HistoryService.instance.saveSessions(
      [userASession],
      userKey: 'alice@example.com',
    );

    // Another user should not see Alice's chats
    final bobChats =
        await HistoryService.instance.loadSessions(userKey: 'bob@example.com');
    expect(bobChats, isEmpty);

    // Re-logging in as Alice restores her full conversation
    final restored = await HistoryService.instance
        .loadSessions(userKey: 'Alice@Example.com');
    expect(restored.length, 1);
    expect(restored.first.id, 'sess-1');
    expect(restored.first.category, 'Productivity');
    expect(restored.first.messages.length, 2);
    expect(restored.first.messages.last.actionChips, ['Timer 5m']);

    await HistoryService.instance.clearAll(userKey: 'alice@example.com');
    final afterClear = await HistoryService.instance
        .loadSessions(userKey: 'alice@example.com');
    expect(afterClear, isEmpty);
  });

  test('GeminiService fast commands handle word timers locally', () async {
    int? startedMinutes;
    final actions = DeviceActionService(
      onStartTimer: (mins) => startedMinutes = mins,
    );
    final gemini = GeminiService(deviceActions: actions);

    final r1 = await gemini.sendMessage('one minute timer');
    expect(startedMinutes, 1);
    expect(r1.actionChips, ['Timer 1m']);

    final r2 = await gemini.sendMessage('1 minute ke timer set chahie');
    expect(startedMinutes, 1);
    expect(r2.actionChips, ['Timer 1m']);

    gemini.dispose();
  });

  test('GeminiService parses YouTube media play and WhatsApp contact messages',
      () async {
    final actions = _RecordingDeviceActionService(onStartTimer: (_) {});
    final gemini = GeminiService(deviceActions: actions);

    await gemini.sendMessage('open youtube and play rukmini song');
    expect(actions.lastMediaApp?.toLowerCase(), 'youtube');
    expect(actions.lastMediaQuery, 'rukmini song');

    await gemini.sendMessage(
      'whatsapp open cheyamani cheppi vamsi ki hi ani pettu',
    );
    expect(actions.lastMsgApp, 'whatsapp');
    expect(actions.lastMsgContact?.toLowerCase(), 'vamsi');
    expect(actions.lastMsgBody, 'hi');

    await gemini.sendMessage('open whatsapp and send hello there to vamsi');
    expect(actions.lastMsgContact?.toLowerCase(), 'vamsi');
    expect(actions.lastMsgBody, 'hello there');

    gemini.dispose();
  });

  testWidgets(
      'Logged-out flow: Welcome -> Get started -> Auth Sign In / Sign Up',
      (WidgetTester tester) async {
    await tester.pumpWidget(const VayuApp());
    await tester.pump(const Duration(milliseconds: 100));

    // Welcome screen shows when logged out
    expect(find.text('Hello!'), findsOneWidget);
    expect(find.text('Get started'), findsOneWidget);
    expect(find.byType(VayuOrb), findsOneWidget);

    // Tapping Get started opens Login / Sign Up page
    await tester.tap(find.text('Get started'));
    await tester.pump(const Duration(milliseconds: 450));

    expect(find.text('Welcome Back'), findsOneWidget);
    expect(find.text('Sign In'), findsWidgets);
    expect(find.text('Sign Up'), findsOneWidget);

    // Switch to Sign Up mode
    await tester.tap(find.text('Sign Up'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Create Account'), findsWidgets);
    expect(find.text('Full Name'), findsOneWidget);

    // Ensure no API keys or .env hints are exposed
    expect(find.textContaining('API Key'), findsNothing);
    expect(find.textContaining('.env'), findsNothing);
  });

  testWidgets(
      'Signed-in Home Dashboard, History sheet, Chat timer, Voice Studio, Settings & Logout on 320x640',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(const VayuApp(skipWelcome: true));
    await tester.pump(const Duration(milliseconds: 200));

    // Skips Welcome and goes straight to Home Dashboard
    expect(find.text('Get started'), findsNothing);
    expect(find.text('50000 left today'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);

    // Tapping View all opens the All Conversations history sheet
    await tester.ensureVisible(find.text('View all'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('View all'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('All Conversations'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Tapping paperclip pin opens the floating reference attachment menu
    await tester.tap(find.byIcon(Icons.attach_file_rounded).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Camera'), findsOneWidget);
    expect(find.text('Photos'), findsOneWidget);
    expect(find.text('Files'), findsOneWidget);
    expect(find.text('Plugins'), findsOneWidget);
    expect(find.text('Think harder'), findsOneWidget);
    expect(find.text('OPTICAL SCAN'), findsNothing);

    await tester.tap(find.text('Think harder'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    // Go to Chat tab and send fast local timer command
    await tester.tap(find.text('Chat'));
    await tester.pump(const Duration(milliseconds: 200));

    await tester.ensureVisible(find.text('5 min timer pettu'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('5 min timer pettu'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Timer 5m'), findsOneWidget);
    expect(find.byType(VayuAudioWaveform), findsWidgets);

    // Voice tab shows wake-word and voice language controls
    await tester.tap(find.text('Voice'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Voice Companion'), findsOneWidget);
    expect(find.text('Voice Activation ("Hey Vayu")'), findsOneWidget);
    expect(find.text('Auto (EN-IN)'), findsOneWidget);

    // Settings tab shows voice settings & Log Out returns to WelcomeScreen
    await tester.tap(find.text('Settings'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Hey Vayu Voice Activation'), findsOneWidget);
    expect(find.text('Log Out'), findsOneWidget);
    expect(find.textContaining('API Key'), findsNothing);
    expect(find.textContaining('.env'), findsNothing);

    // Toggle Dark Mode and verify Home renders Obsidian Black + Aurora palette cleanly
    await tester.ensureVisible(find.text('Dark Mode'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Dark Mode'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Home'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Ask anything'), findsOneWidget);
    await tester.tap(find.text('Settings'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.ensureVisible(find.text('Log Out'));
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.text('Log Out'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Get started'), findsOneWidget);

    // Re-login: chat history must remain saved and restored
    await tester.pumpWidget(const VayuApp(
      key: ValueKey('relogin-app'),
      skipWelcome: true,
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('5 min timer pettu'), findsOneWidget);
  });
}
