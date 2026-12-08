import 'package:flutter/material.dart';
import 'package:ludo_rank/shared/widgets/arabic_text.dart';

import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/shared/widgets/app_ui.dart';

/// Next to a rank that was given by how far the player's pieces got (the
/// match ended at its length limit before they finished).
class ByProgressBadge extends StatelessWidget {
  final Color? color;

  const ByProgressBadge({super.key, this.color});

  static const String label = 'بالتقدّم';

  @override
  Widget build(BuildContext context) {
    final ink = color ?? Theme.of(context).colorScheme.tertiary;
    return Tooltip(
      // The app is left-to-right: the closing mark keeps the full stop
      // at the end of the Arabic line instead of its start.
      message: 'المباراة خلصت قبل ما يوصل، فمركزه حسب تقدّم قطعه.\u200F',
      child: Container(
        key: const ValueKey('by-progress-badge'),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: ink.withValues(alpha: 0.7)),
          color: ink.withValues(alpha: 0.12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.trending_up_rounded, size: 12, color: ink),
            const SizedBox(width: 3),
            Text(
              label,
              textDirection: textDirectionOf(label),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Next to the rank of a player who withdrew from the match (last place,
/// with that place's normal points).
class WithdrewBadge extends StatelessWidget {
  final Color? color;

  const WithdrewBadge({super.key, this.color});

  static const String label = 'انسحب';

  @override
  Widget build(BuildContext context) {
    final ink = color ?? Theme.of(context).colorScheme.error;
    return Tooltip(
      message: 'انسحب من المباراة، فأخد آخر مركز بنقطه العادية.\u200F',
      child: Container(
        key: const ValueKey('withdrew-badge'),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: ink.withValues(alpha: 0.7)),
          color: ink.withValues(alpha: 0.12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.logout_rounded, size: 12, color: ink),
            const SizedBox(width: 3),
            Text(
              label,
              textDirection: textDirectionOf(label),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String roundsLabel(int n) => arabicCount(n, one: 'دورة', few: 'دورات');

String turnsLabel(int n) => arabicCount(n, one: 'دور', few: 'أدوار');

/// "12:05" style length of play.
String playTimeLabel(int seconds) {
  final minutes = seconds ~/ 60;
  final rest = (seconds % 60).toString().padLeft(2, '0');
  return '$minutes:$rest';
}

/// "حد 30 دورة" / "حد 20 دقيقة"; null when there was no limit.
String? limitLabel(MatchLimit limit) {
  final parts = [
    if (limit.rounds != null) roundsLabel(limit.rounds!),
    if (limit.minutes != null)
      arabicCount(limit.minutes!, one: 'دقيقة', few: 'دقايق'),
  ];
  return parts.isEmpty ? null : 'الحد ${parts.join(' أو ')}';
}

/// How long a match lasted: rounds, turns and play time.
String matchLengthLabel({
  required int rounds,
  required int turns,
  required int playSeconds,
}) {
  return [
    roundsLabel(rounds),
    turnsLabel(turns),
    if (playSeconds > 0) 'وقت اللعب ${playTimeLabel(playSeconds)}',
  ].join(' · ');
}
