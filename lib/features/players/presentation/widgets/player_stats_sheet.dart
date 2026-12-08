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
  required Future<PlayerInsights> Function(String? tournamentId) load,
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

/// A player's profile: trophies, win streak, nemesis, captures, sixes,
/// win rate per mode and head-to-head against each opponent. Everything
/// can be narrowed to one tournament.
class PlayerStatsSheet extends StatefulWidget {
  final Player player;

  /// All tournaments when the id is null.
  final Future<PlayerInsights> Function(String? tournamentId) load;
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
  String? _tournamentId;
  late Future<PlayerInsights> _insights = widget.load(null);

  /// The tournaments to filter by (from the first, unfiltered load).
  List<PlayedTournament> _tournaments = const [];

  void _filter(String? tournamentId) {
    setState(() {
      _tournamentId = tournamentId;
      _insights = widget.load(tournamentId);
    });
  }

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
          if (insights != null && _tournamentId == null) {
            _tournaments = insights.tournaments;
          }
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
        if (_tournaments.length > 1) ...[
          const SizedBox(height: 10),
          _TournamentFilter(
            tournaments: _tournaments,
            selected: _tournamentId,
            onChanged: _filter,
          ),
        ],
        const SizedBox(height: 12),
        // Points from matches against the computer still count in the
        // standings (decision 08, 2026-12-06), so they show here too.
        if (s.totalPoints > 0) ...[
          const Text(
            'لعب ضد الكمبيوتر بس، فالإحصائيات فاضية. النقط بتتحسب في الترتيب.',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
          const SizedBox(height: 8),
          _Number(
            key: const ValueKey('player-total-points'),
            label: 'إجمالي النقط',
            value: '${s.totalPoints}',
          ),
        ] else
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
      if (_tournaments.length > 1) ...[
        const SizedBox(height: 10),
        _TournamentFilter(
          tournaments: _tournaments,
          selected: _tournamentId,
          onChanged: _filter,
        ),
      ],
      const SizedBox(height: 12),
      _Highlights(insights: s, nameOf: widget.nameOf),
      const SizedBox(height: 16),
      Text(
        'المراكز',
        style: heading,
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.left,
      ),
      const SizedBox(height: 8),
      Wrap(
        key: const ValueKey('player-placements'),
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (place, label) in const [
            (1, 'الأول'),
            (2, 'التاني'),
            (3, 'التالت'),
            (4, 'الرابع'),
          ])
            _Number(
              key: ValueKey('placement-$place'),
              label: label,
              value: '${s.placementCount(place)}',
            ),
        ],
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _Number(
            key: const ValueKey('player-total-points'),
            label: 'إجمالي النقط',
            value: '${s.totalPoints}',
          ),
          _Number(
            key: const ValueKey('player-average-rank'),
            label: 'متوسط المركز',
            value: s.averageRank == null
                ? '—'
                : s.averageRank!.toStringAsFixed(1),
          ),
          _Number(
            key: const ValueKey('player-last-places'),
            label: 'آخر واحد',
            value: '${s.lastPlaces}',
          ),
          _Number(
            key: const ValueKey('player-losses'),
            label: 'خسارة',
            value: '${s.losses}',
          ),
          _Number(
            key: const ValueKey('player-withdrawals'),
            label: 'انسحاب',
            value: '${s.withdrawals}',
          ),
        ],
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
            _Number(label: 'أكل', value: '${s.captures}'),
            _Number(label: 'اتاكل', value: '${s.timesCaptured}'),
            _Number(label: 'ستات', value: '${s.sixes}'),
            _Number(label: 'رميات', value: '${s.rolls}'),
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
  final String value;

  const _Number({super.key, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      constraints: const BoxConstraints(minWidth: 74),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            value,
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

/// "كل البطولات" or one tournament.
class _TournamentFilter extends StatelessWidget {
  final List<PlayedTournament> tournaments;
  final String? selected;
  final ValueChanged<String?> onChanged;

  const _TournamentFilter({
    required this.tournaments,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String?>(
      key: const ValueKey('player-stats-tournament'),
      initialValue: selected,
      isExpanded: true,
      decoration: const InputDecoration(
        prefixIcon: Icon(Icons.filter_list_rounded),
        isDense: true,
        border: OutlineInputBorder(),
      ),
      items: [
        const DropdownMenuItem<String?>(
          value: null,
          child: Text(
            'كل البطولات',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
        ),
        for (final tournament in tournaments)
          DropdownMenuItem<String?>(
            value: tournament.id,
            child: Text(
              tournament.name,
              overflow: TextOverflow.ellipsis,
              textDirection: textDirectionOf(tournament.name),
              textAlign: TextAlign.left,
            ),
          ),
      ],
      onChanged: onChanged,
    );
  }
}

/// Trophies, win streak and nemesis, as three small cards.
class _Highlights extends StatelessWidget {
  final PlayerInsights insights;
  final String Function(String playerId) nameOf;

  const _Highlights({required this.insights, required this.nameOf});

  @override
  Widget build(BuildContext context) {
    final s = insights;
    final nemesis = s.nemesis;
    final streak = s.streak;
    final last = s.lastMatch;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Highlight(
          key: const ValueKey('player-titles'),
          icon: Icons.emoji_events_rounded,
          color: const Color(0xFFE0A526),
          title: s.titles.isEmpty
              ? 'لسه ماكسبش بطولة'
              : s.titles.length == 1
              ? 'بطل بطولة واحدة'
              : 'بطل ${s.titles.length} بطولات',
          detail: s.titles.isEmpty ? null : s.titles.join('، '),
        ),
        const SizedBox(height: 8),
        _Highlight(
          key: const ValueKey('player-streak'),
          icon: Icons.local_fire_department_rounded,
          color: const Color(0xFFE5533D),
          title: streak.current >= 2
              ? 'كسبان ${matchesLabel(streak.current)} ورا بعض دلوقتي'
              : streak.current == 1
              ? 'كسب آخر مباراة'
              : 'مكسبش آخر مباراة',
          detail: streak.best >= 2
              ? 'أطول سلسلة مكسب: ${matchesLabel(streak.best)} ورا بعض'
              : null,
        ),
        if (last != null) ...[
          const SizedBox(height: 8),
          _Highlight(
            key: const ValueKey('player-last-match'),
            icon: Icons.history_rounded,
            color: const Color(0xFF2E8BC0),
            title: 'آخر مباراة: ${last.tournamentName}',
            detail: lastMatchDetail(last),
          ),
        ],
        if (nemesis != null) ...[
          const SizedBox(height: 8),
          _Highlight(
            key: const ValueKey('player-nemesis'),
            icon: Icons.whatshot_rounded,
            color: const Color(0xFF8E5BD6),
            title: 'خصمه اللدود: ${nameOf(nemesis.opponentId)}',
            detail:
                'بينهم ${nemesis.ahead} - ${nemesis.behind} '
                'في ${matchesLabel(nemesis.matches)} سوا',
          ),
        ],
      ],
    );
  }
}

/// "المركز 2 من 4 · 3 نقاط".
String lastMatchDetail(LastMatchSummary last) {
  final place = last.rank == null
      ? 'المركز مش متسجل'
      : 'المركز ${last.rank} من ${last.playersCount}';
  return '$place · ${pointsLabel(last.points)}';
}

class _Highlight extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String? detail;

  const _Highlight({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    this.detail,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                  textDirection: textDirectionOf(title),
                  textAlign: TextAlign.left,
                ),
                if (detail != null)
                  Text(
                    detail!,
                    style: theme.textTheme.bodySmall,
                    textDirection: textDirectionOf(detail!),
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
