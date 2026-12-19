import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vayu_flutter/services/auth_service.dart';
import 'package:vayu_flutter/services/device_action_service.dart';
import 'package:vayu_flutter/services/gemini_service.dart';
import 'package:vayu_flutter/services/memory_service.dart';
import 'package:vayu_flutter/services/productivity_service.dart';
import 'package:vayu_flutter/services/voice_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('MemoryService persists, deduplicates, formats context, and deletes facts',
      () async {
    final m1 = await MemoryService.instance.addMemory(
      'Prefers Telugu and English replies',
      category: 'preference',
      userKey: 'tester@vayu.ai',
    );
    await MemoryService.instance.addMemory(
      'prefers telugu and english replies',
      category: 'preference',
      userKey: 'tester@vayu.ai',
    );

    final loaded =
        await MemoryService.instance.loadMemories(userKey: 'tester@vayu.ai');
    expect(loaded.length, 1);

    final promptCtx = await MemoryService.instance
        .buildMemoryContextPrompt(userKey: 'tester@vayu.ai');
    expect(promptCtx, contains('Prefers Telugu and English replies'));

    await MemoryService.instance
        .removeMemory(m1.id, userKey: 'tester@vayu.ai');
    final afterDelete =
        await MemoryService.instance.loadMemories(userKey: 'tester@vayu.ai');
    expect(afterDelete, isEmpty);
  });

  test('ProductivityService adds, toggles, and deletes notes cleanly', () async {
    final n = await ProductivityService.instance.addNote(
      title: 'Buy coffee',
      content: 'Medium roast',
      userKey: 'tester@vayu.ai',
    );
    var notes =
        await ProductivityService.instance.loadNotes(userKey: 'tester@vayu.ai');
    expect(notes.length, 1);
    expect(notes.first.isCompleted, isFalse);

    await ProductivityService.instance
        .toggleNote(n.id, userKey: 'tester@vayu.ai');
    notes =
        await ProductivityService.instance.loadNotes(userKey: 'tester@vayu.ai');
    expect(notes.first.isCompleted, isTrue);

    await ProductivityService.instance
        .deleteNote(n.id, userKey: 'tester@vayu.ai');
    notes =
        await ProductivityService.instance.loadNotes(userKey: 'tester@vayu.ai');
    expect(notes, isEmpty);
  });

  test('GeminiService supports PDF attachments, memory/note tools, and web grounding',
      () async {
    dotenv.testLoad(fileInput: 'GEMINI_API_KEY=test-gemini-key\n');
    final capturedPayloads = <Map<String, dynamic>>[];

    final mockClient = MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      capturedPayloads.add(body);

      if (capturedPayloads.length == 1) {
        // 1. PDF response
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': 'Summary of attached PDF.'},
                  ],
                },
              },
            ],
          }),
          200,
        );
      } else if (capturedPayloads.length == 2) {
        // 2. Tool call: remember_fact
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {
                      'functionCall': {
                        'name': 'remember_fact',
                        'args': {
                          'fact': 'My favorite color is cyan',
                          'category': 'preference',
                        },
                      },
                    },
                  ],
                },
              },
            ],
          }),
          200,
        );
      } else {
        // 3. Web search grounding response
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': 'Today in Hyderabad it is 29C and sunny.'},
                  ],
                },
                'groundingMetadata': {
                  'groundingChunks': [
                    {
                      'web': {
                        'title': 'Weather Report',
                        'uri': 'https://example.com/weather',
                      },
                    },
                  ],
                },
              },
            ],
          }),
          200,
        );
      }
    });

    final actions = DeviceActionService(onStartTimer: (_) {});
    final gemini = GeminiService(deviceActions: actions, httpClient: mockClient);

    // 1. PDF upload
    final pdfReply = await gemini.sendMessage(
      'Summarize this PDF',
      fileBytes: Uint8List.fromList([0x25, 0x50, 0x44, 0x46]),
      fileMimeType: 'application/pdf',
    );
    expect(pdfReply.text, 'Summary of attached PDF.');
    final firstUserParts =
        ((capturedPayloads[0]['contents'] as List).last as Map)['parts'] as List;
    expect(
      (firstUserParts[1] as Map)['inlineData']['mimeType'],
      'application/pdf',
    );

    // 2. remember_fact tool call
    final memReply = await gemini.sendMessage(
      'Remember that my favorite color is cyan',
    );
    expect(memReply.actionChips, ['Remembered']);
    final memories = await MemoryService.instance.loadMemories(userKey: 'guest');
    expect(memories.any((m) => m.fact == 'My favorite color is cyan'), isTrue);

    // 3. Web search grounding
    final webReply = await gemini.sendMessage('What is the weather today?');
    expect(capturedPayloads[2]['tools'], [
      {'googleSearch': <String, dynamic>{}},
    ]);
    expect(webReply.text, contains('Weather Report'));
    expect(webReply.text, contains('https://example.com/weather'));

    gemini.dispose();
  });

  test('VoiceService clamps speech rate and pitch safely', () async {
    final voice = VoiceService();
    await voice.setSpeechRate(2.0);
    expect(voice.speechRate, 0.9);
    await voice.setSpeechRate(0.1);
    expect(voice.speechRate, 0.3);

    await voice.setPitch(3.0);
    expect(voice.pitch, 1.4);
    await voice.setPitch(0.1);
    expect(voice.pitch, 0.7);
    voice.dispose();
  });

  test('AuthService.validateEmail catches missing TLD like @gmail', () {
    expect(AuthService.validateEmail(''), isNotNull);
    expect(AuthService.validateEmail('rayapanenilavanya@gmail'), isNotNull);
    expect(AuthService.validateEmail('first.last@gmail'), isNotNull);
    expect(AuthService.validateEmail('user@domain.c'), isNotNull);

    expect(AuthService.validateEmail('rayapanenilavanya@gmail.com'), isNull);
    expect(AuthService.validateEmail('first.last@domain.co.in'), isNull);
    expect(AuthService.authRedirectUrl, 'vayu://auth-callback');
  });
}
