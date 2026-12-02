import 'package:flutter/material.dart';
import 'package:ludo_rank/shared/widgets/arabic_text.dart';

import 'package:ludo_rank/features/ludo_game/presentation/widgets/game_mode_widgets.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart';
import 'package:ludo_rank/shared/widgets/app_ui.dart';
import 'package:ludo_rank/features/tournaments/presentation/extensions/tournament_status_extension.dart';

class TournamentCard extends StatelessWidget {
  final Tournament tournament;

  final TournamentCounts counts;

  final VoidCallback? onTap;

  const TournamentCard({
    super.key,
    required this.tournament,
    this.counts = TournamentCounts.zero,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.emoji_events_rounded,
                      size: 24,
                      color: accentInk(context),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      tournament.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      textDirection: textDirectionOf(tournament.name),
                      textAlign: TextAlign.left,
                    ),
                  ),
                  const SizedBox(width: 8),
                  TournamentStatusChip(status: tournament.status),
                ],
              ),
              const SizedBox(height: 10),
              GameModeLabels(modes: tournament.gameModes),
              const SizedBox(height: 10),
              // The whole card opens the tournament; the chevron says so.
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 16,
                      runSpacing: 6,
                      children: [
                        _CountLabel(
                          icon: Icons.people_alt_rounded,
                          text: playersLabel(counts.players),
                        ),
                        _CountLabel(
                          icon: Icons.sports_esports_rounded,
                          text: matchesLabel(counts.matches),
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
            ],
          ),
        ),
      ),
    );
  }
}

class _CountLabel extends StatelessWidget {
  final IconData icon;
  final String text;

  const _CountLabel({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 6),
        Text(
          text,
          style: theme.textTheme.bodyMedium,
          textDirection: textDirectionOf(text),
          textAlign: TextAlign.left,
        ),
      ],
    );
  }
}

/// Small coloured pill with the tournament status.
class TournamentStatusChip extends StatelessWidget {
  final TournamentStatus status;

  const TournamentStatusChip({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final color = status.color;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(status.icon, size: 15, color: color),
          const SizedBox(width: 4),
          Text(
            status.title,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
            textDirection: textDirectionOf(status.title),
            textAlign: TextAlign.left,
          ),
        ],
      ),
    );
  }
}
