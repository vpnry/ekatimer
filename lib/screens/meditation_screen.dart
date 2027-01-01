import 'dart:async'; // Required for the inactivity Timer
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../providers/timer_provider.dart';
import '../providers/session_provider.dart';
import '../providers/settings_provider.dart';
import '../models/timer_mode.dart';
import '../services/translation_service.dart';
import '../theme/app_theme.dart';
import '../utils/time_utils.dart';
import '../widgets/timer_display.dart';
import 'complete_screen.dart';

class MeditationScreen extends StatefulWidget {
  const MeditationScreen({super.key});

  @override
  State<MeditationScreen> createState() => _MeditationScreenState();
}

class _MeditationScreenState extends State<MeditationScreen>
    with TickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  bool _showStopConfirm = false;
  bool _hasNavigatedToComplete = false;
  String _currentScreenControl = 'deviceTimeOut';

  // Inactivity dimming configurations
  Timer? _dimTimer;
  bool _isAutoDimmed = false;
  static const Duration _autoDimDelay = Duration(
    seconds: 8,
  ); // Time before visual dimming starts

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 0.95, end: 1.05).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _applyScreenControl();
      _resetDimTimer();
    });
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _dimTimer?.cancel();
    WakelockPlus.disable();
    super.dispose();
  }

  void _applyWakelock(String control) {
    if (control == 'on' || control == 'dim') {
      WakelockPlus.enable();
    } else {
      WakelockPlus.disable();
    }
  }

  void _applyScreenControl() {
    final settings = context.read<SettingsProvider>();
    _currentScreenControl = settings.screenControl;
    _applyWakelock(_currentScreenControl);
  }

  bool get _showDimOverlay => _currentScreenControl == 'dim';

  /// Starts or resets the auto-dim countdown timer
  void _resetDimTimer() {
    _dimTimer?.cancel();
    if (!mounted) return;

    final timerProvider = context.read<TimerProvider>();

    // Start inactivity countdown only when timer is running and 'deviceTimeOut' is selected
    if (_currentScreenControl == 'deviceTimeOut' &&
        !_showStopConfirm &&
        timerProvider.state == TimerState.running &&
        !_isAutoDimmed) {
      _dimTimer = Timer(_autoDimDelay, () {
        if (mounted) {
          setState(() {
            _isAutoDimmed = true;
          });
        }
      });
    }
  }

  /// Safe translation helper returning local fallback if key is missing
  String _getDimDontLockText(TranslationService t) {
    final translated = t.translate('meditation.dimDontLock');
    if (translated == 'meditation.dimDontLock') {
      return 'Do not lock the screen yourself';
    }
    return translated;
  }

  /// Safe translation helper returning local fallback if key is missing
  String _getTapToWakeText(TranslationService t) {
    final translated = t.translate('meditation.tapToWake');
    if (translated == 'meditation.tapToWake') {
      return "Do not press the power button.\nThe screen will turn off after your device's Auto-Lock timeout.";
    }
    return translated;
  }

  @override
  Widget build(BuildContext context) {
    final t = TranslationService.of(context);
    final timerProvider = context.watch<TimerProvider>();
    final settingsProvider = context.watch<SettingsProvider>();
    final sessionProvider = context.read<SessionProvider>();

    if (_currentScreenControl != settingsProvider.screenControl) {
      _currentScreenControl = settingsProvider.screenControl;
      _applyWakelock(_currentScreenControl);
      _resetDimTimer();
    }

    // Force wake if the timer state is no longer running (paused, completed, etc.)
    if (timerProvider.state != TimerState.running && _isAutoDimmed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            _isAutoDimmed = false;
          });
        }
      });
    }

    final isDark =
        settingsProvider.themeMode == 'dark' ||
        (settingsProvider.themeMode == 'deviceTheme' &&
            MediaQuery.platformBrightnessOf(context) == Brightness.dark);
    final theme = isDark ? AppTheme.darkTheme : AppTheme.lightTheme;

    // Show delay countdown, handle skip on tap
    final overlayStyle = meditationOverlayStyle(
      isDark: isDark,
      isAutoDimmed: _isAutoDimmed,
      showDimOverlay: _showDimOverlay,
    );

    if (timerProvider.state == TimerState.delaying) {
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: meditationOverlayStyle(
          isDark: isDark,
          isAutoDimmed: false,
          showDimOverlay: false,
        ),
        child: Theme(
          data: theme,
          child: _buildDelayScreen(context, timerProvider, t),
        ),
      );
    }

    if (timerProvider.state == TimerState.completed &&
        !_hasNavigatedToComplete) {
      _hasNavigatedToComplete = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _navigateToComplete(context);
      });
    }

    double progress = 1.0;
    if (timerProvider.totalDurationSeconds > 0) {
      progress =
          timerProvider.remainingSeconds / timerProvider.totalDurationSeconds;
      progress = progress.clamp(0.0, 1.0);
    }

    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: Theme(
      data: theme,
      child: Scaffold(
        backgroundColor: theme.colorScheme.surface,
        body: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) {
            _resetDimTimer(); // Reset dimming countdown on physical screen contact
          },
          child: Stack(
            children: [
              SafeArea(
                child: isLandscape
                    ? _buildLandscapeContent(
                        t,
                        timerProvider,
                        sessionProvider,
                        progress,
                      )
                    : _buildPortraitContent(
                        t,
                        timerProvider,
                        sessionProvider,
                        progress,
                      ),
              ),

              if (_showDimOverlay)
                Positioned.fill(
                  child: IgnorePointer(
                    child: AnimatedOpacity(
                      opacity: 0.45,
                      duration: const Duration(milliseconds: 800),
                      child: Container(color: Colors.black),
                    ),
                  ),
                ),

              // Interactive Auto-Dimming Shield Overlay (deviceTimeOut setting dimming)
              Positioned.fill(
                child: IgnorePointer(
                  ignoring: !_isAutoDimmed,
                  child: GestureDetector(
                    onTap: () {
                      setState(() {
                        _isAutoDimmed = false;
                      });
                      _resetDimTimer();
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 600),
                      color: _isAutoDimmed
                          ? Colors.black.withValues(alpha: 0.96)
                          : Colors.transparent,
                      child: Center(
                        child: AnimatedOpacity(
                          opacity: _isAutoDimmed ? 1.0 : 0.0,
                          duration: const Duration(milliseconds: 600),
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 32,
                              vertical: 24,
                            ),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 320),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _getDimDontLockText(t),
                                    key: const ValueKey('meditation_dim_title'),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Colors.white.withValues(
                                        alpha: 0.42,
                                      ),
                                      fontSize: 15,
                                      fontWeight: FontWeight.w400,
                                      letterSpacing: 0.3,
                                      height: 1.35,
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  Container(
                                    key: const ValueKey('meditation_dim_icon'),
                                    width: 64,
                                    height: 64,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.white.withValues(
                                        alpha: 0.04,
                                      ),
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: 0.12,
                                        ),
                                        width: 1,
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.nights_stay_outlined,
                                      color: Colors.white.withValues(
                                        alpha: 0.42,
                                      ),
                                      size: 28,
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  Text(
                                    _getTapToWakeText(t),
                                    key: const ValueKey(
                                      'meditation_dim_subtitle',
                                    ),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Colors.white.withValues(
                                        alpha: 0.38,
                                      ),
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w300,
                                      letterSpacing: 0.3,
                                      height: 1.45,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              if (_showStopConfirm)
                Container(
                  color: Colors.black54,
                  child: Center(
                    child: Container(
                      margin: const EdgeInsets.all(32),
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Theme.of(
                              context,
                            ).colorScheme.shadow.withAlpha(40),
                            blurRadius: 20,
                            spreadRadius: 5,
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            size: 48,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            t.translate('meditation.endSession'),
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            t.translate(
                              'meditation.meditatingFor',
                              args: {
                                'duration': TimeUtils.formatDurationReadable(
                                  timerProvider.elapsedSeconds,
                                ),
                              },
                            ),
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                          const SizedBox(height: 24),
                          Row(
                            children: [
                              Expanded(
                                child: TextButton(
                                  onPressed: () {
                                    setState(() {
                                      _showStopConfirm = false;
                                    });
                                    _resetDimTimer();
                                  },
                                  child: Text(
                                    t.translate('meditation.continue'),
                                    style: TextStyle(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.primary,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: ElevatedButton(
                                  onPressed: () async {
                                    setState(() {
                                      _showStopConfirm = false;
                                      _hasNavigatedToComplete = true;
                                    });
                                    await timerProvider.stopSession(
                                      completed: false,
                                    );
                                    if (context.mounted) {
                                      _navigateToComplete(
                                        context,
                                        isTimedOut: false,
                                      );
                                    }
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Theme.of(
                                      context,
                                    ).colorScheme.error,
                                    foregroundColor: Theme.of(
                                      context,
                                    ).colorScheme.onError,
                                  ),
                                  child: Text(t.translate('meditation.end')),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  /// Builds the delay countdown screen shown before the session starts.
  Widget _buildDelayScreen(
    BuildContext context,
    TimerProvider timerProvider,
    TranslationService t,
  ) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: GestureDetector(
        onTap: () => timerProvider.skipDelay(),
        child: SafeArea(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  t.translate('meditation.startingIn'),
                  style: TextStyle(
                    fontSize: 18,
                    color: theme.colorScheme.onSurface.withAlpha(180),
                  ),
                ),
                const SizedBox(height: 24),
                AnimatedBuilder(
                  animation: _pulseAnimation,
                  builder: (context, child) {
                    return Transform.scale(
                      scale: _pulseAnimation.value,
                      child: child,
                    );
                  },
                  child: Container(
                    width: 200,
                    height: 200,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: theme.colorScheme.primary.withAlpha(30),
                      border: Border.all(
                        color: theme.colorScheme.primary.withAlpha(100),
                        width: 3,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        '${timerProvider.delayRemainingSeconds}',
                        style: TextStyle(
                          fontSize: 80,
                          fontWeight: FontWeight.w200,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  t.translate('meditation.tapToSkip'),
                  style: TextStyle(
                    fontSize: 14,
                    color: theme.colorScheme.onSurface.withAlpha(120),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildControlButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool isDestructive = false,
    bool large = false,
  }) {
    final theme = Theme.of(context);
    final bgColor = isDestructive
        ? theme.colorScheme.error.withAlpha(30)
        : theme.colorScheme.primary.withAlpha(30);
    final iconColor = isDestructive
        ? theme.colorScheme.error
        : theme.colorScheme.primary;
    final borderColor = isDestructive
        ? theme.colorScheme.error.withAlpha(60)
        : theme.colorScheme.primary.withAlpha(60);
    final labelColor = theme.colorScheme.onSurface.withAlpha(180);

    final double buttonSize = large ? 80 : 64;
    final double iconSize = large ? 36 : 28;
    final double fontSize = large ? 14 : 12;

    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: buttonSize,
            height: buttonSize,
            decoration: BoxDecoration(
              color: bgColor,
              shape: BoxShape.circle,
              border: Border.all(color: borderColor, width: 2),
            ),
            child: Icon(icon, color: iconColor, size: iconSize),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              color: labelColor,
              fontSize: fontSize,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPortraitContent(
    TranslationService t,
    TimerProvider timerProvider,
    SessionProvider sessionProvider,
    double progress,
  ) {
    return Column(
      children: [
        _buildTopBar(t, timerProvider),
        const Spacer(),
        _buildTimerWithPulse(t, timerProvider, sessionProvider, progress),
        // Show "End at: {time}" below the circle for End At mode
        if (timerProvider.timerMode == TimerMode.endAt &&
            timerProvider.endTime != null)
          _buildEndAtText(t, timerProvider),
        if (timerProvider.sessionIntention != null &&
            timerProvider.sessionIntention!.isNotEmpty)
          _buildIntentionBadge(t, timerProvider),
        const Spacer(),
        _buildControlButtons(t, timerProvider),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildLandscapeContent(
    TranslationService t,
    TimerProvider timerProvider,
    SessionProvider sessionProvider,
    double progress,
  ) {
    final bool hasEndAt =
        timerProvider.timerMode == TimerMode.endAt &&
        timerProvider.endTime != null;
    final bool hasIntention =
        timerProvider.sessionIntention != null &&
        timerProvider.sessionIntention!.isNotEmpty;

    return Column(
      children: [
        _buildTopBar(t, timerProvider),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Account for endAt / intention badges below the circle if visible
              final extraHeight =
                  (hasEndAt ? 36.0 : 0.0) + (hasIntention ? 42.0 : 0.0);
              final availableHeight =
                  constraints.maxHeight - extraHeight - 16.0;
              // Use up to 180px, but shrink to fit smaller screens
              final circleSize = availableHeight.clamp(110.0, 180.0);

              return Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Center(
                      child: _buildControlButton(
                        icon: timerProvider.state == TimerState.paused
                            ? Icons.play_arrow_rounded
                            : Icons.pause_rounded,
                        label: timerProvider.state == TimerState.paused
                            ? t.translate('meditation.resume')
                            : t.translate('meditation.pause'),
                        onTap: () {
                          if (timerProvider.state == TimerState.paused) {
                            timerProvider.resumeSession();
                            _resetDimTimer();
                          } else {
                            timerProvider.pauseSession();
                          }
                        },
                        large: true,
                      ),
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildTimerWithPulse(
                        t,
                        timerProvider,
                        sessionProvider,
                        progress,
                        circleSize: circleSize,
                      ),
                      if (hasEndAt) _buildEndAtText(t, timerProvider),
                      if (timerProvider.sessionIntention != null &&
                          timerProvider.sessionIntention!.isNotEmpty)
                        _buildIntentionBadge(t, timerProvider),
                    ],
                  ),
                  Expanded(
                    child: Center(
                      child: _buildControlButton(
                        icon: Icons.stop_rounded,
                        label: t.translate('meditation.stop'),
                        onTap: () {
                          setState(() {
                            _showStopConfirm = true;
                            _isAutoDimmed = false;
                          });
                          _dimTimer?.cancel();
                        },
                        isDestructive: true,
                        large: true,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildTopBar(TranslationService t, TimerProvider timerProvider) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary.withAlpha(30),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                _modeLabel(t, timerProvider.timerMode).toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _currentScreenControl == 'on'
                      ? Icons.brightness_high
                      : _currentScreenControl == 'dim'
                      ? Icons.brightness_low
                      : Icons.brightness_auto,
                  color: Theme.of(context).colorScheme.onSurface.withAlpha(120),
                  size: 16,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    TimeUtils.formatTimeOfDay(DateTime.now()),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color:
                          Theme.of(context).colorScheme.onSurface.withAlpha(180),
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimerWithPulse(
    TranslationService t,
    TimerProvider timerProvider,
    SessionProvider sessionProvider,
    double progress, {
    double circleSize = 280,
  }) {
    return AnimatedBuilder(
      animation: _pulseAnimation,
      builder: (context, child) {
        return Transform.scale(scale: _pulseAnimation.value, child: child);
      },
      child: TimerDisplay(
        timeText: timerProvider.displayTime,
        subtitleLabel: timerProvider.timerMode == TimerMode.endAt
            ? t.translate('meditation.elapsed')
            : timerProvider.timerMode == TimerMode.unlimited
            ? t.translate('stats.thisWeek')
            : t.translate('meditation.elapsed'),
        subtitleValue: timerProvider.timerMode == TimerMode.endAt
            ? timerProvider.elapsedDisplay
            : timerProvider.timerMode == TimerMode.unlimited
            ? TimeUtils.formatDurationReadable(
                sessionProvider.thisWeekDurationSeconds,
              )
            : timerProvider.elapsedDisplay,
        isPaused: timerProvider.state == TimerState.paused,
        progress: progress,
        size: circleSize,
      ),
    );
  }

  Widget _buildEndAtText(TranslationService t, TimerProvider timerProvider) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        '${t.translate('meditation.endAt')} ${TimeUtils.formatTimeOfDay(timerProvider.endTime!, amLabel: t.translate('time.am'), pmLabel: t.translate('time.pm'))}',
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: Theme.of(context).colorScheme.onSurface.withAlpha(180),
        ),
      ),
    );
  }

  Widget _buildIntentionBadge(
    TranslationService t,
    TimerProvider timerProvider,
  ) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 12, 32, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: theme.colorScheme.primary.withAlpha(20),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.spa_outlined,
              size: 14,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                timerProvider.sessionIntention!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  color: theme.colorScheme.onSurface.withAlpha(190),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildControlButtons(
    TranslationService t,
    TimerProvider timerProvider,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _buildControlButton(
            icon: timerProvider.state == TimerState.paused
                ? Icons.play_arrow_rounded
                : Icons.pause_rounded,
            label: timerProvider.state == TimerState.paused
                ? t.translate('meditation.resume')
                : t.translate('meditation.pause'),
            onTap: () {
              if (timerProvider.state == TimerState.paused) {
                timerProvider.resumeSession();
                _resetDimTimer();
              } else {
                timerProvider.pauseSession();
              }
            },
          ),
          const SizedBox(width: 24),
          _buildControlButton(
            icon: Icons.stop_rounded,
            label: t.translate('meditation.stop'),
            onTap: () {
              setState(() {
                _showStopConfirm = true;
                _isAutoDimmed = false;
              });
              _dimTimer?.cancel();
            },
            isDestructive: true,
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

  void _navigateToComplete(
    BuildContext context, {
    bool isTimedOut = true,
  }) async {
    final timerProvider = context.read<TimerProvider>();
    final sessionProvider = context.read<SessionProvider>();
    await sessionProvider.loadSessions();

    if (context.mounted) {
      // Use push instead of pushReplacement to ensure the root _AppEntry route
      // remains safely preserved at the bottom of the navigation stack.
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => CompleteScreen(
            durationSeconds: timerProvider.elapsedSeconds,
            isTimedOut: isTimedOut,
            sessionId: timerProvider.currentSessionId,
          ),
        ),
      );
    }
  }
}

/// Computes the Android/iOS system status-bar and navigation-bar overlay style
/// for [MeditationScreen], ensuring the status bar dims/darkens alongside the
/// dim overlay even when the app is in Light Mode.
SystemUiOverlayStyle meditationOverlayStyle({
  required bool isDark,
  required bool isAutoDimmed,
  required bool showDimOverlay,
}) {
  if (isAutoDimmed) {
    return const SystemUiOverlayStyle(
      statusBarColor: Colors.black,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.black,
      systemNavigationBarIconBrightness: Brightness.light,
      systemStatusBarContrastEnforced: false,
      systemNavigationBarContrastEnforced: false,
    );
  }

  if (showDimOverlay) {
    return const SystemUiOverlayStyle(
      statusBarColor: Color(0x73000000),
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: Color(0x73000000),
      systemNavigationBarIconBrightness: Brightness.light,
      systemStatusBarContrastEnforced: false,
      systemNavigationBarContrastEnforced: false,
    );
  }

  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
    statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness:
        isDark ? Brightness.light : Brightness.dark,
    systemStatusBarContrastEnforced: false,
    systemNavigationBarContrastEnforced: false,
  );
}
