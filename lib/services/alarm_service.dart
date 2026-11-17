import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:alarm/alarm.dart';
import '../theme/colors.dart';

class AlarmService {
  static const int _timedAlarmId = 1001;
  static const int _endAtAlarmId = 1002;
  static const int _unlimitedKeepAliveAlarmId = 1003;

  static final AlarmService _instance = AlarmService._internal();
  factory AlarmService() => _instance;
  AlarmService._internal();

  bool _initialized = false;
  StreamSubscription<dynamic>? _ringingSubscription;

  void Function(int alarmId)? onAlarmFired;

  Future<void> init() async {
    if (_initialized) return;
    await Alarm.init();
    _ringingSubscription = Alarm.ringing.listen((dynamic alarmSet) {
      // alarmSet is an AlarmSet instance from the alarm package
      final alarms = alarmSet?.alarms;
      if (alarms == null) return;
      for (final alarm in alarms) {
        debugPrint('AlarmService: alarm ringing id=${alarm.id}');
        onAlarmFired?.call(alarm.id as int);
      }
    });
    _initialized = true;
  }

  Future<bool> scheduleEndAlarm({
    required int id,
    required DateTime dateTime,
    double volume = 0.8,
    String? assetAudioPath,
    bool vibrate = true,
    String title = 'Meditation Complete',
    String body = 'Your meditation session has ended.',
  }) async {
    try {
      final isIos = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
      final alarmSettings = AlarmSettings(
        id: id,
        dateTime: dateTime,
        assetAudioPath: assetAudioPath,
        loopAudio: false,
        vibrate: vibrate,
        warningNotificationOnKill: isIos,
        androidFullScreenIntent: true,
        androidStopAlarmOnTermination: false,
        allowAlarmOverlap: true,
        volumeSettings: VolumeSettings.fixed(volume: volume),
        notificationSettings: NotificationSettings(
          title: title,
          body: body,
          icon: 'ic_notification',
          iconColor: AppColors.primary,
        ),
      );
      await Alarm.set(alarmSettings: alarmSettings);
      return true;
    } catch (e) {
      debugPrint('AlarmService: scheduleEndAlarm failed: $e');
      return false;
    }
  }

  Future<void> cancelAlarm(int id) async {
    try {
      await Alarm.stop(id);
    } catch (e) {
      debugPrint('AlarmService: cancelAlarm($id) failed: $e');
    }
  }

  Future<void> cancelAllAlarms() async {
    await cancelAlarm(_timedAlarmId);
    await cancelAlarm(_endAtAlarmId);
    await cancelAlarm(_unlimitedKeepAliveAlarmId);
  }

  Future<bool> isAnyAlarmRinging() async {
    try {
      return await Alarm.isRinging();
    } catch (_) {
      return false;
    }
  }

  void dispose() {
    _ringingSubscription?.cancel();
    _ringingSubscription = null;
    _initialized = false;
  }
}
