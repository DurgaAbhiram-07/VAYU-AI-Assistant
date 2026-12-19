import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;

/// Lightweight span representation exported to Amund over OTLP/HTTP JSON.
class AmundSpanRecord {
  final String traceId;
  final String spanId;
  final String? parentSpanId;
  final String name;
  final int kind;
  final DateTime startTime;
  final DateTime endTime;
  final Map<String, Object?> attributes;
  final int statusCode; // 0 = UNSET, 1 = OK, 2 = ERROR
  final String? statusMessage;
  final List<Map<String, dynamic>> events;

  const AmundSpanRecord({
    required this.traceId,
    required this.spanId,
    this.parentSpanId,
    required this.name,
    this.kind = 1,
    required this.startTime,
    required this.endTime,
    this.attributes = const {},
    this.statusCode = 1,
    this.statusMessage,
    this.events = const [],
  });
}

/// Fail-silent OpenTelemetry (OTLP/HTTP JSON) client for Amund (amundai.com).
///
/// Amund does not ship a Dart/Flutter SDK, so V.A.Y.U emits standard
/// OTLP/HTTP JSON traces directly to `https://api.amundai.com/api/v1/otlp/v1/traces`
/// with `gen_ai.*` and `amund.*` semantic attributes.
class AmundTraceService {
  static const String defaultEndpoint =
      'https://api.amundai.com/api/v1/otlp/v1/traces';
  static const String defaultAgentName = 'vayu-assistant';
  static const String defaultAgentVersion = '1.1.0';

  final String _apiKey;
  final Uri _endpoint;
  final String agentName;
  final String agentVersion;
  final http.Client _http;
  final bool _ownsHttpClient;
  final Random _random = Random.secure();

  AmundTraceService({
    String? apiKey,
    String? endpoint,
    this.agentName = defaultAgentName,
    this.agentVersion = defaultAgentVersion,
    http.Client? httpClient,
  })  : _apiKey = _resolveApiKey(apiKey),
        _endpoint = _resolveEndpoint(endpoint),
        _http = httpClient ?? http.Client(),
        _ownsHttpClient = httpClient == null;

  static String _resolveApiKey(String? override) {
    if (override != null) return override.trim();
    final dotenvKey = dotenv.isInitialized
        ? (dotenv.env['AMUND_API_KEY']?.trim() ?? '')
        : '';
    const defineKey = String.fromEnvironment('AMUND_API_KEY');
    final envKey = dotenvKey.isNotEmpty ? dotenvKey : defineKey.trim();
    return envKey == 'YOUR_AMUND_API_KEY_HERE' ? '' : envKey;
  }

  static Uri _resolveEndpoint(String? override) {
    final dotenvEndpoint = dotenv.isInitialized
        ? (dotenv.env['AMUND_ENDPOINT']?.trim() ?? '')
        : '';
    const defineEndpoint = String.fromEnvironment('AMUND_ENDPOINT');
    final raw = override?.trim().isNotEmpty == true
        ? override!.trim()
        : (dotenvEndpoint.isNotEmpty ? dotenvEndpoint : defineEndpoint.trim());
    if (raw.isEmpty) return Uri.parse(defaultEndpoint);
    if (raw.endsWith('/api/v1/otlp/v1/traces')) return Uri.parse(raw);
    if (raw.endsWith('/')) {
      return Uri.parse('${raw}api/v1/otlp/v1/traces');
    }
    return Uri.parse('$raw/api/v1/otlp/v1/traces');
  }

  bool get isEnabled => _apiKey.isNotEmpty;

  String newTraceId() => _randomHex(32);

  String newSpanId() => _randomHex(16);

  String _randomHex(int length) {
    final buffer = StringBuffer();
    for (var i = 0; i < length; i++) {
      buffer.write(_random.nextInt(16).toRadixString(16));
    }
    return buffer.toString();
  }

  static String toUnixNanoString(DateTime dt) =>
      (dt.toUtc().microsecondsSinceEpoch * 1000).toString();

  static List<Map<String, dynamic>> encodeAttributes(
    Map<String, Object?> attrs,
  ) {
    final encoded = <Map<String, dynamic>>[];
    for (final entry in attrs.entries) {
      final value = entry.value;
      if (value == null) continue;
      final Map<String, dynamic> typedValue;
      if (value is bool) {
        typedValue = {'boolValue': value};
      } else if (value is int) {
        typedValue = {'intValue': value.toString()};
      } else if (value is double) {
        typedValue = {'doubleValue': value};
      } else {
        typedValue = {'stringValue': _redactSecrets(value.toString())};
      }
      encoded.add({'key': entry.key, 'value': typedValue});
    }
    return encoded;
  }

