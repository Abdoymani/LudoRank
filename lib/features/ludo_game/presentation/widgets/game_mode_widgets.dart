import 'package:flutter/material.dart';

import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';

/// Picks the game modes a tournament allows: one chip per mode plus
/// "الكل". At least one mode always stays selected.
class GameModesPicker extends StatelessWidget {
  final Set<GameMode> selected;
  final ValueChanged<Set<GameMode>> onChanged;

  const GameModesPicker({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  bool get _all => selected.length == GameMode.values.length;

  void _toggle(GameMode mode, bool on) {
    final next = {...selected};
    if (on) {
      next.add(mode);
    } else if (next.length > 1) {
      next.remove(mode);
    }
    onChanged(GameModeSet.sorted(next));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('أنماط اللعب', style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        Text(
          selected.length == 1
              ? 'كل مباريات البطولة هتبقى ${selected.first.name}.'
              : 'هتختار نمط كل مباراة وانت بتعملها.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            FilterChip(
              key: const ValueKey('game-mode-all'),
              label: const Text('الكل'),
              selected: _all,
              onSelected: (on) => onChanged(
                on ? GameMode.values.toSet() : {GameMode.defaultMode},
              ),
            ),
            for (final mode in GameMode.values)
              Tooltip(
                message: mode.description,
                child: FilterChip(
                  key: ValueKey('game-mode-${mode.id}'),
                  label: Text(mode.name),
                  selected: selected.contains(mode),
                  onSelected: (on) => _toggle(mode, on),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Picks the mode of one match from the tournament's allowed modes.
/// Nothing is preselected: [selected] is null until the user picks.
class GameModeChoice extends StatelessWidget {
  final Set<GameMode> allowed;
  final GameMode? selected;
  final ValueChanged<GameMode> onChanged;

  const GameModeChoice({
    super.key,
    required this.allowed,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chosen = selected;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('نمط المباراة', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final mode in GameModeSet.sorted(allowed))
              ChoiceChip(
                key: ValueKey('match-mode-${mode.id}'),
                label: Text(mode.name),
                selected: mode == chosen,
                onSelected: (_) => onChanged(mode),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          chosen == null ? 'اختار نمط المباراة.' : chosen.description,
          style: theme.textTheme.bodySmall?.copyWith(
            color: chosen == null ? theme.colorScheme.error : null,
          ),
        ),
      ],
    );
  }
}

/// A small label with a mode's name, for lists and headers.
class GameModeLabel extends StatelessWidget {
  final GameMode? mode;

  const GameModeLabel({super.key, required this.mode});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = mode?.name ?? 'نمط غير معروف';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        name,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSecondaryContainer,
        ),
      ),
    );
  }
}
