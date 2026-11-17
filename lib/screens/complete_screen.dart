import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/session_provider.dart';
import '../services/translation_service.dart';
import '../providers/timer_provider.dart';
import '../providers/settings_provider.dart';
import '../theme/colors.dart';
import '../theme/app_theme.dart';
import '../utils/time_utils.dart';
import '../models/meditation_session.dart';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/services.dart';
import '../widgets/edit_session_dialog.dart';

class CompleteScreen extends StatefulWidget {
  final int durationSeconds;
  final bool isTimedOut;
  final String? sessionId;

  const CompleteScreen({
    super.key,
    required this.durationSeconds,
    this.isTimedOut = true,
    this.sessionId,
  });

  @override
  State<CompleteScreen> createState() => _CompleteScreenState();
}

class _CompleteScreenState extends State<CompleteScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _opacityAnimation;

  String _motivation = '';
  String? _loadedQuotesLocale;
  bool _isLoadingMotivation = false;
  int? _ratingOverride;
  bool _hasRatingOverride = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _scaleAnimation = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.5, curve: Curves.elasticOut),
    );
    _opacityAnimation = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.3, 1.0, curve: Curves.easeIn),
    );
    _controller.forward();

    // Reset the timer immediately when CompleteScreen is shown.
    // This puts TimerProvider into idle state, which _AppEntryState
    // detects via _onTimerStateChanged → clears _hasActiveSession
    // → sets _sessionResetComplete = true.
    // The Navigator stack is NOT touched here; CompleteScreen stays
    // visible for the user to read their stats. The stack is only
    // cleared when the user taps "Back to Home" OR when a widget tap
    // comes in (via _ensureMeditationScreen / _resetToHomeScreen).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<TimerProvider>().reset(cancelAlarms: false);
      }
    });
  }

  Future<void> _loadMotivation() async {
    try {
      if (!mounted) return;
      final settings = context.read<SettingsProvider>();
      if (!settings.showQuotes) return;

      final locale = TranslationService.of(context).locale;

      // First, try to load user-imported quotes — these completely replace
      // the built-in quotes when available.
      String? userQuotesJson;
      try {
        userQuotesJson = await settings.getUserQuotes();
      } catch (_) {
        // ignore
      }

      if (!mounted || !settings.showQuotes) return;

      if (userQuotesJson != null) {
        // Use only the user's own quotes
        final allQuotes = <String>[];
        try {
          final userData = json.decode(userQuotesJson);
          if (userData is List) {
            allQuotes.addAll(userData.cast<String>());
          } else if (userData is Map) {
            final localeList = (userData[locale] as List?)?.cast<String>();
            final enList = (userData['en'] as List?)?.cast<String>();
            allQuotes.addAll(localeList ?? enList ?? []);
          }
        } catch (_) {
          // user quotes parse failed, fall through to bundled
        }

        if (allQuotes.isNotEmpty && mounted && settings.showQuotes) {
          setState(() {
            _motivation = allQuotes[Random().nextInt(allQuotes.length)];
            _loadedQuotesLocale = locale;
          });
          return;
        }
      }

      // Fall back to bundled quotes (only if no user quotes were loaded)
      try {
        final data = await rootBundle.loadString('assets/quotes/quotes.json');
        final bundled = json.decode(data) as Map<String, dynamic>;
        final localeQuotes =
            (bundled[locale] as List?)?.cast<String>() ?? [];
        final quotes = localeQuotes.isNotEmpty
            ? localeQuotes
            : ((bundled['en'] as List?)?.cast<String>() ?? []);

        if (quotes.isNotEmpty && mounted && settings.showQuotes) {
          setState(() {
            _motivation = quotes[Random().nextInt(quotes.length)];
            _loadedQuotesLocale = locale;
          });
          return;
        }
      } catch (_) {
        // bundled quotes not available
      }

      // Ultimate fallback
      if (mounted && settings.showQuotes) {
        setState(() {
          _motivation = 'TipitakaPali.org';
          _loadedQuotesLocale = locale;
        });
      }
    } catch (_) {
      if (mounted && context.read<SettingsProvider>().showQuotes) {
        final locale = TranslationService.of(context).locale;
        setState(() {
          _motivation = 'TipitakaPali.org';
          _loadedQuotesLocale = locale;
        });
      }
    } finally {
      _isLoadingMotivation = false;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = TranslationService.of(context);
    final settingsProvider = context.watch<SettingsProvider>();
    final sessionProvider = context.watch<SessionProvider>();

    if (settingsProvider.showQuotes &&
        _loadedQuotesLocale != t.locale &&
        !_isLoadingMotivation) {
      _isLoadingMotivation = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _loadMotivation();
        }
      });
    }

    final isDark =
        settingsProvider.themeMode == 'dark' ||
        (settingsProvider.themeMode == 'deviceTheme' &&
            MediaQuery.platformBrightnessOf(context) == Brightness.dark);
    final theme = isDark ? AppTheme.darkTheme : AppTheme.lightTheme;
    final accentColor = isDark ? AppColors.primaryDark : AppColors.primary;
    final secondaryText = isDark
        ? AppColors.onSurfaceVariantDark
        : AppColors.textSecondaryLight;
    final currentSession = _findCurrentSession(sessionProvider);
    final activeRating = _hasRatingOverride
        ? _ratingOverride
        : currentSession?.rating;

    return Theme(
      data: theme,
      child: Scaffold(
        backgroundColor: theme.colorScheme.surface,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(32, 8, 32, 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ScaleTransition(
                    scale: _scaleAnimation,
                    child: Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.success.withAlpha(30),
                        border: Border.all(color: AppColors.success, width: 3),
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        size: 60,
                        color: AppColors.success,
                      ),
                    ),
                  ),
                  const SizedBox(height: 32),

                  FadeTransition(
                    opacity: _opacityAnimation,
                    child: Column(
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: () {
                              context.read<TimerProvider>().stopSounds();
                              Navigator.of(
                                context,
                              ).popUntil((route) => route.isFirst);
                            },
                            child: Text(t.translate('complete.backToHome')),
                          ),
                        ),

                        const SizedBox(height: 24),

                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 32,
                            vertical: 20,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withAlpha(15)
                                : Colors.black.withAlpha(8),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Column(
                            children: [
                              Text(
                                t.translate('complete.meditationTime'),
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  color: secondaryText,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                TimeUtils.formatDuration(
                                  widget.durationSeconds,
                                ),
                                style: theme.textTheme.headlineLarge?.copyWith(
                                  fontWeight: FontWeight.w300,
                                  fontSize: 48,
                                  letterSpacing: 4,
                                  color: accentColor,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                TimeUtils.formatDurationReadable(
                                  widget.durationSeconds,
                                ),
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  color: secondaryText,
                                ),
                              ),
                              if (currentSession?.intention != null &&
                                  currentSession!.intention!.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: accentColor.withAlpha(25),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.spa_outlined,
                                        size: 14,
                                        color: accentColor,
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          currentSession.intention!,
                                          textAlign: TextAlign.center,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: isDark
                                                    ? AppColors.onSurfaceDark
                                                    : AppColors.onSurfaceLight,
                                                fontWeight: FontWeight.w500,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),

                        const SizedBox(height: 16),

                        Text(
                          widget.isTimedOut
                              ? t.translate('complete.sessionComplete')
                              : t.translate('complete.sessionEnded'),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w400,
                            letterSpacing: 1,
                            color: secondaryText,
                          ),
                        ),

                        const SizedBox(height: 16),

                        // Optional 1-5 Star Rating Card
                        if (currentSession != null)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.white.withAlpha(12)
                                  : Colors.black.withAlpha(6),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  activeRating != null
                                      ? t.translate(
                                          'complete.rated',
                                          args: {'rating': '$activeRating'},
                                        )
                                      : t.translate('complete.rateSession'),
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontSize: 13,
                                    color: secondaryText,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: List.generate(5, (i) {
                                      final star = i + 1;
                                      final isSelected =
                                          (activeRating ?? 0) >= star;
                                      return IconButton(
                                        onPressed: () => _onRateSession(
                                          context,
                                          currentSession,
                                          activeRating == star ? null : star,
                                        ),
                                        icon: Icon(
                                          isSelected
                                              ? Icons.star_rounded
                                              : Icons.star_border_rounded,
                                          size: 32,
                                          color: isSelected
                                              ? const Color(0xFFE6A100)
                                              : secondaryText.withAlpha(140),
                                        ),
                                        tooltip: '$star',
                                      );
                                    }),
                                  ),
                                ),
                              ],
                            ),
                          ),

                        const SizedBox(height: 16),

                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => _onEditSession(context),
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            label: Text(t.translate('editSession.title')),
                          ),
                        ),

                        if (settingsProvider.showQuotes &&
                            _motivation.isNotEmpty) ...[
                          const SizedBox(height: 24),
                          Container(
                            key: const ValueKey('complete_quote_card'),
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 18,
                            ),
                            decoration: BoxDecoration(
                              color: accentColor.withAlpha(14),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: accentColor.withAlpha(45),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Icon(
                                    Icons.format_quote_rounded,
                                    size: 20,
                                    color: accentColor.withAlpha(140),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _motivation,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: theme.colorScheme.onSurface,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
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

  MeditationSession? _findCurrentSession(SessionProvider sessionProvider) {
    if (widget.sessionId != null) {
      for (final s in sessionProvider.sessions) {
        if (s.id == widget.sessionId) {
          return s;
        }
      }
    }
    return sessionProvider.sessions.isNotEmpty
        ? sessionProvider.sessions.first
        : null;
  }

  Future<void> _onRateSession(
    BuildContext context,
    MeditationSession session,
    int? newRating,
  ) async {
    setState(() {
      _hasRatingOverride = true;
      _ratingOverride = newRating;
    });
    final updated = session.copyWith(
      rating: newRating,
      clearRating: newRating == null,
    );
    await context.read<SessionProvider>().updateSession(updated);
  }

  Future<void> _onEditSession(BuildContext context) async {
    final sessionProvider = context.read<SessionProvider>();
    final session = _findCurrentSession(sessionProvider);

    if (session == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              TranslationService.of(context).translate('editSession.notFound'),
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    final updated = await showEditSessionDialog(context, session);
    if (updated != null && context.mounted) {
      setState(() {
        _hasRatingOverride = true;
        _ratingOverride = updated.rating;
      });
      await sessionProvider.updateSession(updated);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              TranslationService.of(context).translate('editSession.updated'),
            ),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.green,
          ),
        );
      }
    }
  }
}
