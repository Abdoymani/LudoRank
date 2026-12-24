part of 'tournament_details_page.dart';

// The two lists of the tournament page: standings and participants.

/// The standings, or why there are none yet.
class _StandingsSection extends StatelessWidget {
  final TournamentStandingsProvider standingsProvider;
  final PlayerProvider playerProvider;
  final VoidCallback onRetry;

  const _StandingsSection({
    required this.standingsProvider,
    required this.playerProvider,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: standingsProvider,
      builder: (context, _) {
        final snapshot = standingsProvider.snapshot;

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
                  for (final (index, standing) in snapshot.standings.indexed)
                    _StandingRow(
                      standing: standing,
                      playerName: playerProvider.getPlayerName(
                        standing.playerId,
                      ),
                      sharesPosition:
                          standing.tiedWithNext ||
                          (index > 0 &&
                              snapshot.standings[index - 1].tiedWithNext),
                    ),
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
}

/// One player in the standings.
class _StandingRow extends StatelessWidget {
  final TournamentStanding standing;
  final String playerName;
  final bool sharesPosition;

  const _StandingRow({
    required this.standing,
    required this.playerName,
    required this.sharesPosition,
  });

  @override
  Widget build(BuildContext context) {
    final medal = MedalColors.forPosition(standing.position);
    final isFirst = standing.position == 1;

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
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
                    fontWeight: isFirst ? FontWeight.bold : FontWeight.w600,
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
                      text: matchesLabel(standing.matchesPlayed),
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
                        text: tieBreakerLabel(standing.aheadBy!),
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
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: isFirst ? Theme.of(context).colorScheme.primary : null,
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
  }
}

/// The players of the tournament, folded until tapped.
class _ParticipantsSection extends StatelessWidget {
  final String tournamentId;
  final TournamentPlayerProvider tournamentPlayerProvider;
  final PlayerProvider playerProvider;
  final bool Function(TournamentPlayer player) canRemove;
  final void Function(TournamentPlayer player) onRemove;

  const _ParticipantsSection({
    required this.tournamentId,
    required this.tournamentPlayerProvider,
    required this.playerProvider,
    required this.canRemove,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      // Names and the archived label come from the players.
      listenable: Listenable.merge([tournamentPlayerProvider, playerProvider]),
      builder: (context, _) {
        final players = tournamentPlayerProvider.players;

        return Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              ExpansionTile(
                key: PageStorageKey('tournament-participants-$tournamentId'),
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
                        subtitle:
                            playerProvider
                                    .getPlayerById(player.playerId)
                                    ?.isActive ==
                                false
                            ? const Align(
                                alignment: Alignment.centerLeft,
                                child: ArchivedLabel(),
                              )
                            : null,
                        trailing: canRemove(player)
                            ? IconButton(
                                key: ValueKey('remove-${player.playerId}'),
                                tooltip: 'شيل من البطولة',
                                icon: const Icon(
                                  Icons.person_remove_alt_1_outlined,
                                ),
                                onPressed: () => onRemove(player),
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
}
