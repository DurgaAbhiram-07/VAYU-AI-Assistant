import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth_service.dart';

/// Tracks local daily message usage with a generous 50,000 messages/day limit.
class DailyQuotaService {
  static const int dailyLimit = 50000;

  String _dateKey = _todayKey();
  int _usedToday = 0;

  static String _todayKey() {
    final now = DateTime.now();
    final y = now.year.toString().padLeft(4, '0');
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  int get usedToday {
    _rolloverIfNeeded();
    return _usedToday;
  }

  int get remainingToday {
    _rolloverIfNeeded();
    return (dailyLimit - _usedToday).clamp(0, dailyLimit);
  }

  bool get canSend => remainingToday > 0;

  void _rolloverIfNeeded() {
    final today = _todayKey();
    if (_dateKey != today) {
      _dateKey = today;
      _usedToday = 0;
    }
  }

  Future<File?> _quotaFile() async {
    if (kIsWeb) return null;
    try {
      final dir = await getApplicationDocumentsDirectory();
      return File('${dir.path}${Platform.pathSeparator}vayu_quota.json');
    } catch (_) {
      return null;
    }
  }

  Future<void> init() async {
    final file = await _quotaFile();
    if (file == null) return;
    try {
      if (await file.exists()) {
        final raw = await file.readAsString();
        final data = jsonDecode(raw) as Map<String, dynamic>;
        final savedDate = data['date']?.toString() ?? '';
        final savedUsed = (data['used'] as num?)?.toInt() ?? 0;
        if (savedDate == _todayKey()) {
          _dateKey = savedDate;
          _usedToday = savedUsed.clamp(0, dailyLimit);
        } else {
          _dateKey = _todayKey();
          _usedToday = 0;
        }
      }
    } catch (_) {}
    if (AuthService.instance.isSignedIn) {
      try {
        final userId = AuthService.instance.currentUser?.id;
        if (userId != null) {
          final row = await Supabase.instance.client
              .from('daily_usage')
              .select('message_count')
              .eq('user_id', userId)
              .eq('usage_date', _todayKey())
              .maybeSingle();
          final serverCount = (row?['message_count'] as num?)?.toInt() ?? 0;
          if (serverCount > _usedToday) {
            _usedToday = serverCount.clamp(0, dailyLimit);
          }
        }
      } catch (_) {}
    }
  }

  Future<void> recordMessage() async {
    _rolloverIfNeeded();
    if (_usedToday < dailyLimit) {
      _usedToday++;
    }
    final file = await _quotaFile();
    if (file != null) {
      try {
        await file.writeAsString(
          jsonEncode({'date': _dateKey, 'used': _usedToday}),
        );
      } catch (_) {}
    }
    if (AuthService.instance.isSignedIn) {
      try {
        final userId = AuthService.instance.currentUser?.id;
        if (userId != null) {
          await Supabase.instance.client.from('daily_usage').upsert({
            'user_id': userId,
            'usage_date': _dateKey,
            'message_count': _usedToday,
          });
        }
      } catch (_) {}
    }
  }
}
