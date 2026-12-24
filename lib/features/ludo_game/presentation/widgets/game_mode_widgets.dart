import 'package:flutter/material.dart';
import 'package:ludo_rank/shared/widgets/arabic_text.dart';

import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';

/// Picks the game modes a tournament allows: one card per mode (icon,
/// name, one-line rule summary, check mark) plus "كل الأنماط".
/// At least one mode always stays selected.
class GameModesPicker extends StatelessWidget {
  final Set<GameMode> selected;
  final ValueChanged<Set<GameMode>> onChanged;

  const GameModesPicker({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  bool get _all => selected.length == GameMode.values.length;

  void _toggle(GameMode mode) {
    final next = {...selected};
    if (!next.remove(mode)) {
      next.add(mode);
    } else if (next.isEmpty) {
      return;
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
        Row(
          children: [
            Expanded(
              child: Text(
                'أنماط اللعب',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.left,
              ),
            ),
            const GameModesGuideButton(),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                selected.length == 1
                    ? 'كل مباريات البطولة هتبقى ${selected.first.name}.'
                    : 'هتختار نمط كل مباراة وانت بتعملها.',
                style: theme.textTheme.bodySmall,
                textDirection: textDirectionOf(
                  selected.length == 1
                      ? 'كل مباريات البطولة هتبقى ${selected.first.name}.'
                      : 'هتختار نمط كل مباراة وانت بتعملها.',
                ),
                textAlign: TextAlign.left,
              ),
            ),
            TextButton(
              key: const ValueKey('game-mode-all'),
              onPressed: () => onChanged(
                _all ? {GameMode.defaultMode} : GameMode.values.toSet(),
              ),
              child: Text(
                _all ? 'نمط واحد' : 'الكل',
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.left,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (final mode in GameMode.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: _ModeCheckCard(
              key: ValueKey('game-mode-${mode.id}'),
              mode: mode,
              selected: selected.contains(mode),
              onTap: () => _toggle(mode),
            ),
          ),
      ],
    );
  }
}

/// One mode in [GameModesPicker].
class _ModeCheckCard extends StatelessWidget {
  final GameMode mode;
  final bool selected;
  final VoidCallback onTap;

  const _ModeCheckCard({
    super.key,
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = mode.color;

    return Material(
      color: selected ? accent.withValues(alpha: 0.12) : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? accent : scheme.outlineVariant,
          width: selected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              GameModeIcon(mode: mode, size: 34),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mode.name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      textDirection: textDirectionOf(mode.name),
                      textAlign: TextAlign.left,
                    ),
                    Text(
                      mode.summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                      textDirection: textDirectionOf(mode.summary),
                      textAlign: TextAlign.left,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selected ? accent : scheme.outline,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Picks the mode of one match from the tournament's allowed modes:
/// one card per mode with its icon and rule summary.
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
        for (final mode in GameModeSet.sorted(allowed))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _ModeOptionCard(
              key: ValueKey('match-mode-${mode.id}'),
              mode: mode,
              selected: mode == chosen,
              onTap: () => onChanged(mode),
            ),
          ),
        if (chosen == null)
          Row(
            children: [
              Icon(
                Icons.touch_app_outlined,
                size: 16,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                'اختار نمط المباراة.',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.left,
              ),
            ],
          ),
      ],
    );
  }
}

class _ModeOptionCard extends StatelessWidget {
  final GameMode mode;
  final bool selected;
  final VoidCallback onTap;

  const _ModeOptionCard({
    super.key,
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = mode.color;

    return Material(
      color: selected ? accent.withValues(alpha: 0.14) : scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? accent : scheme.outlineVariant,
          width: selected ? 1.6 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              GameModeIcon(mode: mode, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mode.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      textDirection: textDirectionOf(mode.name),
                      textAlign: TextAlign.left,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      mode.summary,
                      style: theme.textTheme.bodySmall,
                      textDirection: textDirectionOf(mode.summary),
                      textAlign: TextAlign.left,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                color: selected ? accent : scheme.outline,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The look of each mode: an icon and a colour that stay the same in every
/// theme (like the board's colours), so a mode is recognised at a glance.
extension GameModeLook on GameMode {
  IconData get icon => switch (this) {
    GameMode.fast => Icons.bolt_rounded,
    GameMode.classic => Icons.grid_view_rounded,
    GameMode.twoTokens => Icons.looks_two_rounded,
    GameMode.hunter => Icons.gps_fixed_rounded,
    GameMode.master => Icons.workspace_premium_rounded,
  };

  Color get color => switch (this) {
    GameMode.fast => const Color(0xFFF59E0B),
    GameMode.classic => const Color(0xFF4D91F7),
    GameMode.twoTokens => const Color(0xFF22B07D),
    GameMode.hunter => const Color(0xFFE5484D),
    GameMode.master => const Color(0xFF9B6CF0),
  };

  /// The mode's colour, darkened on light backgrounds so text on a tinted
  /// pill stays readable.
  Color textColor(Brightness brightness) => brightness == Brightness.dark
      ? Color.lerp(color, Colors.white, 0.15)!
      : Color.lerp(color, Colors.black, 0.4)!;

  /// Short facts read from the mode's rules (for the modes guide).
  List<String> get facts {
    final r = rules;
    return [
      r.startTokensOut > 0
          ? (r.startTokensOut == 1
                ? 'قطعة برّه من الأول'
                : '${r.startTokensOut} قطع برّه من الأول')
          : 'كل القطع في البيت',
      switch (r.capturesToOpenHomeLane) {
        0 => 'البيت مفتوح',
        1 => 'أكلة تفتح البيت',
        2 => 'أكلتين تفتح البيت',
        final n => '$n أكلات تفتح البيت',
      },
      if (r.capturesToFinish > 0)
        r.capturesToFinish == 2
            ? 'أكلتين تفتح النهاية'
            : '${r.capturesToFinish} أكلات تفتح النهاية',
      if (r.loseCaptureWhenCaptured)
        'لو اتاكلت يتقفل قفل'
      else if (r.capturesToOpenHomeLane > 1)
        'لو اتاكلت مش بتخسر أكلاتك',
      switch (r.tokensToFinish) {
        1 => 'أول قطعة توصل تكسب',
        2 => 'قطعتين لازم يوصلوا',
        4 => 'الأربع قطع لازم يوصلوا',
        final n => '$n قطع لازم يوصلوا',
      },
    ];
  }
}

/// A mode's icon on a soft disc of its colour.
class GameModeIcon extends StatelessWidget {
  final GameMode mode;
  final double size;

  const GameModeIcon({super.key, required this.mode, this.size = 36});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: mode.color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(mode.icon, color: mode.color, size: size * 0.58),
    );
  }
}

/// A small label with a mode's icon and name, for lists and headers.
class GameModeLabel extends StatelessWidget {
  final GameMode? mode;

  /// Shows "(القديم)": the match keeps the mode's older rules.
  final bool legacy;

  const GameModeLabel({super.key, required this.mode, this.legacy = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mode = this.mode;

    if (mode == null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: theme.colorScheme.secondaryContainer,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          'نمط غير معروف',
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSecondaryContainer,
          ),
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.left,
        ),
      );
    }

    final textColor = mode.textColor(theme.brightness);
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(6, 3, 9, 3),
      decoration: BoxDecoration(
        color: mode.color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: mode.color.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(mode.icon, size: 14, color: mode.color),
          const SizedBox(width: 4),
          Text(
            legacy ? '${mode.name} (القديم)' : mode.name,
            style: theme.textTheme.labelSmall?.copyWith(
              color: textColor,
              fontWeight: FontWeight.w700,
            ),
            textDirection: textDirectionOf(mode.name),
            textAlign: TextAlign.left,
          ),
        ],
      ),
    );
  }
}

/// Mode labels in a wrap (a tournament's allowed modes).
class GameModeLabels extends StatelessWidget {
  final Iterable<GameMode> modes;

