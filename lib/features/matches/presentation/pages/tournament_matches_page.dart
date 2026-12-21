import 'package:ludo_rank/core/errors/user_message.dart';
import 'package:ludo_rank/shared/widgets/arabic_text.dart';
import 'package:flutter/material.dart';
import 'package:ludo_rank/features/matches/presentation/widgets/cancel_match_dialog.dart';
import 'package:ludo_rank/core/audio/game_sound.dart';
import 'package:ludo_rank/core/audio/ui_sounds.dart';

import 'package:ludo_rank/shared/widgets/app_ui.dart';
import 'package:ludo_rank/core/dependency_injection/injection_container.dart';

import 'package:ludo_rank/features/matches/domain/use_cases/cancel_match.dart';
import 'package:ludo_rank/features/matches/domain/entities/match.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_summary.dart';
import 'package:ludo_rank/features/matches/domain/repositories/match_record_repository.dart';
import 'package:ludo_rank/features/matches/presentation/widgets/by_progress_badge.dart';
import 'package:ludo_rank/features/matches/presentation/widgets/match_share.dart';
import 'package:ludo_rank/features/matches/presentation/widgets/match_summary_view.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/matches/presentation/providers/match_provider.dart';
import 'package:ludo_rank/features/matches/presentation/pages/create_match_page.dart';

import 'package:ludo_rank/shared/widgets/app_scaffold.dart';

import 'package:ludo_rank/features/ludo_game/presentation/pages/match_game_page.dart';

import 'package:ludo_rank/features/match_players/domain/entities/match_player.dart';
import 'package:ludo_rank/features/matches/domain/repositories/match_repository.dart';
import 'package:ludo_rank/features/match_players/domain/repositories/match_player_repository.dart';

import 'package:ludo_rank/features/players/domain/entities/player.dart';
import 'package:ludo_rank/features/players/domain/repositories/player_repository.dart';
import 'package:ludo_rank/features/matches/presentation/seat_colors.dart';
import 'package:ludo_rank/features/matches/presentation/widgets/match_status_chip.dart';
import 'package:ludo_rank/features/ludo_game/presentation/widgets/game_mode_widgets.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart';
import 'package:ludo_rank/features/tournaments/domain/repositories/tournament_repository.dart';
import 'package:ludo_rank/features/tournaments/domain/services/tournament_lifecycle_service.dart';

class TournamentMatchesPage extends StatefulWidget {
  final String tournamentId;

  const TournamentMatchesPage({super.key, required this.tournamentId});

  @override
  State<TournamentMatchesPage> createState() => _TournamentMatchesPageState();
}

class _TournamentMatchesPageState extends State<TournamentMatchesPage> {
  late final MatchProvider matchProvider;

  late final MatchPlayerRepository matchPlayerRepository;
  late final PlayerRepository playerRepository;
  String? _expandedMatchId;
  final Map<String, List<_FinishedPlayerResult>> _finishedResults = {};
  final Map<String, MatchSummary> _summaries = {};
  final Set<String> _loadingResults = {};

  /// Null until loaded. New matches are offered only while it is open.
  TournamentStatus? _tournamentStatus;
  String _tournamentName = '';

  bool get _canCreateMatches {
    final status = _tournamentStatus;
    return status == null || TournamentStatusTransitions.isOpen(status);
  }

  /// A regular match can be added (no final made yet: the final closes
  /// regular play).
  bool get _canCreateRegularMatches =>
      _canCreateMatches &&
      !matchProvider.matches.any(
        (match) => match.isFinal && match.status != MatchStatus.cancelled,
      );

  @override
  void initState() {
    super.initState();

    matchProvider = sl<MatchProvider>();
    matchPlayerRepository = sl<MatchPlayerRepository>();
    playerRepository = sl<PlayerRepository>();

    _loadMatches();
  }

  /// Open matches first (started, then not started), then the rest;
  /// newest first within each group.
  static List<Match> sortForList(Iterable<Match> matches) {
    int group(MatchStatus status) => switch (status) {
      MatchStatus.playing => 0,
      MatchStatus.pending => 1,
      _ => 2,
    };

    return matches.toList()..sort((a, b) {
      final byGroup = group(a.status).compareTo(group(b.status));
      if (byGroup != 0) return byGroup;
      return b.matchNumber.compareTo(a.matchNumber);
    });
  }

