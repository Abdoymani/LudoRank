import 'package:flutter/material.dart';
import 'package:ludo_rank/shared/widgets/arabic_text.dart';
import 'package:provider/provider.dart';

import 'package:ludo_rank/shared/widgets/app_scaffold.dart';
import 'package:ludo_rank/shared/widgets/app_loading.dart';
import 'package:ludo_rank/shared/widgets/app_empty_state.dart';

import 'package:ludo_rank/features/players/domain/entities/player.dart';
import 'package:ludo_rank/features/players/presentation/providers/player_provider.dart';

class SelectPlayersPage extends StatefulWidget {
  final String tournamentId;

  /// لاعبون موجودون بالفعل في البطولة ولا يمكن اختيارهم مرة أخرى.
  final Set<String> excludedPlayerIds;

  const SelectPlayersPage({
    super.key,
    required this.tournamentId,
    this.excludedPlayerIds = const {},
  });

  @override
  State<SelectPlayersPage> createState() => _SelectPlayersPageState();
}

class _SelectPlayersPageState extends State<SelectPlayersPage> {
  final Set<String> selectedPlayers = {};

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<PlayerProvider>().loadPlayers();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<PlayerProvider>(
      builder: (context, provider, child) {
        return AppScaffold(
          title: "اختيار اللاعبين",

          body: _buildBody(provider),
        );
      },
    );
  }

  Widget _buildBody(PlayerProvider provider) {
    if (provider.isLoading) {
      return const AppLoading();
    }

    // Archived players are not offered (they stay in the tournaments
    // they already joined).
    final availablePlayers = provider.activePlayers
        .where((player) => !widget.excludedPlayerIds.contains(player.id))
        .toList();

    if (provider.players.isNotEmpty && provider.activePlayers.isEmpty) {
      return const AppEmptyState(
        icon: Icons.archive_outlined,
        title: "كل اللاعبين في الأرشيف",
        subtitle: "رجّع لاعب من الأرشيف في صفحة اللاعبين، أو ضيف لاعب جديد",
      );
    }

    if (provider.players.isNotEmpty && availablePlayers.isEmpty) {
      return const AppEmptyState(
        icon: Icons.how_to_reg_outlined,
        title: "كل اللاعبين في البطولة خلاص",
        subtitle: "أضف لاعبين جددًا أولاً",
      );
    }

    if (provider.players.isEmpty) {
      return const AppEmptyState(
        icon: Icons.people_outline,
        title: "لسه مفيش لاعبين",
        subtitle: "قم بإضافة لاعبين أولاً",
      );
    }

    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            itemCount: availablePlayers.length,

            itemBuilder: (_, index) {
              final Player player = availablePlayers[index];

              final selected = selectedPlayers.contains(player.id);

              return CheckboxListTile(
                value: selected,

                title: Text(
                  player.name,
                  textDirection: textDirectionOf(player.name),
                  textAlign: TextAlign.left,
                ),

                subtitle: Text(
                  player.nickname ?? "",
                  textDirection: textDirectionOf(player.nickname ?? ""),
                  textAlign: TextAlign.left,
                ),

                onChanged: (_) {
                  setState(() {
                    if (selected) {
                      selectedPlayers.remove(player.id);
                    } else {
                      selectedPlayers.add(player.id);
                    }
                  });
                },
              );
            },
          ),
        ),

        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),

            child: FilledButton.icon(
              onPressed: () {
                Navigator.pop(context, selectedPlayers.toList());
              },

              icon: const Icon(Icons.check),

              label: Text(
                "حفظ (${selectedPlayers.length})",
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.left,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
