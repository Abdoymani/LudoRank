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
import 'package:ludo_rank/features/players/presentation/widgets/archived_label.dart';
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

part 'tournament_details_dialogs.dart';
part 'tournament_details_lists.dart';
part 'tournament_details_summary.dart';

enum _TournamentAction { rename, editModes, notes, cancel, delete }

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
      case _TournamentAction.notes:
        await _editNotes();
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

  Future<void> _editNotes() async {
    final current = tournamentProvider.currentTournament;
    if (current == null || current.status == TournamentStatus.unknown) return;
    final notes = await showDialog<String>(
      context: context,
      builder: (_) => _TournamentNotesDialog(initialNotes: current.notes),
    );
    if (notes == null || Tournament.cleanNotes(notes) == current.notes) return;
    final saved = await _manage(
      () => management.updateNotes(widget.tournamentId, notes),
      failure: 'حصلت مشكلة في حفظ الملاحظات، جرّب تاني.',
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
      body: 'ملوش مباريات متحسبة في البطولة دي، فالترتيب مش هيتأثر.',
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
          _TournamentAction.notes,
          Icons.sticky_note_2_outlined,
          tournamentProvider.currentTournament?.notes == null
              ? 'إضافة ملاحظات'
              : 'تعديل الملاحظات',
          // Notes stay editable after the tournament ends or is cancelled.
          enabled: allowed.canRename,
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

  bool _canRemove(TournamentPlayer player) {
    final status = tournamentProvider.currentTournament?.status;
    return status != null &&
        TournamentStatusTransitions.isOpen(status) &&
        !_playedIds.contains(player.playerId);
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
            _HeaderSection(
              tournamentProvider: tournamentProvider,
              standingsProvider: standingsProvider,
              onEditNotes: _editNotes,
            ),
            const SizedBox(height: 12),

            _SummaryStats(
              tournamentPlayerProvider: tournamentPlayerProvider,
              standingsProvider: standingsProvider,
            ),
            const SizedBox(height: 12),

            // الأزرار موجودة مباشرة بعد الهيدر والإحصائيات.
            _buildActionButtons(),
            const SizedBox(height: 16),

            _FinalSection(
              tournamentProvider: tournamentProvider,
              standingsProvider: standingsProvider,
              playerProvider: playerProvider,
              canCreateFinal: () => _ranked().length >= 2,
              onCreateFinal: _createFinal,
            ),

            _StandingsSection(
              standingsProvider: standingsProvider,
              playerProvider: playerProvider,
              onRetry: _loadStandings,
            ),
            const SizedBox(height: 12),

            _ParticipantsSection(
              tournamentId: widget.tournamentId,
              tournamentPlayerProvider: tournamentPlayerProvider,
              playerProvider: playerProvider,
              canRemove: _canRemove,
              onRemove: _removeParticipant,
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
