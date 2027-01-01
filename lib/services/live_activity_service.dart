import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Bridges active meditation session state to iOS ActivityKit Live Activities
/// (Dynamic Island + Lock Screen). No-op on non-iOS platforms.
class LiveActivityService {
  LiveActivityService._();

  static const MethodChannel _channel = MethodChannel(
    'org.tipitakapali.ekatimer/live_activity',
  );

  static bool get _isIos =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  @visibleForTesting
  static Future<void> Function({
    required String sessionId,
    required bool isPaused,
    required bool isUnlimited,
    required int startTimeMs,
    required int? endTimeMs,
    required String pausedDisplayTime,
    required String title,
    required String subtitle,
    required String? intention,
  })?
  testStartOrUpdateHandler;

  @visibleForTesting
  static Future<void> Function()? testEndAllHandler;

  static Future<void> startOrUpdate({
    required String sessionId,
    required bool isPaused,
    required bool isUnlimited,
    required int startTimeMs,
    int? endTimeMs,
    required String pausedDisplayTime,
    required String title,
    required String subtitle,
    String? intention,
  }) async {
    if (testStartOrUpdateHandler != null) {
      await testStartOrUpdateHandler!(
        sessionId: sessionId,
        isPaused: isPaused,
        isUnlimited: isUnlimited,
        startTimeMs: startTimeMs,
        endTimeMs: endTimeMs,
        pausedDisplayTime: pausedDisplayTime,
        title: title,
        subtitle: subtitle,
        intention: intention,
      );
      return;
    }

    if (!_isIos) return;

    try {
      await _channel.invokeMethod<bool>('startOrUpdate', {
        'sessionId': sessionId,
        'isPaused': isPaused,
        'isUnlimited': isUnlimited,
        'startTimeMs': startTimeMs,
        'endTimeMs': endTimeMs,
        'pausedDisplayTime': pausedDisplayTime,
        'title': title,
        'subtitle': subtitle,
        'intention': intention,
      });
    } on MissingPluginException {
      // Ignore in tests or older builds without the native channel.
    } catch (e) {
      debugPrint('LiveActivityService: startOrUpdate error: $e');
    }
  }

  static Future<void> endAll() async {
    if (testEndAllHandler != null) {
      await testEndAllHandler!();
      return;
    }

    if (!_isIos) return;

    try {
      await _channel.invokeMethod<bool>('endAll');
    } on MissingPluginException {
      // Ignore in tests or older builds without the native channel.
    } catch (e) {
      debugPrint('LiveActivityService: endAll error: $e');
    }
  }
}
