import 'package:flutter/material.dart';
import 'package:ludo_rank/shared/widgets/arabic_text.dart';
import 'package:ludo_rank/core/audio/game_sound.dart';
import 'package:ludo_rank/core/audio/ui_sounds.dart';
import 'package:ludo_rank/core/errors/user_message.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/tournaments/domain/services/tournament_management_service.dart';
import 'package:ludo_rank/features/tournaments/domain/services/tournament_standings_calculator.dart';
import 'package:uuid/uuid.dart';

import 'package:ludo_rank/features/ludo_game/presentation/widgets/game_mode_widgets.dart';
import 'package:ludo_rank/shared/widgets/app_ui.dart';
import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/features/matches/presentation/pages/create_match_page.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/matches/presentation/pages/tournament_matches_page.dart';
import 'package:ludo_rank/features/players/presentation/providers/player_provider.dart';
import 'package:ludo_rank/features/tournament_players/domain/entities/tournament_player.dart';
import 'package:ludo_rank/features/tournament_players/presentation/pages/select_players_page.dart';
import 'package:ludo_rank/features/tournament_players/presentation/providers/tournament_player_provider.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart';
import 'package:ludo_rank/features/tournaments/domain/services/tournament_lifecycle_service.dart';
import 'package:ludo_rank/features/tournaments/presentation/providers/tournament_provider.dart';
import 'package:ludo_rank/features/tournaments/presentation/providers/tournament_standings_provider.dart';
import 'package:ludo_rank/features/tournaments/presentation/widgets/share_results.dart';
import 'package:ludo_rank/features/tournaments/presentation/widgets/tournament_card.dart';
import 'package:ludo_rank/shared/widgets/app_scaffold.dart';

enum _TournamentAction { rename, editModes, cancel, delete }

class TournamentDetailsPage extends StatefulWidget {
  final String tournamentId;

  const TournamentDetailsPage({super.key, required this.tournamentId});

  @override
  State<TournamentDetailsPage> createState() => _TournamentDetailsPageState();
}

class _TournamentDetailsPageState extends State<TournamentDetailsPage> {
  final TournamentPlayerProvider tournamentPlayerProvider =
      sl<TournamentPlayerProvider>();

  final TournamentProvider tournamentProvider = sl<TournamentProvider>();

  final PlayerProvider playerProvider = sl<PlayerProvider>();

  final TournamentStandingsProvider standingsProvider =
      sl<TournamentStandingsProvider>();

  final TournamentLifecycleService lifecycle = sl<TournamentLifecycleService>();

  final TournamentManagementService management =
      sl<TournamentManagementService>();

  final uuid = const Uuid();

  TournamentPermissions _permissions = TournamentPermissions.none;

  /// Participants with a match in this tournament (cannot be removed).
  Set<String> _playedIds = const {};

  bool _finishing = false;

  bool _participantsExpanded = false;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    await Future.wait([
      tournamentPlayerProvider.loadPlayers(widget.tournamentId),
      playerProvider.loadPlayers(),
      tournamentProvider.loadTournament(widget.tournamentId),
    ]);

    if (!mounted) return;

