import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_service.dart';

/// One-shot automation status. Cloud runs record execution, not phone delivery.
class ReminderScheduleResult {
  final bool cloudScheduled;
  final bool deviceScheduled;
  const ReminderScheduleResult({
    this.cloudScheduled = false,
    this.deviceScheduled = false,
  });

  String get summary {
    if (cloudScheduled && deviceScheduled) {
      return 'Cloud automation registered and approximate Android notification scheduled.';
    }
    if (deviceScheduled) {
      return 'Approximate Android notification scheduled; cloud automation unavailable.';
    }
    if (cloudScheduled) {
      return 'Cloud automation registered; phone notification unavailable.';
    }
    return 'Saved only; automatic notification and cloud scheduling are unavailable.';
  }
}

class ReminderAutomationService {
  ReminderAutomationService._();
  static final instance = ReminderAutomationService._();
  static const _channel = MethodChannel('com.vayu.assistant/reminders');
  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Called only after the underlying note has been synced successfully.
  Future<bool> registerCloud(String noteId, String userId) async {
    if (AuthService.instance.currentUser?.id != userId) return false;
    try {
      await Supabase.instance.client
          .from('reminder_automation_requests')
          .insert({'note_id': noteId, 'user_id': userId});
      return true;
    } on PostgrestException catch (e) {
      return e.code == '23505'; // Already registered, not another schedule.
    } catch (_) {
      return false;
    }
  }

  Future<bool> scheduleDevice({
    required String owner,
    required String id,
    required DateTime at,
    bool requestPermission = false,
  }) async {
    if (!_isAndroid || !at.isAfter(DateTime.now())) return false;
    try {
      var permission = await Permission.notification.status;
      if (!permission.isGranted && requestPermission) {
        permission = await Permission.notification.request();
      }
      if (!permission.isGranted || AuthService.instance.storageUserKey != owner) {
        return false;
      }
      return await _channel.invokeMethod<bool>('schedule', {
            'owner': owner,
            'id': id,
            'at': at.millisecondsSinceEpoch,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<void> cancelDevice(String owner, String id) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('cancel', {'owner': owner, 'id': id});
    } catch (_) {}
  }

  Future<void> cancelOwner(String owner) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('cancelOwner', {'owner': owner});
    } catch (_) {}
  }

  /// Only the signed-in user can read their cloud ledger, enforced by RLS.
  Future<Map<String, DateTime?>> loadCloudStatus() async {
    final userId = AuthService.instance.currentUser?.id;
    if (!AuthService.instance.isSignedIn || userId == null) return {};
    try {
      final requests = await Supabase.instance.client
          .from('reminder_automation_requests')
          .select('note_id')
          .eq('user_id', userId);
      final runs = await Supabase.instance.client
          .from('reminder_automation_runs')
          .select('note_id, triggered_at')
          .eq('user_id', userId)
          .order('triggered_at', ascending: true);
      if (AuthService.instance.currentUser?.id != userId) return {};
      final status = <String, DateTime?>{
        for (final row in requests) row['note_id'].toString(): null,
      };
      for (final row in runs) {
        status[row['note_id'].toString()] = DateTime.tryParse(
          row['triggered_at'].toString(),
        )?.toLocal();
      }
      return status;
    } catch (_) {
      return {}; // Older deployments continue to work without the new migration.
    }
  }
}
