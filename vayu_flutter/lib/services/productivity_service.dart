import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_service.dart';
import 'reminder_automation_service.dart';

class NoteItem {
  final String id;
  final String title;
  final String content;
  final bool isCompleted;
  final DateTime? remindAt;
  final DateTime createdAt;
  final ReminderScheduleResult scheduleResult;

  const NoteItem({
    required this.id,
    required this.title,
    this.content = '',
    this.isCompleted = false,
    this.remindAt,
    required this.createdAt,
    this.scheduleResult = const ReminderScheduleResult(),
  });

  NoteItem copyWith({
    bool? isCompleted,
    ReminderScheduleResult? scheduleResult,
  }) => NoteItem(
    id: id,
    title: title,
    content: content,
    isCompleted: isCompleted ?? this.isCompleted,
    remindAt: remindAt,
    createdAt: createdAt,
    scheduleResult: scheduleResult ?? this.scheduleResult,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'content': content,
    'isCompleted': isCompleted,
    'remindAt': remindAt?.toIso8601String(),
    'createdAt': createdAt.toIso8601String(),
  };

  factory NoteItem.fromJson(Map<String, dynamic> map) {
    return NoteItem(
      id: (map['id'] ?? '').toString(),
      title: (map['title'] ?? '').toString(),
      content: (map['content'] ?? '').toString(),
      isCompleted: (map['isCompleted'] ?? map['is_completed']) == true,
      remindAt: (map['remindAt'] ?? map['remind_at']) != null
          ? DateTime.tryParse((map['remindAt'] ?? map['remind_at']).toString())
          : null,
      createdAt:
          DateTime.tryParse(
            (map['createdAt'] ?? map['created_at'] ?? '').toString(),
          ) ??
          DateTime.now(),
    );
  }
}

/// Stores personal notes, to-dos, and reminders locally and syncs with
/// Supabase `user_notes` when authenticated.
class ProductivityService {
  ProductivityService._();
  static final ProductivityService instance = ProductivityService._();

  static const String _storagePrefix = 'vayu_user_notes_v1';
  static const int _maxNotes = 50;

  String _keyForUser(String? userKey) {
    final normalized = (userKey ?? 'guest').trim().toLowerCase();
    final safe = (normalized.isEmpty ? 'guest' : normalized).replaceAll(
      RegExp(r'[^a-z0-9@._-]'),
      '_',
    );
    return '${_storagePrefix}_$safe';
  }

