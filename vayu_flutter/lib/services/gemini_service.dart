import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/chat_message.dart';
import 'amund_trace_service.dart';
import 'auth_service.dart';
import 'device_action_service.dart';
import 'memory_service.dart';
import 'productivity_service.dart';

enum AiProfile { turbo, smart }

class GeminiReply {
  final String text;
  final List<String> actionChips;
  final String? traceId;

  GeminiReply({
    required this.text,
    this.actionChips = const [],
    this.traceId,
  });
}

class GeminiStreamUpdate {
  final String partialText;
  final GeminiReply? finalReply;

  const GeminiStreamUpdate({
    required this.partialText,
    this.finalReply,
  });
}

class _ModelResponse {
  final String model;
  final Map<String, dynamic> data;

  _ModelResponse({required this.model, required this.data});
}

class _FastCommandMatch {
  final GeminiReply reply;
  final AmundToolCallTrace trace;

  _FastCommandMatch({required this.reply, required this.trace});
}

class GeminiService {
  static const List<String> _turboModels = [
    'gemini-flash-lite-latest',
    'gemini-3.1-flash-lite-preview',
    'gemini-flash-latest',
    'gemini-3-flash-preview',
  ];

  static const List<String> _smartModels = [
    'gemini-flash-latest',
    'gemini-flash-lite-latest',
    'gemini-3-flash-preview',
    'gemini-3.1-flash-lite-preview',
  ];

  final DeviceActionService deviceActions;
  final http.Client _http;
  final bool _ownsHttpClient;
  final AmundTraceService _amund;
  final bool _ownsAmund;
  final List<Map<String, dynamic>> _history = [];

  late final String _apiKey;
  late final String _supabaseUrl;
  late final String _supabaseAnonKey;
  late final bool _preferChatProxy;
  late final bool _preferVercelProxy;
  AiProfile _profile = AiProfile.turbo;
  String? _lastWorkingModel;

  GeminiService({
    required this.deviceActions,
    http.Client? httpClient,
    AmundTraceService? amund,
  })  : _http = httpClient ?? http.Client(),
        _ownsHttpClient = httpClient == null,
        _amund = amund ?? AmundTraceService(),
        _ownsAmund = amund == null {
    final dotenvKey = dotenv.isInitialized
        ? (dotenv.env['GEMINI_API_KEY']?.trim() ?? '')
        : '';
    const defineKey = String.fromEnvironment('GEMINI_API_KEY');
    final envKey = dotenvKey.isNotEmpty ? dotenvKey : defineKey.trim();
    _apiKey = envKey == 'YOUR_GEMINI_API_KEY_HERE' ? '' : envKey;

    final dotenvUrl = dotenv.isInitialized
        ? (dotenv.env['SUPABASE_URL']?.trim() ?? '')
        : '';
    const defineUrl = String.fromEnvironment('SUPABASE_URL');
    _supabaseUrl = dotenvUrl.isNotEmpty ? dotenvUrl : defineUrl.trim();

    final dotenvAnon = dotenv.isInitialized
        ? ((dotenv.env['SUPABASE_PUBLISHABLE_KEY'] ??
                    dotenv.env['SUPABASE_ANON_KEY'] ??
                    '')
                .trim())
        : '';
    const definePubKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
    const defineAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
    _supabaseAnonKey = dotenvAnon.isNotEmpty
        ? dotenvAnon
        : (definePubKey.trim().isNotEmpty
            ? definePubKey.trim()
            : defineAnonKey.trim());

    final dotenvProxy = dotenv.isInitialized
        ? (dotenv.env['USE_CHAT_PROXY']?.trim().toLowerCase() ?? '')
        : '';
    const defineProxy = String.fromEnvironment('USE_CHAT_PROXY');
    _preferChatProxy = (dotenvProxy.isNotEmpty
            ? dotenvProxy
            : defineProxy.trim().toLowerCase()) ==
        'true';

    const defineVercelProxy = String.fromEnvironment('USE_VERCEL_PROXY');
    _preferVercelProxy = defineVercelProxy.trim().toLowerCase() == 'true';
  }

  AiProfile get profile => _profile;