  static String _redactSecrets(String input) {
    var text = input.replaceAll(RegExp(r'key=[^&\s]+'), 'key=***');
    text = text.replaceAll(RegExp(r'mhq_[A-Za-z0-9_]+'), 'mhq_***');
    text = text.replaceAll(RegExp(r'AIza[0-9A-Za-z\-_]{20,}'), 'AIza***');
    return text;
  }

  Map<String, dynamic> buildOtlpPayload(List<AmundSpanRecord> spans) {
    return {
      'resourceSpans': [
        {
          'resource': {
            'attributes': encodeAttributes({
              'service.name': agentName,
              'amund.agent_version': agentVersion,
              'telemetry.sdk.name': 'vayu-otlp-dart',
              'telemetry.sdk.language': 'dart',
            }),
          },
          'scopeSpans': [
            {
              'scope': {
                'name': 'vayu.amund.otlp',
                'version': agentVersion,
              },
              'spans': spans.map((s) {
                final spanMap = <String, dynamic>{
                  'traceId': s.traceId,
                  'spanId': s.spanId,
                  'name': s.name,
                  'kind': s.kind,
                  'startTimeUnixNano': toUnixNanoString(s.startTime),
                  'endTimeUnixNano': toUnixNanoString(s.endTime),
                  'attributes': encodeAttributes(s.attributes),
                  'status': {
                    'code': s.statusCode,
                    if (s.statusMessage != null && s.statusMessage!.isNotEmpty)
                      'message': _redactSecrets(s.statusMessage!),
                  },
                };
                if (s.parentSpanId != null && s.parentSpanId!.isNotEmpty) {
                  spanMap['parentSpanId'] = s.parentSpanId;
                }
                if (s.events.isNotEmpty) {
                  spanMap['events'] = s.events;
                }
                return spanMap;
              }).toList(),
            },
          ],
        },
      ],
    };
  }

