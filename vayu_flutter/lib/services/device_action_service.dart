import 'dart:io';
import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:torch_light/torch_light.dart';

class ActionResult {
  final bool success;
  final String summary;
  final String chipLabel;

  ActionResult({
    required this.success,
    required this.summary,
    required this.chipLabel,
  });
}

class DeviceActionService {
  static const MethodChannel _nativeChannel =
      MethodChannel('com.vayu.assistant/device');

  final void Function(int minutes) onStartTimer;
  bool _torchEnabled = false;

  DeviceActionService({required this.onStartTimer});

  bool get isTorchEnabled => _torchEnabled;

  static bool get _isAndroid => !kIsWeb && Platform.isAndroid;

  static const Map<String, List<String>> _androidPackageCandidates = {
    'youtube': ['com.google.android.youtube'],
    'youtube music': ['com.google.android.apps.youtube.music'],
    'whatsapp': ['com.whatsapp', 'com.whatsapp.w4b'],
    'instagram': ['com.instagram.android'],
    'spotify': ['com.spotify.music'],
    'chrome': ['com.android.chrome'],
    'browser': [
      'com.android.chrome',
      'com.sec.android.app.sbrowser',
      'org.mozilla.firefox',
    ],
    'maps': ['com.google.android.apps.maps'],
    'google maps': ['com.google.android.apps.maps'],
    'calculator': [
      'com.google.android.calculator',
      'com.sec.android.app.popupcalculator',
      'com.miui.calculator',
      'com.oneplus.calculator',
      'com.coloros.calculator',
      'com.android.calculator2',
    ],
    'gmail': ['com.google.android.gm'],
    'clock': [
      'com.google.android.deskclock',
      'com.sec.android.app.clockpackage',
      'com.oneplus.deskclock',
      'com.android.deskclock',
    ],
    'calendar': [
      'com.google.android.calendar',
      'com.samsung.android.calendar',
      'com.android.calendar',
    ],
    'messages': [
      'com.google.android.apps.messaging',
      'com.samsung.android.messaging',
      'com.android.mms',
    ],
    'play store': ['com.android.vending'],
  };

  static const Map<String, String> _categoryFallbackMap = {
    'calculator': 'android.intent.category.APP_CALCULATOR',
    'calendar': 'android.intent.category.APP_CALENDAR',
    'gmail': 'android.intent.category.APP_EMAIL',
    'chrome': 'android.intent.category.APP_BROWSER',
    'browser': 'android.intent.category.APP_BROWSER',
    'messages': 'android.intent.category.APP_MESSAGING',
    'maps': 'android.intent.category.APP_MAPS',
    'google maps': 'android.intent.category.APP_MAPS',
  };

  static const Map<String, String> _webUrlFallbackMap = {
    'youtube': 'https://www.youtube.com',
    'youtube music': 'https://music.youtube.com',
    'maps': 'https://maps.google.com',
    'google maps': 'https://maps.google.com',
    'spotify': 'https://open.spotify.com',
  };

  Future<ActionResult> toggleFlashlightAuto() {
    return toggleFlashlight(!_torchEnabled);
  }

  Future<ActionResult> toggleFlashlight(bool enable) async {
    HapticFeedback.mediumImpact();
    if (!_isAndroid && (kIsWeb || !Platform.isIOS)) {
      return ActionResult(
        success: false,
        summary: 'Flashlight control is supported on Android and iOS devices.',
        chipLabel: 'Flashlight (Mobile only)',
      );
    }

    try {
      final isAvailable = await TorchLight.isTorchAvailable();
      if (!isAvailable) {
        return ActionResult(
          success: false,
          summary: 'Flashlight hardware is not available on this device.',
          chipLabel: 'Flashlight unavailable',
        );
      }
      if (enable) {
        await TorchLight.enableTorch();
        _torchEnabled = true;
        return ActionResult(
          success: true,
          summary: 'Flashlight turned ON.',
          chipLabel: 'Flashlight ON',
        );
      } else {
        await TorchLight.disableTorch();
        _torchEnabled = false;
        return ActionResult(
          success: true,
          summary: 'Flashlight turned OFF.',
          chipLabel: 'Flashlight OFF',
        );
      }
    } catch (e) {
      return ActionResult(
        success: false,
        summary: 'Could not toggle flashlight: $e',
        chipLabel: 'Flashlight error',
      );
    }
  }

