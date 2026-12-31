import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../providers/settings_provider.dart';
import '../services/background_settings_service.dart';
import '../services/notification_service.dart';
import '../services/persistence_service.dart';
import '../services/translation_service.dart';
import '../theme/app_theme.dart';
import '../theme/colors.dart';

/// Live permission & setup status shown on [OnboardingSetupScreen].
class OnboardingSetupStatus {
  final bool notificationsEnabled;
  final bool batteryUnrestricted;
  final bool exactAlarmGranted;
  final bool dndPolicyGranted;
  final bool iosSoundEnabled;

  const OnboardingSetupStatus({
    this.notificationsEnabled = false,
    this.batteryUnrestricted = false,
    this.exactAlarmGranted = true,
    this.dndPolicyGranted = false,
    this.iosSoundEnabled = true,
  });
}

/// First-run and re-openable permission setup checklist.
///
/// - **Android:** Full live checklist (Notifications, Unrestricted Battery,
///   Exact Alarms, and optional Do Not Disturb bypass).
/// - **iOS:** Lightweight 1-card setup (Notifications + calm Auto-Lock &
///   Focus tips) designed to be App Store friendly and non-blocking.
class OnboardingSetupScreen extends StatefulWidget {
  final bool isFirstRun;
  final VoidCallback? onCompleted;

  @visibleForTesting
  final TargetPlatform? platformOverride;

  @visibleForTesting
  final Future<OnboardingSetupStatus> Function()? statusLoader;

  @visibleForTesting
  final Future<void> Function()? onEnableNotifications;

  @visibleForTesting
  final Future<void> Function()? onEnableBattery;

  @visibleForTesting
  final Future<void> Function()? onOpenOemBattery;

  @visibleForTesting
  final Future<void> Function()? onEnableExactAlarm;

  @visibleForTesting
  final Future<void> Function()? onEnableDnd;

  const OnboardingSetupScreen({
    super.key,
    this.isFirstRun = true,
    this.onCompleted,
    this.platformOverride,
    this.statusLoader,
    this.onEnableNotifications,
    this.onEnableBattery,
    this.onOpenOemBattery,
    this.onEnableExactAlarm,
    this.onEnableDnd,
  });

  @override
  State<OnboardingSetupScreen> createState() => _OnboardingSetupScreenState();
}

