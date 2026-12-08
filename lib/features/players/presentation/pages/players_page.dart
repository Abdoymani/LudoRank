import 'package:flutter/material.dart';
import 'package:ludo_rank/shared/widgets/arabic_text.dart';
import 'package:provider/provider.dart';

import 'package:ludo_rank/core/audio/game_sound.dart';
import 'package:ludo_rank/core/audio/ui_sounds.dart';
import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/features/tournaments/domain/services/tournament_management_service.dart';

import '../providers/player_provider.dart';

import '../../domain/entities/player.dart';

import 'package:ludo_rank/shared/widgets/app_ui.dart';
import 'package:ludo_rank/features/players/presentation/widgets/add_player_dialog.dart';
import 'package:ludo_rank/features/players/presentation/widgets/archived_label.dart';
import 'package:ludo_rank/core/errors/user_message.dart';
import 'package:ludo_rank/features/players/domain/services/player_insights_service.dart';
import 'package:ludo_rank/features/players/presentation/widgets/player_stats_sheet.dart';
import 'package:ludo_rank/shared/widgets/app_empty_state.dart';
import 'package:ludo_rank/shared/widgets/app_error_widget.dart';
import 'package:ludo_rank/shared/widgets/app_loading.dart';
import 'package:ludo_rank/shared/widgets/app_scaffold.dart';

class PlayersPage extends StatefulWidget {
  const PlayersPage({super.key});

  @override
  State<PlayersPage> createState() => _PlayersPageState();
}

class _PlayersPageState extends State<PlayersPage> {
  /// Whether archived players are listed too.
  bool _showArchived = false;