  Future<ActionResult> openApp(String appName) async {
    HapticFeedback.mediumImpact();
    final trimmed = appName.trim();
    final key = trimmed.toLowerCase();

    if (!_isAndroid) {
      return ActionResult(
        success: false,
        summary: 'Opening arbitrary apps is supported on Android devices.',
        chipLabel: 'Android only: ${trimmed.isEmpty ? 'App' : trimmed}',
      );
    }

    if (key == 'settings') {
      try {
        const intent = AndroidIntent(action: 'android.settings.SETTINGS');
        await intent.launch();
        return ActionResult(
          success: true,
          summary: 'Opened Android Settings.',
          chipLabel: 'Opening Settings',
        );
      } catch (e) {
        return ActionResult(
          success: false,
          summary: 'Could not open Android Settings: $e',
          chipLabel: 'Settings error',
        );
      }
    }

    if (key == 'camera') {
      for (final action in [
        'android.media.action.STILL_IMAGE_CAMERA',
        'android.media.action.IMAGE_CAPTURE',
      ]) {
        try {
          final intent = AndroidIntent(action: action);
          await intent.launch();
          return ActionResult(
            success: true,
            summary: 'Opened Camera.',
            chipLabel: 'Opening Camera',
          );
        } catch (_) {}
      }
      return ActionResult(
        success: false,
        summary: 'Could not open Camera.',
        chipLabel: 'Camera error',
      );
    }

    if (key == 'phone' || key == 'dialer') {
      try {
        const intent = AndroidIntent(action: 'android.intent.action.DIAL');
        await intent.launch();
        return ActionResult(
          success: true,
          summary: 'Opened Phone Dialer.',
          chipLabel: 'Opening Phone',
        );
      } catch (e) {
        return ActionResult(
          success: false,
          summary: 'Could not open Phone Dialer: $e',
          chipLabel: 'Phone error',
        );
      }
    }

    final display = trimmed.isEmpty
        ? 'App'
        : trimmed[0].toUpperCase() + trimmed.substring(1);

    final pkgs = _androidPackageCandidates[key] ?? const [];
    for (final pkg in pkgs) {
      try {
        final intent = AndroidIntent(
          action: 'android.intent.action.MAIN',
          category: 'android.intent.category.LAUNCHER',
          package: pkg,
        );
        await intent.launch();
        return ActionResult(
          success: true,
          summary: 'Launched $display.',
          chipLabel: 'Opening $display',
        );
      } catch (_) {}
    }

    if (key == 'clock') {
      try {
        const fallback = AndroidIntent(action: 'android.intent.action.SHOW_ALARMS');
        await fallback.launch();
        return ActionResult(
          success: true,
          summary: 'Opened Clock / Alarms.',
          chipLabel: 'Opening Clock',
        );
      } catch (_) {}
    }

    final category = _categoryFallbackMap[key];
    if (category != null) {
      try {
        final intent = AndroidIntent(
          action: 'android.intent.action.MAIN',
          category: category,
        );
        await intent.launch();
        return ActionResult(
          success: true,
          summary: 'Launched $display.',
          chipLabel: 'Opening $display',
        );
      } catch (_) {}
    }

    final webUrl = _webUrlFallbackMap[key];
    if (webUrl != null) {
      try {
        final intent = AndroidIntent(
          action: 'android.intent.action.VIEW',
          data: webUrl,
        );
        await intent.launch();
        return ActionResult(
          success: true,
          summary: 'Opened $display.',
          chipLabel: 'Opening $display',
        );
      } catch (_) {}
    }

    return ActionResult(
      success: false,
      summary: pkgs.isEmpty && category == null
          ? 'No app shortcut found for "$trimmed".'
          : 'Could not open $trimmed. Make sure it is installed.',
      chipLabel: '$trimmed not found',
    );
  }

