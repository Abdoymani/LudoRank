import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:ludo_rank/shared/widgets/arabic_text.dart';
import 'package:ludo_rank/app/app_routes.dart';
import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/features/backup/data/data_export_service.dart';
import 'package:ludo_rank/core/settings/app_settings.dart';
import 'package:ludo_rank/features/backup/data/backup_restore_service.dart';
import 'package:ludo_rank/features/backup/presentation/weekly_backup_platform.dart';
import 'package:ludo_rank/features/backup/presentation/widgets/backup_sheet.dart';
import 'package:ludo_rank/features/error_log/domain/error_log.dart';
import 'package:ludo_rank/features/home/domain/entities/dashboard_summary.dart';
import 'package:ludo_rank/features/home/presentation/match_resumer.dart';
import 'package:ludo_rank/features/home/presentation/providers/home_provider.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/ludo_game/presentation/widgets/game_mode_widgets.dart';
import 'package:ludo_rank/shared/widgets/app_ui.dart';
import 'package:ludo_rank/features/home/presentation/widgets/honours_board_card.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart';
import 'package:ludo_rank/features/tournaments/domain/services/honours_service.dart';
import 'package:ludo_rank/features/tournaments/presentation/widgets/create_tournament_dialog.dart';
import 'package:ludo_rank/features/tournaments/presentation/widgets/tournament_card.dart';
import 'package:ludo_rank/shared/widgets/app_error_widget.dart';
import 'package:ludo_rank/shared/widgets/app_loading.dart';
import 'package:ludo_rank/shared/widgets/app_scaffold.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await _reload();
      await _weeklyBackup();
    });
  }

  /// Saves the weekly copy on the phone when one is due (phones only, see
  /// [weeklyBackupSupported]).
  Future<void> _weeklyBackup() async {
    if (!weeklyBackupSupported) return;
    if (!sl.isRegistered<BackupRestoreService>()) return;
    try {
      final file = await sl<BackupRestoreService>().weeklyBackupIfDue();
      if (file != null) debugPrint('Weekly backup saved.');
    } catch (e) {
      debugPrint('Weekly backup failed: $e');
    }
  }

  HonoursBoard? _honours;

  Future<void> _reload() async {
    final dashboard = context.read<HomeProvider>().loadDashboard();
    await Future.wait([dashboard, _loadHonours()]);
  }

  Future<void> _loadHonours() async {
    if (!sl.isRegistered<HonoursService>()) return;
    try {
      final board = await sl<HonoursService>().board();
      if (mounted) setState(() => _honours = board);
    } catch (e) {
      debugPrint('Honours board failed: $e');
    }
  }

  BackupDependencies _backupDependencies() => BackupDependencies(
    exportService: () => sl<DataExportService>(),
    restoreService: () => sl<BackupRestoreService>(),
    settings: sl<AppSettings>(),
    errorLog: () => sl<ErrorLog>(),
  );

  /// After a backup or a restore: the counts and the reminder change.
  void _afterBackupChange() {
    if (!mounted) return;
    setState(() {});
    _reload();
  }

  Future<void> _backupFromReminder() async {
    await exportAndShare(context, _backupDependencies());
    _afterBackupChange();
  }

  Future<void> _snoozeBackupReminder() async {
    await sl<AppSettings>().setBackupReminderSnoozedUntil(
      DateTime.now().add(const Duration(days: 3)),
    );
    if (mounted) setState(() {});
  }

  Widget? _buildBackupReminder(HomeProvider provider) {
    if (!sl.isRegistered<AppSettings>()) return null;
    final settings = sl<AppSettings>();
    final now = DateTime.now();
    final remind = shouldRemindBackup(
      lastBackupAt: settings.lastBackupAt,
      snoozedUntil: settings.backupReminderSnoozedUntil,
      now: now,
      hasData: provider.matchesCount > 0,
    );
    if (!remind) return null;
    return BackupReminderCard(
      lastBackupAt: settings.lastBackupAt,
      now: now,
      onBackup: _backupFromReminder,
      onLater: _snoozeBackupReminder,
    );
  }

  /// Opens [location] and refreshes the counts when coming back.
  Future<void> _open(String location) async {
    await context.push(location);
    if (mounted) await _reload();
  }

  Future<void> _createTournament() async {
    await createTournamentAndOpen(context);
    if (mounted) await _reload();
  }

  Future<void> _resume(MatchOverview match) async {
    await resumeMatch(context, match);
    if (mounted) await _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<HomeProvider>(
      builder: (context, provider, child) {
        return AppScaffold(
          title: 'LudoRank',
          actions: [
            BackupButton(
              dependencies: _backupDependencies,
              onChanged: _afterBackupChange,
            ),
          ],
          body: _buildBody(provider),
        );
      },
    );
  }

  Widget _buildBody(HomeProvider provider) {
    final dashboard = provider.dashboard;

    if (dashboard == null && provider.isLoading) {
      return const AppLoading();
    }

    if (dashboard == null && provider.error != null) {
      return AppErrorWidget(message: provider.error!, onRetry: _reload);
    }

    final resumable = dashboard?.resumableMatch;
    final backupReminder = _buildBackupReminder(provider);

    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const _HomeHero(),
          const SizedBox(height: 16),
          if (backupReminder != null) ...[
            backupReminder,
            const SizedBox(height: 16),
          ],
          if (resumable != null) ...[
            _ResumeMatchCard(
              match: resumable,
              onResume: () => _resume(resumable),
            ),
            const SizedBox(height: 16),
          ],

          ElevatedButton.icon(
            onPressed: _createTournament,
            icon: const Icon(Icons.emoji_events),
            label: const Text(
              'إنشاء بطولة جديدة',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
            ),
          ),

          const SizedBox(height: 16),

          // One short row of counts that open their lists.
          Row(
            children: [
              Expanded(
                child: StatTile(
                  icon: Icons.people_alt_rounded,
                  label: 'اللاعبون',
                  value: '${provider.playersCount}',
                  onTap: () => _open(AppRoutes.players),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: StatTile(
                  icon: Icons.emoji_events_rounded,
                  label: 'البطولات',
                  value: '${provider.tournamentsCount}',
                  onTap: () => _open(AppRoutes.tournaments),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: StatTile(
                  icon: Icons.sports_esports_rounded,
                  label: 'المباريات',
                  value: '${provider.matchesCount}',
                  onTap: () => _open(AppRoutes.matches),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          _LastTournamentCard(
            summary: dashboard?.lastTournament,
            onOpen: (id) => _open('${AppRoutes.tournaments}/$id'),
            onCreate: _createTournament,
          ),

          if (_honours != null && !_honours!.isEmpty) ...[
            const SizedBox(height: 12),
            HonoursBoardCard(board: _honours!),
          ],

          const SizedBox(height: 12),

          const _ModesGuideCard(),
        ],
      ),
    );
  }
}

/// Welcome banner at the top of the home page: the logo on a soft wash of
/// the theme's accent.
class _HomeHero extends StatelessWidget {
  const _HomeHero();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primary.withValues(alpha: 0.30),
            scheme.primary.withValues(alpha: 0.08),
          ],
        ),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              width: 68,
              height: 68,
              // The artwork has a thin frame; zoom in a little to hide it.
              child: Transform.scale(
                scale: 1.12,
                child: Image.asset(
                  'assets/images/branding/ludorank_logo.png',
                  fit: BoxFit.cover,
                  semanticLabel: 'LudoRank',
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'LudoRank',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'نظّم بطولات لودو، سجّل النتائج وتابع الترتيب',
                  style: theme.textTheme.bodyMedium,
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.left,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens the game modes guide.
class _ModesGuideCard extends StatelessWidget {
  const _ModesGuideCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showGameModesGuide(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: accentInk(context).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(Icons.menu_book_rounded, color: accentInk(context)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'أنماط اللعب',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.left,
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: 8,
                      runSpacing: 2,
                      children: [
                        for (final mode in GameMode.values)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(mode.icon, size: 16, color: mode.color),
                              const SizedBox(width: 3),
                              Flexible(
                                child: Text(
                                  mode.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall,
                                  textDirection: textDirectionOf(mode.name),
                                  textAlign: TextAlign.left,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResumeMatchCard extends StatelessWidget {
  final MatchOverview match;
  final VoidCallback onResume;

  const _ResumeMatchCard({required this.match, required this.onResume});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      color: colors.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(
              Icons.play_circle_fill_rounded,
              size: 40,
              color: colors.onPrimaryContainer,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'كمّل آخر مباراة',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colors.onPrimaryContainer,
                    ),
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.left,
                  ),
                  const SizedBox(height: 4),
                  ArabicText(
                    '${match.title} • ${match.tournamentName}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: colors.onPrimaryContainer),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: onResume,
              child: const Text(
                'كمّل',
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.left,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LastTournamentCard extends StatelessWidget {
  final LastTournamentSummary? summary;
  final ValueChanged<String> onOpen;
  final VoidCallback onCreate;

  const _LastTournamentCard({
    required this.summary,
    required this.onOpen,
    required this.onCreate,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = this.summary;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              summary?.tournament.status == TournamentStatus.running
                  ? 'البطولة الحالية'
                  : 'آخر بطولة',
              style: theme.textTheme.labelLarge?.copyWith(
                color: accentInk(context),
                fontWeight: FontWeight.bold,
              ),
              textDirection: textDirectionOf(
                summary?.tournament.status == TournamentStatus.running
                    ? 'البطولة الحالية'
                    : 'آخر بطولة',
              ),
              textAlign: TextAlign.left,
            ),
            const SizedBox(height: 8),
            if (summary == null) ...[
              const Text(
                'لسه مفيش بطولات.',
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.left,
              ),
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(
                  onPressed: onCreate,
                  icon: const Icon(Icons.add),
                  label: const Text(
                    'إنشاء بطولة',
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.left,
                  ),
                ),
              ),
            ] else ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      summary.tournament.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      textDirection: textDirectionOf(summary.tournament.name),
                      textAlign: TextAlign.left,
                    ),
                  ),
                  const SizedBox(width: 8),
                  TournamentStatusChip(status: summary.tournament.status),
                ],
              ),
              const SizedBox(height: 8),
              ArabicText(
                '${matchesLabel(summary.counts.matches)} • '
                '${playersLabel(summary.counts.players)}',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 10),
              GameModeLabels(modes: summary.tournament.gameModes),
              const SizedBox(height: 12),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FilledButton.icon(
                  onPressed: () => onOpen(summary.tournament.id),
                  icon: const Icon(Icons.arrow_forward_rounded),
                  label: const Text(
                    'فتح البطولة',
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.left,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
