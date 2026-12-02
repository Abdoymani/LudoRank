import 'package:flutter/material.dart';
import 'package:ludo_rank/shared/widgets/arabic_text.dart';

import 'package:ludo_rank/features/tournaments/domain/services/honours_service.dart';
import 'package:ludo_rank/shared/widgets/app_ui.dart';

/// "لوحة الشرف" on the home page: the best players over every tournament.
class HonoursBoardCard extends StatelessWidget {
  final HonoursBoard board;

  const HonoursBoardCard({super.key, required this.board});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sections = <Widget>[
      if (board.mostTitles.isNotEmpty)
        _Section(
          key: const ValueKey('honours-titles'),
          icon: Icons.emoji_events_rounded,
          color: const Color(0xFFE0A526),
          title: 'أكتر بطولات',
          entries: board.mostTitles,
          valueLabel: (e) => e.value == 1 ? 'بطولة واحدة' : '${e.value} بطولات',
        ),
      if (board.bestWinRate.isNotEmpty)
        _Section(
          key: const ValueKey('honours-win-rate'),
          icon: Icons.percent_rounded,
          color: const Color(0xFF2E9D6A),
          title: 'أعلى نسبة فوز',
          subtitle:
              'من ${matchesLabel(HonoursService.minMatchesForWinRate)} '
              'على الأقل',
          entries: board.bestWinRate,
          valueLabel: (e) => '${e.value}%',
        ),
      if (board.mostCaptures.isNotEmpty)
        _Section(
          key: const ValueKey('honours-captures'),
          icon: Icons.restaurant_rounded,
          color: const Color(0xFFE5533D),
          title: 'أكتر أكل',
          entries: board.mostCaptures,
          valueLabel: (e) => '${e.value}',
        ),
      if (board.longestStreak.isNotEmpty)
        _Section(
          key: const ValueKey('honours-streak'),
          icon: Icons.local_fire_department_rounded,
          color: const Color(0xFF8E5BD6),
          title: 'أطول سلسلة مكسب',
          entries: board.longestStreak,
          valueLabel: (e) => e.value == 1 ? 'مكسب' : '${e.value} ورا بعض',
        ),
    ];

    return Card(
      key: const ValueKey('honours-board'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.military_tech_rounded, color: accentInk(context)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'لوحة الشرف',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.left,
                  ),
                ),
              ],
            ),
            Text(
              'من كل البطولات',
              style: theme.textTheme.bodySmall,
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
            const SizedBox(height: 8),
            for (final section in sections) ...[
              section,
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String? subtitle;
  final List<HonourEntry> entries;
  final String Function(HonourEntry entry) valueLabel;

  const _Section({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    this.subtitle,
    required this.entries,
    required this.valueLabel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final leader = entries.first;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  subtitle == null ? title : '$title ($subtitle)',
                  style: theme.textTheme.bodySmall,
                  textDirection: textDirectionOf(
                    subtitle == null ? title : '$title ($subtitle)',
                  ),
                  textAlign: TextAlign.left,
                ),
                Text(
                  '${leader.name} · ${valueLabel(leader)}'
                  '${leader.detail == null ? '' : ' (${leader.detail})'}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                  textDirection: textDirectionOf(
                    '${leader.name} · ${valueLabel(leader)}'
                    '${leader.detail == null ? '' : ' (${leader.detail})'}',
                  ),
                  textAlign: TextAlign.left,
                ),
                if (entries.length > 1)
                  Text(
                    [
                      for (final entry in entries.skip(1))
                        '${entry.name} ${valueLabel(entry)}',
                    ].join(' · '),
                    style: theme.textTheme.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: textDirectionOf(
                      [
                        for (final entry in entries.skip(1))
                          '${entry.name} ${valueLabel(entry)}',
                      ].join(' · '),
                    ),
                    textAlign: TextAlign.left,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
