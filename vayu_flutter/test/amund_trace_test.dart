import 'dart:convert';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vayu_flutter/services/amund_trace_service.dart';
import 'package:vayu_flutter/services/device_action_service.dart';
import 'package:vayu_flutter/services/gemini_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('AmundTraceService exports OTLP JSON with typed attributes and redacts secrets',
      () async {
    http.Request? capturedRequest;
    final mockClient = MockClient((request) async {
      capturedRequest = request;
      return http.Response('{"accepted":1,"rejected":0,"errors":[]}', 200);
    });

    final service = AmundTraceService(
      apiKey: 'mhq_test_secret_123',
      httpClient: mockClient,
    );

    final start = DateTime.utc(2026, 12, 10, 8, 0, 0);
    final end = DateTime.utc(2026, 12, 10, 8, 0, 1);

    final exportedTraceId = await service.recordAssistantTurn(
      prompt: 'Explain OpenTelemetry using key=AIzaSyDummyKey1234567890123456',
      runStart: start,
      runEnd: end,
      success: true,
      outcomeLabel: 'completed',
      threadId: 'session-42',
      profile: 'turbo',
      responseText: 'OTLP traces spans over HTTP.',
      modelName: 'gemini-flash-latest',
      llmStart: start,
      llmEnd: end,
      inputTokens: 12,
      outputTokens: 8,
      totalTokens: 20,
    );

    expect(exportedTraceId, isNotNull);
    expect(exportedTraceId!.length, 32);
    expect(capturedRequest, isNotNull);
    expect(
      capturedRequest!.url.toString(),
      'https://api.amundai.com/api/v1/otlp/v1/traces',
    );
    expect(
      capturedRequest!.headers['Authorization'],
      'Bearer mhq_test_secret_123',
    );
    expect(capturedRequest!.headers['Content-Type'], 'application/json');
    expect(
      capturedRequest!.headers['User-Agent'],
      startsWith('vayu-flutter/'),
    );

    final decoded = jsonDecode(capturedRequest!.body) as Map<String, dynamic>;
    final resourceSpans = decoded['resourceSpans'] as List<dynamic>;
    final scopeSpans =
        (resourceSpans.first as Map<String, dynamic>)['scopeSpans'] as List;
    final spans = (scopeSpans.first as Map<String, dynamic>)['spans'] as List;
    expect(spans.length, 2);

    final root = spans[0] as Map<String, dynamic>;
    final llm = spans[1] as Map<String, dynamic>;

    expect((root['traceId'] as String).length, 32);
    expect((root['spanId'] as String).length, 16);
    expect(llm['traceId'], root['traceId']);
    expect(llm['parentSpanId'], root['spanId']);

    Map<String, dynamic> attrsToMap(List<dynamic> attrs) {
      return {
        for (final item in attrs)
          (item as Map<String, dynamic>)['key'] as String: item['value'],
      };
    }

    final rootAttrs = attrsToMap(root['attributes'] as List<dynamic>);
    expect(rootAttrs['amund.agent'], {'stringValue': 'vayu-assistant'});
    expect(rootAttrs['amund.span_type'], {'stringValue': 'agent'});
    expect(rootAttrs['amund.outcome.success'], {'boolValue': true});
    expect(rootAttrs['amund.outcome.label'], {'stringValue': 'completed'});
    expect(rootAttrs['amund.thread_id'], {'stringValue': 'session-42'});
    expect(
      (rootAttrs['gen_ai.input.messages'] as Map)['stringValue'],
      isNot(contains('AIzaSyDummyKey')),
    );
    expect(
      (rootAttrs['gen_ai.output.messages'] as Map)['stringValue'],
      contains('OTLP traces spans over HTTP.'),
    );

    final llmAttrs = attrsToMap(llm['attributes'] as List<dynamic>);
    expect(llmAttrs['gen_ai.operation.name'], {'stringValue': 'generate_content'});
    expect(llmAttrs['gen_ai.request.model'], {'stringValue': 'gemini-flash-latest'});
    expect(llmAttrs['gen_ai.usage.input_tokens'], {'intValue': '12'});
    expect(llmAttrs['gen_ai.usage.output_tokens'], {'intValue': '8'});

    service.dispose();
  });

  test('AmundTraceService fails silently when disabled or when ingest returns 500',
      () async {
    final disabled = AmundTraceService(apiKey: '');
    expect(disabled.isEnabled, isFalse);
    expect(
      await disabled.recordAssistantTurn(
        prompt: 'hi',
        runStart: DateTime.now(),
        runEnd: DateTime.now(),
        success: true,
        outcomeLabel: 'completed',
      ),
      isNull,
    );
    disabled.dispose();

    final failingClient = MockClient((_) async => http.Response('err', 500));
    final failingService = AmundTraceService(
      apiKey: 'mhq_test_key',
      httpClient: failingClient,
    );
    expect(
      await failingService.recordAssistantTurn(
        prompt: 'hi',
        runStart: DateTime.now(),
        runEnd: DateTime.now(),
        success: false,
        outcomeLabel: 'error',
        errorMessage: 'boom',
      ),
      isNull,
    );
    failingService.dispose();
  });

  test('GeminiService traces fast-path local commands and Gemini tool calls',
      () async {
    dotenv.testLoad(fileInput: 'GEMINI_API_KEY=test-gemini-key\n');
    final exportedBatches = <Map<String, dynamic>>[];

    final amundClient = MockClient((request) async {
      exportedBatches.add(jsonDecode(request.body) as Map<String, dynamic>);
      return http.Response('{"accepted":1,"rejected":0,"errors":[]}', 200);
    });

    final geminiClient = MockClient((request) async {
      return http.Response(
        jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {
                    'functionCall': {
                      'name': 'play_or_search_media',
                      'args': {'app_name': 'YouTube', 'query': 'lo-fi beats'},
                    },
                  },
                ],
              },
            },
          ],
          'usageMetadata': {
            'promptTokenCount': 25,
            'candidatesTokenCount': 14,
            'totalTokenCount': 39,
          },
        }),
        200,
      );
    });

    final amund = AmundTraceService(
      apiKey: 'mhq_test_key',
      httpClient: amundClient,
    );
    final actions = _StubDeviceActionService();
    final gemini = GeminiService(
      deviceActions: actions,
      httpClient: geminiClient,
      amund: amund,
    );

    // 1. Local fast-path command
    final fastReply = await gemini.sendMessage(
      'one minute timer',
      threadId: 'thread-fast',
    );
    expect(fastReply.actionChips, ['Timer 1m']);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(exportedBatches.length, 1);

    // 2. Gemini LLM + function call
    final llmReply = await gemini.sendMessage(
      'Can you play lo-fi beats on YouTube?',
      threadId: 'thread-llm',
    );
    expect(llmReply.actionChips, ['YouTube: lo-fi beats']);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(exportedBatches.length, 2);

    final secondSpans = ((exportedBatches[1]['resourceSpans'] as List).first
            as Map<String, dynamic>)['scopeSpans'] as List;
    final spans = (secondSpans.first as Map<String, dynamic>)['spans'] as List;
    expect(spans.length, 3); // agent root + llm + tool
    expect(llmReply.traceId, isNotNull);

    gemini.dispose();
    amund.dispose();
  });

  test('AmundTraceService.recordUserFeedback sends verified outcome by vayu_turn key',
      () async {
    http.Request? feedbackReq;
    final mockClient = MockClient((request) async {
      feedbackReq = request;
      return http.Response('{"matched":1,"applied":1}', 200);
    });

    final service = AmundTraceService(
      apiKey: 'mhq_test_key',
      httpClient: mockClient,
    );
    final ok = await service.recordUserFeedback(
      traceId: 'abc123trace',
      helpful: true,
    );
    expect(ok, isTrue);
    expect(
      feedbackReq!.url.toString(),
      'https://api.amundai.com/api/v1/outcomes/by-key',
    );
    final body = jsonDecode(feedbackReq!.body) as Map<String, dynamic>;
    expect(body['key_type'], 'vayu_turn');
    expect(body['key_value'], 'abc123trace');
    expect(body['success'], isTrue);
    expect(body['outcome'], 'user_thumbs_up');
    service.dispose();
  });
}

class _StubDeviceActionService extends DeviceActionService {
  _StubDeviceActionService() : super(onStartTimer: (_) {});

  @override
  Future<ActionResult> playOrSearchMedia({
    required String appName,
    required String query,
  }) async {
    return ActionResult(
      success: true,
      summary: 'Playing "$query" on $appName.',
      chipLabel: '$appName: $query',
    );
  }
}