  Future<void> _loadMatches() async {
    await Future.wait([
      matchProvider.loadMatches(widget.tournamentId),
      _loadTournamentStatus(),
    ]);
  }

  Future<void> _loadTournamentStatus() async {
    try {
      final tournament = await sl<TournamentRepository>().getTournamentById(
        widget.tournamentId,
      );
      if (!mounted || tournament == null) return;
      setState(() {
        _tournamentStatus = tournament.status;
        _tournamentName = tournament.name;
      });
    } catch (e) {
      // Keep offering new matches; CreateMatch still refuses closed ones.
      debugPrint('Tournament status load failed: $e');
    }
  }

  Future<void> _createNewMatch() async {
    // CreateMatchPage returns only after the new match's game page closed,
    // so this reload sees the match's real status (playing/finished).
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CreateMatchPage(tournamentId: widget.tournamentId),
      ),
    );

    if (!mounted) {
      return;
    }

    await _loadMatches();
  }

  Future<void> _refreshMatches() async {
    await _loadMatches();
  }

  Future<void> _cancelMatch(Match match) async {
    final confirmed = await confirmCancelMatch(
      context,
      title: 'إلغاء ${_matchTitle(match)}؟',
    );

    if (!confirmed || !mounted) return;

    try {
      await sl<CancelMatch>()(match.id);
      playUiSound(GameSound.uiRemove);
      if (!mounted) return;
      await _loadMatches();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              '${_matchTitle(match)} اتلغت.',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
          ),
        );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              userMessage(e, cancelMatchFailedMessage),
              textDirection: textDirectionOf(
                userMessage(e, cancelMatchFailedMessage),
              ),
              textAlign: TextAlign.left,
            ),
          ),
        );
    }
  }

  Future<void> _rematch(Match match) async {
    await openRematch(context, match.id);
    if (mounted) await _loadMatches();
  }

  Future<void> _shareMatch(Match match) {
    final results = _finishedResults[match.id] ?? const [];
    final summary = _summaries[match.id];
    return showMatchShareDialog(
      context,
      MatchShareData(
        tournamentName: _tournamentName,
        matchNumber: match.matchNumber,
        isFinal: match.isFinal,
        modeName: GameMode.fromId(match.gameModeId)?.name ?? '',
        rows: [
          for (final r in results)
            MatchShareRow(
              name: r.name,
              rank: r.rank,
              points: r.points,
              color: r.color,
              byProgress:
                  summary?.rankedByProgress(r.playerId, [
                    for (final x in results) x.playerId,
                  ]) ??
                  false,
              withdrew:
                  summary?.withdrawnPlayerIds.contains(r.playerId) ?? false,
            ),
        ],
        length: summary == null || summary.turns == 0
            ? null
            : matchLengthLabel(
                rounds: summary.rounds,
                turns: summary.turns,
                playSeconds: summary.playSeconds,
              ),
        endedByLimit: summary?.endedByLimit ?? false,
      ),
    );
  }

  Future<void> _toggleFinishedMatch(Match match) async {
    if (_expandedMatchId == match.id) {
      setState(() => _expandedMatchId = null);
      return;
    }

    setState(() => _expandedMatchId = match.id);

    if (_finishedResults.containsKey(match.id) ||
        _loadingResults.contains(match.id)) {
      return;
    }

    setState(() => _loadingResults.add(match.id));

    try {
      final matchPlayers = await matchPlayerRepository.getMatchPlayers(
        match.id,
      );

      final results = await Future.wait(
        matchPlayers.map((matchPlayer) async {
          final player = await playerRepository.getPlayerById(
            matchPlayer.playerId,
          );
          final seatColor = match.colorOfSeat(matchPlayer.seat);

          return _FinishedPlayerResult(
            playerId: matchPlayer.playerId,
            name: player?.name ?? 'لاعب غير معروف',
            seat: matchPlayer.seat,
            rank: matchPlayer.rank,
            points: matchPlayer.points,
            color: boardColor(seatColor),
            colorName: boardColorName(seatColor),
          );
        }),
      );

      results.sort((a, b) {
        final rankA = a.rank ?? 999;
        final rankB = b.rank ?? 999;
        return rankA.compareTo(rankB);
      });

      // The log is extra: matches finished before it existed have none,
      // and a failure to read it never hides the result.
      MatchSummary? summary;
      try {
        summary = await sl<MatchRecordRepository>().getSummary(match.id);
      } catch (_) {
        summary = null;
      }

      if (!mounted) return;

      setState(() {
        if (summary != null) _summaries[match.id] = summary;
        _finishedResults[match.id] = results;
        _loadingResults.remove(match.id);
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => _loadingResults.remove(match.id));

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              userMessage(e, 'حصلت مشكلة في تحميل نتيجة المباراة.'),
              textDirection: textDirectionOf(
                userMessage(e, 'حصلت مشكلة في تحميل نتيجة المباراة.'),
              ),
              textAlign: TextAlign.left,
            ),
          ),
        );
    }
  }

  Future<void> _openMatch(Match listed, {bool resumeExisting = false}) async {
    // The list can be older than the database (e.g. the match was started
    // and paused since it loaded). Use the stored status to decide whether
    // this is a new start or a resume.
    Match match = listed;
    try {
      match = await sl<MatchRepository>().getById(listed.id) ?? listed;
    } catch (_) {}
    if (!mounted) return;
    if (match.status == MatchStatus.playing) resumeExisting = true;
    if (match.status == MatchStatus.pending) resumeExisting = false;

    final expectedStatus = resumeExisting
        ? MatchStatus.playing
        : MatchStatus.pending;

    if (match.status != expectedStatus) {
      if (!mounted) return;

      final message = switch (match.status) {
        MatchStatus.playing => 'المباراة بدأت خلاص. دوس «كمّل».',
        MatchStatus.finished => 'المباراة دي خلصت خلاص.',
        MatchStatus.cancelled => 'المباراة دي اتلغت.',
        MatchStatus.pending => 'المباراة لسه ما بدأتش.',
        MatchStatus.unknown =>
          'حالة المباراة دي مش معروفة، والنسخة دي من التطبيق مش هتعرف تفتحها.',
      };

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              message,
              textDirection: textDirectionOf(message),
              textAlign: TextAlign.left,
            ),
          ),
        );

      return;
    }
    try {
      final matchPlayers = await matchPlayerRepository.getMatchPlayers(
        match.id,
      );

      if (!mounted) {
        return;
      }

      final playerEntries = await Future.wait(
        matchPlayers.map((MatchPlayer matchPlayer) async {
          final Player? player = await playerRepository.getPlayerById(
            matchPlayer.playerId,
          );

          if (player == null) {
            throw StateError('اللاعب ${matchPlayer.playerId} غير موجود.');
          }

          return MapEntry(matchPlayer.playerId, player.name);
        }),
      );

      if (!mounted) {
        return;
      }

      final playerNames = <String, String>{
        for (final entry in playerEntries) entry.key: entry.value,
      };

      // A second quick tap: the first one already opened the match, and two
      // pages playing it would overwrite each other's saves.
      if (ModalRoute.of(context)?.isCurrent == false) return;

      final closed = await Navigator.push<Object?>(
        context,
        MaterialPageRoute<Object?>(
          builder: (_) => MatchGamePage(
            matchId: match.id,
            playerNames: playerNames,
            resumeExisting: resumeExisting,
          ),
        ),
      );
      if (!mounted) {
        return;
      }
      if (closed == MatchGamePage.rematch) {
        await openRematch(context, match.id);
        if (!mounted) return;
      }

      // Always refresh: a match left with "pause" is now Playing (resumable)
      // even though the game page did not finish it.
      await _loadMatches();
    } catch (e) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              userMessage(e, 'حصلت مشكلة في فتح المباراة، جرّب تاني.'),
              textDirection: textDirectionOf(
                userMessage(e, 'حصلت مشكلة في فتح المباراة، جرّب تاني.'),
              ),
              textAlign: TextAlign.left,
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'مباريات البطولة',
      floatingActionButton: ListenableBuilder(
        listenable: matchProvider,
        builder: (context, _) => _canCreateRegularMatches
            ? FloatingActionButton.extended(
                onPressed: _createNewMatch,
                icon: const Icon(Icons.add),
                label: const Text(
                  'مباراة جديدة',
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.left,
                ),
              )
            : const SizedBox.shrink(),
      ),
      body: ListenableBuilder(
        listenable: matchProvider,
        builder: (context, _) {
          if (matchProvider.isLoading && matchProvider.matches.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }

          if (matchProvider.error != null && matchProvider.matches.isEmpty) {
            return _ErrorView(
              message: matchProvider.error!,
              onRetry: _loadMatches,
            );
          }

          final matches = sortForList(matchProvider.matches);
          if (matches.isEmpty) {
            return RefreshIndicator(
              onRefresh: _refreshMatches,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(24),
                children: [
                  const SizedBox(height: 80),

                  Icon(
                    Icons.sports_esports_outlined,
                    size: 80,
                    color: Theme.of(context).colorScheme.primary,
                  ),

                  const SizedBox(height: 24),

                  const Text(
                    'لسه مفيش مباريات',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    textDirection: TextDirection.rtl,
                  ),

                  const SizedBox(height: 12),

                  Text(
                    _canCreateMatches
                        ? 'اعمل مباراة جديدة واختار اللاعبين المشاركين فيها.'
                        : 'البطولة دي مقفولة، مينفعش تتضاف لها مباريات.',
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl,
                  ),
                ],
              ),
            );
          }

          final hasError = matchProvider.error != null;

          return RefreshIndicator(
            onRefresh: _refreshMatches,
            child: ListView.builder(
              // Room at the bottom so the FAB never covers a button.
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              itemCount: matches.length + 1 + (hasError ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: _MatchesHeader(
                      matchesCount: matches
                          .where(
                            (match) => match.status != MatchStatus.cancelled,
                          )
                          .length,
                      openCount: matches
                          .where(
                            (match) =>
                                match.status == MatchStatus.playing ||
                                match.status == MatchStatus.pending,
                          )
                          .length,
                      finishedCount: matches
                          .where(
                            (match) => match.status == MatchStatus.finished,
                          )
                          .length,
                    ),
                  );
                }

                if (index > matches.length) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      matchProvider.error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                      textDirection: textDirectionOf(matchProvider.error!),
                    ),
                  );
                }

                final match = matches[index - 1];

                return _MatchCard(
                  key: ValueKey(match.id),
                  match: match,
                  expanded: _expandedMatchId == match.id,
                  loadingResult: _loadingResults.contains(match.id),
                  results: _finishedResults[match.id] ?? const [],
                  summary: _summaries[match.id],
                  deletedPlayers: matchProvider.deletedPlayers(match.id),
                  onTap: () {
                    if (match.status == MatchStatus.finished) {
                      _toggleFinishedMatch(match);
                    } else {
                      _openMatch(match);
                    }
                  },
                  onResume: match.status == MatchStatus.playing
                      ? () => _openMatch(match, resumeExisting: true)
                      : null,
                  onStart: match.status == MatchStatus.pending
                      ? () => _openMatch(match)
                      : null,
                  onCancel: CancelMatch.canCancel(match.status)
                      ? () => _cancelMatch(match)
                      : null,
                  onShare: () => _shareMatch(match),
                  onRematch: _canCreateMatches ? () => _rematch(match) : null,
                );
              },
            ),
          );
        },
      ),
    );
  }
}

