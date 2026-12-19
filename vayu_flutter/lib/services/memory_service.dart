import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth_service.dart';

class UserMemoryItem {
  final String id;
  final String fact;
  final String category;
  final DateTime createdAt;

  const UserMemoryItem({
    required this.id,
    required this.fact,
    this.category = 'general',
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'fact': fact,
        'category': category,
        'createdAt': createdAt.toIso8601String(),
      };

  factory UserMemoryItem.fromJson(Map<String, dynamic> map) {
    return UserMemoryItem(
      id: (map['id'] ?? '').toString(),
      fact: (map['fact'] ?? '').toString(),
      category: (map['category'] ?? 'general').toString(),
      createdAt: DateTime.tryParse(
            (map['createdAt'] ?? map['created_at'] ?? '').toString(),
          ) ??
          DateTime.now(),
    );
  }
}

/// Manages persistent long-term user facts locally and syncs to Supabase
/// `user_memories` when authenticated.
class MemoryService {
  MemoryService._();
  static final MemoryService instance = MemoryService._();

  static const String _storagePrefix = 'vayu_user_memories_v1';
  static const int _maxMemories = 40;

  String _keyForUser(String? userKey) {
    final normalized = (userKey ?? 'guest').trim().toLowerCase();
    final safe = (normalized.isEmpty ? 'guest' : normalized)
        .replaceAll(RegExp(r'[^a-z0-9@._-]'), '_');
    return '${_storagePrefix}_$safe';
  }

  Future<List<UserMemoryItem>> loadMemories({String? userKey}) async {
    final effectiveKey = userKey ?? AuthService.instance.storageUserKey;
    final itemsById = <String, UserMemoryItem>{};

    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_keyForUser(effectiveKey));
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List<dynamic>;
        for (final entry in decoded) {
          final item = UserMemoryItem.fromJson(entry as Map<String, dynamic>);
          if (item.id.isNotEmpty && item.fact.trim().isNotEmpty) {
            itemsById[item.id] = item;
          }
        }
      }
    } catch (_) {}

    if (AuthService.instance.isSignedIn) {
      try {
        final userId = AuthService.instance.currentUser?.id;
        if (userId != null) {
          final rows = await Supabase.instance.client
              .from('user_memories')
              .select('id, fact, category, created_at')
              .eq('user_id', userId)
              .order('created_at', ascending: false)
              .limit(_maxMemories);
          for (final row in (rows as List<dynamic>)) {
            final item = UserMemoryItem.fromJson(row as Map<String, dynamic>);
            if (item.id.isNotEmpty && item.fact.trim().isNotEmpty) {
              itemsById[item.id] = item;
            }
          }
          await _saveLocal(effectiveKey, itemsById.values.toList());
        }
      } catch (_) {}
    }

    final list = itemsById.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list.take(_maxMemories).toList();
  }

  Future<void> _saveLocal(String userKey, List<UserMemoryItem> items) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _keyForUser(userKey),
        jsonEncode(items.take(_maxMemories).map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<UserMemoryItem> addMemory(
    String fact, {
    String category = 'general',
    String? userKey,
  }) async {
    final cleanFact = fact.trim();
    final effectiveKey = userKey ?? AuthService.instance.storageUserKey;
    final existing = await loadMemories(userKey: effectiveKey);

    final duplicate = existing.where(
      (m) => m.fact.toLowerCase() == cleanFact.toLowerCase(),
    );
    if (duplicate.isNotEmpty) return duplicate.first;

    final item = UserMemoryItem(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      fact: cleanFact,
      category: category.trim().isEmpty ? 'general' : category.trim(),
      createdAt: DateTime.now(),
    );

    final updated = [item, ...existing].take(_maxMemories).toList();
    await _saveLocal(effectiveKey, updated);

    if (AuthService.instance.isSignedIn) {
      try {
        final userId = AuthService.instance.currentUser?.id;
        if (userId != null) {
          await Supabase.instance.client.from('user_memories').upsert({
            'id': item.id,
            'user_id': userId,
            'fact': item.fact,
            'category': item.category,
            'created_at': item.createdAt.toUtc().toIso8601String(),
          });
        }
      } catch (_) {}
    }

    return item;
  }

  Future<void> removeMemory(String id, {String? userKey}) async {
    final effectiveKey = userKey ?? AuthService.instance.storageUserKey;
    final existing = await loadMemories(userKey: effectiveKey);
    final updated = existing.where((m) => m.id != id).toList();
    await _saveLocal(effectiveKey, updated);

    if (AuthService.instance.isSignedIn) {
      try {
        final userId = AuthService.instance.currentUser?.id;
        if (userId != null) {
          await Supabase.instance.client
              .from('user_memories')
              .delete()
              .eq('user_id', userId)
              .eq('id', id);
        }
      } catch (_) {}
    }
  }

  Future<String> buildMemoryContextPrompt({String? userKey}) async {
    final items = await loadMemories(userKey: userKey);
    if (items.isEmpty) return '';
    final lines = items.take(15).map((m) => '- ${m.fact}').join('\n');
    return '\nUser long-term preferences & remembered facts:\n$lines';
  }
}
