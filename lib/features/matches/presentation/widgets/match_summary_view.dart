import 'package:flutter/material.dart';

import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_summary.dart';

/// "12:05" style length of play.
String playTimeLabel(int seconds) {
  final minutes = seconds ~/ 60;
  final rest = (seconds % 60).toString().padLeft(2, '0');
  return '$minutes:$rest';
}

/// One line of the match log, in Arabic.
String matchEventLabel(MatchEvent event, String Function(String?) name) {
  return switch (event.type) {
    MatchEventType.capture =>
      '${name(event.playerId)} أكل عسكري لـ${name(event.otherPlayerId)}',
    MatchEventType.tokenHome => 'عسكري لـ${name(event.playerId)} وصل البيت',
    MatchEventType.playerFinished => '${name(event.playerId)} خلّص',
    MatchEventType.threeSixes =>
      '${name(event.playerId)} جاب 3 ستات والدور اتلغى',
    MatchEventType.limitReached => 'الحد خلص، والمباراة قفلت آخر الدور',
  };
}

/// The counts and the log of a finished match, under its result.
class MatchSummaryView extends StatelessWidget {
  final MatchSummary summary;

  /// Player id → name, in seat order.
  final Map<String, String> names;

  /// Who played the first turn (null: not shown).
  final String? starterName;

  const MatchSummaryView({
    super.key,
    required this.summary,
    required this.names,
    this.starterName,
  });

  String _name(String? id) => names[id] ?? 'لاعب';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final info = <String>[
      if (starterName != null) 'بدأ $starterName',
      '${summary.rounds} دورة',
      '${summary.turns} دور',
      if (summary.playSeconds > 0)
        'وقت اللعب ${playTimeLabel(summary.playSeconds)}',
    ];

    return Column(
      key: const ValueKey('match-summary'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'إحصائيات المباراة',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(info.join(' · '), style: theme.textTheme.bodySmall),
        if (summary.endedByLimit)
          Text(
            'خلصت بالحد، واللي ما خلّصوش اترتبوا بالتقدّم.',
            style: theme.textTheme.bodySmall,
          ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columnSpacing: 18,
            horizontalMargin: 4,
            headingRowHeight: 36,
            dataRowMinHeight: 34,
            dataRowMaxHeight: 40,
            columns: const [
              DataColumn(label: Text('اللاعب')),
              DataColumn(label: Text('أكل'), numeric: true),
              DataColumn(label: Text('اتاكل'), numeric: true),
              DataColumn(label: Text('ستات'), numeric: true),
              DataColumn(label: Text('رميات'), numeric: true),
            ],
            rows: [
              for (final entry in names.entries)
                () {
                  final tally = summary.tallies[entry.key] ?? PlayerTally.zero;
                  return DataRow(
                    cells: [
                      DataCell(Text(entry.value)),
                      DataCell(Text('${tally.captures}')),
                      DataCell(Text('${tally.timesCaptured}')),
                      DataCell(Text('${tally.sixes}')),
                      DataCell(Text('${tally.rolls}')),
                    ],
                  );
                }(),
            ],
          ),
        ),
        if (summary.events.isNotEmpty)
          ExpansionTile(
            key: const ValueKey('match-log'),
            tilePadding: EdgeInsets.zero,
            title: Text('سجل المباراة (${summary.events.length})'),
            children: [
              for (final event in summary.events)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Text(
                    'دور ${event.turn}',
                    style: theme.textTheme.bodySmall,
                  ),
                  title: Text(matchEventLabel(event, _name)),
                ),
            ],
          ),
      ],
    );
  }
}
