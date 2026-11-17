import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class DndStatus {
  final bool isDndActive;
  final String interruptionFilter; // all | priority | none | alarms | unknown
  final bool? alarmsAllowedInDnd;
  final bool hasPolicyAccess;
  final bool areNotificationsEnabled;
  final int alarmVolume;
  final int alarmMaxVolume;

  const DndStatus({
    this.isDndActive = false,
    this.interruptionFilter = 'all',
    this.alarmsAllowedInDnd = true,
    this.hasPolicyAccess = false,
    this.areNotificationsEnabled = true,
    this.alarmVolume = 1,
    this.alarmMaxVolume = 1,
  });

  /// True when DND is active in a mode that will or may silence alarms.
  bool get mayBlockAlarms {
    if (!isDndActive) return false;
    if (interruptionFilter == 'none') return true;
    if (interruptionFilter == 'priority' && alarmsAllowedInDnd != true) {
      return true;
    }
    if (interruptionFilter == 'unknown') return true;
    return false;
  }

  /// True when DND blocks alarms and we don't yet have policy access to bypass.
  bool get needsUserWarningOrAction => mayBlockAlarms && !hasPolicyAccess;

  /// True when the system alarm stream volume is muted to 0.
  bool get isAlarmVolumeMuted => alarmMaxVolume > 0 && alarmVolume <= 0;

  factory DndStatus.fromMap(Map<dynamic, dynamic> map) {
    return DndStatus(
      isDndActive: map['isDndActive'] as bool? ?? false,
      interruptionFilter: map['interruptionFilter'] as String? ?? 'all',
      alarmsAllowedInDnd: map['alarmsAllowedInDnd'] as bool?,
      hasPolicyAccess: map['hasPolicyAccess'] as bool? ?? false,
      areNotificationsEnabled: map['areNotificationsEnabled'] as bool? ?? true,
      alarmVolume: map['alarmVolume'] as int? ?? 1,
      alarmMaxVolume: map['alarmMaxVolume'] as int? ?? 1,
    );
  }
}

class IosAlarmStatus {
  final bool notificationsAuthorized;
  final bool soundEnabled;
  final bool timeSensitiveEnabled;

  const IosAlarmStatus({
    this.notificationsAuthorized = true,
    this.soundEnabled = true,
    this.timeSensitiveEnabled = true,
  });

  bool get hasWarning =>
      !notificationsAuthorized || !soundEnabled || !timeSensitiveEnabled;

  factory IosAlarmStatus.fromMap(Map<dynamic, dynamic> map) {
    return IosAlarmStatus(
      notificationsAuthorized: map['notificationsAuthorized'] as bool? ?? true,
      soundEnabled: map['soundEnabled'] as bool? ?? true,
      timeSensitiveEnabled: map['timeSensitiveEnabled'] as bool? ?? true,
    );
  }
}

class BackgroundSettingsService {
  BackgroundSettingsService._();

  static const MethodChannel _channel = MethodChannel(
    'org.tipitakapali.ekatimer/background_settings',
  );

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static bool get _isIos =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  static Future<bool> isBatteryOptimizationIgnored() async {
    if (!_isAndroid) return true;
    try {
      final result = await _channel.invokeMethod<bool>(
        'isBatteryOptimizationIgnored',
      );
      return result ?? false;
    } on MissingPluginException {
      return true;
    } catch (e) {
      debugPrint('BackgroundSettingsService: error checking battery opt: $e');
      return true;
    }
  }

  static Future<String?> requestIgnoreBatteryOptimization() async {
    if (!_isAndroid) return null;
    try {
      await _channel.invokeMethod<void>('requestIgnoreBatteryOptimization');
      return null;
    } on MissingPluginException {
      return 'MISSING_PLUGIN';
    } catch (e) {
      return e.toString();
    }
  }

  static Future<String?> openOemBackgroundSettings() async {
    if (!_isAndroid) return null;
    try {
      await _channel.invokeMethod<void>('openOemBackgroundSettings');
      return null;
    } on MissingPluginException {
      return 'MISSING_PLUGIN';
    } catch (e) {
      return e.toString();
    }
  }

  static Future<DndStatus> getDndStatus() async {
    if (!_isAndroid) return const DndStatus();
    try {
      final result = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'getDndStatus',
      );
      if (result == null) return const DndStatus();
      return DndStatus.fromMap(result);
    } on MissingPluginException {
      return const DndStatus();
    } catch (e) {
      debugPrint('BackgroundSettingsService: error checking DND status: $e');
      return const DndStatus();
    }
  }

  static Future<void> openDndSettings() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('openDndSettings');
    } catch (e) {
      debugPrint('BackgroundSettingsService: openDndSettings error: $e');
    }
  }

  static Future<void> requestDndPolicyAccess() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('requestDndPolicyAccess');
    } catch (e) {
      debugPrint('BackgroundSettingsService: requestDndPolicyAccess error: $e');
    }
  }

  static Future<bool> prepareDndForSession() async {
    if (!_isAndroid) return false;
    try {
      final result = await _channel.invokeMethod<bool>('prepareDndForSession');
      return result ?? false;
    } catch (e) {
      debugPrint('BackgroundSettingsService: prepareDndForSession error: $e');
      return false;
    }
  }

  static Future<void> restoreDndAfterSession() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('restoreDndAfterSession');
    } catch (e) {
      debugPrint('BackgroundSettingsService: restoreDndAfterSession error: $e');
    }
  }

  static Future<void> openSoundSettings() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('openSoundSettings');
    } catch (e) {
      debugPrint('BackgroundSettingsService: openSoundSettings error: $e');
    }
  }

  static Future<void> openAppNotificationSettings() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('openAppNotificationSettings');
    } catch (e) {
      debugPrint(
        'BackgroundSettingsService: openAppNotificationSettings error: $e',
      );
    }
  }

  static Future<IosAlarmStatus> getIosAlarmStatus() async {
    if (!_isIos) return const IosAlarmStatus();
    try {
      final result = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'getIosAlarmStatus',
      );
      if (result == null) return const IosAlarmStatus();
      return IosAlarmStatus.fromMap(result);
    } on MissingPluginException {
      return const IosAlarmStatus();
    } catch (e) {
      debugPrint('BackgroundSettingsService: getIosAlarmStatus error: $e');
      return const IosAlarmStatus();
    }
  }

  static Future<void> openAppSettings() async {
    if (!_isIos) return;
    try {
      await _channel.invokeMethod<void>('openAppSettings');
    } catch (e) {
      debugPrint('BackgroundSettingsService: openAppSettings error: $e');
    }
  }
}
