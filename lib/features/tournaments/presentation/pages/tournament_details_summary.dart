part of 'tournament_details_page.dart';

// The top of the tournament page: header, counts and the final.

/// Name, status, modes, notes and progress.
class _HeaderSection extends StatelessWidget {
  final TournamentProvider tournamentProvider;
  final TournamentStandingsProvider standingsProvider;
  final VoidCallback onEditNotes;

  const _HeaderSection({
    required this.tournamentProvider,
    required this.standingsProvider,
    required this.onEditNotes,
  });

  @override
  Widget build(BuildContext context) {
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
                if (tournament.notes != null) ...[
                  const SizedBox(height: 10),
                  _NotesCard(notes: tournament.notes!, onTap: onEditNotes),
                ],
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
}

/// Players, matches and finished matches.
class _SummaryStats extends StatelessWidget {
  final TournamentPlayerProvider tournamentPlayerProvider;
  final TournamentStandingsProvider standingsProvider;

  const _SummaryStats({
    required this.tournamentPlayerProvider,
    required this.standingsProvider,
  });

  @override
  Widget build(BuildContext context) {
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
}

/// The final: a button to make it, or where it stands, or the champion.
class _FinalSection extends StatelessWidget {
  final TournamentProvider tournamentProvider;
  final TournamentStandingsProvider standingsProvider;
  final PlayerProvider playerProvider;
  final bool Function() canCreateFinal;
  final VoidCallback onCreateFinal;

  const _FinalSection({
    required this.tournamentProvider,
    required this.standingsProvider,
    required this.playerProvider,
    required this.canCreateFinal,
    required this.onCreateFinal,
  });

  @override
  Widget build(BuildContext context) {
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
                              ? 'بطل البطولة: ${playerProvider.getPlayerName(winner)}'
                              : 'النهائي',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                          ),
                          textDirection: textDirectionOf(
                            done && winner != null
                                ? 'بطل البطولة: ${playerProvider.getPlayerName(winner)}'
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

        if (status != TournamentStatus.running || !canCreateFinal()) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: OutlinedButton.icon(
            key: const ValueKey('create-final'),
            onPressed: onCreateFinal,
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
}