  /// Opens YouTube, YouTube Music, Spotify, Maps, or Chrome directly with a
  /// media play/search query instead of stopping on the app's home screen.
  Future<ActionResult> playOrSearchMedia({
    required String appName,
    required String query,
  }) async {
    HapticFeedback.mediumImpact();
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) {
      return openApp(appName);
    }

    final shortQuery =
        cleanQuery.length > 22 ? '${cleanQuery.substring(0, 22)}...' : cleanQuery;
    final cleanApp = appName.trim().isEmpty ? 'YouTube' : appName.trim();

    if (!_isAndroid) {
      return ActionResult(
        success: false,
        summary: 'Playing "$cleanQuery" in $cleanApp is supported on Android devices.',
        chipLabel: '$cleanApp: $shortQuery (Android)',
      );
    }

    try {
      final res = await _nativeChannel.invokeMethod<Map<Object?, Object?>>(
        'playOrSearchMedia',
        <String, dynamic>{
          'app': cleanApp.toLowerCase(),
          'query': cleanQuery,
        },
      );
      if (res != null && res['ok'] == true) {
        final detail =
            (res['detail'] ?? 'Opened $cleanApp for "$cleanQuery".').toString();
        return ActionResult(
          success: true,
          summary: detail,
          chipLabel: '$cleanApp: $shortQuery',
        );
      }
    } catch (_) {
      // Fallback to Android VIEW intent if channel is unavailable
      try {
        final encoded = Uri.encodeComponent(cleanQuery);
        final url = cleanApp.toLowerCase().contains('spotify')
            ? 'https://open.spotify.com/search/$encoded'
            : cleanApp.toLowerCase().contains('maps')
                ? 'https://maps.google.com/?q=$encoded'
                : 'https://www.youtube.com/results?search_query=$encoded';
        final intent = AndroidIntent(
          action: 'android.intent.action.VIEW',
          data: url,
        );
        await intent.launch();
        return ActionResult(
          success: true,
          summary: 'Opened $cleanApp search for "$cleanQuery".',
          chipLabel: '$cleanApp: $shortQuery',
        );
      } catch (_) {}
    }