  /// Sends a finished batch of spans asynchronously and fails silently if offline
  /// or misconfigured so agent execution is never interrupted.
  Future<bool> exportSpans(List<AmundSpanRecord> spans) async {
    if (!isEnabled || spans.isEmpty) return false;
    try {
      final body = jsonEncode(buildOtlpPayload(spans));
      final response = await _http
          .post(
            _endpoint,
            headers: {
              'Authorization': 'Bearer $_apiKey',
              'Content-Type': 'application/json',
              // Explicit non-empty User-Agent prevents Cloudflare 1010 blocks.
              'User-Agent': 'vayu-flutter/$agentVersion',
            },
            body: body,
          )
          .timeout(const Duration(seconds: 8));
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return true;
      }
      debugPrint(
        'Amund OTLP export HTTP ${response.statusCode}: ${response.body}',
      );
      return false;
    } catch (err) {
      debugPrint('Amund OTLP export skipped: $err');
      return false;
    }
  }

  /// Convenience helper to record one V.A.Y.U assistant turn (root agent span,
  /// optional LLM span, and any executed device-action tool spans).
  /// Returns the exported traceId on success, or null when disabled/failed.
  Future<String?> recordAssistantTurn({
    String? traceId,
    required String prompt,
    required DateTime runStart,
    required DateTime runEnd,
    required bool success,
    required String outcomeLabel,
    String? threadId,
    String? userId,
    String? profile,
    String? responseText,
    String? modelName,
    DateTime? llmStart,
    DateTime? llmEnd,
    int? inputTokens,
    int? outputTokens,
    int? totalTokens,
    String? errorMessage,
    List<AmundToolCallTrace> toolCalls = const [],
    bool hadImageAttachment = false,
  }) async {
    if (!isEnabled) return null;

    final resolvedTraceId =
        (traceId != null && traceId.isNotEmpty) ? traceId : newTraceId();
    final rootSpanId = newSpanId();
    final spans = <AmundSpanRecord>[];

    final inputMessagesJson = jsonEncode([
      {'role': 'user', 'content': _redactSecrets(prompt)},
    ]);
    final outputMessagesJson = responseText != null
        ? jsonEncode([
            {'role': 'assistant', 'content': _redactSecrets(responseText)},
          ])
        : null;

    spans.add(
      AmundSpanRecord(
        traceId: resolvedTraceId,
        spanId: rootSpanId,
        name: 'vayu-assistant-turn',
        kind: 1,
        startTime: runStart,
        endTime: runEnd,
        statusCode: success ? 1 : 2,
        statusMessage: success ? null : errorMessage,
        attributes: {
          'amund.agent': agentName,
          'amund.span_type': 'agent',
          'gen_ai.operation.name': 'invoke_agent',
          'amund.outcome.success': success,
          'amund.outcome.label': outcomeLabel,
          'amund.record_key.vayu_turn': resolvedTraceId,
          if (threadId != null && threadId.isNotEmpty) 'amund.thread_id': threadId,
          if (userId != null && userId.isNotEmpty) 'amund.user_id': userId,
          if (profile != null && profile.isNotEmpty) 'vayu.ai_profile': profile,
          'vayu.has_image': hadImageAttachment,
          'gen_ai.input.messages': inputMessagesJson,
          if (outputMessagesJson != null)
            'gen_ai.output.messages': outputMessagesJson,
        },
      ),
    );

    if (modelName != null && llmStart != null && llmEnd != null) {
      final llmSpanId = newSpanId();
      spans.add(
        AmundSpanRecord(
          traceId: resolvedTraceId,
          spanId: llmSpanId,
          parentSpanId: rootSpanId,
          name: 'gemini.generate_content',
          kind: 3, // CLIENT
          startTime: llmStart,
          endTime: llmEnd,
          statusCode: errorMessage == null ? 1 : 2,
          statusMessage: errorMessage,
          attributes: {
            'amund.span_type': 'llm',
            'gen_ai.operation.name': 'generate_content',
            'gen_ai.system': 'google_genai',
            'gen_ai.request.model': modelName,
            'gen_ai.response.model': modelName,
            if (inputTokens != null) 'gen_ai.usage.input_tokens': inputTokens,
            if (outputTokens != null) 'gen_ai.usage.output_tokens': outputTokens,
            if (totalTokens != null) 'gen_ai.usage.total_tokens': totalTokens,
            'gen_ai.input.messages': inputMessagesJson,
            if (outputMessagesJson != null)
              'gen_ai.output.messages': outputMessagesJson,
          },
        ),
      );
    }

    for (final tool in toolCalls) {
      spans.add(
        AmundSpanRecord(
          traceId: resolvedTraceId,
          spanId: newSpanId(),
          parentSpanId: rootSpanId,
          name: tool.name,
          kind: 1,
          startTime: tool.startTime,
          endTime: tool.endTime,
          statusCode: tool.success ? 1 : 2,
          statusMessage: tool.success ? null : tool.outputSummary,
          attributes: {
            'amund.span_type': 'tool',
            'gen_ai.operation.name': 'execute_tool',
            'gen_ai.tool.name': tool.name,
            'tool.input': tool.inputJson,
            'tool.output': tool.outputSummary,
            'vayu.tool_source': tool.source,
          },
        ),
      );
    }

    final ok = await exportSpans(spans);
    return ok ? resolvedTraceId : null;
  }

  /// Sends verified human thumbs-up / thumbs-down feedback to Amund's
  /// Record Outcomes API linked via `vayu_turn` record key.
  Future<bool> recordUserFeedback({
    required String traceId,
    required bool helpful,
  }) async {
    if (!isEnabled || traceId.trim().isEmpty) return false;
    final cleanId = traceId.trim();
    final outcomesUri = Uri.parse(
      _endpoint.toString().replaceFirst(
            '/api/v1/otlp/v1/traces',
            '/api/v1/outcomes/by-key',
          ),
    );
    try {
      final response = await _http
          .post(
            outcomesUri,
            headers: {
              'Authorization': 'Bearer $_apiKey',
              'Content-Type': 'application/json',
              'User-Agent': 'vayu-flutter/$agentVersion',
            },
            body: jsonEncode({
              'key_type': 'vayu_turn',
              'key_value': cleanId,
              'success': helpful,
              'outcome': helpful ? 'user_thumbs_up' : 'user_thumbs_down',
              'event_id': 'vayu-feedback-$cleanId-${helpful ? 'up' : 'down'}',
            }),
          )
          .timeout(const Duration(seconds: 8));
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (err) {
      debugPrint('Amund user feedback skipped: $err');
      return false;
    }
  }

  void dispose() {
    if (_ownsHttpClient) {
      _http.close();
    }
  }
}

class AmundToolCallTrace {
  final String name;
  final String inputJson;
  final String outputSummary;
  final bool success;
  final String source; // 'local_fast_path' or 'gemini_function_call'
  final DateTime startTime;
  final DateTime endTime;

  const AmundToolCallTrace({
    required this.name,
    required this.inputJson,
    required this.outputSummary,
    required this.success,
    required this.source,
    required this.startTime,
    required this.endTime,
  });
}
