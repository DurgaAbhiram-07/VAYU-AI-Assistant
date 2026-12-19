import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/chat_message.dart';
import '../models/chat_session.dart';
import 'auth_service.dart';

class HistoryService {
  static final HistoryService instance = HistoryService();

  static const String _legacyStorageKey = 'vayu_chat_sessions_v1';
  static const int _maxSessions = 30;

  String _keyForUser(String? userKey) {
    final normalized = (userKey ?? 'guest').trim().toLowerCase();
    if (normalized.isEmpty) return '${_legacyStorageKey}_guest';
    final safe = normalized.replaceAll(RegExp(r'[^a-z0-9@._-]'), '_');
    return '${_legacyStorageKey}_$safe';
  }

  List<Map<String, dynamic>> _encodeMessages(List<ChatMessage> messages) {
    return messages.take(60).map((m) {
      return {
        'id': m.id,
        'role': m.role == MessageRole.user ? 'user' : 'assistant',
        'text': m.text,
        'actionChips': m.actionChips,
        if (m.traceId != null) 'traceId': m.traceId,
        if (m.feedback != null) 'feedback': m.feedback,
        'timestamp': m.timestamp.toIso8601String(),
      };
    }).toList();
  }

  List<ChatMessage> _decodeMessages(List<dynamic> msgsRaw) {
    return msgsRaw.map((m) {
      final mm = m as Map<String, dynamic>;
      return ChatMessage(
        id: (mm['id'] ?? '').toString(),
        role: mm['role'] == 'user' ? MessageRole.user : MessageRole.assistant,
        text: (mm['text'] ?? '').toString(),
        actionChips: (mm['actionChips'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList(),
        traceId: mm['traceId']?.toString(),
        feedback: mm['feedback']?.toString(),
        timestamp: DateTime.tryParse((mm['timestamp'] ?? '').toString()) ??
            DateTime.now(),
      );
    }).toList();
  }

  List<ChatSession> _decodeSessions(String raw) {
    final list = jsonDecode(raw) as List<dynamic>;
    return list.map((item) {
      final map = item as Map<String, dynamic>;
      final msgsRaw = (map['messages'] as List<dynamic>? ?? []);
      return ChatSession(
        id: (map['id'] ?? '').toString(),
        title: (map['title'] ?? 'V.A.Y.U Chat').toString(),
        category: (map['category'] ?? 'Assistant').toString(),
        updatedAt: DateTime.tryParse((map['updatedAt'] ?? '').toString()) ??
            DateTime.now(),
        messages: _decodeMessages(msgsRaw),
      );
    }).toList();
  }

  Future<List<ChatSession>> loadSessions({String? userKey}) async {
    final byId = <String, ChatSession>{};
    try {
      final prefs = await SharedPreferences.getInstance();
      final scopedKey = _keyForUser(userKey);
      var raw = prefs.getString(scopedKey);

      if ((raw == null || raw.isEmpty)) {
        final legacyRaw = prefs.getString(_legacyStorageKey);
        if (legacyRaw != null && legacyRaw.isNotEmpty) {
          raw = legacyRaw;
          await prefs.setString(scopedKey, legacyRaw);
          await prefs.remove(_legacyStorageKey);
        }
      }

      if (raw != null && raw.isNotEmpty) {
        for (final s in _decodeSessions(raw)) {
          byId[s.id] = s;
        }
      }
    } catch (_) {}

    if (AuthService.instance.isSignedIn) {
      try {
        final userId = AuthService.instance.currentUser?.id;
        if (userId != null) {
          final rows = await Supabase.instance.client
              .from('chat_sessions')
              .select('id, title, category, messages_json, updated_at')
              .eq('user_id', userId)
              .order('updated_at', ascending: false)
              .limit(_maxSessions);
          for (final row in (rows as List<dynamic>)) {
            final map = row as Map<String, dynamic>;
            final id = (map['id'] ?? '').toString();
            if (id.isEmpty) continue;
            final updatedAt =
                DateTime.tryParse((map['updated_at'] ?? '').toString()) ??
                    DateTime.now();
            final msgsRaw = (map['messages_json'] as List<dynamic>? ?? []);
            final cloudSession = ChatSession(
              id: id,
              title: (map['title'] ?? 'V.A.Y.U Chat').toString(),
              category: (map['category'] ?? 'Assistant').toString(),
              updatedAt: updatedAt,
              messages: _decodeMessages(msgsRaw),
            );
            final existing = byId[id];
            if (existing == null ||
                cloudSession.updatedAt.isAfter(existing.updatedAt)) {
              byId[id] = cloudSession;
            }
          }
        }
      } catch (_) {}
    }

    final merged = byId.values.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return merged.take(_maxSessions).toList();
  }

  Future<void> saveSessions(
    List<ChatSession> sessions, {
    String? userKey,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final trimmed = sessions.take(_maxSessions).map((s) {
        return {
          'id': s.id,
          'title': s.title,
          'category': s.category,
          'updatedAt': s.updatedAt.toIso8601String(),
          'messages': _encodeMessages(s.messages),
        };
      }).toList();
      await prefs.setString(_keyForUser(userKey), jsonEncode(trimmed));
    } catch (_) {}

    if (AuthService.instance.isSignedIn && sessions.isNotEmpty) {
      try {
        final userId = AuthService.instance.currentUser?.id;
        if (userId != null) {
          final rows = sessions.take(_maxSessions).map((s) {
            return {
              'id': s.id,
              'user_id': userId,
              'title': s.title,
              'category': s.category,
              'messages_json': _encodeMessages(s.messages),
              'updated_at': s.updatedAt.toUtc().toIso8601String(),
            };
          }).toList();
          await Supabase.instance.client.from('chat_sessions').upsert(rows);
        }
      } catch (_) {}
    }
  }

  Future<void> clearAll({String? userKey}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyForUser(userKey));
    } catch (_) {}

    if (AuthService.instance.isSignedIn) {
      try {
        final userId = AuthService.instance.currentUser?.id;
        if (userId != null) {
          await Supabase.instance.client
              .from('chat_sessions')
              .delete()
              .eq('user_id', userId);
        }
      } catch (_) {}
    }
  }
}
