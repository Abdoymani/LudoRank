part of 'create_match_page.dart';

// The small widgets of the create-match page (moved out unchanged).
class _PlayersCountButton extends StatelessWidget {
  final int count;
  final bool selected;
  final VoidCallback onTap;

  const _PlayersCountButton({
    required this.count,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final padding = const EdgeInsets.symmetric(vertical: 16);
    final label = Text(
      '$count لاعبين',
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.left,
    );

    if (selected) {
      return FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(padding: padding),
        child: label,
      );
    }

    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(padding: padding),
      child: label,
    );
  }
}

/// The match's game mode: a fixed line when the tournament allows one
/// mode, a required choice when it allows several.
class _GameModeSection extends StatelessWidget {
  final Set<GameMode>? allowed;
  final bool loadFailed;
  final VoidCallback onRetry;
  final GameMode? selected;
  final ValueChanged<GameMode> onChanged;

  const _GameModeSection({
    required this.allowed,
    required this.loadFailed,
    required this.onRetry,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final modes = allowed;
    if (modes == null) {
      if (!loadFailed) return const SizedBox.shrink();
      final theme = Theme.of(context);
      return Row(
        children: [
          Expanded(
            child: Text(
              'معرفناش نحمّل أنماط البطولة.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
          ),
          TextButton(
            onPressed: onRetry,
            child: const Text(
              'حاول تاني',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
          ),
        ],
      );
    }

    if (modes.length > 1) {
      return GameModeChoice(
        allowed: modes,
        selected: selected,
        onChanged: onChanged,
      );
    }

    final mode = modes.single;
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: mode.color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: mode.color.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          GameModeIcon(mode: mode, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'نمط المباراة: ${mode.name}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.left,
                ),
                const SizedBox(height: 2),
                Text(
                  mode.description,
                  style: theme.textTheme.bodySmall,
                  textDirection: textDirectionOf(mode.description),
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

/// A numbered step heading ("1  عدد اللاعبين في المباراة").
class _StepTitle extends StatelessWidget {
  final int number;
  final String title;
  final Widget? trailing;

  const _StepTitle({required this.number, required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      children: [
        Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: scheme.primary,
            shape: BoxShape.circle,
          ),
          child: Text(
            '$number',
            style: TextStyle(
              color: scheme.onPrimary,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
            textDirection: textDirectionOf(title),
            textAlign: TextAlign.left,
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// Shown instead of the player list until a players count is chosen.
class _ChooseCountHint extends StatelessWidget {
  const _ChooseCountHint();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        children: [
          Icon(Icons.groups_2_outlined, size: 40, color: accentInk(context)),
          const SizedBox(height: 8),
          const Text(
            'اختار عدد اللاعبين أولاً',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.bold),
            textDirection: TextDirection.rtl,
          ),
          const SizedBox(height: 4),
          Text(
            'بعدها هتختار مين هيلعب من لاعبين البطولة.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
            textDirection: TextDirection.rtl,
          ),
        ],
      ),
    );
  }
}

enum _LimitKind { none, rounds, minutes }

/// Picks an optional match length limit: none (the default), a number of
/// rounds, or minutes of play.
class MatchLimitPicker extends StatelessWidget {
  final MatchLimit value;
  final ValueChanged<MatchLimit> onChanged;

  const MatchLimitPicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  _LimitKind get _kind => value.rounds != null
      ? _LimitKind.rounds
      : value.minutes != null
      ? _LimitKind.minutes
      : _LimitKind.none;

  @override
  Widget build(BuildContext context) {
    final kind = _kind;
    final choices = kind == _LimitKind.rounds
        ? MatchLimit.roundChoices
        : MatchLimit.minuteChoices;
    final current = kind == _LimitKind.rounds ? value.rounds : value.minutes;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<_LimitKind>(
          key: const ValueKey('match-limit-kind'),
          segments: const [
            ButtonSegment(
              value: _LimitKind.none,
              label: Text(
                'بدون حد',
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.left,
              ),
            ),
            ButtonSegment(
              value: _LimitKind.rounds,
              label: Text(
                'دورات',
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.left,
              ),
            ),
            ButtonSegment(
              value: _LimitKind.minutes,
              label: Text(
                'وقت',
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.left,
              ),
            ),
          ],
          selected: {kind},
          onSelectionChanged: (selection) {
            switch (selection.single) {
              case _LimitKind.none:
                onChanged(MatchLimit.none);
              case _LimitKind.rounds:
                onChanged(MatchLimit(rounds: MatchLimit.roundChoices[1]));
              case _LimitKind.minutes:
                onChanged(MatchLimit(minutes: MatchLimit.minuteChoices[1]));
            }
          },
        ),
        if (kind != _LimitKind.none) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final choice in choices)
                ChoiceChip(
                  key: ValueKey('match-limit-$choice'),
                  label: Text(
                    kind == _LimitKind.rounds
                        ? '$choice دورة'
                        : '$choice دقيقة',
                    textDirection: textDirectionOf(
                      kind == _LimitKind.rounds
                          ? '$choice دورة'
                          : '$choice دقيقة',
                    ),
                    textAlign: TextAlign.left,
                  ),
                  selected: current == choice,
                  onSelected: (_) => onChanged(
                    kind == _LimitKind.rounds
                        ? MatchLimit(rounds: choice)
                        : MatchLimit(minutes: choice),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        Text(
          switch (kind) {
            _LimitKind.none => 'المباراة بتكمل لحد ما الترتيب يكمل، زي العادي.',
            _LimitKind.rounds =>
              'لما الدورات تخلص، المباراة بتقفل في آخر الدور، '
                  'واللي ما خلّصوش بيترتبوا حسب تقدّم قطعهم.',
            _LimitKind.minutes =>
              'الوقت بيتحسب وشاشة المباراة مفتوحة بس. لما يخلص، '
                  'المباراة بتقفل في آخر الدور، واللي ما خلّصوش بيترتبوا '
                  'حسب تقدّم قطعهم.',
          },
          style: Theme.of(context).textTheme.bodySmall,
          textDirection: textDirectionOf(switch (kind) {
            _LimitKind.none => 'المباراة بتكمل لحد ما الترتيب يكمل، زي العادي.',
            _LimitKind.rounds =>
              'لما الدورات تخلص، المباراة بتقفل في آخر الدور، '
                  'واللي ما خلّصوش بيترتبوا حسب تقدّم قطعهم.',
            _LimitKind.minutes =>
              'الوقت بيتحسب وشاشة المباراة مفتوحة بس. لما يخلص، '
                  'المباراة بتقفل في آخر الدور، واللي ما خلّصوش بيترتبوا '
                  'حسب تقدّم قطعهم.',
          }),
          textAlign: TextAlign.left,
        ),
      ],
    );
  }
}

/// How many seats the computer plays (0 to all but one).
class _BotCountRow extends StatelessWidget {
  final int count;
  final int max;
  final ValueChanged<int> onChanged;

  const _BotCountRow({
    required this.count,
    required this.max,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const ValueKey('bot-count'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(Icons.smart_toy_outlined, color: accentInk(context)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'لاعبين كمبيوتر',
                  style: TextStyle(fontWeight: FontWeight.bold),
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.left,
                ),
                Text(
                  count == 0
                      ? 'لو ناقصكم لاعب أو عايز تتدرّب'
                      : 'الكمبيوتر بيلعب لوحده، وبيلعب بذكاء',
                  style: theme.textTheme.bodySmall,
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.left,
                ),
              ],
            ),
          ),
          IconButton(
            key: const ValueKey('bot-count-minus'),
            onPressed: count > 0 ? () => onChanged(count - 1) : null,
            icon: const Icon(Icons.remove_circle_outline),
          ),
          Text(
            '$count',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          IconButton(
            key: const ValueKey('bot-count-plus'),
            onPressed: count < max ? () => onChanged(count + 1) : null,
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
    );
  }
}

/// Says what the final is, on the page that creates it.
class FinalBanner extends StatelessWidget {
  const FinalBanner({super.key});

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFE0A526);
    return Container(
      key: const ValueKey('final-banner'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: gold.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: gold.withValues(alpha: 0.5)),
      ),
      child: const Row(
        children: [
          Icon(Icons.emoji_events_rounded, color: gold),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'دي مباراة النهائي: اللي يكسبها هو بطل البطولة، '
              'ونقطها مش بتتزود على الترتيب.',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
          ),
        ],
      ),
    );
  }
}

/// The colours of a 2- or 3-player match, as a small pill next to the
/// seating step: the seat colours (seat 1 first) and a swap arrow. One tap
/// moves to the next choice (the other pair, or the next colour to sit
/// out); it takes no line of its own.
class _ColorPairChip extends StatelessWidget {
  final List<LudoPlayerColor> colors;
  final VoidCallback onTap;

  const _ColorPairChip({required this.colors, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final names = colors.map(boardColorName).join(' و');
    final out = SeatColors.sittingOut(colors);
    final label = out == null
        ? 'الألوان: $names، دوس عشان تبدّل'
        : 'الألوان: $names، و${boardColorName(out)} برّه، دوس عشان تغيّر';

    Widget dot(LudoPlayerColor color) => Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        color: boardColor(color),
        shape: BoxShape.circle,
        border: Border.all(color: scheme.surface, width: 2),
      ),
    );

    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: out == null
            ? 'بدّل ألوان اللاعبين'
            : 'اختار اللون اللي يقعد برّه (دلوقتي ${boardColorName(out)})',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: const ValueKey('color-pair-chip'),
            borderRadius: BorderRadius.circular(24),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Center(
                child: Container(
                  padding: const EdgeInsetsDirectional.fromSTEB(6, 4, 8, 4),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    textDirection: TextDirection.ltr,
                    children: [
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        transitionBuilder: (child, animation) =>
                            ScaleTransition(scale: animation, child: child),
                        child: SizedBox(
                          key: ValueKey(colors.map((c) => c.name).join()),
                          width: 18 + 12.0 * (colors.length - 1),
                          height: 18,
                          child: Stack(
                            children: [
                              for (var i = 0; i < colors.length; i++)
                                Positioned(
                                  left: 12.0 * i,
                                  child: dot(colors[i]),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.swap_horiz_rounded,
                        size: 18,
                        color: scheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
