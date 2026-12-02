import 'package:flutter/material.dart';
import 'package:ludo_rank/shared/widgets/arabic_text.dart';

import 'package:ludo_rank/features/ludo_game/presentation/widgets/game_mode_widgets.dart';
import 'package:ludo_rank/shared/widgets/app_ui.dart';
import 'package:ludo_rank/features/players/domain/entities/player.dart';
import 'package:ludo_rank/features/players/domain/services/player_insights_service.dart';

/// Opens [PlayerStatsSheet] for [player].
Future<void> showPlayerStatsSheet(
  BuildContext context, {
  required Player player,
  required Future<PlayerInsights> Function() load,
  required String Function(String playerId) nameOf,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) =>
        PlayerStatsSheet(player: player, load: load, nameOf: nameOf),
  );
}

/// A player's deeper numbers: captures, sixes, win rate per mode and
/// head-to-head against each opponent.
class PlayerStatsSheet extends StatefulWidget {
  final Player player;
  final Future<PlayerInsights> Function() load;
  final String Function(String playerId) nameOf;

  const PlayerStatsSheet({
    super.key,
    required this.player,
    required this.load,
    required this.nameOf,
  });

  @override
  State<PlayerStatsSheet> createState() => _PlayerStatsSheetState();
}

class _PlayerStatsSheetState extends State<PlayerStatsSheet> {
  late final Future<PlayerInsights> _insights = widget.load();

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (context, controller) => FutureBuilder<PlayerInsights>(
        future: _insights,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text(
                'حصلت مشكلة في تحميل الإحصائيات.',
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.left,
              ),
            );
          }
          final insights = snapshot.data;
          if (insights == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListView(
            key: const ValueKey('player-stats-sheet'),
            controller: controller,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: _content(context, insights),
          );
        },
      ),
    );
  }

  List<Widget> _content(BuildContext context, PlayerInsights s) {
    final theme = Theme.of(context);
    final heading = theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.bold,
    );
    final small = theme.textTheme.bodySmall;

    if (s.matches == 0) {
      return [
        Text(
          widget.player.name,
          style: theme.textTheme.titleLarge,
          textDirection: textDirectionOf(widget.player.name),
          textAlign: TextAlign.left,
        ),
        const SizedBox(height: 12),
        const Text(
          'لسه ملعبش مباريات خلصانة.',
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.left,
        ),
      ];
    }

    return [
      Text(
        widget.player.name,
        style: theme.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
        ),
        textDirection: textDirectionOf(widget.player.name),
        textAlign: TextAlign.left,
      ),
      const SizedBox(height: 4),
      Text(
        '${matchesLabel(s.matches)} · ${s.wins} فوز · نسبة الفوز ${s.winRate}%',
        style: small,
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.left,
      ),
      const SizedBox(height: 16),
      Text(
        'في الماتشات',
        style: heading,
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.left,
      ),
      const SizedBox(height: 8),
      if (s.matchesWithCounts == 0)
        Text(
          'العدّ ده بيبدأ من الماتشات اللي اتلعبت بعد التحديث ده.',
          style: small,
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.left,
        )
      else ...[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _Number(label: 'أكل', value: s.captures),
            _Number(label: 'اتاكل', value: s.timesCaptured),
            _Number(label: 'ستات', value: s.sixes),
            _Number(label: 'رميات', value: s.rolls),
          ],
        ),
        if (s.matchesWithCounts < s.matches) ...[
          const SizedBox(height: 6),
          Text(
            'محسوبة من آخر ${matchesLabel(s.matchesWithCounts)} (الأقدم ما '
            'كانش بيتعدّ فيها).',
            style: small,
            textDirection: textDirectionOf(
              'محسوبة من آخر ${matchesLabel(s.matchesWithCounts)} (الأقدم ما '
              'كانش بيتعدّ فيها).',
            ),
            textAlign: TextAlign.left,
          ),
        ],
      ],
      const SizedBox(height: 16),
      Text(
        'نسبة الفوز حسب النمط',
        style: heading,
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.left,
      ),
      const SizedBox(height: 8),
      for (final mode in s.modes)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              GameModeLabel(mode: mode.mode),
              const SizedBox(width: 10),
              Expanded(
                child: LinearProgressIndicator(
                  value: mode.winRate / 100,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${mode.winRate}% (${mode.wins}/${mode.matches})',
                textDirection: textDirectionOf(
                  '${mode.winRate}% (${mode.wins}/${mode.matches})',
                ),
                textAlign: TextAlign.left,
              ),
            ],
          ),
        ),
      if (s.opponents.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(
          'وجهًا لوجه',
          style: heading,
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.left,
        ),
        const SizedBox(height: 4),
        Text(
          'مين خلّص أعلى في الماتشات اللي لعبوها سوا.',
          style: small,
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.left,
        ),
        const SizedBox(height: 8),
        for (final rival in s.opponents)
          ListTile(
            key: ValueKey('h2h-${rival.opponentId}'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(
              widget.nameOf(rival.opponentId),
              textDirection: textDirectionOf(widget.nameOf(rival.opponentId)),
              textAlign: TextAlign.left,
            ),
            subtitle: Text(
              '${matchesLabel(rival.matches)} سوا',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
            trailing: Text(
              '${rival.ahead} - ${rival.behind}',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
          ),
      ],
    ];
  }
}

class _Number extends StatelessWidget {
  final String label;
  final int value;

  const _Number({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 74,
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            '$value',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            label,
            style: theme.textTheme.bodySmall,
            textDirection: textDirectionOf(label),
            textAlign: TextAlign.left,
          ),
        ],
      ),
    );
  }
}
