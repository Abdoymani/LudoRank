import 'package:flutter/material.dart';

import 'package:ludo_rank/features/matches/presentation/widgets/by_progress_badge.dart';
import 'package:ludo_rank/features/tournaments/presentation/widgets/share_results.dart';
import 'package:ludo_rank/shared/widgets/app_ui.dart';

/// One player's line in a shared match result.
class MatchShareRow {
  final String name;
  final int? rank;
  final int points;
  final Color color;

  /// Ranked by how far their pieces got (the match ended at its limit).
  final bool byProgress;

  /// Withdrew from the match (last place).
  final bool withdrew;

  const MatchShareRow({
    required this.name,
    required this.rank,
    required this.points,
    required this.color,
    this.byProgress = false,
    this.withdrew = false,
  });
}

/// What a shared match result shows.
class MatchShareData {
  final String tournamentName;
  final int matchNumber;
  final String modeName;
  final List<MatchShareRow> rows;

  /// "30 دورة · 120 دور · وقت اللعب 25:10" (null: not known).
  final String? length;
  final bool endedByLimit;

  /// The tournament's final: its winner is the champion.
  final bool isFinal;

  const MatchShareData({
    required this.tournamentName,
    required this.matchNumber,
    required this.modeName,
    required this.rows,
    this.length,
    this.endedByLimit = false,
    this.isFinal = false,
  });

  String get title => isFinal
      ? 'النهائي'
      : matchNumber > 0
      ? 'مباراة رقم $matchNumber'
      : 'مباراة';
}

/// The result as plain text, ready for a chat.
String matchShareText(MatchShareData data) {
  final lines = <String>[
    '🎲 ${data.tournamentName} · ${data.title} (${data.modeName})',
  ];
  for (final row in data.rows) {
    final medal = switch (row.rank) {
      1 => '🥇',
      2 => '🥈',
      3 => '🥉',
      final rank? => '$rank.',
      null => '-',
    };
    lines.add(
      '$medal ${row.name}: ${pointsLabel(row.points)}'
      '${row.byProgress ? ' (${ByProgressBadge.label})' : ''}'
      '${row.withdrew ? ' (${WithdrewBadge.label})' : ''}',
    );
  }
  if (data.length != null) lines.add('المدة: ${data.length}');
  if (data.endedByLimit) lines.add('خلصت بالحد');
  lines.add('');
  lines.add('LudoRank');
  return lines.join('\n');
}

Future<void> showMatchShareDialog(BuildContext context, MatchShareData data) {
  return showDialog<void>(
    context: context,
    builder: (_) => ShareCardDialog(
      text: matchShareText(data),
      fileName: 'ludorank-match',
      card: MatchShareCard(data: data),
    ),
  );
}

/// The picture of one match's result: fixed colours, like the standings
/// picture, so it looks the same in any theme.
class MatchShareCard extends StatelessWidget {
  final MatchShareData data;

  const MatchShareCard({super.key, required this.data});

  static const _background = Color(0xFF1F1A26);
  static const _gold = Color(0xFFF2B33D);
  static const _text = Colors.white;
  static const _muted = Color(0xFFB9AFC6);

  @override
  Widget build(BuildContext context) {
    final winner = data.rows.where((row) => row.rank == 1).firstOrNull;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        key: const ValueKey('match-share-card'),
        width: 320,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: _background,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _gold.withValues(alpha: 0.6)),
        ),
        child: DefaultTextStyle(
          style: const TextStyle(color: _text, fontSize: 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.casino_rounded, color: _gold, size: 36),
              const SizedBox(height: 6),
              Text(
                data.tournamentName,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${data.title} · ${data.modeName}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: _muted, fontSize: 13),
              ),
              if (winner != null) ...[
                const SizedBox(height: 6),
                Text(
                  data.isFinal
                      ? 'بطل البطولة: ${winner.name}'
                      : 'الكسبان: ${winner.name}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: _gold,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              for (final row in data.rows)
                Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: row.rank == 1
                        ? _gold.withValues(alpha: 0.18)
                        : Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(10),
                    border: Border(
                      right: BorderSide(color: row.color, width: 4),
                    ),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 28,
                        child: Text(
                          '${row.rank ?? '-'}',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: row.rank == 1 ? _gold : _text,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          row.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (row.byProgress) ...[
                        const Text(
                          ByProgressBadge.label,
                          style: TextStyle(color: _muted, fontSize: 11),
                        ),
                        const SizedBox(width: 8),
                      ],
                      if (row.withdrew) ...[
                        const Text(
                          WithdrewBadge.label,
                          style: TextStyle(color: _muted, fontSize: 11),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Text(
                        pointsLabel(row.points),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
              if (data.length != null) ...[
                const SizedBox(height: 4),
                Text(
                  'المدة: ${data.length}'
                  '${data.endedByLimit ? ' · خلصت بالحد' : ''}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _muted, fontSize: 12),
                ),
              ],
              const SizedBox(height: 6),
              const Text(
                'LudoRank',
                textAlign: TextAlign.center,
                style: TextStyle(color: _muted, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