  const GameModeLabels({super.key, required this.modes});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final mode in GameModeSet.sorted(modes.toSet()))
          GameModeLabel(mode: mode),
      ],
    );
  }
}

/// "إيه الفرق؟" link that opens the modes guide.
class GameModesGuideButton extends StatelessWidget {
  final Set<GameMode>? highlight;

  const GameModesGuideButton({super.key, this.highlight});

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: () => showGameModesGuide(context, highlight: highlight),
      icon: const Icon(Icons.help_outline_rounded, size: 18),
      label: const Text(
        'إيه الفرق؟',
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.left,
      ),
      style: TextButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 8),
      ),
    );
  }
}

/// Opens the modes guide: every mode with its icon, sentence and rules.
/// [highlight] (e.g. a tournament's modes) are listed first and marked.
Future<void> showGameModesGuide(
  BuildContext context, {
  Set<GameMode>? highlight,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => GameModesGuide(highlight: highlight),
  );
}

/// The "أنماط اللعب" guide.
class GameModesGuide extends StatelessWidget {
  final Set<GameMode>? highlight;

  const GameModesGuide({super.key, this.highlight});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final marked = highlight ?? const <GameMode>{};
    final modes = [
      ...GameMode.values.where(marked.contains),
      ...GameMode.values.where((mode) => !marked.contains(mode)),
    ];

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Text(
            'أنماط اللعب',
            style: theme.textTheme.titleLarge,
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
          const SizedBox(height: 4),
          Text(
            'في كل الأنماط: الـ6 بتطلّع قطعة وبتديك رمية تانية، '
            'وتلات ستات ورا بعض بيلغوا الدور.',
            style: theme.textTheme.bodySmall,
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
          const SizedBox(height: 16),
          for (final mode in modes)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _GuideCard(mode: mode, marked: marked.contains(mode)),
            ),
        ],
      ),
    );
  }
}

class _GuideCard extends StatelessWidget {
  final GameMode mode;
  final bool marked;

  const _GuideCard({required this.mode, required this.marked});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final textColor = mode.textColor(theme.brightness);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: mode.color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: marked
              ? mode.color.withValues(alpha: 0.7)
              : scheme.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              GameModeIcon(mode: mode, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  mode.name,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  textDirection: textDirectionOf(mode.name),
                  textAlign: TextAlign.left,
                ),
              ),
              if (marked)
                Text(
                  'في البطولة دي',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: textColor,
                    fontWeight: FontWeight.bold,
                  ),
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.left,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            mode.description,
            style: theme.textTheme.bodyMedium,
            textDirection: textDirectionOf(mode.description),
            textAlign: TextAlign.left,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final fact in mode.facts)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Text(
                    fact,
                    style: theme.textTheme.labelSmall,
                    textDirection: textDirectionOf(fact),
                    textAlign: TextAlign.left,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
