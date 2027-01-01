import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../theme/colors.dart';

class NotificationService {
  static const int ongoingSessionNotificationId = 2001;

  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  @visibleForTesting
  static Future<void> Function({
    required String title,
    required String body,
    required bool usesChronometer,
    required bool countDown,
    required int? whenTimestampMs,
  })?
  testShowOngoingHandler;

  @visibleForTesting
  static Future<void> Function()? testCancelOngoingHandler;

  Future<void> init() async {
    if (_initialized) return;

    const androidSettings =
        AndroidInitializationSettings('@drawable/ic_notification');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _plugin.initialize(settings: initSettings);
    _initialized = true;
  }

  Future<bool> requestPermissions() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      await android.requestNotificationsPermission();
    }

    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) {
      await ios.requestPermissions(alert: true, badge: true, sound: true);
    }

    return true;
  }

  Future<void> showNotification({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      'meditation_channel',
      'Meditation Reminders',
      channelDescription: 'Daily meditation reminders',
      importance: Importance.high,
      priority: Priority.high,
      icon: '@drawable/ic_notification',
      color: AppColors.primary,
    );
    const iosDetails = DarwinNotificationDetails(
      presentSound: true,
      interruptionLevel: InterruptionLevel.timeSensitive,
    );
    const details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: details,
      payload: payload,
    );
  }

  Future<void> cancelNotification(int id) async {
    await _plugin.cancel(id: id);
  }

  /// Shows a silent, ongoing Android status-bar notification while an active
  /// meditation session is minimized in the background.
  ///
  /// Uses Android's native chronometer when [usesChronometer] is true so the
  /// countdown or elapsed timer updates live without waking Dart.
  Future<void> showOngoingSessionNotification({
    required String title,
    required String body,
    bool usesChronometer = false,
    bool countDown = false,
    int? whenTimestampMs,
  }) async {
    if (testShowOngoingHandler != null) {
      await testShowOngoingHandler!(
        title: title,
        body: body,
        usesChronometer: usesChronometer,
        countDown: countDown,
        whenTimestampMs: whenTimestampMs,
      );
      return;
    }

    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    if (!_initialized) {
      try {
        await init();
      } catch (_) {
        return;
      }
    }

    try {
      final androidDetails = AndroidNotificationDetails(
        'meditation_ongoing_channel',
        'Active Meditation Session',
        channelDescription:
            'Shows when a meditation session is running in the background',
        importance: Importance.low,
        priority: Priority.low,
        ongoing: true,
        autoCancel: false,
        silent: true,
        playSound: false,
        enableVibration: false,
        onlyAlertOnce: true,
        showWhen: usesChronometer,
        usesChronometer: usesChronometer,
        chronometerCountDown: countDown,
        when: whenTimestampMs,
        icon: '@drawable/ic_notification',
        color: AppColors.primary,
        category: AndroidNotificationCategory.stopwatch,
        visibility: NotificationVisibility.public,
      );

      await _plugin.show(
        id: ongoingSessionNotificationId,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(android: androidDetails),
        payload: 'ongoing_session',
      );
    } catch (e) {
      debugPrint(
        'NotificationService: showOngoingSessionNotification failed: $e',
      );
    }
  }

  /// Dismisses the ongoing background meditation notification on Android.
  Future<void> cancelOngoingSessionNotification() async {
    if (testCancelOngoingHandler != null) {
      await testCancelOngoingHandler!();
      return;
    }

    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    if (!_initialized) return;
    try {
      await _plugin.cancel(id: ongoingSessionNotificationId);
    } catch (e) {
      debugPrint(
        'NotificationService: cancelOngoingSessionNotification failed: $e',
      );
    }
  }

  Future<void> cancelAll() async {
    await _plugin.cancelAll();
  }
}
