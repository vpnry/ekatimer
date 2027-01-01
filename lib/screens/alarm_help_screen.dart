import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/settings_provider.dart';
import '../services/background_settings_service.dart';
import '../services/translation_service.dart';
import '../theme/app_theme.dart';
import '../theme/colors.dart';
import 'onboarding_setup_screen.dart';

class AlarmHelpScreen extends StatefulWidget {
  const AlarmHelpScreen({super.key});

  @override
  State<AlarmHelpScreen> createState() => _AlarmHelpScreenState();
}

class _AlarmHelpScreenState extends State<AlarmHelpScreen>
    with WidgetsBindingObserver {
  bool _batteryIgnored = true;
  bool _batteryChecked = false;
  DndStatus _dndStatus = const DndStatus();
  bool _dndChecked = false;
  IosAlarmStatus _iosStatus = const IosAlarmStatus();
  bool _iosChecked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkStatuses();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkStatuses();
    }
  }

  Future<void> _checkStatuses() async {
    await Future.wait([
      _checkBatteryStatus(),
      _checkDndStatus(),
      _checkIosStatus(),
    ]);
  }

  Future<void> _checkBatteryStatus() async {
    if (!mounted) return;
    try {
      final ignored =
          await BackgroundSettingsService.isBatteryOptimizationIgnored();
      if (mounted) {
        setState(() {
          _batteryIgnored = ignored;
          _batteryChecked = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _batteryChecked = true);
      }
    }
  }

  Future<void> _checkDndStatus() async {
    if (!mounted || kIsWeb || !Platform.isAndroid) return;
    try {
      final status = await BackgroundSettingsService.getDndStatus();
      if (mounted) {
        setState(() {
          _dndStatus = status;
          _dndChecked = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _dndChecked = true);
      }
    }
  }

  Future<void> _checkIosStatus() async {
    if (!mounted || kIsWeb || !Platform.isIOS) return;
    try {
      final status = await BackgroundSettingsService.getIosAlarmStatus();
      if (mounted) {
        setState(() {
          _iosStatus = status;
          _iosChecked = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _iosChecked = true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = TranslationService.of(context);
    final settingsProvider = context.watch<SettingsProvider>();
    final isDark =
        settingsProvider.themeMode == 'dark' ||
        (settingsProvider.themeMode == 'deviceTheme' &&
            MediaQuery.platformBrightnessOf(context) == Brightness.dark);
    final theme = isDark ? AppTheme.darkTheme : AppTheme.lightTheme;
    final isIos = !kIsWeb && Platform.isIOS;
    final isAndroid = !kIsWeb && Platform.isAndroid;

    return Theme(
      data: theme,
      child: Scaffold(
        appBar: AppBar(
          title: Text(t.translate('alarmHelp.title')),
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isIos
                    ? t.translate('alarmHelp.intro.ios')
                    : t.translate('alarmHelp.intro'),
                style: const TextStyle(fontSize: 14, height: 1.5),
              ),
              const SizedBox(height: 20),
              if (isAndroid) ...[
                _buildBatteryCard(t, isDark),
                const SizedBox(height: 12),
                _buildDndCard(t, isDark),
                if (_dndChecked && !_dndStatus.areNotificationsEnabled) ...[
                  const SizedBox(height: 12),
                  _buildAlertCard(
                    isDark: isDark,
                    icon: Icons.notifications_off_outlined,
                    title: t.translate('alarmHelp.notifDisabled'),
                    desc: t.translate('alarmHelp.notifDisabledDesc'),
                    buttonIcon: Icons.notifications_outlined,
                    buttonLabel: t.translate('alarmHelp.openNotifSettings'),
                    onPressed: () =>
                        BackgroundSettingsService.openAppNotificationSettings(),
                  ),
                ],
                if (_dndChecked && _dndStatus.isAlarmVolumeMuted) ...[
                  const SizedBox(height: 12),
                  _buildAlertCard(
                    isDark: isDark,
                    icon: Icons.volume_off_rounded,
                    title: t.translate('alarmHelp.volumeMuted'),
                    desc: t.translate('alarmHelp.volumeMutedDesc'),
                    buttonIcon: Icons.volume_up_outlined,
                    buttonLabel: t.translate('alarmHelp.openSoundSettings'),
                    onPressed: () =>
                        BackgroundSettingsService.openSoundSettings(),
                  ),
                ],
                const SizedBox(height: 24),
              ],
              if (isIos) ...[
                _buildIosStatusCard(t, isDark),
                const SizedBox(height: 24),
              ],

              if (isIos) ...[
                _InfoPoint(
                  number: '1',
                  title: t.translate('alarmHelp.focus'),
                  description: t.translate('alarmHelp.focus.desc'),
                ),
                const SizedBox(height: 20),
                _InfoPoint(
                  number: '2',
                  title: t.translate('alarmHelp.notifications'),
                  description: t.translate('alarmHelp.notifications.ios.desc'),
                ),
                const SizedBox(height: 20),
                _InfoPoint(
                  number: '3',
                  title: t.translate('alarmHelp.backgroundRefresh'),
                  description: t.translate('alarmHelp.backgroundRefresh.desc'),
                ),
                const SizedBox(height: 20),
                _InfoPoint(
                  number: '4',
                  title: t.translate('alarmHelp.volume'),
                  description: t.translate('alarmHelp.volume.ios.desc'),
                ),
              ] else ...[
                _InfoPoint(
                  number: '1',
                  title: t.translate('alarmHelp.notifications'),
                  description: t.translate('alarmHelp.notifications.desc'),
                ),
                const SizedBox(height: 20),
                _InfoPoint(
                  number: '2',
                  title: t.translate('alarmHelp.battery'),
                  description: t.translate('alarmHelp.battery.desc'),
                ),
                const SizedBox(height: 20),
                _InfoPoint(
                  number: '3',
                  title: t.translate('alarmHelp.background'),
                  description: t.translate('alarmHelp.background.desc'),
                ),
                const SizedBox(height: 20),
                _InfoPoint(
                  number: '4',
                  title: t.translate('alarmHelp.volume'),
                  description: t.translate('alarmHelp.volume.desc'),
                ),
              ],
            ],
          ),
        ),
        ),
      ),
    );
  }

  Widget _buildBatteryCard(TranslationService t, bool isDark) {
    String statusLabel;
    String statusDesc;
    Color statusColor;
    IconData statusIcon;

    if (!_batteryChecked) {
      statusLabel = t.translate('alarmHelp.battery.checking');
      statusDesc = '';
      statusColor = isDark
          ? AppColors.onSurfaceVariantDark
          : AppColors.textSecondaryLight;
      statusIcon = Icons.hourglass_empty_rounded;
    } else if (_batteryIgnored) {
      statusLabel = t.translate('alarmHelp.battery.unrestricted');
      statusDesc = t.translate('alarmHelp.battery.unrestricted.desc');
      statusColor = AppColors.success;
      statusIcon = Icons.check_circle_rounded;
    } else {
      statusLabel = t.translate('alarmHelp.battery.optimized');
      statusDesc = t.translate('alarmHelp.battery.optimized.desc');
      statusColor = AppColors.warning;
      statusIcon = Icons.warning_amber_rounded;
    }

    return Card(
      elevation: 0,
      color: isDark
          ? AppColors.surfaceContainerHighDark
          : AppColors.surfaceContainerHighest,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(statusIcon, color: statusColor, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    statusLabel,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
            if (statusDesc.isNotEmpty) ...[
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(left: 32),
                child: Text(
                  statusDesc,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: isDark
                        ? AppColors.onSurfaceVariantDark
                        : AppColors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
            if (!kIsWeb &&
                Platform.isAndroid &&
                _batteryChecked &&
                !_batteryIgnored) ...[
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.only(left: 32),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ActionChip(
                      avatar: const Icon(Icons.battery_charging_full, size: 18),
                      label: Text(t.translate('alarmHelp.battery.openSettings')),
                      onPressed: () =>
                          BackgroundSettingsService
                              .requestIgnoreBatteryOptimization(),
                    ),
                    ActionChip(
                      avatar: const Icon(
                        Icons.settings_backup_restore,
                        size: 18,
                      ),
                      label: Text(t.translate('alarmHelp.battery.openOem')),
                      onPressed: () =>
                          BackgroundSettingsService.openOemBackgroundSettings(),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDndCard(TranslationService t, bool isDark) {
    String statusLabel;
    String statusDesc;
    Color statusColor;
    IconData statusIcon;

    if (!_dndChecked) {
      statusLabel = t.translate('alarmHelp.battery.checking');
      statusDesc = '';
      statusColor = isDark
          ? AppColors.onSurfaceVariantDark
          : AppColors.textSecondaryLight;
      statusIcon = Icons.hourglass_empty_rounded;
    } else if (!_dndStatus.isDndActive) {
      statusLabel = t.translate('alarmHelp.dnd.normal');
      statusDesc = t.translate('alarmHelp.dnd.normalDesc');
      statusColor = AppColors.success;
      statusIcon = Icons.notifications_active_rounded;
    } else if (!_dndStatus.mayBlockAlarms || _dndStatus.hasPolicyAccess) {
      statusLabel = t.translate('alarmHelp.dnd.alarmsAllowed');
      statusDesc = t.translate('alarmHelp.dnd.alarmsAllowedDesc');
      statusColor = AppColors.success;
      statusIcon = Icons.do_not_disturb_off_rounded;
    } else if (_dndStatus.interruptionFilter == 'none') {
      statusLabel = t.translate('alarmHelp.dnd.blocked');
      statusDesc = t.translate('alarmHelp.dnd.blockedDesc');
      statusColor = AppColors.warning;
      statusIcon = Icons.do_not_disturb_on_rounded;
    } else {
      statusLabel = t.translate('alarmHelp.dnd.check');
      statusDesc = t.translate('alarmHelp.dnd.checkDesc');
      statusColor = AppColors.warning;
      statusIcon = Icons.do_not_disturb_on_rounded;
    }

    return Card(
      elevation: 0,
      color: isDark
          ? AppColors.surfaceContainerHighDark
          : AppColors.surfaceContainerHighest,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(statusIcon, color: statusColor, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    statusLabel,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
            if (statusDesc.isNotEmpty) ...[
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(left: 32),
                child: Text(
                  statusDesc,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: isDark
                        ? AppColors.onSurfaceVariantDark
                        : AppColors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
            if (_dndChecked) ...[
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.only(left: 32),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (!_dndStatus.hasPolicyAccess)
                      ActionChip(
                        avatar: const Icon(
                          Icons.verified_user_outlined,
                          size: 18,
                        ),
                        label: Text(t.translate('dnd.allowInDnd')),
                        onPressed: () =>
                            BackgroundSettingsService.requestDndPolicyAccess(),
                      ),
                    ActionChip(
                      avatar: const Icon(
                        Icons.do_not_disturb_on_outlined,
                        size: 18,
                      ),
                      label: Text(t.translate('dnd.openSettings')),
                      onPressed: () =>
                          BackgroundSettingsService.openDndSettings(),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAlertCard({
    required bool isDark,
    required IconData icon,
    required String title,
    required String desc,
    required IconData buttonIcon,
    required String buttonLabel,
    required VoidCallback onPressed,
  }) {
    return Card(
      elevation: 0,
      color: isDark
          ? AppColors.surfaceContainerHighDark
          : AppColors.surfaceContainerHighest,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: AppColors.warning, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.warning,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(left: 32),
              child: Text(
                desc,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: isDark
                      ? AppColors.onSurfaceVariantDark
                      : AppColors.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(left: 32),
              child: ActionChip(
                avatar: Icon(buttonIcon, size: 18),
                label: Text(buttonLabel),
                onPressed: onPressed,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIosStatusCard(TranslationService t, bool isDark) {
    if (!_iosChecked) {
      return Card(
        elevation: 0,
        color: isDark
            ? AppColors.surfaceContainerHighDark
            : AppColors.surfaceContainerHighest,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const Icon(Icons.hourglass_empty_rounded, size: 22),
              const SizedBox(width: 10),
              Text(t.translate('alarmHelp.battery.checking')),
            ],
          ),
        ),
      );
    }

    final hasWarning = _iosStatus.hasWarning;
    final statusColor = hasWarning ? AppColors.warning : AppColors.success;
    final statusIcon = hasWarning
        ? Icons.warning_amber_rounded
        : Icons.check_circle_rounded;
    final title = hasWarning
        ? t.translate('alarmHelp.iosNotif.disabled')
        : t.translate('alarmHelp.dnd.alarmsAllowed');
    final desc = hasWarning
        ? t.translate('alarmHelp.iosNotif.disabledDesc')
        : t.translate('alarmHelp.focus.desc');

    return Card(
      elevation: 0,
      color: isDark
          ? AppColors.surfaceContainerHighDark
          : AppColors.surfaceContainerHighest,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(statusIcon, color: statusColor, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(left: 32),
              child: Text(
                desc,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: isDark
                      ? AppColors.onSurfaceVariantDark
                      : AppColors.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(left: 32),
              child: hasWarning
                  ? ActionChip(
                      avatar: const Icon(Icons.checklist_rounded, size: 18),
                      label: Text(t.translate('onboarding.openSetup')),
                      onPressed: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                const OnboardingSetupScreen(isFirstRun: false),
                          ),
                        );
                        if (mounted) {
                          await _checkStatuses();
                        }
                      },
                    )
                  : ActionChip(
                      avatar: const Icon(Icons.settings_outlined, size: 18),
                      label: Text(t.translate('alarmHelp.iosNotif.openSettings')),
                      onPressed: () =>
                          BackgroundSettingsService.openAppSettings(),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoPoint extends StatelessWidget {
  final String number;
  final String title;
  final String description;

  const _InfoPoint({
    required this.number,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final badgeBg = isDark ? AppColors.primaryDark : AppColors.primary;
    final badgeFg = isDark ? AppColors.onPrimaryDark : Colors.white;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: badgeBg,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            number,
            style: TextStyle(
              color: badgeFg,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                description,
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withAlpha(185),
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