  Future<List<NoteItem>> loadNotes({String? userKey}) async {
    final effectiveKey = userKey ?? AuthService.instance.storageUserKey;
    final byId = <String, NoteItem>{};

    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_keyForUser(effectiveKey));
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List<dynamic>;
        for (final e in decoded) {
          final item = NoteItem.fromJson(e as Map<String, dynamic>);
          if (item.id.isNotEmpty && item.title.trim().isNotEmpty) {
            byId[item.id] = item;
          }
        }
      }
    } catch (_) {}

    if (AuthService.instance.isSignedIn &&
        AuthService.instance.storageUserKey == effectiveKey) {
      try {
        final userId = AuthService.instance.currentUser?.id;
        if (userId != null) {
          final rows = await Supabase.instance.client
              .from('user_notes')
              .select('id, title, content, is_completed, remind_at, created_at')
              .eq('user_id', userId)
              .order('created_at', ascending: false)
              .limit(_maxNotes);
          for (final row in (rows as List<dynamic>)) {
            final item = NoteItem.fromJson(row as Map<String, dynamic>);
            if (item.id.isNotEmpty && item.title.trim().isNotEmpty) {
              byId[item.id] = item;
            }
          }
          await _saveLocal(effectiveKey, byId.values.toList());
        }
      } catch (_) {}
    }

    final list = byId.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list.take(_maxNotes).toList();
  }

  Future<void> _saveLocal(String userKey, List<NoteItem> notes) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _keyForUser(userKey),
        jsonEncode(notes.take(_maxNotes).map((n) => n.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<NoteItem> addNote({
    required String title,
    String content = '',
    DateTime? remindAt,
    String? userKey,
  }) async {
    final effectiveKey = userKey ?? AuthService.instance.storageUserKey;
    final existing = await loadNotes(userKey: effectiveKey);
    final item = NoteItem(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      title: title.trim(),
      content: content.trim(),
      remindAt: remindAt,
      createdAt: DateTime.now(),
    );
    await _saveLocal(effectiveKey, [item, ...existing]);
    var cloudScheduled = false;

    if (AuthService.instance.isSignedIn &&
        AuthService.instance.storageUserKey == effectiveKey) {
      try {
        final userId = AuthService.instance.currentUser?.id;
        if (userId != null) {
          await Supabase.instance.client.from('user_notes').upsert({
            'id': item.id,
            'user_id': userId,
            'title': item.title,
            'content': item.content,
            'is_completed': item.isCompleted,
            'remind_at': item.remindAt?.toUtc().toIso8601String(),
            'created_at': item.createdAt.toUtc().toIso8601String(),
          }, onConflict: 'user_id,id');
          if (remindAt != null && remindAt.isAfter(DateTime.now())) {
            cloudScheduled = await ReminderAutomationService.instance
                .registerCloud(item.id, userId);
          }
        }
      } catch (_) {}
    }
    if (remindAt == null) return item;
    final deviceScheduled = await ReminderAutomationService.instance
        .scheduleDevice(
          owner: effectiveKey,
          id: item.id,
          at: remindAt,
          requestPermission: true,
        );
    return item.copyWith(
      scheduleResult: ReminderScheduleResult(
        cloudScheduled: cloudScheduled,
        deviceScheduled: deviceScheduled,
      ),
    );
  }

  Future<ReminderScheduleResult> enableReminder(
    NoteItem note, {
    String? userKey,
  }) async {
    final effectiveKey = userKey ?? AuthService.instance.storageUserKey;
    final at = note.remindAt;
    if (note.isCompleted ||
        at == null ||
        !at.isAfter(DateTime.now()) ||
        AuthService.instance.storageUserKey != effectiveKey) {
      return const ReminderScheduleResult();
    }
    var cloudScheduled = false;
    final userId = AuthService.instance.currentUser?.id;
    if (AuthService.instance.isSignedIn && userId != null) {
      try {
        await Supabase.instance.client.from('user_notes').upsert({
          'id': note.id,
          'user_id': userId,
          'title': note.title,
          'content': note.content,
          'is_completed': note.isCompleted,
          'remind_at': at.toUtc().toIso8601String(),
          'created_at': note.createdAt.toUtc().toIso8601String(),
        }, onConflict: 'user_id,id');
        cloudScheduled = await ReminderAutomationService.instance.registerCloud(
          note.id,
          userId,
        );
      } catch (_) {}
    }
    final deviceScheduled = await ReminderAutomationService.instance
        .scheduleDevice(
          owner: effectiveKey,
          id: note.id,
          at: at,
          requestPermission: true,
        );
    return ReminderScheduleResult(
      cloudScheduled: cloudScheduled,
      deviceScheduled: deviceScheduled,
    );
  }

  Future<void> toggleNote(String id, {String? userKey}) async {
    final effectiveKey = userKey ?? AuthService.instance.storageUserKey;
    final existing = await loadNotes(userKey: effectiveKey);
    NoteItem? updatedItem;
    final nextList = existing.map((n) {
      if (n.id == id) {
        updatedItem = n.copyWith(isCompleted: !n.isCompleted);
        return updatedItem!;
      }
      return n;
    }).toList();
    await _saveLocal(effectiveKey, nextList);
    if (updatedItem != null) {
      final updated = updatedItem!;
      if (updated.isCompleted) {
        await ReminderAutomationService.instance.cancelDevice(effectiveKey, id);
      } else if (updated.remindAt != null &&
          updated.remindAt!.isAfter(DateTime.now())) {
        await ReminderAutomationService.instance.scheduleDevice(
          owner: effectiveKey,
          id: id,
          at: updated.remindAt!,
        );
      }
    }

    if (updatedItem != null &&
        AuthService.instance.isSignedIn &&
        AuthService.instance.storageUserKey == effectiveKey) {
      try {
        final userId = AuthService.instance.currentUser?.id;
        if (userId != null) {
          await Supabase.instance.client
              .from('user_notes')
              .update({'is_completed': updatedItem!.isCompleted})
              .eq('user_id', userId)
              .eq('id', id);
        }
      } catch (_) {}
    }
  }

  Future<void> deleteNote(String id, {String? userKey}) async {
    final effectiveKey = userKey ?? AuthService.instance.storageUserKey;
    final existing = await loadNotes(userKey: effectiveKey);
    await _saveLocal(effectiveKey, existing.where((n) => n.id != id).toList());

    await ReminderAutomationService.instance.cancelDevice(effectiveKey, id);
    if (AuthService.instance.isSignedIn &&
        AuthService.instance.storageUserKey == effectiveKey) {
      try {
        final userId = AuthService.instance.currentUser?.id;
        if (userId != null) {
          await Supabase.instance.client
              .from('user_notes')
              .delete()
              .eq('user_id', userId)
              .eq('id', id);
        }
      } catch (_) {}
    }
  }
}
