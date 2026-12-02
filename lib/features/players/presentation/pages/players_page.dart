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
  /// Players who appear in a match: they cannot be deleted.
  Set<String>? _playedIds;

  TournamentManagementService get _management =>
      sl<TournamentManagementService>();

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<PlayerProvider>().loadPlayers();
      _loadPlayed();
    });
  }

  Future<void> _loadPlayed() async {
    try {
      final ids = await _management.playersInAnyMatch();
      if (mounted) setState(() => _playedIds = ids);
    } catch (e) {
      debugPrint('Could not read who played: $e');
    }
  }

  Future<void> _deletePlayer(Player player) async {
    final provider = context.read<PlayerProvider>();
    await _management.deletePlayer(player.id);
    playUiSound(GameSound.uiRemove);
    await provider.loadPlayers();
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

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: provider.players.length,
      separatorBuilder: (context, index) {
        return const SizedBox(height: 12);
      },
      itemBuilder: (context, index) {
        final Player player = provider.players[index];
        final stats = provider.statsFor(player.id);
        final nickname = player.nickname;
        final hasNickname = nickname != null && nickname.isNotEmpty;

        return Card(
          key: ValueKey(player.id),
          child: ListTile(
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) => AddPlayerDialog(
                player: player,
                onDelete: _playedIds == null || _playedIds!.contains(player.id)
                    ? null
                    : () => _deletePlayer(player),
              ),
            ),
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
              child: stats.matches == 0
                  ? const Text(
                      'لسه ملعبش مباريات',
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.left,
                    )
                  : Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        StatPill(
                          icon: Icons.sports_esports_rounded,
                          text: matchesLabel(stats.matches),
                        ),
                        StatPill(
                          icon: Icons.emoji_events_outlined,
                          text: '${stats.wins} فوز',
                        ),
                        StatPill(
                          icon: Icons.star_rounded,
                          text: pointsLabel(stats.points),
                          color: accentInk(context),
                        ),
                      ],
                    ),
            ),
            trailing: stats.matches == 0
                ? const Icon(Icons.edit_outlined, size: 20)
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        key: ValueKey('player-stats-${player.id}'),
                        tooltip: 'إحصائيات',
                        icon: const Icon(Icons.bar_chart_rounded),
                        onPressed: () => showPlayerStatsSheet(
                          context,
                          player: player,
                          load: (tournamentId) => sl<PlayerInsightsService>()
                              .load(player.id, tournamentId: tournamentId),
                          nameOf: provider.getPlayerName,
                        ),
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