class _OnboardingSetupScreenState extends State<OnboardingSetupScreen>
    with WidgetsBindingObserver {
  OnboardingSetupStatus _status = const OnboardingSetupStatus();
  bool _loaded = false;
  bool _busy = false;

  bool get _isAndroid {
    if (widget.platformOverride != null) {
      return widget.platformOverride == TargetPlatform.android;
    }
    return !kIsWeb && Platform.isAndroid;
  }

  bool get _isIos {
    if (widget.platformOverride != null) {
      return widget.platformOverride == TargetPlatform.iOS;
    }
    return !kIsWeb && Platform.isIOS;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _refreshStatus();
    }
  }

  Future<void> _refreshStatus() async {
    try {
      final loadedStatus = widget.statusLoader != null
          ? await widget.statusLoader!()
          : await _loadNativeStatus();
      if (mounted) {
        setState(() {
          _status = loadedStatus;
          _loaded = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loaded = true);
      }
    }
  }

  Future<OnboardingSetupStatus> _loadNativeStatus() async {
    if (_isAndroid) {
      final dndStatus = await BackgroundSettingsService.getDndStatus();
      final batteryIgnored =
          await BackgroundSettingsService.isBatteryOptimizationIgnored();
      bool exactAlarmGranted = true;
      try {
        exactAlarmGranted = (await Permission.scheduleExactAlarm.status).isGranted;
      } catch (_) {
        exactAlarmGranted = true;
      }
      return OnboardingSetupStatus(
        notificationsEnabled: dndStatus.areNotificationsEnabled,
        batteryUnrestricted: batteryIgnored,
        exactAlarmGranted: exactAlarmGranted,
        dndPolicyGranted: dndStatus.hasPolicyAccess,
      );
    }

    if (_isIos) {
      final iosStatus = await BackgroundSettingsService.getIosAlarmStatus();
      return OnboardingSetupStatus(
        notificationsEnabled: iosStatus.notificationsAuthorized,
        iosSoundEnabled: iosStatus.soundEnabled,
        batteryUnrestricted: true,
        exactAlarmGranted: true,
      );
    }

    return const OnboardingSetupStatus(
      notificationsEnabled: true,
      batteryUnrestricted: true,
      exactAlarmGranted: true,
    );
  }

  Future<void> _runAction(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        await _refreshStatus();
      }
    }
  }

  Future<void> _handleEnableNotifications() async {
    await _runAction(() async {
      if (widget.onEnableNotifications != null) {
        await widget.onEnableNotifications!();
        return;
      }
      await NotificationService().requestPermissions();
      final updated = await _loadNativeStatus();
      if (!updated.notificationsEnabled ||
          (_isIos && !updated.iosSoundEnabled)) {
        if (_isAndroid) {
          await BackgroundSettingsService.openAppNotificationSettings();
        } else if (_isIos) {
          await BackgroundSettingsService.openAppSettings();
        }
      }
    });
  }

  Future<void> _handleEnableBattery() async {
    await _runAction(() async {
      if (widget.onEnableBattery != null) {
        await widget.onEnableBattery!();
        return;
      }
      await BackgroundSettingsService.requestIgnoreBatteryOptimization();
    });
  }

  Future<void> _handleOpenOemBattery() async {
    await _runAction(() async {
      if (widget.onOpenOemBattery != null) {
        await widget.onOpenOemBattery!();
        return;
      }
      await BackgroundSettingsService.openOemBackgroundSettings();
    });
  }

  Future<void> _handleEnableExactAlarm() async {
    await _runAction(() async {
      if (widget.onEnableExactAlarm != null) {
        await widget.onEnableExactAlarm!();
        return;
      }
      await Permission.scheduleExactAlarm.request();
    });
  }

  Future<void> _handleEnableDnd() async {
    await _runAction(() async {
      if (widget.onEnableDnd != null) {
        await widget.onEnableDnd!();
        return;
      }
      await BackgroundSettingsService.requestDndPolicyAccess();
    });
  }

  Future<void> _finish() async {
    await PersistenceService.setOnboardingCompleted(true);
    if (!mounted) return;
    if (widget.onCompleted != null) {
      widget.onCompleted!();
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  bool get _recommendedComplete {
    if (_isAndroid) {
      return _status.notificationsEnabled &&
          _status.batteryUnrestricted &&
          _status.exactAlarmGranted;
    }
    return _status.notificationsEnabled && _status.iosSoundEnabled;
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
    final primaryColor = isDark ? AppColors.primaryDark : AppColors.primary;
    final secondaryText = isDark
        ? AppColors.onSurfaceVariantDark
        : AppColors.textSecondaryLight;

    return Theme(
      data: theme,
      child: PopScope(
        canPop: !widget.isFirstRun,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && widget.isFirstRun) {
            _finish();
          }
        },
        child: Scaffold(
          appBar: widget.isFirstRun
              ? null
              : AppBar(
                  title: Text(t.translate('onboarding.settingsTitle')),
                ),
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildHeader(
                          context,
                          t: t,
                          primaryColor: primaryColor,
                          secondaryText: secondaryText,
                          isDark: isDark,
                        ),
                        const SizedBox(height: 20),
                        if (_isIos)
                          _buildIosSetupCard(
                            context,
                            t: t,
                            primaryColor: primaryColor,
                            secondaryText: secondaryText,
                            isDark: isDark,
                          )
                        else
                          _buildAndroidChecklist(
                            context,
                            t: t,
                            primaryColor: primaryColor,
                            secondaryText: secondaryText,
                            isDark: isDark,
                          ),
                      ],
                    ),
                  ),
                ),
                _buildBottomActions(
                  context,
                  t: t,
                  primaryColor: primaryColor,
                  secondaryText: secondaryText,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context, {
    required TranslationService t,
    required Color primaryColor,
    required Color secondaryText,
    required bool isDark,
  }) {
    final titleKey = _isIos ? 'onboarding.ios.title' : 'onboarding.title';
    final subtitleKey =
        _isIos ? 'onboarding.ios.subtitle' : 'onboarding.subtitle';

    return Column(
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: primaryColor.withAlpha(isDark ? 36 : 24),
          ),
          clipBehavior: Clip.antiAlias,
          child: Image.asset(
            'assets/images/launch_image.png',
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Icon(
              Icons.self_improvement_rounded,
              size: 38,
              color: primaryColor,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          t.translate(titleKey),
          key: const ValueKey('onboarding_header_title'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          t.translate(subtitleKey),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: secondaryText,
            fontSize: 14,
            height: 1.45,
          ),
        ),
      ],
    );
  }

  Widget _buildAndroidChecklist(
    BuildContext context, {
    required TranslationService t,
    required Color primaryColor,
    required Color secondaryText,
    required bool isDark,
  }) {
    return Column(
      key: const ValueKey('onboarding_android_checklist'),
      children: [
        _buildChecklistCard(
          context,
          cardKey: const ValueKey('onboarding_android_notifications'),
          icon: Icons.notifications_active_outlined,
          title: t.translate('onboarding.notifications.title'),
          description: t.translate('onboarding.notifications.desc'),
          badgeLabel: t.translate('onboarding.recommended'),
          isOptional: false,
          isGranted: _status.notificationsEnabled,
          actionLabel: t.translate('onboarding.enable'),
          onAction: _handleEnableNotifications,
          primaryColor: primaryColor,
          secondaryText: secondaryText,
          isDark: isDark,
        ),
        const SizedBox(height: 12),
        _buildChecklistCard(
          context,
          cardKey: const ValueKey('onboarding_android_battery'),
          icon: Icons.battery_charging_full_rounded,
          title: t.translate('onboarding.battery.title'),
          description: t.translate('onboarding.battery.desc'),
          badgeLabel: t.translate('onboarding.recommended'),
          isOptional: false,
          isGranted: _status.batteryUnrestricted,
          actionLabel: t.translate('onboarding.enable'),
          onAction: _handleEnableBattery,
          secondaryActionLabel: !_status.batteryUnrestricted
              ? t.translate('alarmHelp.battery.openOem')
              : null,
          onSecondaryAction: _handleOpenOemBattery,
          primaryColor: primaryColor,
          secondaryText: secondaryText,
          isDark: isDark,
        ),
        const SizedBox(height: 12),
        _buildChecklistCard(
          context,
          cardKey: const ValueKey('onboarding_android_exact_alarm'),
          icon: Icons.alarm_on_outlined,
          title: t.translate('onboarding.exactAlarm.title'),
          description: t.translate('onboarding.exactAlarm.desc'),
          badgeLabel: t.translate('onboarding.recommended'),
          isOptional: false,
          isGranted: _status.exactAlarmGranted,
          actionLabel: t.translate('onboarding.enable'),
          onAction: _handleEnableExactAlarm,
          primaryColor: primaryColor,
          secondaryText: secondaryText,
          isDark: isDark,
        ),
        const SizedBox(height: 12),
        _buildChecklistCard(
          context,
          cardKey: const ValueKey('onboarding_android_dnd'),
          icon: Icons.do_not_disturb_off_outlined,
          title: t.translate('onboarding.dnd.title'),
          description: t.translate('onboarding.dnd.desc'),
          badgeLabel: t.translate('onboarding.optional'),
          isOptional: true,
          isGranted: _status.dndPolicyGranted,
          actionLabel: t.translate('onboarding.enable'),
          onAction: _handleEnableDnd,
          primaryColor: primaryColor,
          secondaryText: secondaryText,
          isDark: isDark,
        ),
      ],
    );
  }

  Widget _buildChecklistCard(
    BuildContext context, {
    required Key cardKey,
    required IconData icon,
    required String title,
    required String description,
    required String badgeLabel,
    required bool isOptional,
    required bool isGranted,
    required String actionLabel,
    required VoidCallback onAction,
    String? secondaryActionLabel,
    VoidCallback? onSecondaryAction,
    required Color primaryColor,
    required Color secondaryText,
    required bool isDark,
  }) {
    final t = TranslationService.of(context);
    final statusColor = isGranted
        ? AppColors.success
        : (isOptional ? secondaryText : primaryColor);
    final borderColor = isGranted
        ? AppColors.success.withAlpha(isDark ? 120 : 90)
        : (isDark
              ? Colors.white.withAlpha(24)
              : Colors.black.withAlpha(18));

    return Card(
      key: cardKey,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: borderColor, width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: statusColor.withAlpha(isDark ? 42 : 24),
                  ),
                  child: Icon(
                    isGranted ? Icons.check_rounded : icon,
                    color: statusColor,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            title,
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: isGranted
                                  ? AppColors.success.withAlpha(28)
                                  : statusColor.withAlpha(24),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              isGranted
                                  ? t.translate('onboarding.enabled')
                                  : badgeLabel,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: isGranted
                                    ? AppColors.success
                                    : statusColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        description,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: secondaryText,
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (!isGranted) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonal(
                    onPressed: _busy ? null : onAction,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(actionLabel),
                  ),
                  if (secondaryActionLabel != null &&
                      onSecondaryAction != null)
                    TextButton(
                      onPressed: _busy ? null : onSecondaryAction,
                      child: Text(secondaryActionLabel),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildIosSetupCard(
    BuildContext context, {
    required TranslationService t,
    required Color primaryColor,
    required Color secondaryText,
    required bool isDark,
  }) {
    final notifReady = _status.notificationsEnabled && _status.iosSoundEnabled;
    final borderColor = notifReady
        ? AppColors.success.withAlpha(isDark ? 120 : 90)
        : (isDark ? Colors.white.withAlpha(24) : Colors.black.withAlpha(18));

    return Card(
      key: const ValueKey('onboarding_ios_card'),
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: borderColor, width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: (notifReady ? AppColors.success : primaryColor)
                        .withAlpha(isDark ? 42 : 24),
                  ),
                  child: Icon(
                    notifReady
                        ? Icons.check_rounded
                        : Icons.notifications_active_outlined,
                    color: notifReady ? AppColors.success : primaryColor,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            t.translate('onboarding.notifications.title'),
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          if (notifReady)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.success.withAlpha(28),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                t.translate('onboarding.enabled'),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.success,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        t.translate('onboarding.ios.notifDesc'),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: secondaryText,
                          fontSize: 13.5,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              key: const ValueKey('onboarding_ios_status_banner'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: (notifReady ? AppColors.success : AppColors.warning)
                    .withAlpha(isDark ? 36 : 22),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: (notifReady ? AppColors.success : AppColors.warning)
                      .withAlpha(isDark ? 120 : 95),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(
                    notifReady
                        ? Icons.check_circle_rounded
                        : Icons.warning_amber_rounded,
                    size: 20,
                    color: notifReady ? AppColors.success : AppColors.warning,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      notifReady
                          ? t.translate('onboarding.ios.statusReady')
                          : t.translate('onboarding.ios.statusDisabled'),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: notifReady
                            ? AppColors.success
                            : (isDark
                                  ? AppColors.onSurfaceDark
                                  : AppColors.onSurfaceLight),
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Divider(height: 1),
            ),
            _buildTipRow(
              context,
              icon: Icons.nights_stay_outlined,
              iconColor: primaryColor,
              title: t.translate('onboarding.ios.tipAutoLockTitle'),
              description: t.translate('onboarding.ios.tipAutoLockDesc'),
              secondaryText: secondaryText,
            ),
            const SizedBox(height: 14),
            _buildTipRow(
              context,
              icon: Icons.do_not_disturb_on_outlined,
              iconColor: primaryColor,
              title: t.translate('onboarding.ios.tipFocusTitle'),
              description: t.translate('onboarding.ios.tipFocusDesc'),
              secondaryText: secondaryText,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTipRow(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String title,
    required String description,
    required Color secondaryText,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 20, color: iconColor),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: secondaryText,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBottomActions(
    BuildContext context, {
    required TranslationService t,
    required Color primaryColor,
    required Color secondaryText,
  }) {
    final iosNeedsNotifications = _isIos && (!_loaded || !_recommendedComplete);

    if (iosNeedsNotifications) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ElevatedButton.icon(
              key: const ValueKey('onboarding_ios_enable_notif_btn'),
              onPressed: _busy ? null : _handleEnableNotifications,
              icon: const Icon(Icons.notifications_active_outlined, size: 20),
              label: Text(t.translate('onboarding.enableNotifications')),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
            const SizedBox(height: 4),
            TextButton(
              key: const ValueKey('onboarding_skip_btn'),
              onPressed: _finish,
              child: Text(
                widget.isFirstRun
                    ? t.translate('onboarding.skipForNow')
                    : t.translate('common.done'),
                style: TextStyle(color: secondaryText),
              ),
            ),
          ],
        ),
      );
    }

    final primaryLabel = !widget.isFirstRun
        ? t.translate('common.done')
        : (_loaded && _recommendedComplete
              ? t.translate('onboarding.allSet')
              : t.translate('onboarding.getStarted'));

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ElevatedButton(
            key: const ValueKey('onboarding_continue_btn'),
            onPressed: _finish,
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            child: Text(primaryLabel),
          ),
          if (widget.isFirstRun && (!_loaded || !_recommendedComplete)) ...[
            const SizedBox(height: 4),
            TextButton(
              key: const ValueKey('onboarding_skip_btn'),
              onPressed: _finish,
              child: Text(
                t.translate('onboarding.skipForNow'),
                style: TextStyle(color: secondaryText),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
