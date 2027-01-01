import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ekatimer/models/meditation_session.dart';
import 'package:ekatimer/models/timer_mode.dart';
import 'package:ekatimer/providers/session_provider.dart';
import 'package:ekatimer/providers/settings_provider.dart';
import 'package:ekatimer/providers/timer_provider.dart';
import 'package:ekatimer/screens/alarm_help_screen.dart';
import 'package:ekatimer/screens/complete_screen.dart';
import 'package:ekatimer/screens/home_screen.dart';
import 'package:ekatimer/screens/meditation_screen.dart';
import 'package:ekatimer/screens/onboarding_setup_screen.dart';
import 'package:ekatimer/screens/settings_screen.dart';
import 'package:ekatimer/screens/stats_screen.dart';
import 'package:ekatimer/services/persistence_service.dart';
import 'package:ekatimer/services/translation_service.dart';
import 'package:ekatimer/theme/app_theme.dart';
import 'package:ekatimer/theme/colors.dart';
import 'package:ekatimer/widgets/edit_fixed_presets_dialog.dart';
import 'package:ekatimer/widgets/edit_session_dialog.dart';
import 'package:ekatimer/widgets/session_card.dart';

class FakeSessionProvider extends SessionProvider {
  final List<MeditationSession> _items;
  final List<WeeklyDataPoint>? _weeklyData;
  final List<MonthlyDataPoint>? _monthlyData;
  final List<YearlyDataPoint>? _yearlyData;
  MeditationSession? lastUpdated;
  String? lastDeletedId;

  FakeSessionProvider([
    List<MeditationSession>? initial,
    this._weeklyData,
    this._monthlyData,
    this._yearlyData,
  ]) : _items = List<MeditationSession>.from(initial ?? []);

  @override
  List<MeditationSession> get sessions => _items;

  @override
  bool get isLoading => false;

  @override
  int get totalSessions => _items.length;

  @override
  int get totalDurationSeconds =>
      _items.fold(0, (sum, s) => sum + s.durationSeconds);

  @override
  double get averageDurationSeconds =>
      _items.isEmpty ? 0.0 : totalDurationSeconds / _items.length;

  @override
  Future<void> loadSessions() async {
    notifyListeners();
  }

  @override
  Future<int?> getOldestSessionTimestamp() async {
    if (_items.isEmpty) return null;
    int minMs = _items.first.startTime.millisecondsSinceEpoch;
    for (final s in _items) {
      final ms = s.startTime.millisecondsSinceEpoch;
      if (ms < minMs) minMs = ms;
    }
    return minMs;
  }

  @override
  Future<void> updateSession(MeditationSession session) async {
    lastUpdated = session;
    final idx = _items.indexWhere((s) => s.id == session.id);
    if (idx != -1) {
      _items[idx] = session;
    }
    notifyListeners();
  }

  @override
  Future<void> deleteSession(String id) async {
    lastDeletedId = id;
    _items.removeWhere((s) => s.id == id);
    notifyListeners();
  }

  @override
  Future<List<WeeklyDataPoint>> getWeeklyData({int weeks = 8}) async =>
      _weeklyData ?? [WeeklyDataPoint(label: 'W1', durationSeconds: 600)];

  @override
  Future<List<MonthlyDataPoint>> getMonthlyData({int months = 12}) async =>
      _monthlyData ?? [MonthlyDataPoint(label: 'Nov', durationSeconds: 600)];

  @override
  Future<List<YearlyDataPoint>> getYearlyData() async =>
      _yearlyData ?? [YearlyDataPoint(label: '2026', durationSeconds: 600)];
}