    await Future.wait([_loadStandings(), _loadPermissions()]);
  }

  Future<void> _loadPermissions() async {
    try {
      final permissions = await management.permissions(widget.tournamentId);
      final played = await management.playersWithMatches(widget.tournamentId);
      if (!mounted) return;
      setState(() {
        _permissions = permissions;
        _playedIds = played;
      });
    } catch (e) {
      debugPrint('Tournament permissions failed: $e');
    }
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            text,
            textDirection: textDirectionOf(text),
            textAlign: TextAlign.left,
          ),
        ),
      );
  }

  /// Runs a management change, shows its error in Arabic, and reloads.
  Future<bool> _manage(
    Future<void> Function() change, {
    required String failure,
  }) async {
    try {
      await change();
    } catch (e) {
      if (mounted) _showMessage(userMessage(e, failure));
      return false;
    }
    if (!mounted) return true;
    await tournamentProvider.loadTournament(widget.tournamentId);
    if (!mounted) return true;
    await Future.wait([_loadStandings(), _loadPermissions()]);
    return true;
  }

  Future<void> _onAction(_TournamentAction action) async {
    switch (action) {
      case _TournamentAction.rename:
        await _rename();
      case _TournamentAction.editModes:
        await _editModes();
      case _TournamentAction.cancel:
        await _cancelTournament();
      case _TournamentAction.delete:
        await _deleteTournament();
    }
  }

  Future<void> _rename() async {
    final current = tournamentProvider.currentTournament;
    if (current == null) return;
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _RenameTournamentDialog(initialName: current.name),
    );
    if (name == null || name.trim() == current.name) return;
    final saved = await _manage(
      () => management.rename(widget.tournamentId, name),
      failure: 'حصلت مشكلة في تغيير الاسم، جرّب تاني.',
    );
    if (saved) playUiSound(GameSound.uiSuccess);
  }

  Future<void> _editModes() async {
    final current = tournamentProvider.currentTournament;
    if (current == null) return;
    final modes = await showDialog<Set<GameMode>>(
      context: context,
      builder: (_) => _EditModesDialog(initial: current.gameModes),
    );
    if (modes == null) return;
    final saved = await _manage(
      () => management.updateGameModes(widget.tournamentId, modes),
      failure: 'حصلت مشكلة في حفظ الأنماط، جرّب تاني.',
    );
    if (saved) playUiSound(GameSound.uiSuccess);
  }

  Future<void> _cancelTournament() async {
    final confirmed = await _confirm(
      title: 'إلغاء البطولة؟',
      body:
          'البطولة هتتقفل ومش هينفع تضيف فيها مباريات أو لاعبين. '
          'المباريات اللي لسه ما خلصتش هتتلغي، واللي خلصت هتفضل '
          'نتايجها زي ما هي.',
      action: 'إلغاء البطولة',
      key: 'confirm-cancel-tournament',
    );
    if (!confirmed) return;
    final done = await _manage(
      () => management.cancel(widget.tournamentId),
      failure: 'حصلت مشكلة في إلغاء البطولة، جرّب تاني.',
    );
    if (done && mounted) {
      playUiSound(GameSound.uiRemove);
      _showMessage('البطولة اتلغت.');
    }
  }

  Future<void> _deleteTournament() async {
    final confirmed = await _confirm(
      title: 'مسح البطولة؟',
      body: 'البطولة هتتمسح خالص هي وقايمة لاعبينها. ملهاش ولا مباراة.',
      action: 'مسح',
      key: 'confirm-delete-tournament',
    );
    if (!confirmed) return;
    try {
      await management.delete(widget.tournamentId);
    } catch (e) {
      if (mounted) {
        _showMessage(userMessage(e, 'حصلت مشكلة في مسح البطولة، جرّب تاني.'));
      }
      return;
    }
    playUiSound(GameSound.uiRemove);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _removeParticipant(TournamentPlayer participant) async {
    final name = playerProvider.getPlayerName(participant.playerId);
    final confirmed = await _confirm(
      title: 'شيل $name من البطولة؟',
      body: 'ملوش ولا مباراة في البطولة دي، فالترتيب مش هيتأثر.',
      action: 'شيل',
      key: 'confirm-remove-participant',
    );
    if (!confirmed) return;
    final done = await _manage(() async {
      await management.removePlayer(widget.tournamentId, participant.playerId);
      await tournamentPlayerProvider.loadPlayers(widget.tournamentId);
    }, failure: 'حصلت مشكلة في شيل اللاعب، جرّب تاني.');
    if (done) playUiSound(GameSound.uiRemove);
  }

  Future<bool> _confirm({
    required String title,
    required String body,
    required String action,
    required String key,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          title,
          textDirection: textDirectionOf(title),
          textAlign: TextAlign.left,
        ),
        content: Text(
          body,
          textDirection: textDirectionOf(body),
          textAlign: TextAlign.left,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text(
              'رجوع',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
          ),
          FilledButton(
            key: ValueKey(key),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              action,
              textDirection: textDirectionOf(action),
              textAlign: TextAlign.left,
            ),
          ),
        ],
      ),
    );
    return confirmed == true && mounted;
  }

  /// Share the standings (or the champion) as a picture or text, once a
  /// match has finished.
  Widget _buildShareButton() {
    return ListenableBuilder(
      listenable: Listenable.merge([tournamentProvider, standingsProvider]),
      builder: (context, _) {
        final snapshot = standingsProvider.snapshot;
        final tournament = tournamentProvider.currentTournament;
        final ready =
            snapshot != null &&
            tournament != null &&
            snapshot.completedMatches > 0 &&
            snapshot.standings.isNotEmpty;
        return IconButton(
          key: const ValueKey('share-results'),
          tooltip: 'مشاركة النتيجة',
          icon: const Icon(Icons.share_rounded),
          onPressed: !ready
              ? null
              : () => showShareResultsDialog(
                  context,
                  tournamentName: tournament.name,
                  finished: tournament.status == TournamentStatus.finished,
                  completedMatches: snapshot.rankedMatches,
                  standings: snapshot.standings,
                  nameOf: playerProvider.getPlayerName,
                  finalWinnerId: snapshot.finalWinnerId,
                ),
        );
      },
    );
  }

  Widget _buildMenu() {
    final allowed = _permissions;
    PopupMenuItem<_TournamentAction> item(
      _TournamentAction action,
      IconData icon,
      String label, {
      required bool enabled,
      bool danger = false,
    }) {
      final color = danger ? Theme.of(context).colorScheme.error : null;
      return PopupMenuItem(
        value: action,
        enabled: enabled,
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(icon, color: enabled ? color : null),
          title: Text(
            label,
            style: TextStyle(color: enabled ? color : null),
            textDirection: textDirectionOf(label),
            textAlign: TextAlign.left,
          ),
        ),
      );
    }

    return PopupMenuButton<_TournamentAction>(
      key: const ValueKey('tournament-menu'),
      tooltip: 'إدارة البطولة',
      onSelected: _onAction,
      itemBuilder: (_) => [
        item(
          _TournamentAction.rename,
          Icons.edit_rounded,
          'تغيير الاسم',
          enabled: allowed.canRename,
        ),
        item(
          _TournamentAction.editModes,
          Icons.tune_rounded,
          allowed.canEditModes
              ? 'تعديل الأنماط'
              : 'تعديل الأنماط (قبل أول مباراة)',
          enabled: allowed.canEditModes,
        ),
        item(
          _TournamentAction.cancel,
          Icons.block_rounded,
          'إلغاء البطولة',
          enabled: allowed.canCancel,
          danger: true,
        ),
        if (allowed.canDelete)
          item(
            _TournamentAction.delete,
            Icons.delete_outline_rounded,
            'مسح البطولة',
            enabled: true,
            danger: true,
          ),
      ],
    );
  }

  Future<void> _loadStandings() async {
    await standingsProvider.load(
      tournamentId: widget.tournamentId,
      participants: List.of(tournamentPlayerProvider.players),
      playerNames: {
        for (final player in playerProvider.players) player.id: player.name,
      },
    );
  }

  Future<void> _addPlayers() async {
    final result = await Navigator.push<List<String>>(
      context,
      MaterialPageRoute(
        builder: (_) => SelectPlayersPage(
          tournamentId: widget.tournamentId,
          excludedPlayerIds: tournamentPlayerProvider.players
              .map((player) => player.playerId)
              .toSet(),
        ),
      ),
    );

    if (result == null || result.isEmpty) return;

    final joinedAt = DateTime.now();
    await tournamentPlayerProvider.addPlayers([
      for (final playerId in result)
        TournamentPlayer(
          id: uuid.v4(),
          tournamentId: widget.tournamentId,
          playerId: playerId,
          joinedAt: joinedAt,
        ),
    ]);

    if (!mounted) return;

    final addError = tournamentPlayerProvider.error;
    if (addError != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              addError,
              textDirection: textDirectionOf(addError),
              textAlign: TextAlign.left,
            ),
          ),
        );
    } else {
      playUiSound(GameSound.uiSuccess);
    }

    await Future.wait([_loadStandings(), _loadPermissions()]);

    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _openMatches() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            TournamentMatchesPage(tournamentId: widget.tournamentId),
      ),
    );

    if (!mounted) return;

    // إنشاء أو إلغاء أو إنهاء مباريات قد يغيّر حالة البطولة والترتيب.
    await tournamentProvider.loadTournament(widget.tournamentId);
    if (!mounted) return;
    await Future.wait([_loadStandings(), _loadPermissions()]);
  }

  /// Players at the top of the standings who played, in order.
  List<TournamentStanding> _ranked() => [
    for (final standing
        in standingsProvider.snapshot?.standings ??
            const <TournamentStanding>[])
      if (standing.matchesPlayed > 0) standing,
  ];

  String _nameOf(String playerId) => playerProvider.getPlayerName(playerId);

  Future<void> _createFinal() async {
    final ranked = _ranked();
    final tournament = tournamentProvider.currentTournament;
    if (ranked.length < 2 || tournament == null) return;

    // The standings must be settled before the finalists are picked.
    if (await lifecycle.finishBlocker(widget.tournamentId) ==
        TournamentFinishBlocker.unfinishedMatches) {
      if (!mounted) return;
      const message = 'فيه مباريات لسه ما خلصتش. خلّصها أو الغيها قبل النهائي.';
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              message,
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
          ),
        );
      return;
    }
    if (!mounted) return;

    final size = await showDialog<int>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text(
          'نهائي بين مين؟',
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.left,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              'اللي يكسب النهائي هو بطل البطولة. '
              'نقط النهائي مش بتتزود على الترتيب.',
              style: Theme.of(dialogContext).textTheme.bodySmall,
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
          ),
          for (final count in [2, 4])
            if (ranked.length >= count)
              SimpleDialogOption(
                key: ValueKey('final-top-$count'),
                onPressed: () => Navigator.pop(dialogContext, count),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'أول $count',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.left,
                    ),
                    Text(
                      ranked
                          .take(count)
                          .map((s) => _nameOf(s.playerId))
                          .join('، '),
                      textDirection: textDirectionOf(
                        ranked
                            .take(count)
                            .map((s) => _nameOf(s.playerId))
                            .join('، '),
                      ),
                      textAlign: TextAlign.left,
                    ),
                    if (ranked.length > count &&
                        ranked[count - 1].points == ranked[count].points)
                      Text(
                        'فيه تعادل على المركز $count مع '
                        '${_nameOf(ranked[count].playerId)}: '
                        'تقدر تغيّر اللاعبين في الصفحة الجاية.',
                        style: TextStyle(
                          color: Theme.of(dialogContext).colorScheme.error,
                          fontSize: 12,
                        ),
                        textDirection: textDirectionOf(
                          'فيه تعادل على المركز $count مع '
                          '${_nameOf(ranked[count].playerId)}: '
                          'تقدر تغيّر اللاعبين في الصفحة الجاية.',
                        ),
                        textAlign: TextAlign.left,
                      ),
                  ],
                ),
              ),
        ],
      ),
    );
    if (size == null || !mounted) return;

    final modes = tournament.gameModes.toList()
      ..sort((a, b) => a.index.compareTo(b.index));
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CreateMatchPage(
          tournamentId: widget.tournamentId,
          initial: MatchSetup(
            playerIds: [for (final s in ranked.take(size)) s.playerId],
            gameModeId: modes.first.id,
            isFinal: true,
          ),
        ),
      ),
    );
    if (!mounted) return;
    await tournamentProvider.loadTournament(widget.tournamentId);
    if (!mounted) return;
    await Future.wait([_loadStandings(), _loadPermissions()]);
  }

  /// The final: a button to make it, or where it stands, or the champion.
  Widget _buildFinalSection() {
    return ListenableBuilder(
      listenable: Listenable.merge([tournamentProvider, standingsProvider]),
      builder: (context, _) {
        final snapshot = standingsProvider.snapshot;
        final status = tournamentProvider.currentTournament?.status;
        if (snapshot == null) return const SizedBox.shrink();
        final finalMatch = snapshot.finalMatch;
        final winner = snapshot.finalWinnerId;
        const gold = Color(0xFFE0A526);

        if (finalMatch != null) {
          final done = finalMatch.status == MatchStatus.finished;
          return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Container(
              key: const ValueKey('tournament-final'),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: gold.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: gold.withValues(alpha: 0.55)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.emoji_events_rounded, color: gold, size: 32),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          done && winner != null
                              ? 'بطل البطولة: ${_nameOf(winner)}'
                              : 'النهائي',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                          ),
                          textDirection: textDirectionOf(
                            done && winner != null
                                ? 'بطل البطولة: ${_nameOf(winner)}'
                                : 'النهائي',
                          ),
                          textAlign: TextAlign.left,
                        ),
                        Text(
                          done
                              ? 'كسب النهائي، والبطولة خلصت بيه'
                              : 'اتعمل ولسه ما خلصش، العبوه من المباريات. '
                                    'أول ما يخلص البطولة بتخلص.',
                          style: Theme.of(context).textTheme.bodySmall,
                          textDirection: TextDirection.rtl,
                          textAlign: TextAlign.left,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        if (status != TournamentStatus.running || _ranked().length < 2) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: OutlinedButton.icon(
            key: const ValueKey('create-final'),
            onPressed: _createFinal,
            icon: const Icon(Icons.emoji_events_outlined, color: gold),
            label: const Text(
              'اعمل نهائي (اختياري)',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
          ),
        );
      },
    );
  }

  Future<void> _finishTournament() async {
    final messenger = ScaffoldMessenger.of(context);

    final blocker = await lifecycle.finishBlocker(widget.tournamentId);
    if (!mounted) return;

    if (blocker != null) {
      final message = switch (blocker) {
        TournamentFinishBlocker.notRunning => 'البطولة مش شغالة.',
        TournamentFinishBlocker.noFinishedMatches =>
          'البطولة بتخلص بعد ما مباراة واحدة على الأقل تخلص.',
        TournamentFinishBlocker.unfinishedMatches =>
          'فيه مباريات لسه ما خلصتش. خلّصها أو الغيها الأول.',
      };
      messenger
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

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(
          'إنهاء البطولة؟',
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.left,
        ),
        content: const Text(
          'الترتيب الحالي هيبقى هو النتيجة النهائية، '
          'ومش هتقدر تزوّد مباريات أو لاعبين بعد كده.',
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.left,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text(
              'رجوع',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text(
              'إنهاء البطولة',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _finishing = true);
    try {
      await lifecycle.finish(widget.tournamentId);
      await tournamentProvider.loadTournament(widget.tournamentId);
      await _loadPermissions();
      playUiSound(GameSound.uiTrophy);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'البطولة خلصت.',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
          ),
        );
    } catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              userMessage(e, 'حصلت مشكلة في إنهاء البطولة، جرّب تاني.'),
              textDirection: textDirectionOf(
                userMessage(e, 'حصلت مشكلة في إنهاء البطولة، جرّب تاني.'),
              ),
              textAlign: TextAlign.left,
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => _finishing = false);
    }
  }

  Widget _buildHeader() {
    return ListenableBuilder(
      listenable: Listenable.merge([tournamentProvider, standingsProvider]),
      builder: (context, _) {
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final tournament = tournamentProvider.currentTournament;
        final status = tournament?.status;
        final snapshot = standingsProvider.snapshot;
        final total = snapshot?.countedMatches ?? 0;
        final completed = snapshot?.completedMatches ?? 0;

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                scheme.primary.withValues(alpha: 0.26),
                scheme.primary.withValues(alpha: 0.06),
              ],
            ),
            border: Border.all(color: scheme.primary.withValues(alpha: 0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Icon(
                      Icons.emoji_events_rounded,
                      color: scheme.onPrimary,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      tournament?.name ?? 'تفاصيل البطولة',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      textDirection: textDirectionOf(
                        tournament?.name ?? 'تفاصيل البطولة',
                      ),
                      textAlign: TextAlign.left,
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (status != null)
                    TournamentStatusChip(status: status)
                  else if (tournamentProvider.isLoading)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
              if (tournament != null) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: GameModeLabels(modes: tournament.gameModes),
                    ),
                    GameModesGuideButton(highlight: tournament.gameModes),
                  ],
                ),
              ],
              if (total > 0) ...[
                const SizedBox(height: 10),
                ProgressLine(
                  value: completed / total,
                  caption: 'خلص $completed من $total',
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildSummaryStats() {
    return ListenableBuilder(
      listenable: Listenable.merge([
        tournamentPlayerProvider,
        standingsProvider,
      ]),
      builder: (context, _) {
        final snapshot = standingsProvider.snapshot;
        final participantCount = tournamentPlayerProvider.players.length;
        final totalMatches = snapshot?.countedMatches;
        final completedMatches = snapshot?.completedMatches;

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: StatTile(
                icon: Icons.people_alt_rounded,
                label: 'اللاعبين',
                value: '$participantCount',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: StatTile(
                icon: Icons.sports_esports_rounded,
                label: 'كل المباريات',
                value: totalMatches?.toString() ?? '—',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: StatTile(
                icon: Icons.check_circle_outline_rounded,
                label: 'خلصت',
                value: completedMatches?.toString() ?? '—',
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildActionButtons() {
    return ListenableBuilder(
      listenable: tournamentProvider,
      builder: (context, _) {
        final status = tournamentProvider.currentTournament?.status;
        final isOpen =
            status == null || TournamentStatusTransitions.isOpen(status);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildMainActions(isOpen: isOpen),
            if (status == TournamentStatus.running) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _finishing ? null : _finishTournament,
                icon: _finishing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.flag_rounded),
                label: const Text(
                  'إنهاء البطولة',
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.left,
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildMainActions({required bool isOpen}) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: isOpen ? _addPlayers : null,
            icon: const Icon(Icons.group_add_rounded, size: 19),
            label: const Text(
              'إضافة لاعبين',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 13),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton.icon(
            onPressed: _openMatches,
            icon: const Icon(Icons.sports_esports_rounded, size: 21),
            label: Text(
              'المباريات',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 13),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStandingsSection() {
    return ListenableBuilder(
      listenable: standingsProvider,
      builder: (context, _) {
        final snapshot = standingsProvider.snapshot;
        final colors = Theme.of(context).colorScheme;

        return Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionTitle(
                  icon: Icons.leaderboard_rounded,
                  title: 'ترتيب البطولة',
                  trailing: snapshot == null
                      ? null
                      : Text(
                          '${snapshot.completedMatches} خلصت',
                          style: Theme.of(context).textTheme.bodySmall,
                          textDirection: TextDirection.rtl,
                          textAlign: TextAlign.left,
                        ),
                ),
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 8),

                if (standingsProvider.isLoading)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (standingsProvider.error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Column(
                      children: [
                        const Icon(Icons.cloud_off_rounded, size: 34),
                        const SizedBox(height: 8),
                        const Text(
                          'حصلت مشكلة في تحميل ترتيب البطولة',
                          textDirection: TextDirection.rtl,
                          textAlign: TextAlign.left,
                        ),
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: _loadStandings,
                          icon: const Icon(Icons.refresh),
                          label: const Text(
                            'إعادة المحاولة',
                            textDirection: TextDirection.rtl,
                            textAlign: TextAlign.left,
                          ),
                        ),
                      ],
                    ),
                  )
                else if (snapshot == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      'مفيش بيانات للترتيب دلوقتي.',
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.rtl,
                    ),
                  )
                else if (snapshot.completedMatches == 0)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Column(
                      children: [
                        Icon(Icons.emoji_events_outlined, size: 38),
                        SizedBox(height: 8),
                        Text(
                          'لسه مفيش مباريات مكتملة',
                          style: TextStyle(fontWeight: FontWeight.bold),
                          textDirection: TextDirection.rtl,
                          textAlign: TextAlign.left,
                        ),
                        SizedBox(height: 4),
                        Text(
                          'الترتيب هيظهر بعد تسجيل أول نتيجة.',
                          textAlign: TextAlign.center,
                          textDirection: TextDirection.rtl,
                        ),
                      ],
                    ),
                  )
                else if (snapshot.standings.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      'لسه مفيش لاعبين في البطولة.',
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.rtl,
                    ),
                  )
                else ...[
                  ...snapshot.standings.asMap().entries.map((entry) {
                    final index = entry.key;
                    final standing = entry.value;
                    final sharesPosition =
                        standing.tiedWithNext ||
                        (index > 0 &&
                            snapshot.standings[index - 1].tiedWithNext);
                    final playerName = playerProvider.getPlayerName(
                      standing.playerId,
                    );
                    final medal = MedalColors.forPosition(standing.position);
                    final isFirst = standing.position == 1;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: medal?.withValues(alpha: isFirst ? 0.14 : 0.07),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color:
                              medal?.withValues(alpha: isFirst ? 0.55 : 0.3) ??
                              Colors.transparent,
                        ),
                      ),
                      child: Row(
                        children: [
                          RankBadge(position: standing.position),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  playerName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: isFirst
                                        ? FontWeight.bold
                                        : FontWeight.w600,
                                  ),
                                  textDirection: textDirectionOf(playerName),
                                  textAlign: TextAlign.left,
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    StatPill(
                                      icon: Icons.sports_esports_rounded,
                                      text: matchesLabel(
                                        standing.matchesPlayed,
                                      ),
                                    ),
                                    StatPill(
                                      icon: Icons.emoji_events_outlined,
                                      text: '${standing.wins} فوز',
                                    ),
                                    StatPill(
                                      icon: Icons.military_tech_outlined,
                                      text:
                                          'أفضل مركز '
                                          '${standing.bestRank?.toString() ?? "—"}',
                                    ),
                                    if (standing.aheadBy != null)
                                      StatPill(
                                        icon: Icons.trending_up_rounded,
                                        text: tieBreakerLabel(
                                          standing.aheadBy!,
                                        ),
                                        color: accentInk(context),
                                      ),
                                    if (sharesPosition)
                                      const StatPill(
                                        icon: Icons.drag_handle_rounded,
                                        text: 'متعادل',
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${standing.points}',
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(
                                      fontWeight: FontWeight.w900,
                                      color: isFirst ? colors.primary : null,
                                    ),
                              ),
                              Text(
                                'نقطة',
                                style: Theme.of(context).textTheme.bodySmall,
                                textDirection: TextDirection.rtl,
                                textAlign: TextAlign.left,
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 4),
                  Text(
                    'الترتيب بمجموع النقط. لو النقط متساوية: عدد المكسب، '
                    'وبعدين أحسن مركز، وبعدين المواجهة المباشرة. '
                    'مباريات الكمبيوتر بتدّي نقط بس.',
                    style: Theme.of(context).textTheme.bodySmall,
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.left,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  bool _canRemove(TournamentPlayer player) {
    final status = tournamentProvider.currentTournament?.status;
    return status != null &&
        TournamentStatusTransitions.isOpen(status) &&
        !_playedIds.contains(player.playerId);
  }

  Widget _buildParticipantsSection() {
    return ListenableBuilder(
      listenable: tournamentPlayerProvider,
      builder: (context, _) {
        final players = tournamentPlayerProvider.players;

        return Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              ExpansionTile(
                key: PageStorageKey(
                  'tournament-participants-${widget.tournamentId}',
                ),
                initiallyExpanded: _participantsExpanded,
                onExpansionChanged: (expanded) {
                  setState(() {
                    _participantsExpanded = expanded;
                  });
                },
                leading: Icon(Icons.groups_rounded, color: accentInk(context)),
                shape: const Border(),
                collapsedShape: const Border(),
                title: Text(
                  'اللاعبين (${players.length})',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.left,
                ),
                subtitle: const Text(
                  'اضغط لعرض أسماء اللاعبين',
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.left,
                ),
                childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                children: [
                  if (tournamentPlayerProvider.isLoading)
                    const Padding(
                      padding: EdgeInsets.all(20),
                      child: CircularProgressIndicator(),
                    )
                  else if (players.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'لسه مفيش لاعبين في البطولة. استخدم زر إضافة لاعبين.',
                        textAlign: TextAlign.center,
                        textDirection: TextDirection.rtl,
                      ),
                    )
                  else
                    ...players.asMap().entries.map((entry) {
                      final index = entry.key;
                      final player = entry.value;

                      return ListTile(
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 4,
                        ),
                        leading: CircleAvatar(
                          radius: 17,
                          child: Text('${index + 1}'),
                        ),
                        title: Text(
                          playerProvider.getPlayerName(player.playerId),
                          textDirection: textDirectionOf(
                            playerProvider.getPlayerName(player.playerId),
                          ),
                          textAlign: TextAlign.left,
                        ),
                        trailing: _canRemove(player)
                            ? IconButton(
                                key: ValueKey('remove-${player.playerId}'),
                                tooltip: 'شيل من البطولة',
                                icon: const Icon(
                                  Icons.person_remove_alt_1_outlined,
                                ),
                                onPressed: () => _removeParticipant(player),
                              )
                            : null,
                      );
                    }),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'تفاصيل البطولة',
      actions: [_buildShareButton(), _buildMenu()],
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(),
            const SizedBox(height: 12),

            _buildSummaryStats(),
            const SizedBox(height: 12),

            // الأزرار موجودة مباشرة بعد الهيدر والإحصائيات.
            _buildActionButtons(),
            const SizedBox(height: 16),

            _buildFinalSection(),

            _buildStandingsSection(),
            const SizedBox(height: 12),

            _buildParticipantsSection(),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _RenameTournamentDialog extends StatefulWidget {
  final String initialName;

  const _RenameTournamentDialog({required this.initialName});

  @override
  State<_RenameTournamentDialog> createState() =>
      _RenameTournamentDialogState();
}

class _RenameTournamentDialogState extends State<_RenameTournamentDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _controller = TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(context, _controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        'تغيير اسم البطولة',
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.left,
      ),
      content: Form(
        key: _formKey,
        child: ListenableBuilder(
          listenable: _controller,
          builder: (context, _) => TextFormField(
            textDirection: inputDirectionOf(_controller.text),
            textAlign: TextAlign.left,
            controller: _controller,
            autofocus: true,
            maxLength: Tournament.maxNameLength,
            decoration: const InputDecoration(labelText: 'اسم البطولة'),
            onFieldSubmitted: (_) => _save(),
            validator: (value) => value == null || value.trim().isEmpty
                ? 'اكتب اسم البطولة'
                : null,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(
            'إلغاء',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text(
            'حفظ',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
        ),
      ],
    );
  }
}

class _EditModesDialog extends StatefulWidget {
  final Set<GameMode> initial;

  const _EditModesDialog({required this.initial});

  @override
  State<_EditModesDialog> createState() => _EditModesDialogState();
}

class _EditModesDialogState extends State<_EditModesDialog> {
  late Set<GameMode> _modes = widget.initial;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        'أنماط البطولة',
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.left,
      ),
      content: SingleChildScrollView(
        child: GameModesPicker(
          selected: _modes,
          onChanged: (modes) => setState(() => _modes = modes),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(
            'إلغاء',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
        ),
        FilledButton(
          key: const ValueKey('save-modes'),
          onPressed: () => Navigator.pop(context, _modes),
          child: const Text(
            'حفظ',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
        ),
      ],
    );
  }
}

/// "اتقدّم بالمكسب": why a player is above the next one on equal points.
String tieBreakerLabel(TieBreaker by) => switch (by) {
  TieBreaker.wins => 'اتقدّم بالمكسب',
  TieBreaker.bestRank => 'اتقدّم بأحسن مركز',
  TieBreaker.headToHead => 'اتقدّم بالمواجهة المباشرة',
};