  bool get _canUseChatProxy {
    if (_supabaseUrl.isEmpty || _supabaseAnonKey.isEmpty) return false;
    try {
      return AuthService.instance.isSignedIn &&
          (Supabase.instance.client.auth.currentSession?.accessToken ?? '')
              .isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  bool get _canUseVercelProxy =>
      kIsWeb &&
      (Uri.base.scheme == 'http' || Uri.base.scheme == 'https');

  bool get _shouldUseChatProxy =>
      _canUseChatProxy && (_preferChatProxy || (_apiKey.isEmpty && !_preferVercelProxy));

  bool get _shouldUseVercelProxy =>
      _canUseVercelProxy &&
      (_preferVercelProxy || (_apiKey.isEmpty && !_shouldUseChatProxy));

  bool get isConfigured =>
      _apiKey.isNotEmpty || _canUseChatProxy || _canUseVercelProxy;

  Future<bool> sendUserFeedback({
    required String traceId,
    required bool helpful,
  }) {
    return _amund.recordUserFeedback(traceId: traceId, helpful: helpful);
  }

  void setProfile(AiProfile next) {
    _profile = next;
  }

  void resetChat() {
    _history.clear();
  }

  /// Syncs lightweight conversation turns from persisted UI chat history.
  void restoreHistoryFromMessages(List<ChatMessage> messages) {
    final turns = <Map<String, dynamic>>[];
    for (final m in messages) {
      final cleanText = m.text.trim();
      if (cleanText.isEmpty) continue;
      turns.add({
        'role': m.role == MessageRole.user ? 'user' : 'model',
        'parts': [
          {'text': cleanText}
        ],
      });
    }
    _saveTrimmedHistory(turns);
  }

  /// Regenerates the last assistant reply without duplicating user turns in history.
  Future<GeminiReply> regenerateLastReply(
    String prompt, {
    String? threadId,
  }) async {
    if (_history.isNotEmpty && _history.last['role'] == 'model') {
      _history.removeLast();
    }
    if (_history.isNotEmpty && _history.last['role'] == 'user') {
      _history.removeLast();
    }
    return sendMessage(prompt, threadId: threadId);
  }

  void dispose() {
    if (_ownsHttpClient) _http.close();
    if (_ownsAmund) _amund.dispose();
  }

  static const String _systemPrompt =
      'You are V.A.Y.U (Virtual Assistant for Your Universe), a calm, fast, helpful personal AI assistant. '
      'Match the user language naturally: crisp English, Telugu, Tenglish, or Hindi depending on the user. '
      'When the user asks to open YouTube/Spotify/Maps AND play or search something, call play_or_search_media with app_name and query. '
      'When the user asks to send a WhatsApp or SMS message to a contact, call send_message_to_contact with app_name, contact_name, and message (never invent silent delivery if WhatsApp only pre-fills). '
      'When the user shares a preference or asks you to remember something long-term, call remember_fact. '
      'When the user asks to save a note, task, to-do, or reminder, call add_note_or_reminder (or list_notes to read them). '
      'Report the actual reminder scheduling status from the tool; never promise a phone alert or cloud execution when unavailable. '
      'When the user asks to schedule a calendar event/meeting, call create_calendar_event. '
      'When the user asks to open Wi-Fi, Bluetooth, Display, Sound, Location, or Battery settings, call open_system_setting. '
      'Keep replies direct, honest, and concise.';

  Future<String> _buildEffectiveSystemPrompt() async {
    try {
      final memoryCtx = await MemoryService.instance.buildMemoryContextPrompt();
      if (memoryCtx.isNotEmpty) {
        return '$_systemPrompt\n$memoryCtx';
      }
    } catch (_) {}
    return _systemPrompt;
  }

  static final List<Map<String, dynamic>> _toolsPayload = [
    {
      'functionDeclarations': [
        {
          'name': 'play_or_search_media',
          'description':
              'Play or search a song, video, topic, or location inside YouTube, YouTube Music, Spotify, Google Maps, or Chrome. Use this instead of open_app whenever a query/song/video/place is specified.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'app_name': {
                'type': 'STRING',
                'description': 'Target app: YouTube, YouTube Music, Spotify, Maps, or Chrome',
              },
              'query': {
                'type': 'STRING',
                'description': 'Song title, video name, artist, search phrase, or destination',
              },
            },
            'required': ['app_name', 'query'],
          },
        },
        {
          'name': 'send_message_to_contact',
          'description':
              'Open WhatsApp or SMS pre-filled with a message to a named contact or phone number.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'app_name': {
                'type': 'STRING',
                'description': 'Messaging app: WhatsApp or SMS',
              },
              'contact_name': {
                'type': 'STRING',
                'description': 'Recipient contact name (e.g., Vamsi)',
              },
              'phone_number': {
                'type': 'STRING',
                'description': 'Optional phone number if provided directly by the user',
              },
              'message': {
                'type': 'STRING',
                'description': 'Exact text message to pre-fill',
              },
            },
            'required': ['app_name', 'message'],
          },
        },
        {
          'name': 'call_contact',
          'description': 'Open the phone dialer for a contact name or phone number.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'contact_or_phone': {
                'type': 'STRING',
                'description': 'Contact name or phone number',
              },
            },
            'required': ['contact_or_phone'],
          },
        },
        {
          'name': 'toggle_flashlight',
          'description': 'Turn the device flashlight/torch ON or OFF.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'enable': {
                'type': 'BOOLEAN',
                'description': 'true to turn flashlight ON, false to turn OFF',
              },
            },
            'required': ['enable'],
          },
        },
        {
          'name': 'open_app',
          'description':
              'Open an installed Android application by friendly name when no search query, song, or message recipient is requested.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'app_name': {
                'type': 'STRING',
                'description': 'Friendly name of the app to open',
              },
            },
            'required': ['app_name'],
          },
        },
        {
          'name': 'set_alarm',
          'description': 'Set a native Android alarm at a specific 24-hour time.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'hour': {
                'type': 'INTEGER',
                'description': 'Hour in 24-hour format (0-23)',
              },
              'minute': {
                'type': 'INTEGER',
                'description': 'Minute (0-59)',
              },
              'label': {
                'type': 'STRING',
                'description': 'Optional alarm label',
              },
            },
            'required': ['hour', 'minute'],
          },
        },
        {
          'name': 'start_timer',
          'description':
              'Start the in-app countdown timer for a given number of minutes.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'minutes': {
                'type': 'INTEGER',
                'description': 'Duration in minutes',
              },
            },
            'required': ['minutes'],
          },
        },
        {
          'name': 'remember_fact',
          'description':
              'Save an important user preference, contact detail, or fact into long-term memory.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'fact': {
                'type': 'STRING',
                'description': 'Concise fact to remember about the user',
              },
              'category': {
                'type': 'STRING',
                'description': 'Category such as preference, contact, work, or personal',
              },
            },
            'required': ['fact'],
          },
        },
        {
          'name': 'add_note_or_reminder',
          'description':
              'Save a note, shopping item, to-do task, or reminder for the user.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'title': {
                'type': 'STRING',
                'description': 'Short title of the note or reminder',
              },
              'content': {
                'type': 'STRING',
                'description': 'Optional additional details',
              },
              'remind_minutes_from_now': {
                'type': 'INTEGER',
                'description': 'Optional countdown minutes if user wants a quick timer reminder',
              },
            },
            'required': ['title'],
          },
        },
        {
          'name': 'list_notes',
          'description': 'Read back the user saved notes and to-do items.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {},
          },
        },
        {
          'name': 'create_calendar_event',
          'description': 'Open Android Calendar pre-filled to create an event or meeting.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'title': {
                'type': 'STRING',
                'description': 'Event title',
              },
              'description': {
                'type': 'STRING',
                'description': 'Optional event description',
              },
              'hours_from_now': {
                'type': 'INTEGER',
                'description': 'How many hours from now the event starts (default 1)',
              },
              'duration_minutes': {
                'type': 'INTEGER',
                'description': 'Event duration in minutes (default 60)',
              },
            },
            'required': ['title'],
          },
        },
        {
          'name': 'open_system_setting',
          'description': 'Open a specific Android system settings panel such as wifi, bluetooth, display, sound, location, or battery.',
          'parameters': {
            'type': 'OBJECT',
            'properties': {
              'setting': {
                'type': 'STRING',
                'description': 'Setting panel: wifi, bluetooth, display, sound, location, or battery',
              },
            },
            'required': ['setting'],
          },
        },
      ],
    },
  ];

  static const Map<String, int> _wordNumbers = {
    'one': 1,
    'a': 1,
    'an': 1,
    'two': 2,
    'three': 3,
    'four': 4,
    'five': 5,
    'six': 6,
    'seven': 7,
    'eight': 8,
    'nine': 9,
    'ten': 10,
    'eleven': 11,
    'twelve': 12,
    'fifteen': 15,
    'twenty': 20,
    'twenty five': 25,
    'thirty': 30,
    'forty five': 45,
    'sixty': 60,
  };

  int? _parseNumberToken(String raw) {
    final clean = raw.trim().toLowerCase();
    return int.tryParse(clean) ?? _wordNumbers[clean];
  }

  String _cleanMediaQuery(String raw) {
    var q = raw.trim();
    q = q.replaceAll(
      RegExp(
        r'\s+(?:ani\s+cheyi|cheyi|chey|pettu|please)$',
        caseSensitive: false,
      ),
      '',
    );
    return q.replaceAll(RegExp(r'^["\x27]+|["\x27]+$'), '').trim();
  }

  Future<_FastCommandMatch> _executeFastTool(
    String toolName,
    Map<String, Object?> args,
    FutureOr<ActionResult> Function() action,
  ) async {
    final start = DateTime.now();
    final res = await action();
    final end = DateTime.now();
    return _FastCommandMatch(
      reply: GeminiReply(text: res.summary, actionChips: [res.chipLabel]),
      trace: AmundToolCallTrace(
        name: toolName,
        inputJson: jsonEncode(args),
        outputSummary: res.summary,
        success: res.success,
        source: 'local_fast_path',
        startTime: start,
        endTime: end,
      ),
    );
  }

  /// Instant local fast-path (<5ms) for unambiguous device commands so users
  /// get zero-lag execution without waiting on a network round-trip.
  Future<_FastCommandMatch?> _tryLocalFastCommand(String prompt) async {
    final trimmed = prompt.trim();
    if (trimmed.isEmpty || trimmed.length > 140) return null;
    final lower =
        trimmed.toLowerCase().replaceAll(RegExp(r'[.!,]+$'), '').trim();

    if (lower.contains('?') ||
        RegExp(r'\b(why|how|what|explain|who|when|which|define)\b')
            .hasMatch(lower)) {
      return null;
    }

    // 1. WhatsApp / SMS message patterns (English & Tenglish)
    // e.g. "open whatsapp and send hi to vamsi",
    //      "open whatsapp and message vamsi hi",
    //      "whatsapp open cheyi vamsi ki hi ani pettu",
    //      "send hi to vamsi on whatsapp"
    final waSendToMatch = RegExp(
      r'^(?:(?:open\s+)?whatsapp\s+(?:and\s+)?(?:send|msg|message)\s+(.+?)\s+to\s+([a-z0-9\s.+_-]+)|send\s+(.+?)\s+to\s+([a-z0-9\s.+_-]+)\s+(?:on|in|via)\s+whatsapp)$',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (waSendToMatch != null) {
      final msg = (waSendToMatch.group(1) ?? waSendToMatch.group(3) ?? '')
          .trim()
          .replaceAll(RegExp(r'^["\x27]+|["\x27]+$'), '');
      final contact =
          (waSendToMatch.group(2) ?? waSendToMatch.group(4) ?? '').trim();
      if (msg.isNotEmpty && contact.isNotEmpty) {
        return _executeFastTool(
          'send_message_to_contact',
          {'app_name': 'whatsapp', 'contact_name': contact, 'message': msg},
          () => deviceActions.sendMessageToContact(
            appName: 'whatsapp',
            contactName: contact,
            message: msg,
          ),
        );
      }
    }

    final waTenglishMatch = RegExp(
      r'^.*?whatsapp(?:\s+(?:lo|open|cheyamani|cheyamante|cheyandi|cheppi|cheyi|chesi|chey|and|please|plz))*\s+([a-z][a-z0-9\s]{0,28}?)\s+ki\s+(.+?)\s+(?:ani\s+)?(?:pettu|pampu|send(?:\s+cheyi|\s+chey)?)$',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (waTenglishMatch != null) {
      final contact = (waTenglishMatch.group(1) ?? '').trim();
      final msg = (waTenglishMatch.group(2) ?? '')
          .trim()
          .replaceAll(RegExp(r'^["\x27]+|["\x27]+$'), '');
      if (contact.isNotEmpty && msg.isNotEmpty) {
        return _executeFastTool(
          'send_message_to_contact',
          {'app_name': 'whatsapp', 'contact_name': contact, 'message': msg},
          () => deviceActions.sendMessageToContact(
            appName: 'whatsapp',
            contactName: contact,
            message: msg,
          ),
        );
      }
    }

    // 2. YouTube / Spotify / Maps play & search patterns
    // e.g. "open youtube and play rukmini song", "play rukmini song on youtube"
    final mediaOpenAndPlay = RegExp(
      r'^(?:open|launch)\s+(youtube music|youtube|spotify|google maps|maps)\s+(?:and\s+|to\s+)?(?:play|search(?:\s+for)?|watch|open|navigate(?:\s+to)?|find)\s+(.+)$',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (mediaOpenAndPlay != null) {
      final app = (mediaOpenAndPlay.group(1) ?? 'youtube').trim();
      final query = _cleanMediaQuery(mediaOpenAndPlay.group(2) ?? '');
      if (query.isNotEmpty) {
        return _executeFastTool(
          'play_or_search_media',
          {'app_name': app, 'query': query},
          () => deviceActions.playOrSearchMedia(appName: app, query: query),
        );
      }
    }

    final mediaPlayOnApp = RegExp(
      r'^(?:play|search|watch)\s+(.+?)\s+(?:on|in)\s+(youtube music|youtube|spotify)$',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (mediaPlayOnApp != null) {
      final query = _cleanMediaQuery(mediaPlayOnApp.group(1) ?? '');
      final app = (mediaPlayOnApp.group(2) ?? 'youtube').trim();
      if (query.isNotEmpty) {
        return _executeFastTool(
          'play_or_search_media',
          {'app_name': app, 'query': query},
          () => deviceActions.playOrSearchMedia(appName: app, query: query),
        );
      }
    }

    final mediaTenglish = RegExp(
      r'^(youtube music|youtube|spotify)\s+(?:lo|open\s+cheyi(?:\s+and)?|open\s+chesi)\s+(?:play\s+)?(.+?)(?:\s+play\s+cheyi|\s+pettu)?$',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (mediaTenglish != null) {
      final app = (mediaTenglish.group(1) ?? 'youtube').trim();
      final query = _cleanMediaQuery(mediaTenglish.group(2) ?? '');
      if (query.isNotEmpty &&
          query.toLowerCase() != 'open' &&
          query.toLowerCase() != 'open cheyi') {
        return _executeFastTool(
          'play_or_search_media',
          {'app_name': app, 'query': query},
          () => deviceActions.playOrSearchMedia(appName: app, query: query),
        );
      }
    }

    // 3. Flashlight ON / OFF / Toggle
    if (lower == 'flashlight' ||
        lower == 'torch' ||
        lower == 'toggle flashlight' ||
        lower == 'flashlight toggle') {
      return _executeFastTool(
        'toggle_flashlight',
        {'mode': 'toggle'},
        () => deviceActions.toggleFlashlightAuto(),
      );
    }
    if (RegExp(
          r'^(please\s+)?(turn\s+|switch\s+)?(the\s+)?(flashlight|torch)(\s+light)?\s+(on|off)(\s+cheyi|\s+chey|\s+karo|\s+pettu)?$',
        ).hasMatch(lower) ||
        RegExp(r'^(on|off)\s+(the\s+)?(flashlight|torch)$').hasMatch(lower)) {
      final enable = !RegExp(r'\boff\b').hasMatch(lower);
      return _executeFastTool(
        'toggle_flashlight',
        {'enable': enable},
        () => deviceActions.toggleFlashlight(enable),
      );
    }

    // 4. Countdown Timer ("1 minute timer", "one minute timer", "5 min timer pettu")
    if (lower.contains('timer')) {
      const tokenPattern =
          r'(\d{1,3}|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|fifteen|twenty\s+five|twenty|thirty|forty\s+five|sixty|a|an)';
      final m1 = RegExp(
        '$tokenPattern\\s*(?:min|mins|minute|minutes|m)\\b',
      ).firstMatch(lower);
      final m2 = RegExp(
        'timer(?:\\s+for|\\s+of)?\\s+$tokenPattern\\s*(?:min|mins|minute|minutes|m)\\b',
      ).firstMatch(lower);
      final match = m1 ?? m2;
      if (match != null) {
        final mins = _parseNumberToken(match.group(1) ?? '');
        if (mins != null && mins > 0) {
          return _executeFastTool(
            'start_timer',
            {'minutes': mins},
            () => deviceActions.startTimer(mins),
          );
        }
      }
    }

    // 5. Alarm ("set alarm for 6:30 am", "morning 6:30 alarm pettu", "7 pm alarm")
    if (lower.contains('alarm') || lower.contains('wake me')) {
      final timeMatch = RegExp(
        r'\b(\d{1,2})(?::(\d{2}))?\s*(a\.?m\.?|p\.?m\.?)?\b',
      ).firstMatch(lower);
      if (timeMatch != null) {
        var hour = int.tryParse(timeMatch.group(1)!) ?? 7;
        final minute = int.tryParse(timeMatch.group(2) ?? '0') ?? 0;
        final meridiemRaw = (timeMatch.group(3) ?? '').replaceAll('.', '');
        final hasEveningWord =
            RegExp(r'\b(evening|night|tonight|afternoon)\b').hasMatch(lower);
        final hasMorningWord = RegExp(r'\bmorning\b').hasMatch(lower);

        if (meridiemRaw == 'pm' || (meridiemRaw.isEmpty && hasEveningWord)) {
          if (hour >= 1 && hour < 12) hour += 12;
        } else if (meridiemRaw == 'am' ||
            (meridiemRaw.isEmpty && hasMorningWord)) {
          if (hour == 12) hour = 0;
        }

        if (hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59) {
          return _executeFastTool(
            'set_alarm',
            {'hour': hour, 'minute': minute, 'label': 'V.A.Y.U Alarm'},
            () => deviceActions.setAlarm(
              hour: hour,
              minute: minute,
              label: 'V.A.Y.U Alarm',
            ),
          );
        }
      }
    }

    // 6. Open App ("YouTube open cheyi", "open YouTube", "launch Chrome")
    const knownApps = [
      'youtube music',
      'google maps',
      'play store',
      'youtube',
      'whatsapp',
      'instagram',
      'spotify',
      'chrome',
      'browser',
      'maps',
      'settings',
      'calculator',
      'camera',
      'gmail',
      'clock',
      'calendar',
      'messages',
      'phone',
      'dialer',
    ];
    for (final app in knownApps) {
      if (lower == 'open $app' ||
          lower == 'launch $app' ||
          lower == '$app open' ||
          lower == '$app open cheyi' ||
          lower == '$app open chey' ||
          lower == '$app open karo' ||
          lower == 'open $app app') {
        return _executeFastTool(
          'open_app',
          {'app_name': app},
          () => deviceActions.openApp(app),
        );
      }
    }

    return null;
  }

  bool _needsDeviceTools(
    String prompt,
    Uint8List? imageBytes, [
    Uint8List? fileBytes,
  ]) {
    if (imageBytes != null || fileBytes != null) return false;
    final lower = prompt.toLowerCase();
    return RegExp(
      r'\b(flashlight|torch|alarm|timer|open|launch|start|wake|play|song|video|music|watch|search|find|navigate|directions|send|message|msg|text|call|dial|remember|note|notes|todo|to-do|remind|reminder|calendar|schedule|meeting|event|wifi|wi-fi|bluetooth|brightness|display|volume|sound|battery|location|pettu|pampu|cheyi|chey|youtube|whatsapp|instagram|spotify|chrome|browser|maps|settings|calculator|camera|gmail|clock|messages|phone|dialer|play store)\b',
    ).hasMatch(lower);
  }

  bool _needsWebSearch(
    String prompt,
    Uint8List? imageBytes,
    Uint8List? fileBytes,
  ) {
    if (imageBytes != null || fileBytes != null) return false;
    if (_needsDeviceTools(prompt, imageBytes, fileBytes)) return false;
    final lower = prompt.toLowerCase();
    return RegExp(
      r'\b(latest|news|weather|today|yesterday|current|currently|live|score|price|stock|exchange rate|who won|breaking|2026|search web)\b',
    ).hasMatch(lower);
  }

  Map<String, dynamic> _buildGenerationConfig(String model) {
    return <String, dynamic>{
      'maxOutputTokens': 420,
      'temperature': 0.65,
    };
  }

  String _sanitizeError(Object err) {
    var msg = err.toString().replaceFirst('Exception: ', '');
    msg = msg.replaceAll(RegExp(r'key=[^&\s]+'), 'key=***');
    msg = msg.replaceAll(RegExp(r'https?://[^\s]+'), 'AI service');
    if (msg.contains('TimeoutException')) {
      return 'AI server took too long to respond. Please try once more.';
    }
    return msg;
  }

  Future<_ModelResponse> _postToModel(
    String model,
    List<Map<String, dynamic>> contents, {
    required bool includeTools,
    bool useWebSearch = false,
    String? systemPromptOverride,
    Duration timeout = const Duration(seconds: 12),
    String? threadId,
  }) async {
    final activeSystemPrompt = systemPromptOverride ?? _systemPrompt;
    final payload = <String, dynamic>{
      'systemInstruction': {
        'parts': [
          {'text': activeSystemPrompt},
        ],
      },
      'contents': contents,
      if (includeTools)
        'tools': _toolsPayload
      else if (useWebSearch)
        'tools': const [
          {'googleSearch': <String, dynamic>{}},
        ],
      'generationConfig': _buildGenerationConfig(model),
    };

    if (_shouldUseChatProxy) {
      final token =
          Supabase.instance.client.auth.currentSession?.accessToken ?? '';
      final proxyUri = Uri.parse('$_supabaseUrl/functions/v1/chat-proxy');
      final response = await _http
          .post(
            proxyUri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
              'apikey': _supabaseAnonKey,
            },
            body: jsonEncode({
              'model': model,
              'stream': false,
              if (threadId != null) 'thread_id': threadId,
              ...payload,
            }),
          )
          .timeout(timeout);
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = decoded['data'] as Map<String, dynamic>? ?? decoded;
        return _ModelResponse(model: model, data: data);
      }
      final msg = decoded['message']?.toString() ?? 'HTTP ${response.statusCode}';
      throw _ApiHttpException(response.statusCode, msg);
    }

    if (_shouldUseVercelProxy) {
      final vercelUri = Uri.base.resolve('/api/chat');
      final response = await _http
          .post(
            vercelUri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'model': model,
              'stream': false,
              if (threadId != null) 'thread_id': threadId,
              ...payload,
            }),
          )
          .timeout(timeout);
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = decoded['data'] as Map<String, dynamic>? ?? decoded;
        return _ModelResponse(model: model, data: data);
      }
      final errObj = decoded['error'] as Map<String, dynamic>?;
      final msg = errObj?['message']?.toString() ??
          decoded['message']?.toString() ??
          'HTTP ${response.statusCode}';
      throw _ApiHttpException(response.statusCode, msg);
    }

    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/${Uri.encodeComponent(model)}:generateContent?key=${Uri.encodeComponent(_apiKey)}',
    );

    final response = await _http
        .post(
          uri,
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode(payload),
        )
        .timeout(timeout);

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return _ModelResponse(model: model, data: decoded);
    }

    final errObj = decoded['error'] as Map<String, dynamic>?;
    final msg = errObj?['message']?.toString() ?? 'HTTP ${response.statusCode}';
    throw _ApiHttpException(response.statusCode, msg);
  }

  /// Launches primary model immediately and hedges backup models after a short
  /// stagger so slow/503 preview endpoints never stall the response.
  Future<_ModelResponse> _postWithHedgedRace(
    List<Map<String, dynamic>> contents, {
    required bool includeTools,
    bool useWebSearch = false,
    String? systemPromptOverride,
  }) async {
    final baseList =
        _profile == AiProfile.turbo ? _turboModels : _smartModels;
    final candidates = <String>[
      if (_lastWorkingModel != null && baseList.contains(_lastWorkingModel))
        _lastWorkingModel!,
      ...baseList.where((m) => m != _lastWorkingModel),
    ];

    final completer = Completer<_ModelResponse>();
    final timers = <Timer>[];
    var launched = 0;
    var finished = 0;
    Object? lastError;

    void cancelTimers() {
      for (final t in timers) {
        t.cancel();
      }
      timers.clear();
    }

    void launchIndex(int index) {
      if (completer.isCompleted || index >= candidates.length) return;
      launched++;
      final model = candidates[index];

      _postToModel(
        model,
        contents,
        includeTools: includeTools,
        useWebSearch: useWebSearch,
        systemPromptOverride: systemPromptOverride,
        timeout: const Duration(seconds: 12),
      ).then((res) {
        if (!completer.isCompleted) {
          _lastWorkingModel = model;
          cancelTimers();
          completer.complete(res);
        }
      }).catchError((Object err) {
        finished++;
        lastError = err;

        if (!completer.isCompleted && launched < candidates.length) {
          launchIndex(launched);
        }

        if (!completer.isCompleted && finished >= candidates.length) {
          cancelTimers();
          completer.completeError(
            Exception(_sanitizeError(lastError ?? 'AI service unavailable.')),
          );
        }
      });
    }

    launchIndex(0);

    for (var i = 1; i < candidates.length; i++) {
      final delayMs = i * 1800;
      timers.add(Timer(Duration(milliseconds: delayMs), () {
        if (!completer.isCompleted && launched <= i) {
          launchIndex(i);
        }
      }));
    }

    return completer.future;
  }

  void _saveTrimmedHistory(List<Map<String, dynamic>> turns) {
    final sanitized = turns.map((turn) {
      if (turn['role'] == 'user' && turn['parts'] is List) {
        final parts = (turn['parts'] as List).cast<Map<String, dynamic>>();
        final filtered =
            parts.where((p) => !p.containsKey('inlineData')).toList();
        return {
          'role': 'user',
          'parts': filtered.isEmpty
              ? [
                  {'text': '[Image analyzed]'}
                ]
              : filtered,
        };
      }
      return turn;
    }).toList();

    var startIdx = sanitized.length > 10 ? sanitized.length - 10 : 0;
    while (startIdx < sanitized.length && sanitized[startIdx]['role'] != 'user') {
      startIdx++;
    }
    _history
      ..clear()
      ..addAll(sanitized.sublist(startIdx));
  }

  Future<GeminiReply> sendMessage(
    String prompt, {
    Uint8List? imageBytes,
    Uint8List? fileBytes,
    String? fileMimeType,
    String? threadId,
  }) async {
    final runStart = DateTime.now();
    final turnTraceId = _amund.isEnabled ? _amund.newTraceId() : null;

    // 1. Sub-5ms local execution for clear device commands
    if (imageBytes == null && fileBytes == null) {
      final fastMatch = await _tryLocalFastCommand(prompt);
      if (fastMatch != null) {
        _saveTrimmedHistory([
          ..._history,
          {
            'role': 'user',
            'parts': [
              {'text': prompt}
            ],
          },
          {
            'role': 'model',
            'parts': [
              {'text': fastMatch.reply.text}
            ],
          },
        ]);
        unawaited(
          _amund.recordAssistantTurn(
            traceId: turnTraceId,
            prompt: prompt,
            runStart: runStart,
            runEnd: DateTime.now(),
            success: fastMatch.trace.success,
            outcomeLabel:
                fastMatch.trace.success ? 'fast_command' : 'fast_command_failed',
            threadId: threadId,
            profile: _profile.name,
            responseText: fastMatch.reply.text,
            toolCalls: [fastMatch.trace],
          ),
        );
        return GeminiReply(
          text: fastMatch.reply.text,
          actionChips: fastMatch.reply.actionChips,
          traceId: turnTraceId,
        );
      }
    }

    if (!isConfigured) {
      return GeminiReply(
        text: 'Assistant service is currently offline. Please try again shortly.',
      );
    }

    final effectivePrompt = prompt.isEmpty
        ? (fileBytes != null
            ? 'Summarize and analyze this attached document clearly.'
            : 'Analyze this image clearly and concisely.')
        : prompt;

    final userParts = <Map<String, dynamic>>[
      {'text': effectivePrompt},
      if (imageBytes != null)
        {
          'inlineData': {
            'mimeType': 'image/jpeg',
            'data': base64Encode(imageBytes),
          },
        },
      if (fileBytes != null &&
          fileMimeType != null &&
          fileMimeType.isNotEmpty)
        {
          'inlineData': {
            'mimeType': fileMimeType,
            'data': base64Encode(fileBytes),
          },
        },
    ];

    final workingContents = <Map<String, dynamic>>[
      ..._history,
      {'role': 'user', 'parts': userParts},
    ];

    final llmStart = DateTime.now();
    try {
      final effectiveSystemPrompt = await _buildEffectiveSystemPrompt();
      final includeDeviceTools =
          _needsDeviceTools(prompt, imageBytes, fileBytes);
      final useWebSearch =
          _needsWebSearch(prompt, imageBytes, fileBytes);
      final res = await _postWithHedgedRace(
        workingContents,
        includeTools: includeDeviceTools,
        useWebSearch: useWebSearch,
        systemPromptOverride: effectiveSystemPrompt,
      );
      final llmEnd = DateTime.now();

      final usage = res.data['usageMetadata'] as Map<String, dynamic>?;
      final inputTokens = (usage?['promptTokenCount'] as num?)?.toInt();
      final outputTokens = (usage?['candidatesTokenCount'] as num?)?.toInt();
      final totalTokens = (usage?['totalTokenCount'] as num?)?.toInt();

      final candidates = res.data['candidates'] as List<dynamic>?;
      if (candidates == null || candidates.isEmpty) {
        throw Exception('No response returned. Please try again.');
      }

      final firstCandidate = candidates.first as Map<String, dynamic>;
      final content = firstCandidate['content'] as Map<String, dynamic>?;
      final rawParts = (content?['parts'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();

      final fnCalls =
          rawParts.where((p) => p.containsKey('functionCall')).toList();
      if (fnCalls.isNotEmpty) {
        final List<String> chips = [];
        final List<String> summaries = [];
        final List<AmundToolCallTrace> toolTraces = [];

        for (final part in fnCalls) {
          final call = part['functionCall'] as Map<String, dynamic>;
          final rawName = (call['name'] ?? '').toString();
          final cleanName =
              rawName.contains(':') ? rawName.split(':').last : rawName;
          final args = (call['args'] as Map<String, dynamic>?) ?? const {};

          final toolStart = DateTime.now();
          ActionResult result;
          switch (cleanName) {
            case 'play_or_search_media':
              result = await deviceActions.playOrSearchMedia(
                appName: (args['app_name'] ?? 'YouTube').toString(),
                query: (args['query'] ?? '').toString(),
              );
              break;
            case 'send_message_to_contact':
              result = await deviceActions.sendMessageToContact(
                appName: (args['app_name'] ?? 'WhatsApp').toString(),
                contactName: args['contact_name']?.toString(),
                phoneNumber: args['phone_number']?.toString(),
                message: (args['message'] ?? '').toString(),
              );
              break;
            case 'call_contact':
              result = await deviceActions.callContact(
                (args['contact_or_phone'] ?? '').toString(),
              );
              break;
            case 'toggle_flashlight':
              result =
                  await deviceActions.toggleFlashlight(args['enable'] == true);
              break;
            case 'open_app':
              result = await deviceActions
                  .openApp((args['app_name'] ?? '').toString());
              break;
            case 'set_alarm':
              final hour = (args['hour'] as num?)?.toInt() ?? 7;
              final minute = (args['minute'] as num?)?.toInt() ?? 0;
              final label = (args['label'] ?? 'V.A.Y.U Alarm').toString();
              result = await deviceActions.setAlarm(
                hour: hour,
                minute: minute,
                label: label,
              );
              break;
            case 'start_timer':
              final mins = (args['minutes'] as num?)?.toInt() ?? 5;
              result = deviceActions.startTimer(mins);
              break;
            case 'remember_fact':
              final fact = (args['fact'] ?? '').toString().trim();
              final cat = (args['category'] ?? 'general').toString().trim();
              if (fact.isEmpty) {
                result = ActionResult(
                  success: false,
                  summary: 'Nothing provided to remember.',
                  chipLabel: 'Memory skipped',
                );
              } else {
                await MemoryService.instance.addMemory(fact, category: cat);
                result = ActionResult(
                  success: true,
                  summary: 'Got it — I will remember: "$fact".',
                  chipLabel: 'Remembered',
                );
              }
              break;
            case 'add_note_or_reminder':
              final title = (args['title'] ?? '').toString().trim();
              final noteBody = (args['content'] ?? '').toString().trim();
              final remindMins =
                  (args['remind_minutes_from_now'] as num?)?.toInt();
              if (title.isEmpty) {
                result = ActionResult(
                  success: false,
                  summary: 'Note title was empty.',
                  chipLabel: 'Note error',
                );
              } else {
                final remindAt = remindMins != null && remindMins > 0
                    ? DateTime.now().add(Duration(minutes: remindMins))
                    : null;
                final note = await ProductivityService.instance.addNote(
                  title: title,
                  content: noteBody,
                  remindAt: remindAt,
                );
                result = ActionResult(
                  success: true,
                  summary: remindMins != null && remindMins > 0
                      ? 'Saved reminder "$title" (${remindMins}m). ${note.scheduleResult.summary}'
                      : 'Saved note "$title".',
                  chipLabel: 'Note: $title',
                );
              }
              break;
            case 'list_notes':
              final notes = await ProductivityService.instance.loadNotes();
              final active = notes.where((n) => !n.isCompleted).toList();
              if (active.isEmpty) {
                result = ActionResult(
                  success: true,
                  summary: 'You have no pending notes or reminders.',
                  chipLabel: 'Notes (0)',
                );
              } else {
                final preview =
                    active.take(6).map((n) => '• ${n.title}').join('\n');
                result = ActionResult(
                  success: true,
                  summary: 'Your saved notes:\n$preview',
                  chipLabel: 'Notes (${active.length})',
                );
              }
              break;
            case 'create_calendar_event':
              result = await deviceActions.createCalendarEvent(
                title: (args['title'] ?? 'V.A.Y.U Event').toString(),
                description: (args['description'] ?? '').toString(),
                hoursFromNow: (args['hours_from_now'] as num?)?.toInt() ?? 1,
                durationMinutes:
                    (args['duration_minutes'] as num?)?.toInt() ?? 60,
              );
              break;
            case 'open_system_setting':
              result = await deviceActions.openSystemSetting(
                (args['setting'] ?? 'settings').toString(),
              );
              break;
            default:
              result = ActionResult(
                success: false,
                summary: 'Action not supported.',
                chipLabel: 'Unsupported',
              );
          }
          final toolEnd = DateTime.now();

          toolTraces.add(
            AmundToolCallTrace(
              name: cleanName,
              inputJson: jsonEncode(args),
              outputSummary: result.summary,
              success: result.success,
              source: 'gemini_function_call',
              startTime: toolStart,
              endTime: toolEnd,
            ),
          );
          chips.add(result.chipLabel);
          summaries.add(result.summary);
        }

        final inlineText = rawParts
            .map((p) => p['text']?.toString() ?? '')
            .join()
            .trim();
        final replyText =
            inlineText.isNotEmpty ? inlineText : summaries.join(' ');
        final allToolsOk = toolTraces.every((t) => t.success);

        _saveTrimmedHistory([
          ...workingContents,
          {
            'role': 'model',
            'parts': [
              {'text': replyText}
            ],
          },
        ]);

        unawaited(
          _amund.recordAssistantTurn(
            traceId: turnTraceId,
            prompt: effectivePrompt,
            runStart: runStart,
            runEnd: DateTime.now(),
            success: allToolsOk,
            outcomeLabel: allToolsOk ? 'tool_executed' : 'tool_partial_failure',
            threadId: threadId,
            profile: _profile.name,
            responseText: replyText,
            modelName: res.model,
            llmStart: llmStart,
            llmEnd: llmEnd,
            inputTokens: inputTokens,
            outputTokens: outputTokens,
            totalTokens: totalTokens,
            toolCalls: toolTraces,
            hadImageAttachment: imageBytes != null,
          ),
        );

        return GeminiReply(
          text: replyText,
          actionChips: chips,
          traceId: turnTraceId,
        );
      }

      final text = rawParts
          .map((p) => p['text']?.toString() ?? '')
          .join()
          .trim();

      final grounding =
          firstCandidate['groundingMetadata'] as Map<String, dynamic>?;
      final chunks = (grounding?['groundingChunks'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();
      final sources = <String>[];
      for (final c in chunks) {
        final web = c['web'] as Map<String, dynamic>?;
        final title = web?['title']?.toString().trim() ?? '';
        final uri = web?['uri']?.toString().trim() ?? '';
        if (title.isNotEmpty && uri.isNotEmpty && sources.length < 3) {
          sources.add('• [$title]($uri)');
        }
      }

      _saveTrimmedHistory([
        ...workingContents,
        {'role': 'model', 'parts': rawParts},
      ]);

      final combinedText = sources.isNotEmpty && text.isNotEmpty
          ? '$text\n\nSources:\n${sources.join('\n')}'
          : text;
      final replyText = combinedText.isNotEmpty ? combinedText : 'Done.';
      unawaited(
        _amund.recordAssistantTurn(
          traceId: turnTraceId,
          prompt: effectivePrompt,
          runStart: runStart,
          runEnd: DateTime.now(),
          success: text.isNotEmpty,
          outcomeLabel: text.isNotEmpty ? 'completed' : 'empty_response',
          threadId: threadId,
          profile: _profile.name,
          responseText: replyText,
          modelName: res.model,
          llmStart: llmStart,
          llmEnd: llmEnd,
          inputTokens: inputTokens,
          outputTokens: outputTokens,
          totalTokens: totalTokens,
          hadImageAttachment: imageBytes != null,
        ),
      );

      return GeminiReply(text: replyText, traceId: turnTraceId);
    } catch (err) {
      unawaited(
        _amund.recordAssistantTurn(
          traceId: turnTraceId,
          prompt: effectivePrompt,
          runStart: runStart,
          runEnd: DateTime.now(),
          success: false,
          outcomeLabel: 'error',
          threadId: threadId,
          profile: _profile.name,
          modelName: _lastWorkingModel,
          llmStart: llmStart,
          llmEnd: DateTime.now(),
          errorMessage: _sanitizeError(err),
          hadImageAttachment: imageBytes != null,
        ),
      );
      rethrow;
    }
  }

  /// Streams incremental text tokens over SSE when possible, falling back cleanly
  /// to hedged `sendMessage` for local fast-path commands, function calls, or mocks.
  Stream<GeminiStreamUpdate> sendMessageStream(
    String prompt, {
    Uint8List? imageBytes,
    Uint8List? fileBytes,
    String? fileMimeType,
    String? threadId,
  }) async* {
    final needsTools = _needsDeviceTools(prompt, imageBytes, fileBytes);
    final needsSearch = _needsWebSearch(prompt, imageBytes, fileBytes);
    final canAttemptSse = isConfigured &&
        !needsTools &&
        !needsSearch &&
        _ownsHttpClient &&
        !_shouldUseChatProxy &&
        _apiKey.isNotEmpty;

    if (canAttemptSse) {
      final runStart = DateTime.now();
      final turnTraceId = _amund.isEnabled ? _amund.newTraceId() : null;
      final effectivePrompt = prompt.isEmpty
          ? (fileBytes != null
              ? 'Summarize and analyze this attached document clearly.'
              : 'Analyze this image clearly and concisely.')
          : prompt;
      final userParts = <Map<String, dynamic>>[
        {'text': effectivePrompt},
        if (imageBytes != null)
          {
            'inlineData': {
              'mimeType': 'image/jpeg',
              'data': base64Encode(imageBytes),
            },
          },
        if (fileBytes != null &&
            fileMimeType != null &&
            fileMimeType.isNotEmpty)
          {
            'inlineData': {
              'mimeType': fileMimeType,
              'data': base64Encode(fileBytes),
            },
          },
      ];
      final workingContents = <Map<String, dynamic>>[
        ..._history,
        {'role': 'user', 'parts': userParts},
      ];

      final baseList =
          _profile == AiProfile.turbo ? _turboModels : _smartModels;
      final model =
          (_lastWorkingModel != null && baseList.contains(_lastWorkingModel))
              ? _lastWorkingModel!
              : baseList.first;
      final llmStart = DateTime.now();

      final effectiveSystemPrompt = await _buildEffectiveSystemPrompt();
      try {
        final uri = Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/${Uri.encodeComponent(model)}:streamGenerateContent?alt=sse&key=${Uri.encodeComponent(_apiKey)}',
        );
        final request = http.Request('POST', uri)
          ..headers['Content-Type'] = 'application/json'
          ..body = jsonEncode({
            'systemInstruction': {
              'parts': [
                {'text': effectiveSystemPrompt},
              ],
            },
            'contents': workingContents,
            'generationConfig': _buildGenerationConfig(model),
          });

        final streamed =
            await _http.send(request).timeout(const Duration(seconds: 12));
        if (streamed.statusCode >= 200 && streamed.statusCode < 300) {
          final buffer = StringBuffer();
          int? inputTokens;
          int? outputTokens;
          int? totalTokens;

          await for (final line in streamed.stream
              .transform(utf8.decoder)
              .transform(const LineSplitter())) {
            if (!line.startsWith('data:')) continue;
            final jsonPart = line.substring(5).trim();
            if (jsonPart.isEmpty || jsonPart == '[DONE]') continue;
            final chunk = jsonDecode(jsonPart) as Map<String, dynamic>;
            final usage = chunk['usageMetadata'] as Map<String, dynamic>?;
            if (usage != null) {
              inputTokens =
                  (usage['promptTokenCount'] as num?)?.toInt() ?? inputTokens;
              outputTokens = (usage['candidatesTokenCount'] as num?)?.toInt() ??
                  outputTokens;
              totalTokens =
                  (usage['totalTokenCount'] as num?)?.toInt() ?? totalTokens;
            }
            final candidates = chunk['candidates'] as List<dynamic>?;
            if (candidates == null || candidates.isEmpty) continue;
            final content = (candidates.first as Map<String, dynamic>)['content']
                as Map<String, dynamic>?;
            final parts = (content?['parts'] as List<dynamic>? ?? [])
                .cast<Map<String, dynamic>>();
            for (final p in parts) {
              final piece = p['text']?.toString() ?? '';
              if (piece.isNotEmpty) {
                buffer.write(piece);
                yield GeminiStreamUpdate(partialText: buffer.toString());
              }
            }
          }

          final finalText = buffer.toString().trim();
          if (finalText.isNotEmpty) {
            _lastWorkingModel = model;
            _saveTrimmedHistory([
              ...workingContents,
              {
                'role': 'model',
                'parts': [
                  {'text': finalText},
                ],
              },
            ]);
            unawaited(
              _amund.recordAssistantTurn(
                traceId: turnTraceId,
                prompt: effectivePrompt,
                runStart: runStart,
                runEnd: DateTime.now(),
                success: true,
                outcomeLabel: 'completed_stream',
                threadId: threadId,
                profile: _profile.name,
                responseText: finalText,
                modelName: model,
                llmStart: llmStart,
                llmEnd: DateTime.now(),
                inputTokens: inputTokens,
                outputTokens: outputTokens,
                totalTokens: totalTokens,
                hadImageAttachment: imageBytes != null,
              ),
            );
            yield GeminiStreamUpdate(
              partialText: finalText,
              finalReply: GeminiReply(text: finalText, traceId: turnTraceId),
            );
            return;
          }
        }
      } catch (_) {
        // Fall back seamlessly to hedged non-streaming race below.
      }
    }

    final reply = await sendMessage(
      prompt,
      imageBytes: imageBytes,
      fileBytes: fileBytes,
      fileMimeType: fileMimeType,
      threadId: threadId,
    );
    yield GeminiStreamUpdate(partialText: reply.text, finalReply: reply);
  }
}

class _ApiHttpException implements Exception {
  final int statusCode;
  final String message;

  _ApiHttpException(this.statusCode, this.message);

  @override
  String toString() => message;
}
