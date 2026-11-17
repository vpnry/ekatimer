import 'package:alarm/alarm.dart';
import 'package:alarm/service/alarm_storage.dart';
import 'package:alarm/src/alarm_trigger_api_impl.dart';
import 'package:alarm/src/platform_timers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_host.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeHost host;

  AlarmSettings buildAlarm(int id, DateTime dateTime) => AlarmSettings(
        id: id,
        dateTime: dateTime,
        volumeSettings: const VolumeSettings.fixed(),
        notificationSettings: const NotificationSettings(
          title: 'Test',
          body: 'Body',
        ),
      );

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    Alarm.resetForTesting();
    AlarmStorage.resetForTesting();
    AlarmTriggerApiImpl.resetForTesting();
    host = FakeHost()..install();
  });

  tearDown(() {
    PlatformTimers.stopAll();
    host.remove();
    Alarm.resetForTesting();
    AlarmStorage.resetForTesting();
    AlarmTriggerApiImpl.resetForTesting();
    debugDefaultTargetPlatformOverride = null;
  });

  test('PlatformTimers.stopAlarm cancels an in-flight delayed fallback ring',
      () async {
    await Alarm.init();

    final dueSoon = DateTime.now().add(const Duration(milliseconds: 50));
    final alarm = buildAlarm(1001, dueSoon);
    await Alarm.set(alarmSettings: alarm);

    // Wait past due time so the 200ms periodic timer triggers _alarmRang
    // (which sleeps 700ms before calling Alarm.alarmRang).
    await Future<void>.delayed(const Duration(milliseconds: 260));
    expect(Alarm.ringing.value.containsId(1001), isFalse);

    // Cancel the alarm during the 700ms fallback grace window.
    await Alarm.stop(1001);

    // Wait past the 700ms fallback delay; the cancelled alarm must stay silent.
    await Future<void>.delayed(const Duration(milliseconds: 650));
    expect(Alarm.ringing.value.containsId(1001), isFalse);
  });

  test('PlatformTimers.stopAll cancels an in-flight delayed fallback ring',
      () async {
    await Alarm.init();

    final dueSoon = DateTime.now().add(const Duration(milliseconds: 50));
    await Alarm.set(alarmSettings: buildAlarm(1002, dueSoon));

    await Future<void>.delayed(const Duration(milliseconds: 260));
    await Alarm.stopAll();

    await Future<void>.delayed(const Duration(milliseconds: 650));
    expect(Alarm.ringing.value.containsId(1002), isFalse);
  });
}