Future<Widget> _wrapApp({
  required Widget child,
  required Map<String, Map<String, String>> translations,
  SettingsProvider? settingsProvider,
  SessionProvider? sessionProvider,
  TimerProvider? timerProvider,
  ThemeMode themeMode = ThemeMode.light,
  String locale = 'en',
}) async {
  final settings = settingsProvider ?? SettingsProvider();
  final sessions = sessionProvider ?? FakeSessionProvider();
  final timer = timerProvider ?? TimerProvider();

  return MultiProvider(
    providers: [
      ChangeNotifierProvider<SettingsProvider>.value(value: settings),
      ChangeNotifierProvider<SessionProvider>.value(value: sessions),
      ChangeNotifierProvider<TimerProvider>.value(value: timer),
    ],
    child: TranslationService(
      translations: translations,
      locale: locale,
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: themeMode,
        home: child,
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Map<String, Map<String, String>> translations;

  setUpAll(() async {
    translations = await TranslationService.loadTranslations();
    await rootBundle.loadString('assets/quotes/quotes.json');
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('HomeScreen Presets, Granular Picker & Intention', () {
    testWidgets('Presets have larger high-contrast text in dark mode', (tester) async {
      final settings = SettingsProvider();
      addTearDown(settings.dispose);
      await settings.setThemeMode('dark');

      await tester.pumpWidget(
        await _wrapApp(
          child: const MeditationHomeScreen(),
          translations: translations,
          settingsProvider: settings,
          themeMode: ThemeMode.dark,
        ),
      );
      await tester.pumpAndSettle();

      // Default selected is 15 (first recent duration); unselected preset "2h" has high-contrast bright text
      final text2h = tester.widget<Text>(find.text('2h').first);
      expect(text2h.style?.fontSize, greaterThanOrEqualTo(16));
      expect(text2h.style?.color, isNot(equals(AppColors.textSecondaryLight)));
      expect(text2h.style!.color!.computeLuminance(), greaterThan(0.7));

      // Tap "1h" preset to select it; selected preset uses dark foreground on bright primaryDark background
      await tester.tap(find.text('1h').first);
      await tester.pumpAndSettle();

      final text1h = tester.widget<Text>(find.text('1h').first);
      expect(text1h.style?.fontSize, greaterThanOrEqualTo(16));
      expect(text1h.style?.color, equals(AppColors.onPrimaryDark));
    });

    testWidgets('User can add a new preset via prominent Add button', (tester) async {
      await tester.pumpWidget(
        await _wrapApp(
          child: const MeditationHomeScreen(),
          translations: translations,
        ),
      );
      await tester.pumpAndSettle();

      final addButton = find.byKey(const ValueKey('home_add_preset_button'));
      expect(addButton, findsOneWidget);
      final addRect = tester.getRect(addButton);
      expect(addRect.height, greaterThanOrEqualTo(46));
      expect(addRect.width, greaterThanOrEqualTo(140));

      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();

      // AddPresetDialog has Hours and Minutes fields inside AlertDialog
      final dialogFields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(dialogFields.at(0), '0');
      await tester.enterText(dialogFields.at(1), '25');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('25 m'), findsWidgets);
    });

    testWidgets('EditFixedPresetsDialog allows adding and removing presets', (tester) async {
      List<int>? savedResult;

      await tester.pumpWidget(
        await _wrapApp(
          translations: translations,
          child: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  savedResult = await showDialog<List<int>>(
                    context: context,
                    builder: (_) => const EditFixedPresetsDialog(
                      currentOptions: [60, 90, 120, 180],
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      // Add a 5th preset row
      await tester.tap(find.text('Add Preset'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNWidgets(5));

      // Delete the 2nd row
      await tester.tap(find.byIcon(Icons.delete_outline_rounded).at(1));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNWidgets(4));

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(savedResult, [60, 120, 180, 45]);
    });

    testWidgets('Slider is completely removed in Timed mode and presets/recent select durations', (tester) async {
      await tester.pumpWidget(
        await _wrapApp(
          child: const MeditationHomeScreen(),
          translations: translations,
        ),
      );
      await tester.pumpAndSettle();

      // No linear slider, wheel picker, or granular scrubber bar
      expect(find.byType(Slider), findsNothing);
      expect(find.byType(ListWheelScrollView), findsNothing);
      expect(find.byKey(const ValueKey('granular_duration_bar')), findsNothing);
      expect(find.byKey(const ValueKey('granular_duration_scrubber')), findsNothing);
      expect(find.byIcon(Icons.dialpad_rounded), findsNothing);
      expect(find.text('-5'), findsNothing);
      expect(find.text('-1'), findsNothing);
      expect(find.text('+1'), findsNothing);
      expect(find.text('+5'), findsNothing);

      // Selecting a preset or recent chip updates the Play button duration
      await tester.tap(find.text('2h').first);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('home_start_button')),
          matching: find.text('2h'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('30 m').first);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('home_start_button')),
          matching: find.text('30 m'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('End At hour and minute wheels scroll endlessly across boundaries', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        await _wrapApp(
          child: const MeditationHomeScreen(),
          translations: translations,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('End At'));
      await tester.pumpAndSettle();

      final hourWheelFinder = find.byKey(const ValueKey('end_at_hour_wheel'));
      final minuteWheelFinder = find.byKey(const ValueKey('end_at_minute_wheel'));
      expect(hourWheelFinder, findsOneWidget);
      expect(minuteWheelFinder, findsOneWidget);

      final hourWheel = tester.widget<ListWheelScrollView>(hourWheelFinder);
      final minuteWheel = tester.widget<ListWheelScrollView>(minuteWheelFinder);
      expect(hourWheel.childDelegate, isA<ListWheelChildLoopingListDelegate>());
      expect(minuteWheel.childDelegate, isA<ListWheelChildLoopingListDelegate>());

      final hourCtrl = hourWheel.controller! as FixedExtentScrollController;
      final minuteCtrl = minuteWheel.controller! as FixedExtentScrollController;

      // Hour: jump to 23, scroll forward past 23 -> 0 (12:xx AM)
      hourCtrl.jumpToItem(23);
      minuteCtrl.jumpToItem(0);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('home_start_button')),
          matching: find.text('Until 11:00 PM'),
        ),
        findsOneWidget,
      );

      await tester.drag(hourWheelFinder, const Offset(0, -48));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('home_start_button')),
          matching: find.text('Until 12:00 AM'),
        ),
        findsOneWidget,
      );

      // Hour: scroll backward from 00 -> 23 (11:00 PM)
      await tester.drag(hourWheelFinder, const Offset(0, 48));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('home_start_button')),
          matching: find.text('Until 11:00 PM'),
        ),
        findsOneWidget,
      );

      // Minute: jump to 59, scroll forward past 59 -> 0 (11:00 PM)
      minuteCtrl.jumpToItem(59);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('home_start_button')),
          matching: find.text('Until 11:59 PM'),
        ),
        findsOneWidget,
      );

      await tester.drag(minuteWheelFinder, const Offset(0, -48));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('home_start_button')),
          matching: find.text('Until 11:00 PM'),
        ),
        findsOneWidget,
      );

      // Minute: scroll backward from 0 -> 59 again
      await tester.drag(minuteWheelFinder, const Offset(0, 48));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('home_start_button')),
          matching: find.text('Until 11:59 PM'),
        ),
        findsOneWidget,
      );

      // Negative and multi-revolution indices still wrap cleanly via modulo
      hourCtrl.jumpToItem(-1);
      minuteCtrl.jumpToItem(125);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('home_start_button')),
          matching: find.text('Until 11:05 PM'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Optional session name field sits under Play button with centered label', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        await _wrapApp(
          child: const MeditationHomeScreen(),
          translations: translations,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('What are you sitting for? (optional)'), findsNothing);
      expect(find.text('Meditation session task / name:'), findsNothing);
      final labelFinder = find.byKey(const ValueKey('home_intention_label'));
      final fieldFinder = find.byKey(const ValueKey('home_intention_field'));
      final playFinder = find.byKey(const ValueKey('home_start_button'));
      expect(labelFinder, findsOneWidget);
      expect(fieldFinder, findsOneWidget);
      expect(playFinder, findsOneWidget);
      expect(find.text('Give this meditation session a name'), findsOneWidget);
      expect(find.text('Optional'), findsOneWidget);

      final labelWidget = tester.widget<Text>(labelFinder);
      expect(labelWidget.textAlign, TextAlign.center);

      // Verify field and its centered label sit strictly below the Play button
      final playRect = tester.getRect(playFinder);
      final labelRect = tester.getRect(labelFinder);
      final fieldRect = tester.getRect(fieldFinder);
      expect(labelRect.top, greaterThanOrEqualTo(playRect.bottom + 12));
      expect((labelRect.center.dx - 390 / 2).abs(), lessThanOrEqualTo(4.0));
      expect(fieldRect.top, greaterThan(labelRect.bottom));
      expect(fieldRect.height, greaterThanOrEqualTo(44));

      await tester.enterText(fieldFinder, 'Breath & equanimity');
      await tester.pump();
      expect(find.text('Breath & equanimity'), findsOneWidget);

      // Clear button clears the entered session name
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      expect(find.text('Breath & equanimity'), findsNothing);
    });

    testWidgets('HomeScreen layout keeps comfortable spacing and bigger Add button with 7 presets in dark mode', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
      addTearDown(tester.view.reset);

      SharedPreferences.setMockInitialValues({
        'fixed_hour_presets': '60,90,120,180,722,1403,1104',
        'recent_durations': '1403,600,15,30',
      });

      final settings = SettingsProvider();
      addTearDown(settings.dispose);
      await settings.setThemeMode('dark');

      await tester.pumpWidget(
        await _wrapApp(
          child: const MeditationHomeScreen(),
          translations: translations,
          settingsProvider: settings,
          themeMode: ThemeMode.dark,
        ),
      );
      await tester.pumpAndSettle();

      final editBtnRect = tester.getRect(
        find.byKey(const ValueKey('home_edit_presets_btn')),
      );
      final presetsWrapRect = tester.getRect(
        find.byKey(const ValueKey('home_presets_wrap')),
      );
      final addBtnRect = tester.getRect(
        find.byKey(const ValueKey('home_add_preset_button')),
      );
      final recentWrapRect = tester.getRect(
        find.byKey(const ValueKey('home_recent_wrap')),
      );
      final playRect = tester.getRect(
        find.byKey(const ValueKey('home_start_button')),
      );
      final labelRect = tester.getRect(
        find.byKey(const ValueKey('home_intention_label')),
      );
      final fieldRect = tester.getRect(
        find.byKey(const ValueKey('home_intention_field')),
      );

      // Vertical hierarchy & generous separation between sections
      expect(editBtnRect.height, greaterThanOrEqualTo(30));
      expect(presetsWrapRect.top - editBtnRect.bottom, greaterThanOrEqualTo(8));
      expect(addBtnRect.top - presetsWrapRect.bottom, greaterThanOrEqualTo(8));
      expect(addBtnRect.height, greaterThanOrEqualTo(46));
      expect(addBtnRect.width, greaterThanOrEqualTo(140));
      expect(find.text('Recent'), findsOneWidget);
      expect(recentWrapRect.top - addBtnRect.bottom, greaterThanOrEqualTo(20));
      expect(playRect.top - recentWrapRect.bottom, greaterThanOrEqualTo(12));
      expect(labelRect.top - playRect.bottom, greaterThanOrEqualTo(12));
      expect(fieldRect.bottom, lessThanOrEqualTo(844 - 34));

      // Preset chips have >=42px tap height and >=10px spacing between neighbors
      final preset1hRect = tester.getRect(
        find.descendant(
          of: find.byKey(const ValueKey('home_presets_wrap')),
          matching: find.ancestor(
            of: find.text('1h'),
            matching: find.byType(InkWell),
          ),
        ),
      );
      final preset1h30Rect = tester.getRect(
        find.descendant(
          of: find.byKey(const ValueKey('home_presets_wrap')),
          matching: find.ancestor(
            of: find.text('1h 30m'),
            matching: find.byType(InkWell),
          ),
        ),
      );
      expect(preset1hRect.height, greaterThanOrEqualTo(42));
      expect(preset1h30Rect.left - preset1hRect.right, greaterThanOrEqualTo(10));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Custom presets > 600m (e.g. 23h 23m) can be selected without clamping to 10h', (tester) async {
      SharedPreferences.setMockInitialValues({
        'fixed_hour_presets': '60,90,1403',
        'recent_durations': '1403,600,15,30',
      });

      await tester.pumpWidget(
        await _wrapApp(
          child: const MeditationHomeScreen(),
          translations: translations,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('23h 23m').first);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('home_start_button')),
          matching: find.text('23h 23m'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('HomeScreen handles soft keyboard open when editing session task/name without overflow', (tester) async {
      addTearDown(tester.view.reset);
      for (final size in [const Size(390, 844), const Size(320, 568)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        tester.view.padding = const FakeViewPadding(top: 24, bottom: 20);
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);

        await tester.pumpWidget(
          await _wrapApp(
            child: MeditationHomeScreen(key: UniqueKey()),
            translations: translations,
          ),
        );
        await tester.pumpAndSettle();

        final fieldFinder = find.byKey(const ValueKey('home_intention_field'));
        await tester.ensureVisible(fieldFinder);
        await tester.enterText(fieldFinder, 'Evening metta');
        await tester.pumpAndSettle();

        expect(find.text('Evening metta'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('StatsScreen Sessions Range Bug & Calendar Mode', () {
    testWidgets('Shows empty-range message instead of "No sessions yet" when older sessions exist', (tester) async {
      final oldDate = DateTime.now().subtract(const Duration(days: 15));
      final oldSession = MeditationSession(
        id: 'old-session-1',
        startTime: DateTime(oldDate.year, oldDate.month, oldDate.day, 7, 0),
        endTime: DateTime(oldDate.year, oldDate.month, oldDate.day, 8, 0),
        durationSeconds: 3600,
        completed: true,
        intention: 'Morning mindfulness',
        rating: 5,
      );
      final fakeProvider = FakeSessionProvider([oldSession]);

      await tester.pumpWidget(
        await _wrapApp(
          child: const StatsScreen(),
          translations: translations,
          sessionProvider: fakeProvider,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Sessions'));
      await tester.pumpAndSettle();

      // Must NOT falsely say "No sessions yet"
      expect(find.text('No sessions yet'), findsNothing);
      // Must explain range is empty and provide Show All button + action bar
      expect(find.text('No sessions in this date range'), findsOneWidget);
      expect(find.text('Show All Sessions'), findsOneWidget);

      // Tapping Show All Sessions reveals the 15-day-old session with intention
      await tester.tap(find.text('Show All Sessions'));
      await tester.pumpAndSettle();

      expect(find.text('Morning mindfulness'), findsOneWidget);
      expect(find.byType(SessionCard), findsOneWidget);
    });

    testWidgets('Shows "No sessions yet" only when DB truly has zero sessions', (tester) async {
      final emptyProvider = FakeSessionProvider([]);

      await tester.pumpWidget(
        await _wrapApp(
          child: const StatsScreen(),
          translations: translations,
          sessionProvider: emptyProvider,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Sessions'));
      await tester.pumpAndSettle();

      expect(find.text('No sessions yet'), findsOneWidget);
    });

    testWidgets('Sessions tab supports Copy as CSV, Copy as Text, and Export CSV button without overflow', (tester) async {
      String? copiedText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copiedText = (call.arguments as Map<dynamic, dynamic>)['text'] as String?;
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final now = DateTime.now();
      final s1 = MeditationSession(
        id: 'csv-export-1',
        startTime: DateTime(now.year, now.month, now.day, 7, 0),
        endTime: DateTime(now.year, now.month, now.day, 7, 30),
        durationSeconds: 1800,
        targetDurationSeconds: 1800,
        completed: true,
        intention: 'Too la so',
        rating: 5,
        notes: 'Good night',
      );
      final provider = FakeSessionProvider([s1]);

      await tester.pumpWidget(
        await _wrapApp(
          child: const StatsScreen(),
          translations: translations,
          sessionProvider: provider,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Sessions'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('stats_export_csv_btn')), findsOneWidget);
      expect(find.text('Export CSV'), findsOneWidget);
      expect(find.byKey(const ValueKey('stats_copy_menu_btn')), findsOneWidget);

      // Copy as CSV
      await tester.tap(find.byKey(const ValueKey('stats_copy_menu_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy as CSV'));
      await tester.pumpAndSettle();

      expect(copiedText, isNotNull);
      expect(
        copiedText,
        startsWith(
          'startTime,endTime,durationSeconds,targetDurationSeconds,timerMode,completed,notes,intention,rating',
        ),
      );
      expect(copiedText, isNot(contains('csv-export-1')));
      expect(copiedText, contains('1800'));
      expect(copiedText, contains('Good night'));
      expect(copiedText, contains('Too la so'));
      expect(copiedText, contains(',5'));
      expect(find.text('CSV copied to clipboard'), findsOneWidget);

      // Copy as Text still works
      await tester.tap(find.byKey(const ValueKey('stats_copy_menu_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy as Text'));
      await tester.pumpAndSettle();
      expect(copiedText, contains('[★5/5]'));
      expect(copiedText, contains('(Too la so)'));

      // Narrow 320px + 1.8x font scale wraps action bar with zero overflow
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 568),
            textScaler: TextScaler.linear(1.8),
          ),
          child: await _wrapApp(
            child: const StatsScreen(),
            translations: translations,
            sessionProvider: provider,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Sessions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sessions'));
      await tester.pumpAndSettle();
      expect(find.text('Export CSV'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Calendar mode renders month grid and shows sessions for tapped day', (tester) async {
      final now = DateTime.now();
      final dayInCurrentMonth = now.day > 1 ? 1 : now.day;
      final session = MeditationSession(
        id: 'cal-1',
        startTime: DateTime(now.year, now.month, dayInCurrentMonth, 8, 0),
        durationSeconds: 2700, // 45m
        completed: true,
        intention: 'Calm abiding',
        rating: 4,
      );
      final provider = FakeSessionProvider([session]);

      await tester.pumpWidget(
        await _wrapApp(
          child: const StatsScreen(),
          translations: translations,
          sessionProvider: provider,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Calendar'));
      await tester.pumpAndSettle();

      // Weekday header Mon..Sun should render
      expect(find.text('Mon'), findsOneWidget);
      expect(find.text('Sun'), findsOneWidget);
      // Cell shows 45m duration badge (also in month total summary)
      expect(find.text('45m'), findsNWidgets(2));

      // Tap day cell and check session card appears below calendar
      await tester.tap(
        find.byKey(
          ValueKey('calendar_day_${now.year}_${now.month}_$dayInCurrentMonth'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Calm abiding'));
      expect(find.text('Calm abiding'), findsOneWidget);
      expect(find.byType(SessionCard), findsOneWidget);
    });

    testWidgets('Calendar mode navigates to previous month and jumps back to Today', (tester) async {
      final now = DateTime.now();
      final prevMonth = DateTime(now.year, now.month - 1, 10, 9, 0);
      final prevSession = MeditationSession(
        id: 'cal-prev',
        startTime: prevMonth,
        durationSeconds: 3600,
        completed: true,
        intention: 'Previous month sit',
      );
      final provider = FakeSessionProvider([prevSession]);

      await tester.pumpWidget(
        await _wrapApp(
          child: const StatsScreen(),
          translations: translations,
          sessionProvider: provider,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Calendar'));
      await tester.pumpAndSettle();

      // Current month has 0 sessions; navigate to previous month
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(
          ValueKey('calendar_day_${prevMonth.year}_${prevMonth.month}_10'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Previous month sit'));
      expect(find.text('Previous month sit'), findsOneWidget);

      // Jump back to current month with Today button
      await tester.ensureVisible(find.text('Today'));
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      expect(find.text('No sessions on this day'), findsOneWidget);
    });

    testWidgets('Weekly, Monthly, and Yearly tabs use larger readable font sizes and breakdown cards without overflow', (tester) async {
      final weekly = [
        for (int i = 1; i <= 8; i++)
          WeeklyDataPoint(label: 'W$i', durationSeconds: i == 8 ? 5400 : 1800),
      ];
      final monthly = [
        for (final m in const [
          'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
          'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
        ])
          MonthlyDataPoint(label: m, durationSeconds: m == 'Dec' ? 7200 : 900),
      ];
      final yearly = [
        YearlyDataPoint(label: '2026', durationSeconds: 18000),
        YearlyDataPoint(label: '2025', durationSeconds: 3600),
        YearlyDataPoint(label: '2024', durationSeconds: 0),
      ];

      final provider = FakeSessionProvider(const [], weekly, monthly, yearly);
      final settings = SettingsProvider();
      addTearDown(settings.dispose);
      await settings.setThemeMode('dark');

      Future<void> verifyTab({
        required String tabLabel,
        required Key chartKey,
        required Key breakdownKey,
        required String sampleLabel,
        required String sampleDuration,
      }) async {
        final tabFinder = find.text(tabLabel);
        await tester.ensureVisible(tabFinder);
        await tester.pumpAndSettle();
        await tester.tap(tabFinder);
        await tester.pumpAndSettle();

        final chartFinder = find.byKey(chartKey);
        final breakdownFinder = find.byKey(breakdownKey);
        expect(chartFinder, findsOneWidget);
        expect(breakdownFinder, findsOneWidget);

        final chartAxisText = tester.widget<Text>(
          find.descendant(
            of: chartFinder,
            matching: find.text(sampleLabel),
          ).first,
        );
        expect(chartAxisText.style?.fontSize, greaterThanOrEqualTo(14));

        final chartValueText = tester.widget<Text>(
          find.descendant(
            of: chartFinder,
            matching: find.text(sampleDuration),
          ).first,
        );
        expect(chartValueText.style?.fontSize, greaterThanOrEqualTo(13));

        final breakdownLabelText = tester.widget<Text>(
          find.descendant(
            of: breakdownFinder,
            matching: find.text(sampleLabel),
          ).first,
        );
        expect(breakdownLabelText.style?.fontSize, greaterThanOrEqualTo(17));
        expect(tester.takeException(), isNull);
      }

      // Standard phone size
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        await _wrapApp(
          child: const StatsScreen(),
          translations: translations,
          sessionProvider: provider,
          settingsProvider: settings,
          themeMode: ThemeMode.dark,
        ),
      );
      await tester.pumpAndSettle();

      await verifyTab(
        tabLabel: 'Weekly',
        chartKey: const ValueKey('stats_weekly_chart'),
        breakdownKey: const ValueKey('stats_weekly_breakdown'),
        sampleLabel: 'W8',
        sampleDuration: '1h 30m',
      );
      await verifyTab(
        tabLabel: 'Monthly',
        chartKey: const ValueKey('stats_monthly_chart'),
        breakdownKey: const ValueKey('stats_monthly_breakdown'),
        sampleLabel: 'Dec',
        sampleDuration: '2h',
      );
      await verifyTab(
        tabLabel: 'Yearly',
        chartKey: const ValueKey('stats_yearly_chart'),
        breakdownKey: const ValueKey('stats_yearly_breakdown'),
        sampleLabel: '2026',
        sampleDuration: '5h',
      );

      // Narrow 320px + 1.8x font scale across Weekly, Monthly, Yearly
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 568),
            textScaler: TextScaler.linear(1.8),
          ),
          child: await _wrapApp(
            child: const StatsScreen(),
            translations: translations,
            sessionProvider: provider,
            settingsProvider: settings,
            themeMode: ThemeMode.dark,
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (final tab in const ['Weekly', 'Monthly', 'Yearly']) {
        final tabFinder = find.text(tab);
        await tester.ensureVisible(tabFinder);
        await tester.pumpAndSettle();
        await tester.tap(tabFinder);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      // Light mode Monthly uses high-contrast AppColors.secondary instead of pale primaryLight
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      final lightSettings = SettingsProvider();
      addTearDown(lightSettings.dispose);
      await lightSettings.setThemeMode('light');
      await tester.pumpWidget(
        await _wrapApp(
          child: const StatsScreen(),
          translations: translations,
          sessionProvider: provider,
          settingsProvider: lightSettings,
          themeMode: ThemeMode.light,
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Monthly'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Monthly'));
      await tester.pumpAndSettle();
      final monthlyValueText = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('stats_monthly_breakdown')),
          matching: find.text('2h'),
        ).first,
      );
      expect(monthlyValueText.style?.color, AppColors.secondary);
      expect(monthlyValueText.style?.color, isNot(AppColors.primaryLight));
    });
  });

  group('AlarmHelpScreen', () {
    testWidgets('AlarmHelpScreen renders cleanly in dark mode', (tester) async {
      final settings = SettingsProvider();
      addTearDown(settings.dispose);
      await settings.setThemeMode('dark');

      await tester.pumpWidget(
        await _wrapApp(
          child: const AlarmHelpScreen(),
          translations: translations,
          settingsProvider: settings,
          themeMode: ThemeMode.dark,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Alarm Troubleshooting'), findsOneWidget);
      expect(find.text('Check Volume & Do Not Disturb'), findsOneWidget);
    });
  });

  group('CompleteScreen Rating & EditSessionDialog', () {
    testWidgets('CompleteScreen displays intention and saves/clears star rating', (tester) async {
      final session = MeditationSession(
        id: 'comp-1',
        startTime: DateTime.now().subtract(const Duration(minutes: 30)),
        durationSeconds: 1800,
        completed: true,
        intention: 'Gratitude',
      );
      final provider = FakeSessionProvider([session]);

      await tester.pumpWidget(
        await _wrapApp(
          child: const CompleteScreen(
            durationSeconds: 1800,
            isTimedOut: true,
            sessionId: 'comp-1',
          ),
          translations: translations,
          sessionProvider: provider,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Gratitude'), findsOneWidget);
      expect(find.text('Rate this session (optional)'), findsOneWidget);

      // Tap 4th star
      final fourthStar = find.byIcon(Icons.star_border_rounded).at(3);
      await tester.ensureVisible(fourthStar);
      await tester.tap(fourthStar);
      await tester.pumpAndSettle();

      expect(provider.lastUpdated?.rating, 4);
      expect(find.text('Rated 4/5'), findsOneWidget);

      // Tap 4th star again to clear rating
      final filledFourthStar = find.byIcon(Icons.star_rounded).at(3);
      await tester.tap(filledFourthStar);
      await tester.pumpAndSettle();

      expect(provider.lastUpdated?.rating, isNull);
      expect(find.text('Rate this session (optional)'), findsOneWidget);
    });

    testWidgets('EditSessionDialog edits and clears intention, rating, and notes', (tester) async {
      final session = MeditationSession(
        id: 'edit-1',
        startTime: DateTime(2026, 11, 10, 7, 0),
        durationSeconds: 1800,
        intention: 'Old intention',
        rating: 3,
        notes: 'Old note',
      );
      MeditationSession? result;

      await tester.pumpWidget(
        await _wrapApp(
          translations: translations,
          child: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  result = await showEditSessionDialog(context, session);
                },
                child: const Text('Edit'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();

      expect(find.text('Session Task / Name'), findsOneWidget);
      expect(
        find.text('Meditation session task / name (optional)'),
        findsOneWidget,
      );

      // Clear intention, notes, and rating
      await tester.enterText(
        find.widgetWithText(TextField, 'Old intention'),
        '',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Old note'),
        '',
      );
      await tester.ensureVisible(find.text('Clear'));
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Save'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.intention, isNull);
      expect(result!.rating, isNull);
      expect(result!.notes, isNull);
    });
  });

  group('Regression tests for edge cases & layout', () {
    testWidgets('AddPresetDialog validates empty/zero duration and saves valid entry', (tester) async {
      await tester.pumpWidget(
        await _wrapApp(
          child: const MeditationHomeScreen(),
          translations: translations,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('home_add_preset_button')));
      await tester.pumpAndSettle();

      // Saving empty fields shows fillAll error
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Please fill in all fields.'), findsOneWidget);

      // Entering 0h 0m shows invalidRange error
      final dialogFields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(dialogFields.at(0), '0');
      await tester.enterText(dialogFields.at(1), '0');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Each value must be a number between 1 and 100800.'), findsOneWidget);

      // Valid duration saves via Done and creates preset chip
      await tester.enterText(dialogFields.at(0), '1');
      await tester.enterText(dialogFields.at(1), '23');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('1h 23m'), findsWidgets);
    });

    testWidgets('EditFixedPresetsDialog deduplicates presets and handles focused deletion', (tester) async {
      List<int>? savedResult;

      await tester.pumpWidget(
        await _wrapApp(
          translations: translations,
          child: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  savedResult = await showDialog<List<int>>(
                    context: context,
                    builder: (_) => const EditFixedPresetsDialog(
                      currentOptions: [60, 90, 120, 180],
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      // Enter duplicate 60 into 2nd row while focused, then delete 2nd row
      await tester.tap(find.byType(TextField).at(1));
      await tester.enterText(find.byType(TextField).at(1), '60');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.delete_outline_rounded).at(1));
      await tester.pumpAndSettle();

      // Add two rows: first gets 45, second gets 25 (no duplicate 45)
      await tester.tap(find.text('Add Preset'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add Preset'));
      await tester.pumpAndSettle();

      // Also change the last row to duplicate 60 and save -> deduplicated
      await tester.enterText(find.byType(TextField).last, '60');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(savedResult, [60, 120, 180, 45]);
    });

    testWidgets('StatsScreen date picker does not crash when oldest session is today', (tester) async {
      final now = DateTime.now();
      final todaySession = MeditationSession(
        id: 'today-1',
        startTime: DateTime(now.year, now.month, now.day, 8, 0),
        durationSeconds: 1800,
      );
      final provider = FakeSessionProvider([todaySession]);

      await tester.pumpWidget(
        await _wrapApp(
          child: const StatsScreen(),
          translations: translations,
          sessionProvider: provider,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Sessions'));
      await tester.pumpAndSettle();

      // Tapping From date chip (default 6 days ago < today oldestDate) must clamp safely
      await tester.tap(find.textContaining('From: '));
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    });

    testWidgets('StatsScreen Calendar renders without overflow under 1.8x font scale', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final now = DateTime.now();
      final session = MeditationSession(
        id: 'scale-1',
        startTime: DateTime(now.year, now.month, now.day, 7, 0),
        durationSeconds: 3600,
      );
      final provider = FakeSessionProvider([session]);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 640),
            textScaler: TextScaler.linear(1.8),
          ),
          child: await _wrapApp(
            child: const StatsScreen(),
            translations: translations,
            sessionProvider: provider,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Calendar'));
      await tester.tap(find.text('Calendar'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });

    testWidgets('CompleteScreen and EditSessionDialog fit 320px narrow screen with no overflow', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final session = MeditationSession(
        id: 'narrow-1',
        startTime: DateTime(2026, 11, 10, 7, 0),
        durationSeconds: 1800,
        completed: false,
        intention: 'Peace',
        rating: 4,
      );
      final provider = FakeSessionProvider([session]);

      await tester.pumpWidget(
        await _wrapApp(
          child: const CompleteScreen(
            durationSeconds: 1800,
            isTimedOut: false,
            sessionId: 'narrow-1',
          ),
          translations: translations,
          sessionProvider: provider,
          themeMode: ThemeMode.dark,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Session Ended Early'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Open EditSessionDialog with rating set (Clear button visible) on 320px screen
      await tester.ensureVisible(find.text('Edit Session Record'));
      await tester.tap(find.text('Edit Session Record'));
      await tester.pumpAndSettle();

      expect(find.text('Clear'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('MeditationScreen displays sessionIntention badge', (tester) async {
      final timer = TimerProvider();
      addTearDown(timer.dispose);
      timer.configure(
        mode: TimerMode.timed,
        durationMinutes: 15,
        intention: 'Equanimity',
      );

      await tester.pumpWidget(
        await _wrapApp(
          child: const MeditationScreen(),
          translations: translations,
          timerProvider: timer,
        ),
      );
      await tester.pump();

      expect(find.text('Equanimity'), findsOneWidget);
    });

    testWidgets('MeditationScreen auto-dim overlay shows do-not-lock text above icon and power-button guidance below without overflow', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final timer = TimerProvider();
      addTearDown(timer.dispose);
      timer.configure(
        mode: TimerMode.timed,
        durationMinutes: 15,
      );

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 568),
            textScaler: TextScaler.linear(1.8),
          ),
          child: await _wrapApp(
            child: const MeditationScreen(),
            translations: translations,
            timerProvider: timer,
          ),
        ),
      );
      await tester.pump();

      final titleFinder = find.byKey(const ValueKey('meditation_dim_title'));
      final iconFinder = find.byKey(const ValueKey('meditation_dim_icon'));
      final subtitleFinder = find.byKey(const ValueKey('meditation_dim_subtitle'));

      expect(titleFinder, findsOneWidget);
      expect(iconFinder, findsOneWidget);
      expect(subtitleFinder, findsOneWidget);
      expect(find.text('Do not lock the screen yourself'), findsOneWidget);
      expect(
        find.text(
          "Do not press the power button.\nThe screen will turn off after your device's Auto-Lock timeout.",
        ),
        findsOneWidget,
      );

      final titleRect = tester.getRect(titleFinder);
      final iconRect = tester.getRect(iconFinder);
      final subtitleRect = tester.getRect(subtitleFinder);
      expect(titleRect.bottom, lessThan(iconRect.top));
      expect(iconRect.bottom, lessThan(subtitleRect.top));
      expect(tester.takeException(), isNull);

      // Verify dim / auto-dim system status bar styles darken even in Light Mode
      final autoDimStyle = meditationOverlayStyle(
        isDark: false,
        isAutoDimmed: true,
        showDimOverlay: false,
      );
      expect(autoDimStyle.statusBarColor, Colors.black);
      expect(autoDimStyle.statusBarIconBrightness, Brightness.light);
      expect(autoDimStyle.systemNavigationBarColor, Colors.black);
      expect(autoDimStyle.systemStatusBarContrastEnforced, isFalse);

      final dimStyle = meditationOverlayStyle(
        isDark: false,
        isAutoDimmed: false,
        showDimOverlay: true,
      );
      expect(dimStyle.statusBarColor, const Color(0x73000000));
      expect(dimStyle.statusBarIconBrightness, Brightness.light);
    });

    testWidgets('HomeScreen keeps Play button fully visible without scrolling on compact and standard phones', (tester) async {
      addTearDown(tester.view.reset);
      final viewports = <({Size size, FakeViewPadding padding, double textScale})>[
        (size: const Size(320, 568), padding: const FakeViewPadding(top: 20, bottom: 0), textScale: 1.0),
        (size: const Size(360, 640), padding: const FakeViewPadding(top: 24, bottom: 24), textScale: 1.0),
        (size: const Size(360, 640), padding: const FakeViewPadding(top: 24, bottom: 24), textScale: 1.3),
        (size: const Size(375, 667), padding: const FakeViewPadding(top: 20, bottom: 0), textScale: 1.0),
        (size: const Size(390, 844), padding: const FakeViewPadding(top: 47, bottom: 34), textScale: 1.0),
      ];

      for (final vp in viewports) {
        tester.view.physicalSize = vp.size;
        tester.view.devicePixelRatio = 1.0;
        tester.view.padding = vp.padding;

        await tester.pumpWidget(
          await _wrapApp(
            translations: translations,
            child: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(vp.textScale),
                ),
                child: MeditationHomeScreen(key: UniqueKey()),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final usableBottom = vp.size.height - vp.padding.bottom;
        for (final modeLabel in ['Timed', 'End At', 'Unlimited']) {
          await tester.tap(find.text(modeLabel));
          await tester.pumpAndSettle();

          final playIconRect = tester.getRect(find.byIcon(Icons.play_arrow_rounded));
          expect(playIconRect.top, greaterThanOrEqualTo(vp.padding.top));
          expect(
            playIconRect.bottom,
            lessThanOrEqualTo(usableBottom),
            reason: 'Play icon clipped on ${vp.size} (${vp.textScale}x) in $modeLabel mode',
          );

          final startButtonMaterial = find.ancestor(
            of: find.byIcon(Icons.play_arrow_rounded),
            matching: find.byType(Material),
          ).first;
          final buttonRect = tester.getRect(startButtonMaterial);
          expect(
            buttonRect.bottom,
            lessThanOrEqualTo(usableBottom),
            reason: 'Start button circle clipped below SafeArea on ${vp.size} (${vp.textScale}x) in $modeLabel mode',
          );
          expect(tester.takeException(), isNull);
        }
      }
    });

    testWidgets('HomeScreen fits 320px narrow screen and 1.8x font scale with zero overflow', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 568),
            textScaler: TextScaler.linear(1.8),
          ),
          child: await _wrapApp(
            child: const MeditationHomeScreen(),
            translations: translations,
            themeMode: ThemeMode.dark,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('home_add_preset_button')), findsOneWidget);
      await tester.ensureVisible(find.byIcon(Icons.play_arrow_rounded));
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('home_intention_field')));
      expect(find.byKey(const ValueKey('home_intention_label')), findsOneWidget);
      expect(find.byKey(const ValueKey('home_intention_field')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('HomeScreen displays localized labels for recent and session name (vi)', (tester) async {
      await tester.pumpWidget(
        await _wrapApp(
          child: const MeditationHomeScreen(),
          translations: translations,
          locale: 'vi',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Gần đây'), findsOneWidget);
      expect(find.text('Đặt tên cho phiên thiền này'), findsOneWidget);
      expect(find.text('Tuỳ chọn'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Optional Quotes Setting & CompleteScreen', () {
    setUp(() {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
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
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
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

    testWidgets('CompleteScreen shows quote when enabled and hides it when disabled', (tester) async {
      SharedPreferences.setMockInitialValues({
        'show_quotes': true,
        'user_quotes': '["Custom mindfulness quote"]',
      });
      final settings = SettingsProvider();
      addTearDown(settings.dispose);
      await settings.loadSettings();
      expect(settings.showQuotes, isTrue);

      await tester.pumpWidget(
        await _wrapApp(
          child: const CompleteScreen(
            durationSeconds: 1800,
            isTimedOut: true,
          ),
          translations: translations,
          settingsProvider: settings,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('complete_quote_card')), findsOneWidget);
      expect(find.byIcon(Icons.format_quote_rounded), findsOneWidget);
      expect(find.text('Custom mindfulness quote'), findsOneWidget);

      // Disable quotes -> quote card disappears immediately
      await settings.setShowQuotes(false);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('complete_quote_card')), findsNothing);
      expect(find.byIcon(Icons.format_quote_rounded), findsNothing);
      expect(find.text('Custom mindfulness quote'), findsNothing);
      expect(find.text('TipitakaPali.org'), findsNothing);
    });

    testWidgets('CompleteScreen starting with default showQuotes=false skips quote and loads it if re-enabled', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsProvider();
      addTearDown(settings.dispose);
      await settings.loadSettings();
      expect(settings.showQuotes, isFalse);

      await tester.pumpWidget(
        await _wrapApp(
          child: const CompleteScreen(
            durationSeconds: 1200,
            isTimedOut: true,
          ),
          translations: translations,
          settingsProvider: settings,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('complete_quote_card')), findsNothing);
      expect(find.byIcon(Icons.format_quote_rounded), findsNothing);
      expect(find.text('TipitakaPali.org'), findsNothing);

      // Re-enable quotes while mounted -> loads bundled quotes and renders card
      await settings.setShowQuotes(true);
      await tester.pump();
      await tester.runAsync(() => rootBundle.loadString('assets/quotes/quotes.json'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('complete_quote_card')), findsOneWidget);
      expect(find.byIcon(Icons.format_quote_rounded), findsOneWidget);
      expect(find.textContaining('Dhammapada'), findsOneWidget);
    });

    testWidgets('SettingsScreen toggles Show Quotes, persists preference, and expands/collapses quote tools', (tester) async {
      final settings = SettingsProvider();
      addTearDown(settings.dispose);
      await settings.loadSettings();
      expect(settings.showQuotes, isFalse);

      await tester.pumpWidget(
        await _wrapApp(
          child: const SettingsScreen(),
          translations: translations,
          settingsProvider: settings,
        ),
      );
      await tester.pumpAndSettle();

      final toggleFinder = find.byKey(const ValueKey('settings_show_quotes_switch'));
      await tester.scrollUntilVisible(
        toggleFinder,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('Show Quotes'), findsOneWidget);
      expect(
        find.text('Display a quote when a session completes'),
        findsOneWidget,
      );
      expect(tester.widget<SwitchListTile>(toggleFinder).value, isFalse);
      expect(find.text('Import Quotes.json'), findsNothing);
      expect(find.text('Clear Quotes.json'), findsNothing);
      expect(find.text('Create Your Own Quotes'), findsNothing);

      // Turn Show Quotes on -> quote import tools appear
      await tester.tap(toggleFinder);
      await tester.pumpAndSettle();

      expect(settings.showQuotes, isTrue);
      expect(tester.widget<SwitchListTile>(toggleFinder).value, isTrue);
      await tester.scrollUntilVisible(
        find.text('Create Your Own Quotes'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Import Quotes.json'), findsOneWidget);
      expect(find.text('Clear Quotes.json'), findsOneWidget);

      final persisted = await SettingsProvider().alsoLoad();
      addTearDown(persisted.dispose);
      expect(persisted.showQuotes, isTrue);

      // Turn Show Quotes back off -> quote tools collapse
      await tester.ensureVisible(toggleFinder);
      await tester.tap(toggleFinder);
      await tester.pumpAndSettle();

      expect(settings.showQuotes, isFalse);
      expect(tester.widget<SwitchListTile>(toggleFinder).value, isFalse);
      expect(find.text('Import Quotes.json'), findsNothing);
    });

    testWidgets('SettingsScreen Show Quotes fits 320px width and 1.8x font scale in dark mode and localized locale', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final settings = SettingsProvider();
      addTearDown(settings.dispose);
      await settings.loadSettings();

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 568),
            textScaler: TextScaler.linear(1.8),
          ),
          child: await _wrapApp(
            child: const SettingsScreen(),
            translations: translations,
            settingsProvider: settings,
            themeMode: ThemeMode.dark,
            locale: 'vi',
          ),
        ),
      );
      await tester.pumpAndSettle();

      final toggleFinder = find.byKey(const ValueKey('settings_show_quotes_switch'));
      await tester.scrollUntilVisible(
        toggleFinder,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('Hiện trích dẫn'), findsOneWidget);
      expect(
        find.text('Hiển thị trích dẫn khi hoàn thành phiên'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      await tester.tap(toggleFinder);
      await tester.pumpAndSettle();
      expect(settings.showQuotes, isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('Onboarding Setup Checklist (Android & iOS)', () {
    testWidgets('Android renders full 4-item live checklist, updates on enable, persists completion, and fits 320px + 1.8x', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var status = const OnboardingSetupStatus(
        notificationsEnabled: false,
        batteryUnrestricted: false,
        exactAlarmGranted: false,
        dndPolicyGranted: false,
      );
      var completedCalled = false;

      await tester.pumpWidget(
        await _wrapApp(
          translations: translations,
          themeMode: ThemeMode.dark,
          child: OnboardingSetupScreen(
            isFirstRun: true,
            platformOverride: TargetPlatform.android,
            statusLoader: () async => status,
            onEnableNotifications: () async {
              status = OnboardingSetupStatus(
                notificationsEnabled: true,
                batteryUnrestricted: status.batteryUnrestricted,
                exactAlarmGranted: status.exactAlarmGranted,
                dndPolicyGranted: status.dndPolicyGranted,
              );
            },
            onEnableBattery: () async {
              status = OnboardingSetupStatus(
                notificationsEnabled: status.notificationsEnabled,
                batteryUnrestricted: true,
                exactAlarmGranted: status.exactAlarmGranted,
                dndPolicyGranted: status.dndPolicyGranted,
              );
            },
            onEnableExactAlarm: () async {
              status = OnboardingSetupStatus(
                notificationsEnabled: status.notificationsEnabled,
                batteryUnrestricted: status.batteryUnrestricted,
                exactAlarmGranted: true,
                dndPolicyGranted: status.dndPolicyGranted,
              );
            },
            onEnableDnd: () async {
              status = OnboardingSetupStatus(
                notificationsEnabled: status.notificationsEnabled,
                batteryUnrestricted: status.batteryUnrestricted,
                exactAlarmGranted: status.exactAlarmGranted,
                dndPolicyGranted: true,
              );
            },
            onCompleted: () => completedCalled = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('onboarding_android_checklist')), findsOneWidget);
      expect(find.byKey(const ValueKey('onboarding_android_notifications')), findsOneWidget);
      expect(find.byKey(const ValueKey('onboarding_android_battery')), findsOneWidget);
      expect(find.byKey(const ValueKey('onboarding_android_exact_alarm')), findsOneWidget);
      expect(find.byKey(const ValueKey('onboarding_android_dnd')), findsOneWidget);
      expect(find.byKey(const ValueKey('onboarding_ios_card')), findsNothing);
      expect(find.byKey(const ValueKey('onboarding_skip_btn')), findsOneWidget);
      expect(find.text('Optional'), findsOneWidget);

      // Enable the 3 recommended items
      for (final cardKey in const [
        ValueKey('onboarding_android_notifications'),
        ValueKey('onboarding_android_battery'),
        ValueKey('onboarding_android_exact_alarm'),
      ]) {
        final btn = find.descendant(
          of: find.byKey(cardKey),
          matching: find.text('Enable'),
        );
        await tester.ensureVisible(btn);
        await tester.pumpAndSettle();
        await tester.tap(btn);
        await tester.pumpAndSettle();
      }

      // All recommended items enabled -> primary CTA flips to All Set and Skip hides
      expect(find.text('All Set — Get Started'), findsOneWidget);
      expect(find.byKey(const ValueKey('onboarding_skip_btn')), findsNothing);

      // Complete onboarding -> persists flag and invokes callback
      await tester.tap(find.byKey(const ValueKey('onboarding_continue_btn')));
      await tester.pumpAndSettle();
      expect(completedCalled, isTrue);
      expect(await PersistenceService.isOnboardingCompleted(), isTrue);

      // Narrow 320px + 1.8x font scale renders Android checklist with zero overflow
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 568),
            textScaler: TextScaler.linear(1.8),
          ),
          child: await _wrapApp(
            translations: translations,
            themeMode: ThemeMode.dark,
            child: OnboardingSetupScreen(
              isFirstRun: true,
              platformOverride: TargetPlatform.android,
              statusLoader: () async => const OnboardingSetupStatus(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('iOS renders lightweight 1-card setup, supports Skip and Enable, and fits 320px + 1.8x', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var iosStatus = const OnboardingSetupStatus(
        notificationsEnabled: false,
        iosSoundEnabled: true,
      );
      var completedCalled = false;

      await tester.pumpWidget(
        await _wrapApp(
          translations: translations,
          themeMode: ThemeMode.light,
          child: OnboardingSetupScreen(
            isFirstRun: true,
            platformOverride: TargetPlatform.iOS,
            statusLoader: () async => iosStatus,
            onEnableNotifications: () async {
              iosStatus = const OnboardingSetupStatus(
                notificationsEnabled: true,
                iosSoundEnabled: true,
              );
            },
            onCompleted: () => completedCalled = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('onboarding_ios_card')), findsOneWidget);
      expect(find.byKey(const ValueKey('onboarding_android_checklist')), findsNothing);
      expect(find.text('Ready for Peaceful Sits'), findsOneWidget);
      expect(find.text('Let Auto-Lock turn off your screen'), findsOneWidget);
      expect(find.text('Focus & Silent Mode'), findsOneWidget);
      // Status banner sits inside card while Enable Notifications replaces Get Started at bottom
      expect(find.byKey(const ValueKey('onboarding_ios_status_banner')), findsOneWidget);
      expect(
        find.text('Notifications disabled — alarm may not ring'),
        findsOneWidget,
      );
      expect(find.text('Get Started'), findsNothing);
      expect(find.byKey(const ValueKey('onboarding_continue_btn')), findsNothing);
      expect(find.byKey(const ValueKey('onboarding_ios_enable_notif_btn')), findsOneWidget);
      expect(find.byKey(const ValueKey('onboarding_skip_btn')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('onboarding_ios_enable_notif_btn')));
      await tester.pumpAndSettle();

      expect(find.text('Enabled'), findsOneWidget);
      expect(find.text('Notifications & alarm ready'), findsOneWidget);
      expect(find.text('All Set — Get Started'), findsOneWidget);
      expect(find.byKey(const ValueKey('onboarding_ios_enable_notif_btn')), findsNothing);
      expect(find.byKey(const ValueKey('onboarding_skip_btn')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('onboarding_continue_btn')));
      await tester.pumpAndSettle();
      expect(completedCalled, isTrue);
      expect(await PersistenceService.isOnboardingCompleted(), isTrue);

      // Narrow 320px + 1.8x font scale renders iOS card cleanly
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 568),
            textScaler: TextScaler.linear(1.8),
          ),
          child: await _wrapApp(
            translations: translations,
            themeMode: ThemeMode.dark,
            child: OnboardingSetupScreen(
              isFirstRun: true,
              platformOverride: TargetPlatform.iOS,
              statusLoader: () async => const OnboardingSetupStatus(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('SettingsScreen opens Alarm & Setup Checklist in re-open mode', (tester) async {
      final settings = SettingsProvider();
      addTearDown(settings.dispose);
      await settings.loadSettings();

      await tester.pumpWidget(
        await _wrapApp(
          child: const SettingsScreen(),
          translations: translations,
          settingsProvider: settings,
        ),
      );
      await tester.pumpAndSettle();

      final tileFinder = find.byKey(const ValueKey('settings_setup_checklist_tile'));
      await tester.scrollUntilVisible(
        tileFinder,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tileFinder, findsOneWidget);

      await tester.tap(tileFinder);
      await tester.pumpAndSettle();

      expect(find.byType(OnboardingSetupScreen), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

extension on SettingsProvider {
  Future<SettingsProvider> alsoLoad() async {
    await loadSettings();
    return this;
  }
}
