import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/session_provider.dart';
import '../providers/settings_provider.dart';
import '../services/translation_service.dart';
import '../services/csv_data_service.dart';
import '../theme/colors.dart';
import '../theme/app_theme.dart';
import '../utils/time_utils.dart';
import '../models/meditation_session.dart';
import '../widgets/session_card.dart';
import '../widgets/edit_session_dialog.dart';

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  late DateTime _sessionStartDate;
  late DateTime _sessionEndDate;
  late DateTime _calendarMonth;
  late DateTime _selectedCalendarDay;

  DateTime? _oldestDate;

  // Make futures nullable to avoid LateInitializationError during first build.
  Future<List<dynamic>>? _weeklyDataFuture;
  Future<List<dynamic>>? _monthlyDataFuture;
  Future<List<dynamic>>? _yearlyDataFuture;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _sessionEndDate = DateTime(now.year, now.month, now.day);
    _sessionStartDate = _sessionEndDate.subtract(const Duration(days: 6));
    _calendarMonth = DateTime(now.year, now.month, 1);
    _selectedCalendarDay = DateTime(now.year, now.month, now.day);
    _tabController = TabController(length: 6, vsync: this);

    // Safely load the data after the initial widget build frame completes.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadData();
    });
  }

  void _loadData() {
    final provider = context.read<SessionProvider>();
    final loadFuture = provider.loadSessions();

    setState(() {
      _weeklyDataFuture = loadFuture.then((_) => provider.getWeeklyData());
      _monthlyDataFuture = loadFuture.then((_) => provider.getMonthlyData());
      _yearlyDataFuture = loadFuture.then((_) => provider.getYearlyData());
    });

    _refreshOldestDate();
  }

  void _refreshOldestDate() {
    context
        .read<SessionProvider>()
        .getOldestSessionTimestamp()
        .then((timestamp) {
          if (!mounted) return;
          setState(() {
            if (timestamp == null) {
              _oldestDate = null;
            } else {
              final dt = DateTime.fromMillisecondsSinceEpoch(timestamp);
              _oldestDate = DateTime(dt.year, dt.month, dt.day);
            }
          });
        })
        .catchError((_) {});
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  // Generates short durations to fit clean labels on small screens.
  String _formatShortDuration(int seconds) {
    if (seconds <= 0) return '';
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final remainingSeconds = seconds % 60;

    if (hours > 0) {
      return minutes > 0 ? '${hours}h ${minutes}m' : '${hours}h';
    } else if (minutes > 0) {
      return '${minutes}m';
    } else {
      return '${remainingSeconds}s';
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = TranslationService.of(context);
    final sessionProvider = context.watch<SessionProvider>();
    final settingsProvider = context.watch<SettingsProvider>();

    final isDark =
        settingsProvider.themeMode == 'dark' ||
        (settingsProvider.themeMode == 'deviceTheme' &&
            MediaQuery.platformBrightnessOf(context) == Brightness.dark);
    final theme = isDark ? AppTheme.darkTheme : AppTheme.lightTheme;

    return Theme(
      data: theme,
      child: Scaffold(
        appBar: AppBar(
          title: Text(t.translate('stats.title')),
          // Delete-all button is inside the Sessions tab
          bottom: TabBar(
            controller: _tabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: t.translate('stats.overview')),
              Tab(text: t.translate('stats.sessions')),
              Tab(text: t.translate('stats.calendar')),
              Tab(text: t.translate('stats.weekly')),
              Tab(text: t.translate('stats.monthly')),
              Tab(text: t.translate('stats.yearly')),
            ],
          ),
        ),
        body: SafeArea(
          top: false,
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildOverviewTab(context, sessionProvider),
              _buildSessionsTab(context, sessionProvider),
              _buildCalendarTab(context, sessionProvider),
              _buildWeeklyTab(context, sessionProvider),
              _buildMonthlyTab(context, sessionProvider),
              _buildYearlyTab(context, sessionProvider),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOverviewTab(BuildContext context, SessionProvider provider) {
    final t = TranslationService.of(context);
    if (provider.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primaryColor = isDark ? AppColors.primaryDark : AppColors.primary;
    final streakColor = isDark ? AppColors.tertiaryDark : AppColors.accent;
    final bestStreakColor = isDark
        ? AppColors.secondaryDark
        : AppColors.secondary;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _buildBigCard(
                  context,
                  label: t.translate('stats.totalSessions'),
                  value: '${provider.totalSessions}',
                  icon: Icons.self_improvement,
                  color: primaryColor,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildBigCard(
                  context,
                  label: t.translate('stats.currentStreak'),
                  value:
                      '${provider.currentStreak} ${provider.currentStreak == 1 ? t.translate('stats.day') : t.translate('stats.days')}',
                  icon: Icons.local_fire_department,
                  color: streakColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildBigCard(
                  context,
                  label: t.translate('stats.totalTime'),
                  value: TimeUtils.formatDurationReadable(
                    provider.totalDurationSeconds,
                  ),
                  icon: Icons.access_time,
                  color: AppColors.success,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildBigCard(
                  context,
                  label: t.translate('stats.bestStreak'),
                  value:
                      '${provider.longestStreak} ${provider.longestStreak == 1 ? t.translate('stats.day') : t.translate('stats.days')}',
                  icon: Icons.emoji_events,
                  color: bestStreakColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: primaryColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.show_chart_rounded,
                      color: primaryColor,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.translate('stats.averageSession'),
                          style: theme.textTheme.bodyMedium,
                        ),
                        Text(
                          TimeUtils.formatDurationReadable(
                            provider.averageDurationSeconds.round(),
                          ),
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w300,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            t.translate('stats.thisPeriod'),
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          _buildPeriodRow(
            context,
            t.translate('stats.today'),
            provider.todayDurationSeconds,
          ),
          _buildPeriodRow(
            context,
            t.translate('stats.thisWeek'),
            provider.thisWeekDurationSeconds,
          ),
          _buildPeriodRow(
            context,
            t.translate('stats.last14Days'),
            provider.last14DaysDurationSeconds,
          ),
          _buildPeriodRow(
            context,
            t.translate('stats.thisMonth'),
            provider.thisMonthDurationSeconds,
          ),
          _buildPeriodRow(
            context,
            t.translate('stats.thisYear'),
            provider.thisYearDurationSeconds,
          ),
        ],
      ),
    );
  }

  Widget _buildBigCard(
    BuildContext context, {
    required String label,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: 8),
            Text(
              value,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: color,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(fontSize: 12),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPeriodRow(BuildContext context, String label, int seconds) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(label, style: Theme.of(context).textTheme.bodyLarge),
          ),
          const SizedBox(width: 8),
          Text(
            TimeUtils.formatDurationReadable(seconds),
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            textAlign: TextAlign.right,
          ),
        ],
      ),
    );
  }

  Widget _buildSessionsTab(BuildContext context, SessionProvider provider) {
    final t = TranslationService.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondaryText = isDark
        ? AppColors.onSurfaceVariantDark
        : AppColors.textSecondaryLight;
    final primaryColor = isDark ? AppColors.primaryDark : AppColors.primary;

    if (provider.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (provider.sessions.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.self_improvement,
                size: 80,
                color: primaryColor.withAlpha(110),
              ),
              const SizedBox(height: 16),
              Text(
                t.translate('history.noSessions'),
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w300,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                t.translate('history.noSessionsDesc'),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: secondaryText,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Filter sessions by date range
    final filteredSessions = provider.sessions
        .where((s) {
          final d = DateTime(
            s.startTime.year,
            s.startTime.month,
            s.startTime.day,
          );
          return d.isAtSameMomentAs(_sessionStartDate) ||
              d.isAfter(_sessionStartDate);
        })
        .where((s) {
          final d = DateTime(
            s.startTime.year,
            s.startTime.month,
            s.startTime.day,
          );
          return d.isAtSameMomentAs(_sessionEndDate) ||
              d.isBefore(_sessionEndDate);
        })
        .toList();

    final groupedSessions = <String, List<MeditationSession>>{};
    for (final session in filteredSessions) {
      final dateKey =
          '${session.startTime.year}-${session.startTime.month.toString().padLeft(2, '0')}-${session.startTime.day.toString().padLeft(2, '0')}';
      groupedSessions.putIfAbsent(dateKey, () => []);
      groupedSessions[dateKey]!.add(session);
    }

    final sortedDates = groupedSessions.keys.toList()
      ..sort((a, b) => b.compareTo(a));

    return Column(
      children: [
        // ─── Action bar (always visible when records exist) ─────
        _buildSessionsActionBar(context, provider, filteredSessions),
        const Divider(height: 1),
        // ─── Session list or empty-range prompt ──────────────────
        Expanded(
          child: filteredSessions.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.date_range_rounded,
                          size: 64,
                          color: primaryColor.withAlpha(140),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          t.translate('history.noSessionsInRange'),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          t.translate(
                            'history.noSessionsInRangeDesc',
                            args: {'count': '${provider.sessions.length}'},
                          ),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: secondaryText,
                          ),
                        ),
                        const SizedBox(height: 16),
                        OutlinedButton.icon(
                          onPressed: () => _showAllSessionsRange(provider),
                          icon: const Icon(Icons.history_rounded, size: 18),
                          label: Text(t.translate('stats.showAllSessions')),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(top: 8, bottom: 24),
                  itemCount: sortedDates.length,
                  itemBuilder: (context, index) {
                    final dateKey = sortedDates[index];
                    final sessions = groupedSessions[dateKey]!;
                    final date = DateTime.parse(dateKey);

                    final totalSeconds = sessions.fold(
                      0,
                      (sum, s) => sum + s.durationSeconds,
                    );

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Wrap(
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  runSpacing: 4,
                                  children: [
                                    Text(
                                      TimeUtils.formatDate(date),
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: primaryColor.withAlpha(25),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        '${sessions.length} ${sessions.length == 1 ? t.translate('history.session') : t.translate('history.sessions')}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: primaryColor,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                TimeUtils.formatDurationReadable(totalSeconds),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: secondaryText,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        ...sessions.map(
                          (session) => SessionCard(
                            id: session.id,
                            startTime: session.startTime,
                            durationSeconds: session.durationSeconds,
                            completed: session.completed,
                            notes: session.notes,
                            intention: session.intention,
                            rating: session.rating,
                            onDelete: () => _confirmDelete(context, session.id),
                            onEdit: () => _onEditSession(context, session),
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

  void _showAllSessionsRange(SessionProvider provider) {
    if (provider.sessions.isEmpty) return;
    DateTime earliest = provider.sessions.first.startTime;
    DateTime latest = provider.sessions.first.startTime;
    for (final s in provider.sessions) {
      if (s.startTime.isBefore(earliest)) earliest = s.startTime;
      if (s.startTime.isAfter(latest)) latest = s.startTime;
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final latestDay = DateTime(latest.year, latest.month, latest.day);
    setState(() {
      _sessionStartDate = DateTime(earliest.year, earliest.month, earliest.day);
      _sessionEndDate = latestDay.isAfter(today) ? latestDay : today;
    });
  }

  void _setQuickDaysRange(int days) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    setState(() {
      _sessionEndDate = today;
      _sessionStartDate = today.subtract(Duration(days: days - 1));
    });
  }

  Widget _buildSessionsActionBar(
    BuildContext context,
    SessionProvider provider,
    List<MeditationSession> filteredSessions,
  ) {
    final t = TranslationService.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondaryText = isDark
        ? AppColors.onSurfaceVariantDark
        : AppColors.textSecondaryLight;
    final primaryColor = isDark ? AppColors.primaryDark : AppColors.primary;

    final filteredTotalSeconds = filteredSessions.fold(
      0,
      (sum, s) => sum + s.durationSeconds,
    );
    final sessionCount = filteredSessions.length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Row 1: From / To date pickers + quick range chips ──
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 8,
            children: [
              _buildDateChip(
                context,
                label: t.translate('stats.from'),
                date: _sessionStartDate,
                onTap: () => _pickDate(isStart: true),
              ),
              Icon(
                Icons.arrow_forward,
                size: 16,
                color: secondaryText,
              ),
              _buildDateChip(
                context,
                label: t.translate('stats.to'),
                date: _sessionEndDate,
                onTap: () => _pickDate(isStart: false),
              ),
              _buildRangeChip(
                context,
                label: t.translate('stats.last7Days'),
                primaryColor: primaryColor,
                onTap: () => _setQuickDaysRange(7),
              ),
              _buildRangeChip(
                context,
                label: t.translate('stats.last30Days'),
                primaryColor: primaryColor,
                onTap: () => _setQuickDaysRange(30),
              ),
              _buildRangeChip(
                context,
                label: t.translate('stats.all'),
                primaryColor: primaryColor,
                onTap: () => _showAllSessionsRange(provider),
              ),
            ],
          ),
          const SizedBox(height: 6),
          // ── Row 2: Summary + Copy (Text/CSV) + Export CSV ──
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                '$sessionCount ${sessionCount == 1 ? t.translate('history.session') : t.translate('history.sessions')} — ${TimeUtils.formatDurationReadable(filteredTotalSeconds)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: secondaryText,
                ),
              ),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 4,
                runSpacing: 4,
                children: [
                  PopupMenuButton<String>(
                    key: const ValueKey('stats_copy_menu_btn'),
                    enabled: filteredSessions.isNotEmpty,
                    tooltip: t.translate('stats.copy'),
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      Icons.copy_rounded,
                      size: 20,
                      color: filteredSessions.isEmpty
                          ? theme.disabledColor
                          : null,
                    ),
                    onSelected: (choice) {
                      if (choice == 'csv') {
                        _copySessionsAsCsvToClipboard(
                          context,
                          filteredSessions,
                        );
                      } else {
                        _copySessionsToClipboard(
                          context,
                          filteredSessions,
                          _sessionStartDate,
                          _sessionEndDate,
                        );
                      }
                    },
                    itemBuilder: (ctx) => [
                      PopupMenuItem<String>(
                        value: 'text',
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.notes_rounded, size: 18),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(t.translate('stats.copyText')),
                            ),
                          ],
                        ),
                      ),
                      PopupMenuItem<String>(
                        value: 'csv',
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.table_chart_outlined, size: 18),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(t.translate('stats.copyCsv')),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Builder(
                    builder: (btnCtx) {
                      final disabled = filteredSessions.isEmpty;
                      final btnColor = disabled
                          ? theme.disabledColor
                          : primaryColor;
                      return Tooltip(
                        message: t.translate('stats.exportFiltered'),
                        child: InkWell(
                          key: const ValueKey('stats_export_csv_btn'),
                          borderRadius: BorderRadius.circular(8),
                          onTap: disabled
                              ? null
                              : () => _exportFilteredSessions(
                                  btnCtx,
                                  filteredSessions,
                                  _sessionStartDate,
                                  _sessionEndDate,
                                ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: disabled
                                  ? Colors.transparent
                                  : primaryColor.withAlpha(18),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: disabled
                                    ? theme.disabledColor.withAlpha(80)
                                    : primaryColor.withAlpha(70),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.file_upload_outlined,
                                  size: 16,
                                  color: btnColor,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    t.translate('stats.exportCsv'),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: btnColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRangeChip(
    BuildContext context, {
    required String label,
    required Color primaryColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: primaryColor.withAlpha(18),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: primaryColor.withAlpha(60)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: primaryColor,
          ),
        ),
      ),
    );
  }

  Widget _buildDateChip(
    BuildContext context, {
    required String label,
    required DateTime date,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondaryText = isDark
        ? AppColors.onSurfaceVariantDark
        : AppColors.textSecondaryLight;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: theme.dividerColor),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.calendar_today,
              size: 14,
              color: secondaryText,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                '$label ${_formatShortDate(date)}',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatShortDate(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  Future<void> _pickDate({required bool isStart}) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final now = DateTime.now();
    final lastDate = DateTime(now.year, now.month, now.day).add(
      const Duration(days: 1),
    );
    var firstDate = _oldestDate ?? DateTime(2000);
    if (firstDate.isAfter(lastDate)) {
      firstDate = lastDate;
    }
    var initial = isStart ? _sessionStartDate : _sessionEndDate;
    if (initial.isBefore(firstDate)) initial = firstDate;
    if (initial.isAfter(lastDate)) initial = lastDate;

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstDate,
      lastDate: lastDate,
      builder: (ctx, child) {
        return Theme(
          data: Theme.of(ctx).copyWith(
            colorScheme: isDark
                ? const ColorScheme.dark(primary: AppColors.primaryDark)
                : const ColorScheme.light(primary: AppColors.primary),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        if (isStart) {
          _sessionStartDate = DateTime(picked.year, picked.month, picked.day);
          // Ensure start is not after end
          if (_sessionStartDate.isAfter(_sessionEndDate)) {
            _sessionEndDate = _sessionStartDate;
          }
        } else {
          _sessionEndDate = DateTime(picked.year, picked.month, picked.day);
          // Ensure end is not before start
          if (_sessionEndDate.isBefore(_sessionStartDate)) {
            _sessionStartDate = _sessionEndDate;
          }
        }
      });
    }
  }

  void _copySessionsToClipboard(
    BuildContext context,
    List<MeditationSession> sessions,
    DateTime startDate,
    DateTime endDate,
  ) {
    final t = TranslationService.of(context);

    final buffer = StringBuffer();
    final rangeLabel =
        '${_formatShortDate(startDate)} — ${_formatShortDate(endDate)}';
    buffer.writeln('${t.translate('stats.title')} — $rangeLabel');
    buffer.writeln('─' * 32);
    buffer.writeln();

    // Group by date
    final grouped = <String, List<MeditationSession>>{};
    for (final session in sessions) {
      final key =
          '${session.startTime.year}-${session.startTime.month.toString().padLeft(2, '0')}-${session.startTime.day.toString().padLeft(2, '0')}';
      grouped.putIfAbsent(key, () => []);
      grouped[key]!.add(session);
    }

    final sortedDates = grouped.keys.toList()..sort((a, b) => b.compareTo(a));

    int totalSeconds = 0;
    for (final dateKey in sortedDates) {
      final daySessions = grouped[dateKey]!;
      final dayTotal = daySessions.fold(0, (sum, s) => sum + s.durationSeconds);
      totalSeconds += dayTotal;

      buffer.writeln(
        '$dateKey — ${TimeUtils.formatDurationReadable(dayTotal)} (${daySessions.length} ${daySessions.length == 1 ? t.translate('history.session') : t.translate('history.sessions')})',
      );
      for (final session in daySessions) {
        final status = session.completed ? '✓' : '✗';
        final parts = <String>[
          '  $status ${TimeUtils.formatDurationReadable(session.durationSeconds)}',
        ];
        if (session.rating != null && session.rating! > 0) {
          parts.add('[★${session.rating}/5]');
        }
        if (session.intention != null && session.intention!.isNotEmpty) {
          parts.add('(${session.intention})');
        }
        if (session.notes != null && session.notes!.isNotEmpty) {
          parts.add('- ${session.notes}');
        }
        buffer.writeln(parts.join(' '));
      }
    }

    buffer.writeln();
    buffer.writeln('─' * 32);
    final count = sessions.length;
    buffer.writeln(
      '${t.translate('stats.totalTime')}: ${TimeUtils.formatDurationReadable(totalSeconds)} — $count ${count == 1 ? t.translate('history.session') : t.translate('history.sessions')}',
    );

    Clipboard.setData(ClipboardData(text: buffer.toString()));

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(t.translate('stats.copied')),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _copySessionsAsCsvToClipboard(
    BuildContext context,
    List<MeditationSession> sessions,
  ) {
    final t = TranslationService.of(context);
    final csvString = CsvDataService.encodeSessionsToCsv(sessions);
    Clipboard.setData(ClipboardData(text: csvString));

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(t.translate('stats.copiedCsv')),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _exportFilteredSessions(
    BuildContext context,
    List<MeditationSession> sessions,
    DateTime startDate,
    DateTime endDate,
  ) async {
    if (sessions.isEmpty) return;

    final box = context.findRenderObject() as RenderBox?;
    final origin = box != null ? box.localToGlobal(Offset.zero) & box.size : null;

    try {
      final filename =
          'ekatimer_${_formatShortDate(startDate)}_${_formatShortDate(endDate)}.csv';
      await CsvDataService.exportSessionsToCsv(
        sessions,
        filename: filename,
        sharePositionOrigin: origin,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              TranslationService.of(context).translate('stats.exported'),
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${TranslationService.of(context).translate('stats.exportFailed')}: $e',
            ),
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _onEditSession(
    BuildContext context,
    MeditationSession session,
  ) async {
    final updated = await showEditSessionDialog(context, session);
    if (updated != null && context.mounted) {
      final provider = context.read<SessionProvider>();
      await provider.updateSession(updated);
      if (mounted) {
        setState(() {
          _weeklyDataFuture = provider.getWeeklyData();
          _monthlyDataFuture = provider.getMonthlyData();
          _yearlyDataFuture = provider.getYearlyData();
        });
      }
      _refreshOldestDate();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(TranslationService.of(context).translate('editSession.updated')),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.green,
          ),
        );
      }
    }
  }

  void _confirmDelete(BuildContext context, String id) {
    final t = TranslationService.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.translate('history.deleteSession')),
        content: Text(t.translate('history.deleteConfirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(t.translate('history.cancel')),
          ),
          TextButton(
            onPressed: () async {
              final provider = context.read<SessionProvider>();
              Navigator.of(ctx).pop();
              await provider.deleteSession(id);
              if (mounted) {
                setState(() {
                  _weeklyDataFuture = provider.getWeeklyData();
                  _monthlyDataFuture = provider.getMonthlyData();
                  _yearlyDataFuture = provider.getYearlyData();
                });
              }
              _refreshOldestDate();
            },
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: Text(t.translate('history.delete')),
          ),
        ],
      ),
    );
  }

  Widget _buildCalendarTab(BuildContext context, SessionProvider provider) {
    final t = TranslationService.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primaryColor = isDark ? AppColors.primaryDark : AppColors.primary;
    final secondaryText = isDark
        ? AppColors.onSurfaceVariantDark
        : AppColors.textSecondaryLight;

    if (provider.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    // Group all sessions by normalized local date (year-month-day)
    final sessionsByDay = <DateTime, List<MeditationSession>>{};
    for (final session in provider.sessions) {
      final dayKey = DateTime(
        session.startTime.year,
        session.startTime.month,
        session.startTime.day,
      );
      sessionsByDay.putIfAbsent(dayKey, () => []).add(session);
    }

    final year = _calendarMonth.year;
    final month = _calendarMonth.month;
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final firstWeekdayOffset = DateTime(year, month, 1).weekday - 1; // Mon=0..Sun=6

    int monthTotalSeconds = 0;
    int monthSessionCount = 0;
    int monthActiveDays = 0;
    for (int d = 1; d <= daysInMonth; d++) {
      final list = sessionsByDay[DateTime(year, month, d)];
      if (list != null && list.isNotEmpty) {
        monthActiveDays++;
        monthSessionCount += list.length;
        monthTotalSeconds += list.fold(0, (s, e) => s + e.durationSeconds);
      }
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final currentMonth = DateTime(now.year, now.month, 1);
    final isCurrentMonth = _calendarMonth.year == currentMonth.year &&
        _calendarMonth.month == currentMonth.month;

    final selectedDayKey = DateTime(
      _selectedCalendarDay.year,
      _selectedCalendarDay.month,
      _selectedCalendarDay.day,
    );
    final selectedDaySessions = sessionsByDay[selectedDayKey] ?? const [];
    final selectedDayDuration = selectedDaySessions.fold(
      0,
      (sum, s) => sum + s.durationSeconds,
    );

    final weekdayKeys = const [
      'weekday.mon',
      'weekday.tue',
      'weekday.wed',
      'weekday.thu',
      'weekday.fri',
      'weekday.sat',
      'weekday.sun',
    ];

    final monthName = t.translate('month.$month');
    final monthTitle = '$monthName $year';

    final totalGridCells = firstWeekdayOffset + daysInMonth;
    final weekRows = (totalGridCells + 6) ~/ 7;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Month header with prev / next / Today ──
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: () {
                  setState(() {
                    _calendarMonth = DateTime(year, month - 1, 1);
                    _selectedCalendarDay = _calendarMonth;
                  });
                },
              ),
              Expanded(
                child: Text(
                  monthTitle,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (!isCurrentMonth ||
                  selectedDayKey != today)
                TextButton(
                  onPressed: () {
                    setState(() {
                      _calendarMonth = currentMonth;
                      _selectedCalendarDay = today;
                    });
                  },
                  child: Text(t.translate('stats.todayBtn')),
                ),
              IconButton(
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: !_calendarMonth.isBefore(currentMonth)
                    ? null
                    : () {
                        setState(() {
                          _calendarMonth = DateTime(year, month + 1, 1);
                          _selectedCalendarDay = _calendarMonth;
                        });
                      },
              ),
            ],
          ),
          const SizedBox(height: 8),

          // ── Month summary strip ──
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: _buildCalendarStatItem(
                      context,
                      label: t.translate('stats.totalSessions'),
                      value: '$monthSessionCount',
                      color: primaryColor,
                    ),
                  ),
                  Expanded(
                    child: _buildCalendarStatItem(
                      context,
                      label: t.translate('stats.totalTime'),
                      value: TimeUtils.formatDurationReadable(monthTotalSeconds),
                      color: AppColors.success,
                    ),
                  ),
                  Expanded(
                    child: _buildCalendarStatItem(
                      context,
                      label: t.translate('stats.activeDays'),
                      value: '$monthActiveDays/$daysInMonth',
                      color: isDark ? AppColors.tertiaryDark : AppColors.accent,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // ── Weekday headers ──
          Row(
            children: weekdayKeys.map((key) {
              return Expanded(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      t.translate(key),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: secondaryText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 6),

          // ── Calendar Grid ──
          Column(
            children: List.generate(weekRows, (weekIndex) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: List.generate(7, (colIndex) {
                    final cellIndex = weekIndex * 7 + colIndex;
                    final dayNum = cellIndex - firstWeekdayOffset + 1;
                    if (dayNum < 1 || dayNum > daysInMonth) {
                      return const Expanded(child: SizedBox(height: 52));
                    }

                    final cellDate = DateTime(year, month, dayNum);
                    final daySessions = sessionsByDay[cellDate] ?? const [];
                    final daySeconds = daySessions.fold(
                      0,
                      (sum, s) => sum + s.durationSeconds,
                    );
                    final isToday = cellDate == today;
                    final isSelected = cellDate == selectedDayKey;
                    final isFuture = cellDate.isAfter(today);

                    Color cellBg;
                    if (daySeconds <= 0) {
                      cellBg = isDark
                          ? Colors.white.withAlpha(10)
                          : Colors.black.withAlpha(8);
                    } else if (daySeconds < 1800) {
                      cellBg = primaryColor.withAlpha(isDark ? 45 : 34);
                    } else if (daySeconds < 3600) {
                      cellBg = primaryColor.withAlpha(isDark ? 85 : 72);
                    } else if (daySeconds < 7200) {
                      cellBg = primaryColor.withAlpha(isDark ? 180 : 215);
                    } else {
                      cellBg = primaryColor.withAlpha(isDark ? 235 : 248);
                    }

                    final bool strongFill = daySeconds >= 3600;
                    final Color dayTextColor = strongFill
                        ? (isDark ? AppColors.onPrimaryDark : Colors.white)
                        : isFuture
                        ? secondaryText.withAlpha(140)
                        : theme.colorScheme.onSurface;
                    final Color durationTextColor = strongFill
                        ? (isDark ? AppColors.onPrimaryDark : Colors.white)
                        : (isDark
                              ? AppColors.primaryFixed
                              : AppColors.onPrimaryFixedVariant);

                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: GestureDetector(
                          key: ValueKey(
                            'calendar_day_${cellDate.year}_${cellDate.month}_${cellDate.day}',
                          ),
                          onTap: () {
                            setState(() {
                              _selectedCalendarDay = cellDate;
                            });
                          },
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 52),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 3,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: cellBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isSelected
                                    ? primaryColor
                                    : isToday
                                    ? primaryColor.withAlpha(150)
                                    : Colors.transparent,
                                width: isSelected ? 2 : 1.2,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          '$dayNum',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: isToday || isSelected
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                            color: dayTextColor,
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (isToday) ...[
                                      const SizedBox(width: 2),
                                      Container(
                                        width: 4,
                                        height: 4,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: strongFill
                                              ? dayTextColor
                                              : primaryColor,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                if (daySeconds > 0) ...[
                                  const SizedBox(height: 2),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      _formatCalendarCellDuration(daySeconds),
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: durationTextColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              );
            }),
          ),

          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 12),

          // ── Selected Day Sessions ──
          Row(
            children: [
              Expanded(
                child: Text(
                  TimeUtils.formatDate(selectedDayKey),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (selectedDaySessions.isNotEmpty)
                Text(
                  '${selectedDaySessions.length} ${selectedDaySessions.length == 1 ? t.translate('history.session') : t.translate('history.sessions')} · ${TimeUtils.formatDurationReadable(selectedDayDuration)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: secondaryText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (selectedDaySessions.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text(
                t.translate('stats.noSessionsOnDay'),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: secondaryText,
                ),
              ),
            )
          else
            ...selectedDaySessions.map(
              (session) => SessionCard(
                id: session.id,
                startTime: session.startTime,
                durationSeconds: session.durationSeconds,
                completed: session.completed,
                notes: session.notes,
                intention: session.intention,
                rating: session.rating,
                onDelete: () => _confirmDelete(context, session.id),
                onEdit: () => _onEditSession(context, session),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCalendarStatItem(
    BuildContext context, {
    required String label,
    required String value,
    required Color color,
  }) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall,
        ),
      ],
    );
  }

  String _formatCalendarCellDuration(int seconds) {
    if (seconds < 60) return '${seconds}s';
    final totalMinutes = seconds ~/ 60;
    final hours = totalMinutes ~/ 60;
    final mins = totalMinutes % 60;
    if (hours > 0 && mins > 0) {
      return '${hours}h${mins}m';
    }
    if (hours > 0) return '${hours}h';
    return '${mins}m';
  }

  Widget _buildWeeklyTab(BuildContext context, SessionProvider provider) {
    final t = TranslationService.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (_weeklyDataFuture == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return FutureBuilder<List<dynamic>>(
      future: _weeklyDataFuture,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final data = snapshot.data!;
        final accent = isDark ? AppColors.primaryDark : AppColors.primary;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.translate('stats.weeklyTitle'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 24),
              SizedBox(
                key: const ValueKey('stats_weekly_chart'),
                height: 270,
                child: _buildBarChart(
                  context,
                  data: data,
                  barColor: accent,
                ),
              ),
              if (data.isNotEmpty) ...[
                const SizedBox(height: 20),
                _buildPeriodBreakdownCard(
                  context,
                  key: const ValueKey('stats_weekly_breakdown'),
                  items: data.reversed
                      .map((d) => (
                            label: d.label as String,
                            durationSeconds: d.durationSeconds as int,
                          ))
                      .toList(),
                  accentColor: accent,
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildMonthlyTab(BuildContext context, SessionProvider provider) {
    final t = TranslationService.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (_monthlyDataFuture == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return FutureBuilder<List<dynamic>>(
      future: _monthlyDataFuture,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final data = snapshot.data!;
        final accent =
            isDark ? AppColors.secondaryDark : AppColors.secondary;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.translate('stats.monthlyTitle'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 24),
              SizedBox(
                key: const ValueKey('stats_monthly_chart'),
                height: 270,
                child: _buildBarChart(
                  context,
                  data: data,
                  barColor: accent,
                ),
              ),
              if (data.isNotEmpty) ...[
                const SizedBox(height: 20),
                _buildPeriodBreakdownCard(
                  context,
                  key: const ValueKey('stats_monthly_breakdown'),
                  items: data.reversed
                      .map((d) => (
                            label: d.label as String,
                            durationSeconds: d.durationSeconds as int,
                          ))
                      .toList(),
                  accentColor: accent,
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildYearlyTab(BuildContext context, SessionProvider provider) {
    final t = TranslationService.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (_yearlyDataFuture == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return FutureBuilder<List<dynamic>>(
      future: _yearlyDataFuture,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final data = snapshot.data!;
        const itemsPerRow = 4;
        final rowCount = (data.length + itemsPerRow - 1) ~/ itemsPerRow;
        const rowHeight = 190.0;
        final chartHeight = data.isEmpty ? 120.0 : rowCount * rowHeight;
        final accent = isDark ? AppColors.primaryDark : AppColors.primary;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.translate('stats.yearlyTitle'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 24),
              SizedBox(
                key: const ValueKey('stats_yearly_chart'),
                height: chartHeight,
                child: _buildYearlyChart(
                  context,
                  data: data,
                  barColor: isDark
                      ? AppColors.primaryDark.withAlpha(200)
                      : AppColors.primary.withAlpha(180),
                  itemsPerRow: itemsPerRow,
                ),
              ),
              if (data.isNotEmpty) ...[
                const SizedBox(height: 20),
                _buildPeriodBreakdownCard(
                  context,
                  key: const ValueKey('stats_yearly_breakdown'),
                  items: data
                      .map((d) => (
                            label: d.label as String,
                            durationSeconds: d.durationSeconds as int,
                          ))
                      .toList(),
                  accentColor: accent,
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildPeriodBreakdownCard(
    BuildContext context, {
    required Key key,
    required List<({String label, int durationSeconds})> items,
    required Color accentColor,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondaryText = isDark
        ? AppColors.onSurfaceVariantDark
        : AppColors.textSecondaryLight;

    return Card(
      key: key,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (int i = 0; i < items.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        items[i].label,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontSize: 17,
                          fontWeight: items[i].durationSeconds > 0
                              ? FontWeight.w500
                              : FontWeight.w400,
                          color: items[i].durationSeconds > 0
                              ? theme.colorScheme.onSurface
                              : secondaryText,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Text(
                        TimeUtils.formatDurationReadable(
                          items[i].durationSeconds,
                        ),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: items[i].durationSeconds > 0
                              ? accentColor
                              : secondaryText,
                        ),
                        textAlign: TextAlign.right,
                      ),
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

  Widget _buildChartBarColumn(
    BuildContext context, {
    required String label,
    required int seconds,
    required int maxSeconds,
    required double maxBarHeight,
    required Color barColor,
  }) {
    final theme = Theme.of(context);
    final bool hasValue = seconds > 0;
    final height = maxSeconds > 0 ? (seconds / maxSeconds) * maxBarHeight : 0.0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          SizedBox(
            height: 24,
            child: hasValue
                ? FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _formatShortDuration(seconds),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurface,
                      ),
                      maxLines: 1,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          const SizedBox(height: 6),
          Container(
            height: height.clamp(4.0, maxBarHeight),
            decoration: BoxDecoration(
              color: hasValue
                  ? barColor
                  : theme.dividerColor.withValues(alpha: 0.15),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(6),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 24,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurface,
                ),
                maxLines: 1,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Yearly bar chart that splits years into multiple rows (4 per row)
  /// so labels and bar values remain large and easy to read.
  Widget _buildYearlyChart(
    BuildContext context, {
    required List<dynamic> data,
    required Color barColor,
    int itemsPerRow = 4,
  }) {
    final t = TranslationService.of(context);
    if (data.isEmpty) {
      return Center(
        child: Text(
          t.translate('stats.noData'),
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      );
    }

    // Group data into rows of itemsPerRow each.
    final rows = <List<dynamic>>[];
    for (int i = 0; i < data.length; i += itemsPerRow) {
      final end = (i + itemsPerRow < data.length)
          ? i + itemsPerRow
          : data.length;
      rows.add(data.sublist(i, end));
    }

    return Column(
      children: rows.map((rowData) {
        final maxSeconds = rowData.fold<int>(
          0,
          (max, d) => d.durationSeconds > max ? d.durationSeconds : max,
        );

        return Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Real data bars.
              ...rowData.map((point) {
                return Expanded(
                  child: _buildChartBarColumn(
                    context,
                    label: point.label,
                    seconds: point.durationSeconds,
                    maxSeconds: maxSeconds,
                    maxBarHeight: 110.0,
                    barColor: barColor,
                  ),
                );
              }),
              // Invisible spacers for partial last row so bar widths stay consistent.
              if (rowData.length < itemsPerRow)
                ...List.generate(
                  itemsPerRow - rowData.length,
                  (_) => const Expanded(child: SizedBox.shrink()),
                ),
            ],
          ),
        );
      }).toList(),
    );
  }

  // Unified bar chart component with generous column widths so labels stay readable.
  Widget _buildBarChart(
    BuildContext context, {
    required List<dynamic> data,
    required Color barColor,
  }) {
    final t = TranslationService.of(context);
    if (data.isEmpty) {
      return Center(
        child: Text(
          t.translate('stats.noData'),
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      );
    }

    final maxSeconds = data.fold<int>(
      0,
      (max, d) => d.durationSeconds > max ? d.durationSeconds : max,
    );

    const minColumnWidth = 60.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final needsHorizontalScroll =
            data.length * minColumnWidth > constraints.maxWidth;

        if (needsHorizontalScroll) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            reverse: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: data.map((point) {
                return SizedBox(
                  width: minColumnWidth,
                  child: _buildChartBarColumn(
                    context,
                    label: point.label,
                    seconds: point.durationSeconds,
                    maxSeconds: maxSeconds,
                    maxBarHeight: 160.0,
                    barColor: barColor,
                  ),
                );
              }).toList(),
            ),
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: data.map((point) {
            return Expanded(
              child: _buildChartBarColumn(
                context,
                label: point.label,
                seconds: point.durationSeconds,
                maxSeconds: maxSeconds,
                maxBarHeight: 160.0,
                barColor: barColor,
              ),
            );
          }).toList(),
        );
      },
    );
  }
}
