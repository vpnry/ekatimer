import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:ekatimer/app.dart';
import 'package:ekatimer/models/app_settings.dart';
import 'package:ekatimer/models/meditation_session.dart';
import 'package:ekatimer/models/timer_mode.dart';
import 'package:ekatimer/providers/settings_provider.dart';
import 'package:ekatimer/providers/timer_provider.dart';
import 'package:ekatimer/services/csv_data_service.dart';
import 'package:ekatimer/services/live_activity_service.dart';
import 'package:ekatimer/services/notification_service.dart';
import 'package:ekatimer/services/persistence_service.dart';
import 'package:ekatimer/services/background_settings_service.dart';
import 'package:ekatimer/services/translation_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MeditationSession intention and rating', () {
    test('toMap and fromMap round-trip with intention and rating', () {
      final start = DateTime(2026, 11, 10, 6, 30, 0);
      final end = DateTime(2026, 11, 10, 7, 30, 0);
      final session = MeditationSession(
        id: 'test-1',
        startTime: start,
        endTime: end,
        durationSeconds: 3600,
        targetDurationSeconds: 3600,
        timerMode: 'timed',
        completed: true,
        notes: 'Deep calm',
        intention: 'Loving-kindness',
        rating: 5,
      );

      final map = session.toMap();
      final decoded = MeditationSession.fromMap(map);

      expect(decoded.id, 'test-1');
      expect(decoded.intention, 'Loving-kindness');
      expect(decoded.rating, 5);
      expect(decoded.notes, 'Deep calm');
    });

    test('fromMap safely handles missing or out-of-range rating', () {
      final legacyMap = {
        'id': 'legacy-1',
        'startTime': DateTime(2026, 1, 1, 8, 0).millisecondsSinceEpoch,
        'endTime': null,
        'durationSeconds': 1800,
        'targetDurationSeconds': 1800,
        'timerMode': 'timed',
        'completed': 1,
        'notes': null,
      };
      final legacySession = MeditationSession.fromMap(legacyMap);
      expect(legacySession.intention, isNull);
      expect(legacySession.rating, isNull);

      final badRating0 = MeditationSession.fromMap({...legacyMap, 'rating': 0});
      expect(badRating0.rating, isNull);

      final badRating6 = MeditationSession.fromMap({...legacyMap, 'rating': 6});
      expect(badRating6.rating, isNull);
    });

    test('copyWith clears notes, intention, and rating when clear flags set', () {
      final session = MeditationSession(
        id: 'test-2',
        startTime: DateTime(2026, 11, 10, 6, 0),
        durationSeconds: 900,
        notes: 'Some note',
        intention: 'Breath awareness',
        rating: 4,
      );

      final cleared = session.copyWith(
        clearNotes: true,
        clearIntention: true,
        clearRating: true,
      );

      expect(cleared.notes, isNull);
      expect(cleared.intention, isNull);
      expect(cleared.rating, isNull);
    });
  });

  group('CsvDataService encode & parse', () {
    test('round-trips intention, rating, and notes', () {
      final sessions = [
        MeditationSession(
          id: 'csv-1',
          startTime: DateTime(2026, 11, 1, 6, 0, 0),
          endTime: DateTime(2026, 11, 1, 7, 0, 0),
          durationSeconds: 3600,
          targetDurationSeconds: 3600,
          timerMode: 'timed',
          completed: true,
          notes: 'Peaceful, steady',
          intention: 'Metta & clarity',
          rating: 5,
        ),
        MeditationSession(
          id: 'csv-2',
          startTime: DateTime(2026, 11, 2, 18, 0, 0),
          endTime: DateTime(2026, 11, 2, 18, 30, 0),
          durationSeconds: 1800,
          targetDurationSeconds: 1800,
          timerMode: 'endAt',
          completed: false,
          notes: null,
          intention: null,
          rating: null,
        ),
      ];

      final csv = CsvDataService.encodeSessionsToCsv(sessions);
      expect(
        csv,
        startsWith(
          'startTime,endTime,durationSeconds,targetDurationSeconds,timerMode,completed,notes,intention,rating',
        ),
      );
      expect(csv, isNot(contains('csv-1')));
      expect(csv, isNot(contains('csv-2')));

      final parsed = CsvDataService.parseCsvString(csv);

      expect(parsed.length, 2);
      expect(parsed[0].id, isNotEmpty);
      expect(parsed[0].startTime, DateTime(2026, 11, 1, 6, 0, 0));
      expect(parsed[0].intention, 'Metta & clarity');
      expect(parsed[0].rating, 5);
      expect(parsed[0].notes, 'Peaceful, steady');

      expect(parsed[1].id, isNotEmpty);
      expect(parsed[1].id, isNot(parsed[0].id));
      expect(parsed[1].startTime, DateTime(2026, 11, 2, 18, 0, 0));
      expect(parsed[1].intention, isNull);
      expect(parsed[1].rating, isNull);
      expect(parsed[1].completed, isFalse);
    });

    test('parses legacy 8-column CSV without intention or rating', () {
      const legacyCsv =
          'id,startTime,endTime,durationSeconds,targetDurationSeconds,timerMode,completed,notes\n'
          'old-1,2025-05-01T06:00:00.000,2025-05-01T07:00:00.000,3600,3600,timed,1,Good sit\n';
      final parsed = CsvDataService.parseCsvString(legacyCsv);

      expect(parsed.length, 1);
      expect(parsed[0].id, 'old-1');
      expect(parsed[0].notes, 'Good sit');
      expect(parsed[0].intention, isNull);
      expect(parsed[0].rating, isNull);
    });

    test('generated 3-year demo CSV parses completely via CsvDataService', () {
      final tempDir = Directory.systemTemp.createTempSync('ekatimer_csv_test_');
      addTearDown(() => tempDir.deleteSync(recursive: true));
      final csvFile = File('${tempDir.path}/meditation_log_3years.csv');

      final result = Process.runSync('python3', [
        'scripts/generate_meditation_log_csv.py',
        '--end-date',
        '2026-12-31',
        '--output',
        csvFile.path,
      ]);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect(csvFile.existsSync(), isTrue);

      final content = csvFile.readAsStringSync();
      final lines = content.trim().split('\n');
      final parsed = CsvDataService.parseCsvString(content);

      expect(parsed.length, lines.length - 1);
      expect(parsed.length, greaterThan(2000));
      final years = parsed.map((s) => s.startTime.year).toSet();
      expect(years.length, 3);

      final avgSeconds =
          parsed.fold<int>(0, (sum, s) => sum + s.durationSeconds) /
              parsed.length;
      expect(avgSeconds, closeTo(5400, 300)); // ~1.5h per session

      final sessionsPerDay = <String, int>{};
      for (final s in parsed) {
        final key =
            '${s.startTime.year}-${s.startTime.month}-${s.startTime.day}';
        sessionsPerDay[key] = (sessionsPerDay[key] ?? 0) + 1;
      }
      expect(
        sessionsPerDay.values.every((count) => count >= 3 && count <= 4),
        isTrue,
      );
    });
  });

  group('PersistenceService presets and active session intention', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('supports custom preset counts other than 4', () async {
      expect(await PersistenceService.loadFixedHourPresets(), [60, 90, 120, 180]);

      await PersistenceService.saveFixedHourPresets([15, 25, 45, 60, 90, 120]);
      expect(
        await PersistenceService.loadFixedHourPresets(),
        [15, 25, 45, 60, 90, 120],
      );

      await PersistenceService.saveFixedHourPresets([20]);
      expect(await PersistenceService.loadFixedHourPresets(), [20]);
    });

    test('saves, loads, and clears active session intention', () async {
      await PersistenceService.saveActiveSession(
        startTime: 1700000000000,
        durationSeconds: 3600,
        mode: 'timed',
        isPaused: false,
        pauseDuration: 0,
        endTime: 1700003600000,
        intention: '  Body scan  ',
      );

      expect(await PersistenceService.loadActiveSessionIntention(), 'Body scan');

      await PersistenceService.clearActiveSession();
      expect(await PersistenceService.loadActiveSessionIntention(), isNull);
    });
  });

  group('DndStatus and IosAlarmStatus', () {
    test('identifies blocking DND modes accurately', () {
      const off = DndStatus(isDndActive: false, interruptionFilter: 'all');
      expect(off.mayBlockAlarms, isFalse);
      expect(off.needsUserWarningOrAction, isFalse);

      const alarmsOnly = DndStatus(
        isDndActive: true,
        interruptionFilter: 'alarms',
        alarmsAllowedInDnd: true,
      );
      expect(alarmsOnly.mayBlockAlarms, isFalse);
      expect(alarmsOnly.needsUserWarningOrAction, isFalse);

      const totalSilenceNoAccess = DndStatus(
        isDndActive: true,
        interruptionFilter: 'none',
        alarmsAllowedInDnd: false,
        hasPolicyAccess: false,
      );
      expect(totalSilenceNoAccess.mayBlockAlarms, isTrue);
      expect(totalSilenceNoAccess.needsUserWarningOrAction, isTrue);

      const totalSilenceWithAccess = DndStatus(
        isDndActive: true,
        interruptionFilter: 'none',
        alarmsAllowedInDnd: false,
        hasPolicyAccess: true,
      );
      expect(totalSilenceWithAccess.mayBlockAlarms, isTrue);
      expect(totalSilenceWithAccess.needsUserWarningOrAction, isFalse);

      const priorityBlocked = DndStatus(
        isDndActive: true,
        interruptionFilter: 'priority',
        alarmsAllowedInDnd: false,
        hasPolicyAccess: false,
      );
      expect(priorityBlocked.mayBlockAlarms, isTrue);
      expect(priorityBlocked.needsUserWarningOrAction, isTrue);

      const priorityAllowed = DndStatus(
        isDndActive: true,
        interruptionFilter: 'priority',
        alarmsAllowedInDnd: true,
        hasPolicyAccess: false,
      );
      expect(priorityAllowed.mayBlockAlarms, isFalse);
      expect(priorityAllowed.needsUserWarningOrAction, isFalse);
    });

    test('IosAlarmStatus flags disabled notifications, sound, or timeSensitive', () {
      expect(const IosAlarmStatus().hasWarning, isFalse);
      expect(
        const IosAlarmStatus(notificationsAuthorized: false).hasWarning,
        isTrue,
      );
      expect(const IosAlarmStatus(soundEnabled: false).hasWarning, isTrue);
      expect(
        const IosAlarmStatus(timeSensitiveEnabled: false).hasWarning,
        isTrue,
      );
    });

    test('DndStatus detects muted alarm volume and notification status', () {
      const muted = DndStatus(
        alarmVolume: 0,
        alarmMaxVolume: 7,
        areNotificationsEnabled: false,
      );
      expect(muted.isAlarmVolumeMuted, isTrue);
      expect(muted.areNotificationsEnabled, isFalse);

      const audible = DndStatus(
        alarmVolume: 4,
        alarmMaxVolume: 7,
        areNotificationsEnabled: true,
      );
      expect(audible.isAlarmVolumeMuted, isFalse);

      final parsed = DndStatus.fromMap({
        'isDndActive': true,
        'interruptionFilter': 'none',
        'alarmsAllowedInDnd': false,
        'hasPolicyAccess': false,
        'areNotificationsEnabled': false,
        'alarmVolume': 0,
        'alarmMaxVolume': 7,
      });
      expect(parsed.isAlarmVolumeMuted, isTrue);
      expect(parsed.needsUserWarningOrAction, isTrue);
      expect(parsed.areNotificationsEnabled, isFalse);
    });
  });

  group('TimerProvider intention and DND lifecycle', () {
    late List<String> dndCalls;
    late List<Map<String, dynamic>> insertedRows;

    setUp(() {
      dndCalls = <String>[];
      insertedRows = <Map<String, dynamic>>[];
      SharedPreferences.setMockInitialValues({});
      databaseFactory = databaseFactorySqflitePlugin;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const bgChannel =
          MethodChannel('org.tipitakapali.ekatimer/background_settings');
      const sqfliteChannel = MethodChannel('com.tekartik.sqflite');
      const audioChannel = MethodChannel('xyz.luan/audioplayers');
      const audioGlobalChannel = MethodChannel('xyz.luan/audioplayers.global');
      const alarmChannel = MethodChannel('com.gdelataillade.alarm/api');

      messenger.setMockMethodCallHandler(bgChannel, (call) async {
        dndCalls.add(call.method);
        if (call.method == 'prepareDndForSession') return true;
        return null;
      });
      messenger.setMockMethodCallHandler(sqfliteChannel, (call) async {
        if (call.method == 'getDatabasesPath') return '/tmp';
        if (call.method == 'openDatabase') return {'id': 1};
        if (call.method == 'query') {
          final args = call.arguments as Map<dynamic, dynamic>?;
          final sql = (args?['sql'] as String? ?? '').toLowerCase();
          if (sql.contains('user_version')) {
            return {
              'columns': ['user_version'],
              'rows': [
                [2],
              ],
            };
          }
          return {'columns': <String>[], 'rows': <List<dynamic>>[]};
        }
        if (call.method == 'execute') return null;
        if (call.method == 'insert') {
          final args = call.arguments as Map<dynamic, dynamic>?;
          if (args != null) {
            insertedRows.add(Map<String, dynamic>.from(args));
          }
          return 1;
        }
        if (call.method == 'update') return 1;
        if (call.method == 'closeDatabase') return null;
        return null;
      });
      messenger.setMockMethodCallHandler(audioChannel, (call) async => null);
      messenger.setMockMethodCallHandler(
          audioGlobalChannel, (call) async => null);
      messenger.setMockMethodCallHandler(alarmChannel, (call) async => null);
    });

    tearDown(() {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
          const MethodChannel('org.tipitakapali.ekatimer/background_settings'),
          null);
      messenger.setMockMethodCallHandler(
          const MethodChannel('com.tekartik.sqflite'), null);
      messenger.setMockMethodCallHandler(
          const MethodChannel('xyz.luan/audioplayers'), null);
      messenger.setMockMethodCallHandler(
          const MethodChannel('xyz.luan/audioplayers.global'), null);
      messenger.setMockMethodCallHandler(
          const MethodChannel('com.gdelataillade.alarm/api'), null);
    });

    test('configure sets, trims, and clears sessionIntention', () async {
      final timer = TimerProvider();
      addTearDown(timer.dispose);

      timer.configure(
          mode: TimerMode.timed, durationMinutes: 25, intention: '  Metta  ');
      expect(timer.sessionIntention, 'Metta');
      expect(timer.durationMinutes, 25);

      timer.configure(intention: '   ');
      expect(timer.sessionIntention, isNull);

      timer.configure(intention: 'Calm');
      expect(timer.sessionIntention, 'Calm');
      timer.configure(clearIntention: true);
      expect(timer.sessionIntention, isNull);
      await Future<void>.delayed(Duration.zero);
    });

    test('hasPendingDndRestore stays true on reset(cancelAlarms: false) and clears on stopSounds', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      final timer = TimerProvider();
      addTearDown(timer.dispose);
      timer.startSound = 'none';
      timer.endSound = 'none';
      timer.startVibration = 'none';
      timer.endVibration = 'none';

      timer.configure(mode: TimerMode.timed, durationMinutes: 1, intention: 'Focus');
      await timer.startSession();
      expect(dndCalls, contains('prepareDndForSession'));

      // Complete naturally -> schedules 20s DND restore grace timer & saves intention
      await timer.stopSession(completed: true);
      expect(timer.hasPendingDndRestore, isTrue);
      expect(insertedRows, isNotEmpty);
      expect(insertedRows.last['arguments'], contains('Focus'));

      // CompleteScreen calls reset(cancelAlarms: false) -> must keep pending restore active
      timer.reset(cancelAlarms: false);
      expect(timer.hasPendingDndRestore, isTrue);

      // Tapping Back to Home calls stopSounds() -> clears pending restore & restores DND
      await timer.stopSounds();
      expect(timer.hasPendingDndRestore, isFalse);
      expect(dndCalls, contains('restoreDndAfterSession'));
    });
  });

  group('TranslationService completeness', () {
    test('all supported languages exist and match English keys & placeholders', () async {
      final translations = await TranslationService.loadTranslations();
      final expectedLocales = TranslationService.supportedLanguages.keys
          .where((k) => k != 'system')
          .toList();

      expect(translations.keys.toSet(), containsAll(expectedLocales));
      final enKeys = translations['en']!.keys.toSet();
      final baseRaw = await rootBundle.loadString(
        'assets/translations/translations_base.json',
      );
      final baseJson = json.decode(baseRaw) as Map<String, dynamic>;
      final baseEnKeys = (baseJson['en'] as Map<String, dynamic>).keys.toSet();
      expect(baseEnKeys, equals(enKeys));
      expect(
        enKeys,
        containsAll([
          'home.recent',
          'home.intentionLabel',
          'home.intentionHint',
          'editSession.intention',
          'editSession.intentionHint',
          'settings.showQuotes',
          'settings.showQuotesDesc',
          'stats.copyText',
          'stats.copyCsv',
          'stats.copiedCsv',
          'stats.exportCsv',
          'meditation.dimDontLock',
          'meditation.tapToWake',
          'common.done',
          'onboarding.settingsTitle',
          'onboarding.title',
          'onboarding.ios.title',
          'onboarding.notifications.title',
          'onboarding.battery.title',
          'onboarding.exactAlarm.title',
          'onboarding.dnd.title',
          'onboarding.skipForNow',
          'onboarding.ios.statusReady',
          'onboarding.ios.statusDisabled',
          'onboarding.openSetup',
          'notification.runningTitle',
          'notification.pausedTitle',
          'notification.endsAt',
          'notification.tapToReturn',
        ]),
      );
      expect(
        translations['en']!['home.intentionLabel'],
        'Give this meditation session a name',
      );
      expect(
        translations['en']!['editSession.intention'],
        'Session Task / Name',
      );
      final placeholderRegex = RegExp(r'\{(\w+)\}');

      for (final locale in expectedLocales) {
        final map = translations[locale]!;
        expect(
          map.keys.toSet(),
          equals(enKeys),
          reason: 'Locale $locale key mismatch with en',
        );
        for (final key in enKeys) {
          final val = map[key]!;
          expect(val.trim(), isNotEmpty, reason: '$locale.$key is empty');
          final enArgs = placeholderRegex
              .allMatches(translations['en']![key]!)
              .map((m) => m.group(1))
              .toSet();
          final locArgs = placeholderRegex
              .allMatches(val)
              .map((m) => m.group(1))
              .toSet();
          expect(
            locArgs,
            equals(enArgs),
            reason: '$locale.$key placeholder mismatch',
          );
        }
      }
    });
  });

  group('Optional quotes setting', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('AppSettings defaults showQuotes to false and supports copyWith', () {
      const defaults = AppSettings();
      expect(defaults.showQuotes, isFalse);

      final shown = defaults.copyWith(showQuotes: true);
      expect(shown.showQuotes, isTrue);

      final unchanged = shown.copyWith(locale: 'vi');
      expect(unchanged.showQuotes, isTrue);
      expect(unchanged.locale, 'vi');
    });

    test('PersistenceService & SettingsProvider persist showQuotes and preserve user quotes', () async {
      final initial = await PersistenceService.loadSettings();
      expect(initial.showQuotes, isFalse);

      final provider = SettingsProvider();
      addTearDown(provider.dispose);
      int notifyCount = 0;
      provider.addListener(() => notifyCount++);

      await provider.loadSettings();
      expect(provider.showQuotes, isFalse);

      await provider.setUserQuotes('["Mindful breath."]');
      await provider.setShowQuotes(true);
      expect(provider.showQuotes, isTrue);
      expect(notifyCount, greaterThanOrEqualTo(2));

      // Fresh provider reload picks up persisted true while retaining custom quotes
      final reloaded = SettingsProvider();
      addTearDown(reloaded.dispose);
      await reloaded.loadSettings();
      expect(reloaded.showQuotes, isTrue);
      expect(await reloaded.getUserQuotes(), '["Mindful breath."]');

      await reloaded.setShowQuotes(false);
      expect(reloaded.showQuotes, isFalse);
      final afterDisable = await PersistenceService.loadSettings();
      expect(afterDisable.showQuotes, isFalse);
    });
  });

  group('Onboarding setup persistence', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('PersistenceService defaults onboardingCompleted to false and persists true', () async {
      expect(await PersistenceService.isOnboardingCompleted(), isFalse);
      await PersistenceService.setOnboardingCompleted(true);
      expect(await PersistenceService.isOnboardingCompleted(), isTrue);
    });
  });

  group('Android background session notification', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        const MethodChannel('org.tipitakapali.ekatimer/background_settings'),
        (call) async => false,
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers'),
        (call) async => null,
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers.global'),
        (call) async => null,
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('com.gdelataillade.alarm/api'),
        (call) async => null,
      );
    });

    tearDown(() {
      NotificationService.testShowOngoingHandler = null;
      NotificationService.testCancelOngoingHandler = null;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        const MethodChannel('org.tipitakapali.ekatimer/background_settings'),
        null,
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers'),
        null,
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers.global'),
        null,
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('com.gdelataillade.alarm/api'),
        null,
      );
    });

    test('syncs countdown, count-up, paused, and idle states accurately', () async {
      final translations = await TranslationService.loadTranslations();
      final t = TranslationService(
        translations: translations,
        locale: 'en',
        child: const SizedBox.shrink(),
      );

      final shownCalls = <Map<String, dynamic>>[];
      var cancelCount = 0;

      NotificationService.testShowOngoingHandler = ({
        required String title,
        required String body,
        required bool usesChronometer,
        required bool countDown,
        required int? whenTimestampMs,
      }) async {
        shownCalls.add({
          'title': title,
          'body': body,
          'usesChronometer': usesChronometer,
          'countDown': countDown,
          'whenTimestampMs': whenTimestampMs,
        });
      };
      NotificationService.testCancelOngoingHandler = () async {
        cancelCount++;
      };

      final timer = TimerProvider();
      addTearDown(() {
        timer.reset();
        timer.dispose();
      });

      // Idle -> cancels, does not show
      await syncBackgroundSessionNotification(timerProvider: timer, t: t);
      expect(shownCalls, isEmpty);
      expect(cancelCount, 1);

      // Running Timed mode with intention -> live countdown chronometer
      timer.configure(
        mode: TimerMode.timed,
        durationMinutes: 30,
        intention: 'Breath awareness',
      );
      await timer.startSession();
      await syncBackgroundSessionNotification(
        timerProvider: timer,
        t: t,
        now: DateTime.now(),
      );
      expect(shownCalls.length, 1);
      expect(shownCalls.last['title'], 'Meditation in Progress · Breath awareness');
      expect(shownCalls.last['body'], contains('Ends at '));
      expect(shownCalls.last['body'], contains('Tap to return'));
      expect(shownCalls.last['usesChronometer'], isTrue);
      expect(shownCalls.last['countDown'], isTrue);
      expect(
        shownCalls.last['whenTimestampMs'],
        timer.endTime!.millisecondsSinceEpoch,
      );

      // Paused -> non-chronometer paused notification
      await timer.pauseSession();
      await syncBackgroundSessionNotification(timerProvider: timer, t: t);
      expect(shownCalls.length, 2);
      expect(shownCalls.last['title'], 'Meditation Paused · Breath awareness');
      expect(shownCalls.last['usesChronometer'], isFalse);

      // Unlimited running -> live count-up chronometer
      timer.reset();
      expect(cancelCount, greaterThanOrEqualTo(2));
      timer.configure(mode: TimerMode.unlimited);
      await timer.startSession();
      final fixedNow = DateTime.now();
      await syncBackgroundSessionNotification(
        timerProvider: timer,
        t: t,
        now: fixedNow,
      );
      expect(shownCalls.last['title'], 'Meditation in Progress');
      expect(shownCalls.last['usesChronometer'], isTrue);
      expect(shownCalls.last['countDown'], isFalse);
      expect(
        shownCalls.last['whenTimestampMs'],
        fixedNow.millisecondsSinceEpoch - (timer.elapsedSeconds * 1000),
      );
    });
  });

  group('iOS Live Activity lifecycle', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        const MethodChannel('org.tipitakapali.ekatimer/background_settings'),
        (call) async => false,
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers'),
        (call) async => null,
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers.global'),
        (call) async => null,
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('com.gdelataillade.alarm/api'),
        (call) async => null,
      );
    });

    tearDown(() {
      LiveActivityService.testStartOrUpdateHandler = null;
      LiveActivityService.testEndAllHandler = null;
      NotificationService.testShowOngoingHandler = null;
      NotificationService.testCancelOngoingHandler = null;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        const MethodChannel('org.tipitakapali.ekatimer/background_settings'),
        null,
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers'),
        null,
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers.global'),
        null,
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('com.gdelataillade.alarm/api'),
        null,
      );
    });

    test('starts, pauses, resumes, handles unlimited mode, and ends Live Activity', () async {
      final updates = <Map<String, dynamic>>[];
      var endCalls = 0;

      LiveActivityService.testStartOrUpdateHandler = ({
        required String sessionId,
        required bool isPaused,
        required bool isUnlimited,
        required int startTimeMs,
        required int? endTimeMs,
        required String pausedDisplayTime,
        required String title,
        required String subtitle,
        required String? intention,
      }) async {
        updates.add({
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
      };
      LiveActivityService.testEndAllHandler = () async {
        endCalls++;
      };

      final timer = TimerProvider();
      addTearDown(() {
        timer.reset();
        timer.dispose();
      });

      // Idle -> ends any lingering Live Activity
      await timer.syncLiveActivity();
      expect(updates, isEmpty);
      expect(endCalls, 1);

      // Start timed session with intention
      timer.configure(
        mode: TimerMode.timed,
        durationMinutes: 45,
        intention: 'Metta',
      );
      await timer.startSession();
      expect(updates.length, 1);
      expect(updates.last['isPaused'], isFalse);
      expect(updates.last['isUnlimited'], isFalse);
      expect(updates.last['endTimeMs'], timer.endTime!.millisecondsSinceEpoch);
      expect(updates.last['subtitle'], contains('Ends at '));
      expect(updates.last['intention'], 'Metta');

      // Pause -> updates Live Activity to paused state
      await timer.pauseSession();
      expect(updates.length, 2);
      expect(updates.last['isPaused'], isTrue);
      expect(updates.last['title'], 'Meditation Paused');

      // Resume -> updates Live Activity back to running with shifted endTime
      await timer.resumeSession();
      expect(updates.length, 3);
      expect(updates.last['isPaused'], isFalse);
      expect(updates.last['endTimeMs'], timer.endTime!.millisecondsSinceEpoch);

      // Reset -> ends Live Activity
      timer.reset();
      expect(endCalls, greaterThanOrEqualTo(2));

      // Unlimited session -> isUnlimited true, null endTimeMs
      timer.configure(mode: TimerMode.unlimited);
      await timer.startSession();
      expect(updates.last['isUnlimited'], isTrue);
      expect(updates.last['endTimeMs'], isNull);
      expect(updates.last['isPaused'], isFalse);
    });
  });
}
