import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/timer_provider.dart';
import '../providers/settings_provider.dart';
import '../models/timer_mode.dart';
import '../services/alarm_service.dart';
import '../services/background_settings_service.dart';
import '../services/translation_service.dart';
import '../theme/colors.dart';
import '../theme/app_theme.dart';
import '../services/persistence_service.dart';
import '../services/widget_action_handler.dart';

import '../widgets/edit_fixed_presets_dialog.dart';
import 'meditation_screen.dart';
import 'stats_screen.dart';
import 'settings_screen.dart';
import 'alarm_help_screen.dart';

class MeditationHomeScreen extends StatefulWidget {
  const MeditationHomeScreen({super.key});

  @override
  State<MeditationHomeScreen> createState() => _MeditationHomeScreenState();
}

class _MeditationHomeScreenState extends State<MeditationHomeScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;
  int _selectedDurationMinutes = 60;
  late int _endAtHour;
  late int _endAtMinute;
  TimerMode _selectedMode = TimerMode.timed;
  bool _initializedMode = false;

  List<int> _fixedHourOptions = [60, 90, 120, 180];
  List<int> _recentDurations = [15, 30, 45, 60];

  bool _batteryWarningShown = false;

  DndStatus _dndStatus = const DndStatus();
  IosAlarmStatus _iosAlarmStatus = const IosAlarmStatus();

  late FixedExtentScrollController _endAtHourController;
  late FixedExtentScrollController _endAtMinuteController;

  final TextEditingController _intentionController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeIn,
    );
    _fadeController.forward();
    _initEndAtTime();

    _endAtHourController = FixedExtentScrollController(
      initialItem: _endAtHour,
    );
    _endAtMinuteController = FixedExtentScrollController(
      initialItem: _endAtMinute,
    );

    _loadRecentDurations();
    _loadFixedHourPresets();
    _checkBatteryOnStartup();
    _cleanupAndCheckAlarmEnvironment();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _refreshAlarmEnvironmentStatus();
    }
  }

  Future<void> _cleanupAndCheckAlarmEnvironment() async {
    await Future.delayed(Duration.zero);
    if (!mounted) return;
    final timerProvider = context.read<TimerProvider>();
    if (timerProvider.state == TimerState.idle &&
        !timerProvider.hasPendingDndRestore) {
      final ringing = await AlarmService().isAnyAlarmRinging();
      if (!ringing) {
        await BackgroundSettingsService.restoreDndAfterSession();
      }
    }
    await _refreshAlarmEnvironmentStatus();
  }

  Future<void> _refreshAlarmEnvironmentStatus() async {
    if (kIsWeb) return;
    if (Platform.isAndroid) {
      final status = await BackgroundSettingsService.getDndStatus();
      if (mounted) {
        setState(() => _dndStatus = status);
      }
    } else if (Platform.isIOS) {
      final iosStatus = await BackgroundSettingsService.getIosAlarmStatus();
      if (mounted) {
        setState(() => _iosAlarmStatus = iosStatus);
      }
    }
  }

  Future<void> _checkBatteryOnStartup() async {
    if (_batteryWarningShown || kIsWeb || !Platform.isAndroid) return;
    await Future.delayed(Duration.zero);
    if (!mounted) return;

    try {
      final ignored =
          await BackgroundSettingsService.isBatteryOptimizationIgnored();
      if (!mounted) return;
      if (!ignored) {
        _showBatteryWarningDialog();
      }
    } catch (_) {}
    _batteryWarningShown = true;
  }

  void _showBatteryWarningDialog() {
    if (!mounted) return;
    final t = TranslationService.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondaryColor = isDark
        ? AppColors.onSurfaceVariantDark
        : AppColors.textSecondaryLight;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primary.withAlpha(20),
                ),
                clipBehavior: Clip.antiAlias,
                child: Image.asset(
                  'assets/images/launch_image.png',
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => Icon(
                    Icons.nightlight_round,
                    size: 52,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                t.translate('home.batteryWarning.title'),
                textAlign: TextAlign.center,
                style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                t.translate('home.batteryWarning.desc'),
                textAlign: TextAlign.center,
                style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                  color: secondaryColor,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    BackgroundSettingsService.requestIgnoreBatteryOptimization();
                  },
                  icon: const Icon(Icons.settings_rounded, size: 18),
                  label: Text(t.translate('home.batteryWarning.fixNow')),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(
                  t.translate('home.batteryWarning.later'),
                  style: TextStyle(color: secondaryColor),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _loadRecentDurations() async {
    final saved = await PersistenceService.loadRecentDurations();
    if (saved.length == 4 && mounted) {
      setState(() {
        _recentDurations = saved;
        _selectedDurationMinutes = saved[0];
      });
    }
  }

  Future<void> _loadFixedHourPresets() async {
    final saved = await PersistenceService.loadFixedHourPresets();
    if (saved.isNotEmpty && mounted) {
      setState(() {
        _fixedHourOptions = saved;
      });
    }
  }

  Future<void> _showEditFixedPresetsDialog(BuildContext context) async {
    final result = await showDialog<List<int>>(
      context: context,
      builder: (ctx) =>
          EditFixedPresetsDialog(currentOptions: _fixedHourOptions),
    );

    if (result != null && result.isNotEmpty) {
      setState(() {
        _fixedHourOptions = result;
      });
      PersistenceService.saveFixedHourPresets(result);
    }
  }

  Future<void> _onAddPresetPressed(BuildContext context) async {
    final added = await showAddPresetDialog(context);
    if (added == null || !mounted) return;

    setState(() {
      if (!_fixedHourOptions.contains(added)) {
        _fixedHourOptions = [..._fixedHourOptions, added];
        PersistenceService.saveFixedHourPresets(_fixedHourOptions);
      }
      _selectedDurationMinutes = added;
    });
  }

  void _initEndAtTime() {
    final now = DateTime.now();
    final endAt = now.add(const Duration(minutes: 90));
    _endAtHour = endAt.hour;
    _endAtMinute = endAt.minute;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _fadeController.dispose();
    _endAtHourController.dispose();
    _endAtMinuteController.dispose();
    _intentionController.dispose();
    super.dispose();
  }

  void _addRecentDuration(int minutes) {
    _recentDurations.remove(minutes);
    _recentDurations.insert(0, minutes);
    if (_recentDurations.length > 4) {
      _recentDurations = _recentDurations.sublist(0, 4);
    }
    PersistenceService.saveRecentDurations(_recentDurations);
  }

  String _formatMinutes(int minutes, TranslationService t) {
    if (minutes >= 60) {
      final hours = minutes ~/ 60;
      final mins = minutes % 60;
      if (mins == 0) {
        return '$hours${t.translate('home.hours')}';
      }
      return '$hours${t.translate('home.hours')} $mins${t.translate('home.minutes')}';
    }
    return '$minutes ${t.translate('home.minutes')}';
  }

  @override
  Widget build(BuildContext context) {
    final t = TranslationService.of(context);
    final timerProvider = context.watch<TimerProvider>();
    final settingsProvider = context.watch<SettingsProvider>();

    timerProvider.intervalMinutes =
        settingsProvider.soundConfig.intervalMinutes;
    timerProvider.vibrationIntervalMinutes =
        settingsProvider.vibrationConfig.intervalMinutes;
    timerProvider.startSound = settingsProvider.soundConfig.startSound;
    timerProvider.endSound = settingsProvider.soundConfig.endSound;
    timerProvider.intervalSound = settingsProvider.soundConfig.intervalSound;
    timerProvider.startVibration =
        settingsProvider.vibrationConfig.startVibration;
    timerProvider.endVibration = settingsProvider.vibrationConfig.endVibration;
    timerProvider.intervalVibration =
        settingsProvider.vibrationConfig.intervalVibration;
    timerProvider.sessionDelaySeconds = settingsProvider.sessionDelaySeconds;
    timerProvider.volume = settingsProvider.soundConfig.volume;
    timerProvider.alarmNotificationTitle =
        t.translate('alarm.notificationTitle');
    timerProvider.alarmNotificationBody =
        t.translate('alarm.notificationBody');

    // Consume selectedWidgetMode here to support both cold starts and warm-start resumes.
    if (WidgetActionHandler.selectedWidgetMode != null) {
      _selectedMode = TimerMode.fromString(
        WidgetActionHandler.selectedWidgetMode!,
      );
      WidgetActionHandler.selectedWidgetMode = null; // consume once
      _initializedMode = true;
    } else if (!_initializedMode) {
      _selectedMode = settingsProvider.defaultTimerMode;
      _initializedMode = true;
    }

    final isDark =
        settingsProvider.themeMode == 'dark' ||
        (settingsProvider.themeMode == 'deviceTheme' &&
            MediaQuery.platformBrightnessOf(context) == Brightness.dark);

    SystemChrome.setSystemUIOverlayStyle(
      isDark
          ? SystemUiOverlayStyle.light.copyWith(
              statusBarColor: Colors.transparent,
            )
          : SystemUiOverlayStyle.dark.copyWith(
              statusBarColor: AppTheme.lightTheme.scaffoldBackgroundColor,
            ),
    );

    final accentColor = isDark ? AppColors.primaryDark : AppColors.primary;
    final mq = MediaQuery.of(context);
    final usableHeight = mq.size.height - mq.padding.top - mq.padding.bottom;
    final isCompactHeight = usableHeight < 650;
    final isVeryCompactHeight = usableHeight < 580;
    final isNarrowWidth = mq.size.width < 360;

    return Theme(
      data: isDark ? AppTheme.darkTheme : AppTheme.lightTheme,
      child: Scaffold(
        body: SafeArea(
          child: FadeTransition(
            opacity: _fadeAnimation,
            child: GestureDetector(
              onTap: () => FocusScope.of(context).unfocus(),
              behavior: HitTestBehavior.translucent,
              child: CustomScrollView(
                slivers: [
                  SliverAppBar(
                    floating: true,
                    toolbarHeight: 48,
                    leading: IconButton(
                      icon: const Icon(Icons.info_outline_rounded),
                      onPressed: () =>
                          _navigateTo(context, const AlarmHelpScreen()),
                      tooltip: t.translate('alarmHelp.title'),
                    ),
                    title: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            t.translate('app.splash.subtitle'),
                            style: const TextStyle(fontWeight: FontWeight.w300),
                          ),
                          Text(
                            t.translate('app.splash.timer'),
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: accentColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    actions: [
                      IconButton(
                        icon: const Icon(Icons.bar_chart_rounded),
                        onPressed: () =>
                            _navigateTo(context, const StatsScreen()),
                        tooltip: t.translate('home.statistics'),
                      ),
                      IconButton(
                        icon: const Icon(Icons.settings_rounded),
                        onPressed: () =>
                            _navigateTo(context, const SettingsScreen()),
                        tooltip: t.translate('home.settings'),
                      ),
                    ],
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.only(bottom: isCompactHeight ? 16 : 24),
                      child: Column(
                        children: [
                          _buildModeSelector(
                            context,
                            isDark,
                            isCompact: isCompactHeight,
                          ),
                          _buildEnvironmentBanner(context, isDark),
                          SizedBox(height: isCompactHeight ? 4 : 8),
                          if (_selectedMode == TimerMode.timed)
                            _buildDurationPicker(
                              context,
                              isDark,
                              isCompact: isCompactHeight,
                              isNarrow: isNarrowWidth,
                            )
                          else if (_selectedMode == TimerMode.endAt)
                            _buildEndAtPicker(
                              context,
                              isDark,
                              isCompact: isCompactHeight,
                            )
                          else
                            _buildUnlimitedInfo(
                              context,
                              isDark,
                              isCompact: isCompactHeight,
                            ),
                          SizedBox(height: isCompactHeight ? 8 : 14),
                          _buildStartButton(
                            context,
                            isDark,
                            size: isVeryCompactHeight ? 120.0 : 132.0,
                          ),
                          SizedBox(height: isCompactHeight ? 10 : 14),
                          _buildIntentionField(context, isDark),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEnvironmentBanner(BuildContext context, bool isDark) {
    if (kIsWeb) return const SizedBox.shrink();
    final t = TranslationService.of(context);

    if (Platform.isAndroid) {
      final hasEndSound =
          context.read<SettingsProvider>().soundConfig.endSound != 'none';
      if (!_dndStatus.areNotificationsEnabled) {
        return _buildAndroidWarningCard(
          isDark: isDark,
          icon: Icons.notifications_off_outlined,
          title: t.translate('alarmHelp.notifDisabled'),
          desc: t.translate('alarmHelp.notifDisabledDesc'),
          buttonLabel: t.translate('alarmHelp.openNotifSettings'),
          onPressed: () =>
              BackgroundSettingsService.openAppNotificationSettings(),
        );
      }
      if (hasEndSound && _dndStatus.isAlarmVolumeMuted) {
        return _buildAndroidWarningCard(
          isDark: isDark,
          icon: Icons.volume_off_rounded,
          title: t.translate('alarmHelp.volumeMuted'),
          desc: t.translate('alarmHelp.volumeMutedDesc'),
          buttonLabel: t.translate('alarmHelp.openSoundSettings'),
          onPressed: () => BackgroundSettingsService.openSoundSettings(),
        );
      }

      if (_dndStatus.isDndActive) {
        if (_dndStatus.needsUserWarningOrAction) {
          final desc = _dndStatus.interruptionFilter == 'none'
              ? t.translate('dnd.totalSilenceDesc')
              : t.translate('dnd.priorityDesc');
          return Container(
            margin: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.warning.withAlpha(35)
                  : AppColors.warning.withAlpha(25),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.warning.withAlpha(140)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.do_not_disturb_on_rounded,
                      color: AppColors.warning,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        t.translate('dnd.warningTitle'),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: isDark
                              ? AppColors.onSurfaceDark
                              : AppColors.onSurfaceLight,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  desc,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.35,
                    color: isDark
                        ? AppColors.onSurfaceVariantDark
                        : AppColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    OutlinedButton(
                      onPressed: () =>
                          BackgroundSettingsService.requestDndPolicyAccess(),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        visualDensity: VisualDensity.compact,
                        side: BorderSide(color: AppColors.warning),
                      ),
                      child: Text(
                        t.translate('dnd.allowInDnd'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? AppColors.onSurfaceDark
                              : AppColors.onSurfaceLight,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          BackgroundSettingsService.openDndSettings(),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                      child: Text(
                        t.translate('dnd.openSettings'),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        }

        if (_dndStatus.mayBlockAlarms && _dndStatus.hasPolicyAccess) {
          return Container(
            margin: const EdgeInsets.fromLTRB(24, 6, 24, 0),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: (isDark ? AppColors.primaryDark : AppColors.primary)
                  .withAlpha(25),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.notifications_active_outlined,
                  size: 16,
                  color: isDark ? AppColors.primaryDark : AppColors.primary,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    t.translate('dnd.bypassActive'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: isDark
                          ? AppColors.onSurfaceDark
                          : AppColors.onSurfaceLight,
                    ),
                  ),
                ),
              ],
            ),
          );
        }
      }
    }

    if (Platform.isIOS && _iosAlarmStatus.hasWarning) {
      return Container(
        margin: const EdgeInsets.fromLTRB(20, 8, 20, 0),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.warning.withAlpha(25),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.warning.withAlpha(120)),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.notifications_off_outlined,
              color: AppColors.warning,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                t.translate('alarmHelp.iosNotif.disabledDesc'),
                style: TextStyle(
                  fontSize: 12,
                  color: isDark
                      ? AppColors.onSurfaceDark
                      : AppColors.onSurfaceLight,
                ),
              ),
            ),
            TextButton(
              onPressed: () => BackgroundSettingsService.openAppSettings(),
              child: Text(
                t.translate('alarmHelp.iosNotif.openSettings'),
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildAndroidWarningCard({
    required bool isDark,
    required IconData icon,
    required String title,
    required String desc,
    required String buttonLabel,
    required VoidCallback onPressed,
  }) {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.warning.withAlpha(25),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.warning.withAlpha(120)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppColors.warning, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: isDark
                        ? AppColors.onSurfaceDark
                        : AppColors.onSurfaceLight,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            desc,
            style: TextStyle(
              fontSize: 12,
              height: 1.35,
              color: isDark
                  ? AppColors.onSurfaceVariantDark
                  : AppColors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              visualDensity: VisualDensity.compact,
              side: BorderSide(color: AppColors.warning),
            ),
            child: Text(
              buttonLabel,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isDark
                    ? AppColors.onSurfaceDark
                    : AppColors.onSurfaceLight,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModeSelector(
    BuildContext context,
    bool isDark, {
    bool isCompact = false,
  }) {
    final t = TranslationService.of(context);
    final unselectedColor = isDark
        ? AppColors.onSurfaceVariantDark
        : AppColors.textSecondaryLight;
    final selectedBg = isDark ? AppColors.primaryDark : AppColors.primary;
    final selectedFg = isDark ? AppColors.onPrimaryDark : Colors.white;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.surfaceContainerHighDark
            : Colors.black.withAlpha(10),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        children: TimerMode.values.map((mode) {
          final isSelected = _selectedMode == mode;
          return Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _selectedMode = mode),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                padding: EdgeInsets.symmetric(vertical: isCompact ? 4 : 6),
                decoration: BoxDecoration(
                  color: isSelected ? selectedBg : Colors.transparent,
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _getModeIcon(mode),
                      size: 18,
                      color: isSelected ? selectedFg : unselectedColor,
                    ),
                    const SizedBox(height: 2),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _modeLabel(t, mode),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: isSelected ? selectedFg : unselectedColor,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildDurationPicker(
    BuildContext context,
    bool isDark, {
    bool isCompact = false,
    bool isNarrow = false,
  }) {
    final t = TranslationService.of(context);
    final isSelectedFixed = _fixedHourOptions.contains(
      _selectedDurationMinutes,
    );
    final accentColor = isDark ? AppColors.primaryDark : AppColors.primary;
    final selectedFg = isDark ? AppColors.onPrimaryDark : Colors.white;
    final mutedText = isDark
        ? AppColors.onSurfaceVariantDark
        : AppColors.textSecondaryLight;

    final presetUnselectedBg = isDark
        ? AppColors.surfaceContainerHighestDark
        : AppColors.surfaceContainer;
    final presetUnselectedBorder = isDark
        ? AppColors.outlineDark.withAlpha(200)
        : AppColors.outlineVariant;
    final presetUnselectedText = isDark
        ? const Color(0xFFF5F7F7)
        : AppColors.onSurfaceLight;

    final recentUnselectedBg = isDark
        ? AppColors.surfaceContainerHighDark
        : AppColors.surfaceContainerLow;
    final recentUnselectedBorder = isDark
        ? AppColors.outlineDark.withAlpha(130)
        : AppColors.outlineVariant.withAlpha(160);
    final recentUnselectedText = isDark
        ? AppColors.onSurfaceDark
        : AppColors.onSurfaceLight;

    return Column(
      children: [
        InkWell(
          key: const ValueKey('home_edit_presets_btn'),
          borderRadius: BorderRadius.circular(14),
          onTap: () => _showEditFixedPresetsDialog(context),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 16,
              vertical: isCompact ? 4 : 7,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    t.translate('home.editPresetDuration'),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: accentColor,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(width: 6),
                Icon(Icons.edit_rounded, size: 16, color: accentColor),
              ],
            ),
          ),
        ),
        SizedBox(height: isCompact ? 4 : 8),

        // Preset buttons (spacious tap targets, high contrast)
        Padding(
          padding: EdgeInsets.symmetric(horizontal: isNarrow ? 12 : 16),
          child: Wrap(
            key: const ValueKey('home_presets_wrap'),
            spacing: isCompact ? 8 : 10,
            runSpacing: isCompact ? 7 : 9,
            alignment: WrapAlignment.center,
            children: List.generate(_fixedHourOptions.length, (index) {
              final minutes = _fixedHourOptions[index];
              final displayLabel = _formatMinutes(minutes, t);
              final isSelected =
                  _selectedDurationMinutes == minutes && isSelectedFixed;
              return Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(21),
                  onTap: () {
                    setState(() {
                      _selectedDurationMinutes = minutes;
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    constraints: BoxConstraints(
                      minWidth: isCompact ? 48 : 54,
                      minHeight: isCompact ? 38 : 42,
                    ),
                    padding: EdgeInsets.symmetric(
                      horizontal: isCompact ? 12 : 15,
                      vertical: isCompact ? 6 : 8,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected ? accentColor : presetUnselectedBg,
                      borderRadius: BorderRadius.circular(21),
                      border: Border.all(
                        color: isSelected
                            ? accentColor
                            : presetUnselectedBorder,
                        width: isSelected ? 1.8 : 1.3,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          displayLabel,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w600,
                            color: isSelected
                                ? selectedFg
                                : presetUnselectedText,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),

        SizedBox(height: isCompact ? 8 : 10),

        // Prominent Add Preset button
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: const ValueKey('home_add_preset_button'),
              borderRadius: BorderRadius.circular(24),
              onTap: () => _onAddPresetPressed(context),
              child: Container(
                constraints: BoxConstraints(
                  minWidth: isCompact ? 140 : 160,
                  minHeight: isCompact ? 46 : 48,
                ),
                padding: EdgeInsets.symmetric(
                  horizontal: isCompact ? 22 : 28,
                  vertical: isCompact ? 9 : 11,
                ),
                decoration: BoxDecoration(
                  color: accentColor.withAlpha(isDark ? 38 : 20),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: accentColor.withAlpha(isDark ? 190 : 150),
                    width: 1.5,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add_rounded, size: 22, color: accentColor),
                    const SizedBox(width: 6),
                    Text(
                      t.translate('home.addPreset'),
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: accentColor,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        SizedBox(height: isCompact ? 6 : 10),

        // Recent duration section header
        Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.history_rounded,
              size: 14,
              color: mutedText.withAlpha(190),
            ),
            const SizedBox(width: 5),
            Text(
              t.translate('home.recent'),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.3,
                color: mutedText.withAlpha(200),
              ),
            ),
          ],
        ),
        SizedBox(height: isCompact ? 4 : 6),

        // Recent duration chips
        Padding(
          padding: EdgeInsets.symmetric(horizontal: isNarrow ? 10 : 16),
          child: Wrap(
            key: const ValueKey('home_recent_wrap'),
            spacing: isNarrow ? 6 : (isCompact ? 8 : 10),
            runSpacing: isCompact ? 7 : 8,
            alignment: WrapAlignment.center,
            children: List.generate(_recentDurations.length, (index) {
              final minutes = _recentDurations[index];
              final isSelected =
                  _selectedDurationMinutes == minutes &&
                  !_fixedHourOptions.contains(minutes);
              return Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(19),
                  onTap: () {
                    setState(() {
                      _selectedDurationMinutes = minutes;
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    constraints: BoxConstraints(
                      minWidth: isNarrow ? 40 : (isCompact ? 46 : 50),
                      minHeight: isCompact ? 36 : 38,
                    ),
                    padding: EdgeInsets.symmetric(
                      horizontal: isNarrow ? 10 : (isCompact ? 11 : 13),
                      vertical: isCompact ? 6 : 7,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? accentColor.withAlpha(isDark ? 225 : 215)
                          : recentUnselectedBg,
                      borderRadius: BorderRadius.circular(19),
                      border: Border.all(
                        color: isSelected
                            ? accentColor
                            : recentUnselectedBorder,
                        width: 1.1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          _formatMinutes(minutes, t),
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color:
                                isSelected ? selectedFg : recentUnselectedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ],
    );
  }

  Widget _buildEndAtPicker(
    BuildContext context,
    bool isDark, {
    bool isCompact = false,
  }) {
    final t = TranslationService.of(context);
    final accentColor = isDark ? AppColors.primaryDark : AppColors.primary;
    final secondaryText = isDark
        ? AppColors.onSurfaceVariantDark
        : AppColors.textSecondaryLight;

    return Column(
      children: [
        if (!isCompact) const SizedBox(height: 8),
        Text(
          t.translate('home.endAtTime'),
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(color: secondaryText),
        ),
        SizedBox(height: isCompact ? 8 : 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          decoration: BoxDecoration(
            color: isDark
                ? AppColors.surfaceContainerHighDark
                : Colors.black.withAlpha(8),
            borderRadius: BorderRadius.circular(20),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 64,
                  height: 120,
                  child: ListWheelScrollView.useDelegate(
                    key: const ValueKey('end_at_hour_wheel'),
                    itemExtent: 48,
                    diameterRatio: 1.2,
                    useMagnifier: true,
                    magnification: 1.1,
                    physics: const FixedExtentScrollPhysics(),
                    controller: _endAtHourController,
                    onSelectedItemChanged: (index) {
                      setState(() => _endAtHour = index);
                    },
                    childDelegate: ListWheelChildLoopingListDelegate(
                      children: List.generate(24, (index) {
                        final isSelected = index == _endAtHour;
                        return Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              index.toString().padLeft(2, '0'),
                              style: TextStyle(
                                fontSize: isSelected ? 28 : 20,
                                fontWeight: isSelected
                                    ? FontWeight.w500
                                    : FontWeight.w300,
                                color: isSelected
                                    ? accentColor
                                    : secondaryText.withAlpha(120),
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    ':',
                    style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                      fontWeight: FontWeight.w300,
                      fontSize: 28,
                    ),
                  ),
                ),
                SizedBox(
                  width: 64,
                  height: 120,
                  child: ListWheelScrollView.useDelegate(
                    key: const ValueKey('end_at_minute_wheel'),
                    itemExtent: 48,
                    diameterRatio: 1.2,
                    useMagnifier: true,
                    magnification: 1.1,
                    physics: const FixedExtentScrollPhysics(),
                    controller: _endAtMinuteController,
                    onSelectedItemChanged: (index) {
                      setState(() => _endAtMinute = index);
                    },
                    childDelegate: ListWheelChildLoopingListDelegate(
                      children: List.generate(60, (index) {
                        final isSelected = index == _endAtMinute;
                        return Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              index.toString().padLeft(2, '0'),
                              style: TextStyle(
                                fontSize: isSelected ? 28 : 20,
                                fontWeight: isSelected
                                    ? FontWeight.w500
                                    : FontWeight.w300,
                                color: isSelected
                                    ? accentColor
                                    : secondaryText.withAlpha(120),
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  _endAtHour >= 12
                      ? t.translate('time.pm')
                      : t.translate('time.am'),
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(color: secondaryText),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildUnlimitedInfo(
    BuildContext context,
    bool isDark, {
    bool isCompact = false,
  }) {
    final t = TranslationService.of(context);
    final accentColor = isDark ? AppColors.primaryDark : AppColors.primary;
    final secondaryText = isDark
        ? AppColors.onSurfaceVariantDark
        : AppColors.textSecondaryLight;

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: 24,
        vertical: isCompact ? 8 : 20,
      ),
      child: Column(
        children: [
          Icon(
            Icons.all_inclusive,
            size: 48,
            color: accentColor.withAlpha(180),
          ),
          const SizedBox(height: 12),
          Text(
            t.translate('home.noTimeLimit'),
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w300),
          ),
          const SizedBox(height: 6),
          Text(
            t.translate('home.meditateFreely'),
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodyLarge?.copyWith(color: secondaryText),
          ),
        ],
      ),
    );
  }

  Widget _buildIntentionField(BuildContext context, bool isDark) {
    final t = TranslationService.of(context);
    final accentColor = isDark ? AppColors.primaryDark : AppColors.primary;
    final labelColor = isDark
        ? AppColors.onSurfaceVariantDark
        : AppColors.textSecondaryLight;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              t.translate('home.intentionLabel'),
              key: const ValueKey('home_intention_label'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: labelColor,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ),
          TextField(
            key: const ValueKey('home_intention_field'),
            controller: _intentionController,
            maxLength: 120,
            maxLines: 1,
            textInputAction: TextInputAction.done,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: t.translate('home.intentionHint'),
              counterText: '',
              isDense: true,
              prefixIcon: Icon(
                Icons.spa_outlined,
                size: 20,
                color: accentColor,
              ),
              suffixIcon: _intentionController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () {
                        setState(() => _intentionController.clear());
                      },
                    )
                  : null,
              filled: true,
              fillColor: isDark
                  ? AppColors.surfaceContainerHighDark
                  : AppColors.surfaceContainerLow,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide(
                  color: isDark
                      ? AppColors.outlineVariantDark
                      : AppColors.outlineVariant.withAlpha(140),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide(color: accentColor, width: 1.4),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStartButton(
    BuildContext context,
    bool isDark, {
    double size = 132,
  }) {
    final t = TranslationService.of(context);
    final buttonBg = isDark ? AppColors.primaryDark : AppColors.primary;
    final buttonFg = isDark ? AppColors.onPrimaryDark : Colors.white;
    final glowSize = size + 18;

    return SizedBox(
      key: const ValueKey('home_start_button'),
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Positioned(
            width: glowSize,
            height: glowSize,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: buttonBg.withAlpha(45),
                      blurRadius: 24,
                      spreadRadius: 4,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Material(
            elevation: 8,
            shape: const CircleBorder(),
            color: buttonBg,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => _startSession(context),
              child: Container(
                width: size,
                height: size,
                alignment: Alignment.center,
                padding: const EdgeInsets.all(12),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.play_arrow_rounded,
                        size: 48,
                        color: buttonFg,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _selectedMode == TimerMode.timed
                            ? _formatMinutes(_selectedDurationMinutes, t)
                            : _selectedMode == TimerMode.endAt
                            ? '${t.translate('home.until')} ${_endAtHour > 12 ? _endAtHour - 12 : (_endAtHour == 0 ? 12 : _endAtHour)}:${_endAtMinute.toString().padLeft(2, '0')} ${_endAtHour >= 12 ? t.translate('time.pm') : t.translate('time.am')}'
                            : t.translate('home.begin'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: buttonFg,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _modeLabel(TranslationService t, TimerMode mode) {
    switch (mode) {
      case TimerMode.timed:
        return t.translate('home.mode.timed');
      case TimerMode.endAt:
        return t.translate('home.mode.endAt');
      case TimerMode.unlimited:
        return t.translate('home.mode.unlimited');
    }
  }

  IconData _getModeIcon(TimerMode mode) {
    switch (mode) {
      case TimerMode.timed:
        return Icons.timelapse_rounded;
      case TimerMode.endAt:
        return Icons.schedule_rounded;
      case TimerMode.unlimited:
        return Icons.all_inclusive;
    }
  }

  Future<bool> _confirmStartIfDndBlocking(BuildContext context) async {
    if (kIsWeb || !Platform.isAndroid || _selectedMode == TimerMode.unlimited) {
      return true;
    }

    final status = await BackgroundSettingsService.getDndStatus();
    if (!mounted) return false;
    setState(() => _dndStatus = status);

    if (!status.needsUserWarningOrAction) {
      return true;
    }

    if (!context.mounted) return false;
    final t = TranslationService.of(context);

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(
              Icons.do_not_disturb_on_rounded,
              color: AppColors.warning,
              size: 24,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(t.translate('dnd.dialogTitle'))),
          ],
        ),
        content: Text(t.translate('dnd.dialogDesc')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('settings'),
            child: Text(t.translate('dnd.openSettings')),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('allow'),
            child: Text(t.translate('dnd.allowInDnd')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop('start'),
            child: Text(t.translate('dnd.startAnyway')),
          ),
        ],
      ),
    );

    if (action == 'allow') {
      await BackgroundSettingsService.requestDndPolicyAccess();
      return false;
    } else if (action == 'settings') {
      await BackgroundSettingsService.openDndSettings();
      return false;
    }
    return action == 'start';
  }

  void _startSession(BuildContext context) async {
    FocusScope.of(context).unfocus();
    final shouldStart = await _confirmStartIfDndBlocking(context);
    if (!shouldStart || !context.mounted) return;

    final timerProvider = context.read<TimerProvider>();
    final intentionText = _intentionController.text.trim();

    if (_selectedMode == TimerMode.timed) {
      _addRecentDuration(_selectedDurationMinutes);

      timerProvider.configure(
        mode: _selectedMode,
        durationMinutes: _selectedDurationMinutes,
        intention: intentionText.isNotEmpty ? intentionText : null,
        clearIntention: intentionText.isEmpty,
      );
    } else if (_selectedMode == TimerMode.endAt) {
      timerProvider.configure(
        mode: _selectedMode,
        endAtHour: _endAtHour,
        endAtMinute: _endAtMinute,
        intention: intentionText.isNotEmpty ? intentionText : null,
        clearIntention: intentionText.isEmpty,
      );
    } else {
      timerProvider.configure(
        mode: _selectedMode,
        intention: intentionText.isNotEmpty ? intentionText : null,
        clearIntention: intentionText.isEmpty,
      );
    }

    _intentionController.clear();
    await timerProvider.startSession();

    if (context.mounted) {
      Navigator.of(context).push(
        PageRouteBuilder(
          pageBuilder: (context, animation, secondaryAnimation) =>
              const MeditationScreen(),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(opacity: animation, child: child);
          },
          transitionDuration: const Duration(milliseconds: 500),
        ),
      );
    }
  }

  void _navigateTo(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen)).then((
      _,
    ) {
      if (mounted) {
        _refreshAlarmEnvironmentStatus();
      }
    });
  }
}
