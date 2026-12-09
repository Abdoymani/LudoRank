import 'package:flutter/material.dart';
import 'package:ludo_rank/shared/widgets/arabic_text.dart';

import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_summary.dart';
import 'package:ludo_rank/features/matches/presentation/widgets/by_progress_badge.dart';

export 'package:ludo_rank/features/matches/presentation/widgets/by_progress_badge.dart'
    show playTimeLabel;

/// One line of the match log, in Arabic.
String matchEventLabel(MatchEvent event, String Function(String?) name) {
  return switch (event.type) {
    MatchEventType.capture =>
      '${name(event.playerId)} أكل قطعة لـ${name(event.otherPlayerId)}',
    MatchEventType.tokenHome => 'قطعة لـ${name(event.playerId)} وصلت البيت',
    MatchEventType.playerFinished => '${name(event.playerId)} خلّص',
    MatchEventType.threeSixes =>
      '${name(event.playerId)} جاب 3 ستات والدور اتلغى',
    MatchEventType.limitReached => 'الحد خلص، والمباراة قفلت آخر الدور',
    MatchEventType.lockOpened =>
      '${name(event.playerId)} فتح ${_lockName(event.lock)}',
    MatchEventType.lockClosed =>
      '${_lockName(event.lock)} بتاع ${name(event.playerId)} '
          'اتقفل تاني',
    MatchEventType.withdrew => '${name(event.playerId)} انسحب',
  };
}

/// "قفل البيت" (the lock at the home-lane entry) or "قفل النهاية" (the
/// old Hunter's upper lock at the finish).
String _lockName(int? lock) => lock == 2 ? 'قفل النهاية' : 'قفل البيت';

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
    final scheme = theme.colorScheme;
    final length = matchLengthLabel(
      rounds: summary.rounds,
      turns: summary.turns,
      playSeconds: summary.playSeconds,
    );
    final limit = limitLabel(summary.limit);

    return Column(
      key: const ValueKey('match-summary'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'إحصائيات المباراة',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.left,
        ),
        if (starterName != null) ...[
          const SizedBox(height: 4),
          Text(
            'بدأ $starterName',
            style: theme.textTheme.bodySmall,
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
        ],
        const SizedBox(height: 8),
        Container(
          key: const ValueKey('match-length'),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: scheme.primaryContainer.withValues(alpha: 0.35),
            border: Border.all(color: scheme.primary.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              Icon(Icons.timer_outlined, size: 20, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'المدة: $length',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.left,
                    ),
                    if (limit != null)
                      Text(
                        summary.endedByLimit
                            ? '$limit، وخلصت بالحد: اللي ما وصلوش '
                                  'اترتبوا بالتقدّم.'
                            : '$limit، والمباراة خلصت قبله.',
                        style: theme.textTheme.bodySmall,
                        textDirection: textDirectionOf(
                          summary.endedByLimit
                              ? '$limit، وخلصت بالحد: اللي ما وصلوش '
                                    'اترتبوا بالتقدّم.'
                              : '$limit، والمباراة خلصت قبله.',
                        ),
                        textAlign: TextAlign.left,
                      ),
                  ],
                ),
              ),
            ],
          ),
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
              DataColumn(
                label: Text(
                  'اللاعب',
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.left,
                ),
              ),
              DataColumn(
                label: Text(
                  'أكل',
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.left,
                ),
                numeric: true,
              ),
              DataColumn(
                label: Text(
                  'اتاكل',
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.left,
                ),
                numeric: true,
              ),
              DataColumn(
                label: Text(
                  'ستات',
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.left,
                ),
                numeric: true,
              ),
              DataColumn(
                label: Text(
                  'رميات',
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.left,
                ),
                numeric: true,
              ),
            ],
            rows: [
              for (final entry in names.entries)
                () {
                  final tally = summary.tallies[entry.key] ?? PlayerTally.zero;
                  return DataRow(
                    cells: [
                      DataCell(
                        Text(
                          entry.value,
                          textDirection: textDirectionOf(entry.value),
                          textAlign: TextAlign.left,
                        ),
                      ),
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
            title: Text(
              'سجل المباراة (${summary.events.length})',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
            children: [
              for (final event in summary.events)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Text(
                    'دور ${event.turn}',
                    style: theme.textTheme.bodySmall,
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.left,
                  ),
                  title: Text(
                    matchEventLabel(event, _name),
                    textDirection: textDirectionOf(
                      matchEventLabel(event, _name),
                    ),
                    textAlign: TextAlign.left,
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