/// One line of counts above the list (the page title already says what
/// the list is).
class _MatchesHeader extends StatelessWidget {
  final int matchesCount;
  final int openCount;
  final int finishedCount;

  const _MatchesHeader({
    required this.matchesCount,
    required this.openCount,
    required this.finishedCount,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _CountChip(
          icon: Icons.sports_esports_rounded,
          text: matchesLabel(matchesCount),
          color: accentInk(context),
        ),
        if (openCount > 0)
          _CountChip(
            icon: Icons.play_circle_outline_rounded,
            text: '$openCount مفتوحة',
            color: const Color(0xFF38B879),
          ),
        if (finishedCount > 0)
          _CountChip(
            icon: Icons.flag_rounded,
            text: '$finishedCount منتهية',
            color: const Color(0xFF4D91F7),
          ),
      ],
    );
  }
}

class _CountChip extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;

  const _CountChip({
    required this.icon,
    required this.text,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 6),
          Text(
            text,
            textDirection: textDirectionOf(text),
            style: TextStyle(fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
  }
}

class _MatchCard extends StatelessWidget {
  final Match match;
  final VoidCallback onTap;
  final bool expanded;
  final bool loadingResult;
  final List<_FinishedPlayerResult> results;
  final MatchSummary? summary;

  /// Set for a cancelled match whose players were deleted later.
  final CancelledMatchRoster? deletedPlayers;
  final VoidCallback? onResume;
  final VoidCallback? onStart;
  final VoidCallback? onCancel;
  final VoidCallback? onShare;
  final VoidCallback? onRematch;

  const _MatchCard({
    super.key,
    required this.match,
    required this.onTap,
    required this.expanded,
    required this.loadingResult,
    required this.results,
    this.summary,
    this.deletedPlayers,
    required this.onResume,
    required this.onStart,
    required this.onCancel,
    this.onShare,
    this.onRematch,
  });

  /// The players of this cancelled match deleted since, if any.
  CancelledMatchRoster? get _lostPlayers {
    final roster = deletedPlayers;
    return roster != null && roster.deleted > 0 ? roster : null;
  }

  /// "3 لاعبين", or "2 من 3 لاعبين" when some of them were deleted.
  String _playersText() {
    final roster = _lostPlayers;
    if (roster == null) return playersLabel(match.playersCount);
    return '${roster.present} من ${playersLabel(roster.original)}';
  }

  @override
  Widget build(BuildContext context) {
    final isFinished = match.status == MatchStatus.finished;
    final isCancelled = match.status == MatchStatus.cancelled;
    final scheme = Theme.of(context).colorScheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      shape: match.status == MatchStatus.playing
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: scheme.primary, width: 1.4),
            )
          : null,
      child: Column(
        children: [
          InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: accentInk(context).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          match.matchNumber > 0 ? '${match.matchNumber}' : '#',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: accentInk(context),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _matchTitle(match),
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                              textDirection: textDirectionOf(
                                _matchTitle(match),
                              ),
                              textAlign: TextAlign.left,
                            ),
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                GameModeLabel(mode: match.gameMode),
                                StatPill(
                                  icon: Icons.people_alt_rounded,
                                  text: _playersText(),
                                ),
                                if (_lostPlayers case final lost?)
                                  StatPill(
                                    icon: Icons.person_off_outlined,
                                    text: lost.deleted == 1
                                        ? 'لاعب اتمسح'
                                        : '${lost.deleted} لاعبين اتمسحوا',
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      MatchStatusChip(status: match.status),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Divider(),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        isFinished
                            ? Icons.emoji_events_outlined
                            : isCancelled
                            ? Icons.block_rounded
                            : Icons.play_circle_outline_rounded,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isFinished
                              ? (expanded
                                    ? 'إخفاء نتيجة المباراة'
                                    : 'عرض نتيجة المباراة')
                              : (isCancelled
                                    ? 'اتلغت، مش هتتحسب'
                                    : match.status == MatchStatus.playing
                                    ? 'متوقفة، تكمل من مكانها'
                                    : 'جاهزة تبدأ'),
                          textDirection: textDirectionOf(
                            isFinished
                                ? (expanded
                                      ? 'إخفاء نتيجة المباراة'
                                      : 'عرض نتيجة المباراة')
                                : (isCancelled
                                      ? 'اتلغت، مش هتتحسب'
                                      : match.status == MatchStatus.playing
                                      ? 'متوقفة، تكمل من مكانها'
                                      : 'جاهزة تبدأ'),
                          ),
                          textAlign: TextAlign.left,
                        ),
                      ),
                      if (!isCancelled)
                        Icon(
                          isFinished
                              ? (expanded
                                    ? Icons.keyboard_arrow_up
                                    : Icons.keyboard_arrow_down)
                              : Icons.arrow_forward_ios,
                          size: 18,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (onResume != null || onStart != null || onCancel != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (onCancel != null)
                    TextButton.icon(
                      onPressed: onCancel,
                      style: TextButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.error,
                      ),
                      icon: const Icon(Icons.cancel_outlined),
                      label: const Text(
                        'إلغاء',
                        textDirection: TextDirection.rtl,
                        textAlign: TextAlign.left,
                      ),
                    ),
                  if (onStart != null)
                    FilledButton.icon(
                      onPressed: onStart,
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text(
                        'ابدأ',
                        textDirection: TextDirection.rtl,
                        textAlign: TextAlign.left,
                      ),
                    ),
                  if (onResume != null)
                    FilledButton.icon(
                      onPressed: onResume,
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text(
                        'كمّل',
                        textDirection: TextDirection.rtl,
                        textAlign: TextAlign.left,
                      ),
                    ),
                ],
              ),
            ),

          if (expanded) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(16),
              child: _buildResultContent(context),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildResultContent(BuildContext context) {
    final theme = Theme.of(context);

    if (loadingResult) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (results.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Text(
          'مفيش تفاصيل نتيجة متسجلة للمباراة دي.',
          textAlign: TextAlign.center,
          textDirection: TextDirection.rtl,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'نتيجة المباراة',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.left,
        ),
        const SizedBox(height: 12),

        for (final result in results)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.45,
              ),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: result.color.withValues(alpha: 0.55)),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: result.color,
                  child: Icon(
                    Icons.person,
                    color: onSeatColor(result.color),
                    size: 19,
                  ),
                ),
                const SizedBox(width: 10),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        result.name,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                        textDirection: textDirectionOf(result.name),
                        textAlign: TextAlign.left,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'اللون: ${result.colorName}',
                        style: theme.textTheme.bodySmall,
                        textDirection: TextDirection.rtl,
                        textAlign: TextAlign.left,
                      ),
                    ],
                  ),
                ),

                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      result.rank == null
                          ? 'بدون ترتيب'
                          : 'المركز ${result.rank}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                      textDirection: textDirectionOf(
                        result.rank == null
                            ? 'بدون ترتيب'
                            : 'المركز ${result.rank}',
                      ),
                      textAlign: TextAlign.left,
                    ),
                    if (summary?.rankedByProgress(result.playerId, [
                          for (final x in results) x.playerId,
                        ]) ??
                        false) ...[
                      const SizedBox(height: 3),
                      const ByProgressBadge(),
                    ],
                    if (summary?.withdrawnPlayerIds.contains(result.playerId) ??
                        false) ...[
                      const SizedBox(height: 3),
                      const WithdrewBadge(),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      pointsLabel(result.points),
                      textDirection: textDirectionOf(
                        pointsLabel(result.points),
                      ),
                      textAlign: TextAlign.left,
                    ),
                  ],
                ),
              ],
            ),
          ),

        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 4,
          children: [
            if (onRematch != null)
              TextButton.icon(
                key: const ValueKey('match-rematch'),
                onPressed: onRematch,
                icon: const Icon(Icons.replay_rounded),
                label: const Text(
                  'نفس اللاعبين تاني',
                  textDirection: TextDirection.rtl,
                ),
              ),
            if (onShare != null)
              TextButton.icon(
                key: const ValueKey('match-share'),
                onPressed: onShare,
                icon: const Icon(Icons.share_rounded),
                label: const Text(
                  'شارك النتيجة',
                  textDirection: TextDirection.rtl,
                ),
              ),
          ],
        ),

        if (summary != null) ...[
          const SizedBox(height: 8),
          MatchSummaryView(
            summary: summary!,
            starterName: results
                .where((result) => result.seat == match.startingSeat)
                .map((result) => result.name)
                .firstOrNull,
            names: {
              for (final result in [
                ...results,
              ]..sort((a, b) => a.seat.compareTo(b.seat)))
                result.playerId: result.name,
            },
          ),
        ],
      ],
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorView({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 60),

            const SizedBox(height: 16),

            const Text(
              'حصلت مشكلة في تحميل المباريات',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              textDirection: TextDirection.rtl,
            ),

            const SizedBox(height: 8),

            Text(
              message,
              textAlign: TextAlign.center,
              textDirection: textDirectionOf(message),
            ),

            const SizedBox(height: 20),

            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text(
                'إعادة المحاولة',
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

class _FinishedPlayerResult {
  final String playerId;
  final String name;
  final int seat;
  final int? rank;
  final int points;
  final Color color;
  final String colorName;

  const _FinishedPlayerResult({
    required this.playerId,
    required this.name,
    required this.seat,
    required this.rank,
    required this.points,
    required this.color,
    required this.colorName,
  });
}

String _matchTitle(Match match) {
  if (match.isFinal) return 'النهائي';
  return match.matchNumber > 0
      ? 'مباراة رقم ${match.matchNumber}'
      : 'مباراة ${match.id.substring(0, 8)}';
}