  TournamentManagementService get _management =>
      sl<TournamentManagementService>();

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<PlayerProvider>().loadPlayers();
    });
  }

  /// Opens [player]'s edit dialog. It offers delete only to a player
  /// who can be deleted (no match that counts, not in a finished
  /// tournament), asked fresh for this player; otherwise archiving.
  Future<void> _openPlayer(Player player) async {
    bool? canDelete;
    try {
      canDelete = await _management.canDeletePlayer(player.id);
    } catch (e) {
      debugPrint('Could not read whether the player can be deleted: $e');
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => AddPlayerDialog(
        player: player,
        onDelete: canDelete == true ? () => _deletePlayer(player) : null,
        deleteBlocked: player.isActive && canDelete == false,
      ),
    );
  }

  Future<void> _deletePlayer(Player player) async {
    final provider = context.read<PlayerProvider>();
    await _management.deletePlayer(player.id);
    playUiSound(GameSound.uiRemove);
    await provider.loadPlayers();
  }

  void _showMessage(String text, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            text,
            textDirection: textDirectionOf(text),
            textAlign: TextAlign.left,
          ),
          action: action,
        ),
      );
  }

  /// Archives [player] (or brings them back), with an undo.
  Future<void> _setArchived(Player player, {required bool archived}) async {
    final provider = context.read<PlayerProvider>();
    try {
      await provider.setArchived(player, archived: archived);
    } catch (e) {
      if (mounted) {
        _showMessage(userMessage(e, 'حصلت مشكلة في حفظ اللاعب، جرّب تاني.'));
      }
      return;
    }
    if (!mounted) return;
    playUiSound(archived ? GameSound.uiRemove : GameSound.uiSuccess);
    _showMessage(
      archived
          ? '${player.name} اتأرشف. مش هيظهر وانت بتختار لاعبين، '
                'ونتايجه زي ما هي.'
          : '${player.name} رجع من الأرشيف.',
      action: SnackBarAction(
        label: 'تراجع',
        onPressed: () => provider
            .setArchived(player, archived: !archived)
            .catchError((Object e) => debugPrint('Undo archive failed: $e')),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<PlayerProvider>(
      builder: (context, provider, child) {
        return AppScaffold(
          title: 'اللاعبون',

          floatingActionButton: FloatingActionButton(
            onPressed: () async {
              await showDialog(
                context: context,
                builder: (_) => const AddPlayerDialog(),
              );
            },
            child: const Icon(Icons.add),
          ),

          body: _buildBody(provider),
        );
      },
    );
  }

  Widget _buildBody(PlayerProvider provider) {
    if (provider.isLoading) {
      return const AppLoading();
    }

    if (provider.error != null) {
      return AppErrorWidget(
        message: provider.error!,
        onRetry: provider.loadPlayers,
      );
    }

    if (provider.players.isEmpty) {
      return const AppEmptyState(
        icon: Icons.people_outline,
        title: "لسه مفيش لاعبين",
        subtitle: "اضغط على زر + لإضافة أول لاعب",
      );
    }

    final archivedCount = provider.archivedCount;
    final showArchived = _showArchived && archivedCount > 0;
    final players = showArchived ? provider.players : provider.activePlayers;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (archivedCount > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilterChip(
                key: const ValueKey('show-archived'),
                avatar: const Icon(Icons.archive_outlined, size: 18),
                selected: showArchived,
                onSelected: (value) => setState(() => _showArchived = value),
                label: Text(
                  'إظهار المؤرشفين ($archivedCount)',
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.left,
                ),
              ),
            ),
          ),
        Expanded(
          child: players.isEmpty
              ? const AppEmptyState(
                  icon: Icons.archive_outlined,
                  title: 'كل اللاعبين في الأرشيف',
                  subtitle:
                      'اضغط "إظهار المؤرشفين" علشان ترجّع حد، أو ضيف لاعب جديد',
                )
              : _buildList(provider, players),
        ),
      ],
    );
  }

  Widget _buildList(PlayerProvider provider, List<Player> players) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: players.length,
      separatorBuilder: (context, index) {
        return const SizedBox(height: 12);
      },
      itemBuilder: (context, index) {
        final Player player = players[index];
        final archived = !player.isActive;
        final stats = provider.statsFor(player.id);
        final nickname = player.nickname;
        final hasNickname = nickname != null && nickname.isNotEmpty;

        return Card(
          key: ValueKey(player.id),
          child: ListTile(
            onTap: () => _openPlayer(player),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 6,
            ),
            leading: CircleAvatar(
              radius: 22,
              backgroundColor: Theme.of(
                context,
              ).colorScheme.primary.withValues(alpha: 0.18),
              foregroundColor: accentInk(context),
              child: Text(
                player.name.characters.first.toUpperCase(),
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                ),
              ),
            ),
            title: Text(
              hasNickname ? '${player.name} ($nickname)' : player.name,
              style: const TextStyle(fontWeight: FontWeight.bold),
              textDirection: textDirectionOf(
                hasNickname ? '${player.name} ($nickname)' : player.name,
              ),
              textAlign: TextAlign.left,
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: stats.played == 0
                  ? Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (archived) const ArchivedLabel(),
                        const Text(
                          'لسه ملعبش مباريات',
                          textDirection: TextDirection.rtl,
                          textAlign: TextAlign.left,
                        ),
                      ],
                    )
                  : Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (archived) const ArchivedLabel(),
                        // Matches and wins are their own record (no
                        // computer matches); a player who only played the
                        // computer still has points.
                        if (stats.matches > 0) ...[
                          StatPill(
                            icon: Icons.sports_esports_rounded,
                            text: matchesLabel(stats.matches),
                          ),
                          StatPill(
                            icon: Icons.emoji_events_outlined,
                            text: '${stats.wins} فوز',
                          ),
                        ],
                        StatPill(
                          icon: Icons.star_rounded,
                          text: pointsLabel(stats.points),
                          color: accentInk(context),
                        ),
                      ],
                    ),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (stats.played > 0)
                  IconButton(
                    key: ValueKey('player-stats-${player.id}'),
                    tooltip: 'إحصائيات',
                    icon: const Icon(Icons.bar_chart_rounded),
                    onPressed: () => showPlayerStatsSheet(
                      context,
                      player: player,
                      load: (tournamentId) => sl<PlayerInsightsService>().load(
                        player.id,
                        tournamentId: tournamentId,
                      ),
                      nameOf: provider.getPlayerName,
                    ),
                  ),
                IconButton(
                  key: ValueKey('archive-player-${player.id}'),
                  tooltip: archived ? 'رجّعه من الأرشيف' : 'أرشفة',
                  icon: Icon(
                    archived
                        ? Icons.unarchive_outlined
                        : Icons.archive_outlined,
                  ),
                  onPressed: () => _setArchived(player, archived: !archived),
                ),
                const Icon(Icons.edit_outlined, size: 20),
              ],
            ),
          ),
        );
      },
    );
  }
}