    return ActionResult(
      success: false,
      summary: 'Could not search "$cleanQuery" in $cleanApp.',
      chipLabel: '$cleanApp error',
    );
  }

  Future<Map<String, String>?> _lookupContact(String contactName) async {
    try {
      final status = await Permission.contacts.request();
      if (!status.isGranted) return null;
      final res = await _nativeChannel.invokeMethod<Map<Object?, Object?>>(
        'findContactPhone',
        <String, dynamic>{'name': contactName.trim()},
      );
      if (res == null) return null;
      return {
        'displayName': (res['displayName'] ?? contactName).toString(),
        'phone': (res['phone'] ?? '').toString(),
        'rawNumber': (res['rawNumber'] ?? '').toString(),
      };
    } catch (_) {
      return null;
    }
  }

  /// Looks up a contact in Android Contacts (if permission granted) and opens
  /// WhatsApp or SMS directly with the recipient chat and message pre-filled.
  Future<ActionResult> sendMessageToContact({
    String appName = 'whatsapp',
    String? contactName,
    String? phoneNumber,
    required String message,
  }) async {
    HapticFeedback.mediumImpact();
    final msg = message.trim();
    final contact = contactName?.trim() ?? '';
    final targetApp = appName.trim().toLowerCase();

    if (!_isAndroid) {
      final who = contact.isNotEmpty
          ? contact
          : (phoneNumber?.trim().isNotEmpty == true ? phoneNumber!.trim() : 'contact');
      return ActionResult(
        success: false,
        summary: 'Opening $appName chat with "$msg" to $who is supported on Android devices.',
        chipLabel: 'Message $who (Android)',
      );
    }

    String resolvedPhone = phoneNumber?.replaceAll(RegExp(r'[^0-9+]'), '') ?? '';
    String resolvedName = contact;

    if (resolvedPhone.isEmpty && contact.isNotEmpty) {
      final match = await _lookupContact(contact);
      if (match != null && (match['phone'] ?? '').isNotEmpty) {
        resolvedPhone =
            targetApp.contains('sms') || targetApp.contains('message')
                ? (match['rawNumber'] ?? match['phone'] ?? '')
                : (match['phone'] ?? '');
        resolvedName = match['displayName'] ?? contact;
      }
    }

    final displayWho = resolvedName.isNotEmpty
        ? resolvedName
        : (resolvedPhone.isNotEmpty ? resolvedPhone : 'recipient');

    if (targetApp.contains('sms') || targetApp.contains('message')) {
      try {
        final ok = await _nativeChannel.invokeMethod<bool>(
          'openSmsComposer',
          <String, dynamic>{
            'phone': resolvedPhone,
            'message': msg,
          },
        );
        if (ok == true) {
          return ActionResult(
            success: true,
            summary: resolvedPhone.isNotEmpty
                ? 'Opened SMS composer for $displayWho with "$msg" ready — tap Send.'
                : 'Opened SMS composer with "$msg" — select $displayWho and tap Send.',
            chipLabel: 'SMS: $displayWho',
          );
        }
      } catch (_) {}
      return ActionResult(
        success: false,
        summary: 'Could not open the SMS app.',
        chipLabel: 'SMS error',
      );
    }

    try {
      final res = await _nativeChannel.invokeMethod<Map<Object?, Object?>>(
        'openWhatsAppChat',
        <String, dynamic>{
          'phone': resolvedPhone,
          'message': msg,
        },
      );
      if (res != null && res['ok'] == true) {
        final direct = res['direct'] == true;
        return ActionResult(
          success: true,
          summary: direct
              ? 'Opened $displayWho\'s WhatsApp chat with "$msg" ready — tap Send in WhatsApp to deliver.'
              : 'Opened WhatsApp with "$msg" ready — pick ${contact.isNotEmpty ? contact : 'the contact'} and tap Send (allow Contacts permission if you want direct contact matching).',
          chipLabel: 'WhatsApp: $displayWho',
        );
      }
    } catch (_) {}

    return ActionResult(
      success: false,
      summary: 'Could not open WhatsApp. Make sure WhatsApp is installed.',
      chipLabel: 'WhatsApp error',
    );
  }

  Future<ActionResult> callContact(String contactOrPhone) async {
    HapticFeedback.mediumImpact();
    final target = contactOrPhone.trim();
    if (!_isAndroid) {
      return ActionResult(
        success: false,
        summary: 'Dialing $target is supported on Android devices.',
        chipLabel: 'Call $target (Android)',
      );
    }

    var phone = RegExp(r'^[+\d\s-]{5,}$').hasMatch(target)
        ? target.replaceAll(RegExp(r'[^\d+]'), '')
        : '';
    var label = target;

    if (phone.isEmpty && target.isNotEmpty) {
      final match = await _lookupContact(target);
      if (match != null) {
        phone = match['rawNumber'] ?? match['phone'] ?? '';
        label = match['displayName'] ?? target;
      }
    }

    try {
      final ok = await _nativeChannel.invokeMethod<bool>(
        'dialContact',
        <String, dynamic>{'phone': phone},
      );
      if (ok == true) {
        return ActionResult(
          success: true,
          summary: phone.isNotEmpty
              ? 'Opened dialer for $label ($phone).'
              : 'Opened Phone Dialer (contact "$target" number not matched).',
          chipLabel: 'Dial $label',
        );
      }
    } catch (_) {}

    return openApp('phone');
  }

  Future<ActionResult> setAlarm({
    required int hour,
    required int minute,
    String label = 'V.A.Y.U Alarm',
  }) async {
    HapticFeedback.mediumImpact();
    final safeHour = hour.clamp(0, 23);
    final safeMinute = minute.clamp(0, 59);
    final hh = safeHour.toString().padLeft(2, '0');
    final mm = safeMinute.toString().padLeft(2, '0');

    if (!_isAndroid) {
      return ActionResult(
        success: false,
        summary: 'Setting native system alarms is supported on Android devices.',
        chipLabel: 'Alarm $hh:$mm (Android only)',
      );
    }

    try {
      final intent = AndroidIntent(
        action: 'android.intent.action.SET_ALARM',
        arguments: <String, dynamic>{
          'android.intent.extra.alarm.HOUR': safeHour,
          'android.intent.extra.alarm.MINUTES': safeMinute,
          'android.intent.extra.alarm.MESSAGE': label,
          'android.intent.extra.alarm.SKIP_UI': false,
        },
      );
      await intent.launch();
      return ActionResult(
        success: true,
        summary: 'Native Android alarm requested for $hh:$mm ($label).',
        chipLabel: 'Alarm $hh:$mm',
      );
    } catch (e) {
      return ActionResult(
        success: false,
        summary: 'Failed to set alarm: $e',
        chipLabel: 'Alarm error',
      );
    }
  }

  ActionResult startTimer(int minutes) {
    HapticFeedback.mediumImpact();
    final safeMinutes = minutes.clamp(1, 180);
    onStartTimer(safeMinutes);
    return ActionResult(
      success: true,
      summary: 'Started a $safeMinutes minute countdown timer.',
      chipLabel: 'Timer ${safeMinutes}m',
    );
  }

  Future<bool> shareText(String text) async {
    HapticFeedback.lightImpact();
    if (_isAndroid) {
      try {
        final intent = AndroidIntent(
          action: 'android.intent.action.SEND',
          type: 'text/plain',
          arguments: <String, dynamic>{
            'android.intent.extra.TEXT': text,
          },
        );
        await intent.launchChooser('Share V.A.Y.U response');
        return true;
      } catch (_) {}
    }
    await Clipboard.setData(ClipboardData(text: text));
    return false;
  }

  Future<ActionResult> createCalendarEvent({
    required String title,
    String description = '',
    int hoursFromNow = 1,
    int durationMinutes = 60,
  }) async {
    HapticFeedback.mediumImpact();
    if (!_isAndroid) {
      return ActionResult(
        success: false,
        summary: 'Creating native calendar events is supported on Android.',
        chipLabel: 'Calendar (Android only)',
      );
    }
    final startMs = DateTime.now()
        .add(Duration(hours: hoursFromNow.clamp(0, 720)))
        .millisecondsSinceEpoch;
    try {
      final ok = await _nativeChannel.invokeMethod<bool>(
        'createCalendarEvent',
        <String, dynamic>{
          'title': title,
          'description': description,
          'startTimeMs': startMs,
          'durationMinutes': durationMinutes,
        },
      );
      if (ok == true) {
        return ActionResult(
          success: true,
          summary: 'Opened Calendar to save "$title".',
          chipLabel: 'Calendar: $title',
        );
      }
    } catch (_) {}
    return ActionResult(
      success: false,
      summary: 'Could not open Calendar app.',
      chipLabel: 'Calendar unavailable',
    );
  }

  Future<ActionResult> openSystemSetting(String setting) async {
    HapticFeedback.lightImpact();
    if (!_isAndroid) {
      return ActionResult(
        success: false,
        summary: 'System settings shortcuts are supported on Android.',
        chipLabel: 'Settings (Android only)',
      );
    }
    try {
      final ok = await _nativeChannel.invokeMethod<bool>(
        'openSystemSetting',
        <String, dynamic>{'setting': setting},
      );
      if (ok == true) {
        final label = setting.trim().isEmpty ? 'Settings' : setting.trim();
        return ActionResult(
          success: true,
          summary: 'Opened $label settings.',
          chipLabel: 'Settings: $label',
        );
      }
    } catch (_) {}
    return openApp('settings');
  }

  Future<bool> setWallpaperFromBytes(Uint8List bytes) async {
    if (!_isAndroid || bytes.isEmpty) return false;
    try {
      final ok = await _nativeChannel.invokeMethod<bool>(
        'setWallpaper',
        <String, dynamic>{'bytes': bytes},
      );
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  Future<String?> consumePendingLaunchAction() async {
    if (!_isAndroid) return null;
    try {
      return await _nativeChannel.invokeMethod<String>(
        'consumePendingLaunchAction',
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> setKeepScreenOn(bool enable) async {
    if (!_isAndroid) return;
    try {
      await _nativeChannel.invokeMethod<bool>(
        'setKeepScreenOn',
        <String, dynamic>{'enable': enable},
      );
    } catch (_) {}
  }
}
