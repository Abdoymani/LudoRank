import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:ludo_rank/app/theme_controller.dart';
import 'package:ludo_rank/core/theme/app_background.dart';
import 'package:ludo_rank/core/theme/app_theme_preset.dart';
import 'package:ludo_rank/shared/widgets/app_backdrop.dart';

/// App bar button that opens the look sheet: light/dark, colour and
/// background (all saved across restarts and applied live).
class ThemeModeButton extends StatelessWidget {
  const ThemeModeButton({super.key});

  static const Map<ThemeMode, String> labels = {
    ThemeMode.system: 'تلقائي',
    ThemeMode.light: 'فاتح',
    ThemeMode.dark: 'داكن',
  };

  static const Map<ThemeMode, IconData> icons = {
    ThemeMode.system: Icons.brightness_auto_rounded,
    ThemeMode.light: Icons.light_mode_rounded,
    ThemeMode.dark: Icons.dark_mode_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final current = context.select<ThemeController, ThemeMode>(
      (controller) => controller.themeMode,
    );
    return IconButton(
      tooltip: 'المظهر',
      icon: Icon(icons[current]),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        useSafeArea: true,
        builder: (_) => ChangeNotifierProvider.value(
          value: context.read<ThemeController>(),
          child: const ThemeSheet(),
        ),
      ),
    );
  }
}

/// The "المظهر" sheet.
class ThemeSheet extends StatelessWidget {
  const ThemeSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ThemeController>();
    final theme = Theme.of(context);
    final titleStyle = theme.textTheme.titleSmall;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('المظهر', style: theme.textTheme.titleLarge),
          const SizedBox(height: 16),
          Text('الوضع', style: titleStyle),
          const SizedBox(height: 8),
          SegmentedButton<ThemeMode>(
            showSelectedIcon: false,
            segments: [
              for (final mode in ThemeMode.values)
                ButtonSegment<ThemeMode>(
                  value: mode,
                  icon: Icon(ThemeModeButton.icons[mode], size: 18),
                  label: Text(
                    ThemeModeButton.labels[mode]!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            selected: {controller.themeMode},
            onSelectionChanged: (s) => controller.setThemeMode(s.first),
          ),
          const SizedBox(height: 20),
          Text('اللون', style: titleStyle),
          const SizedBox(height: 8),
          // One row: every colour fits on a phone, none drops to a lone
          // second line.
          Row(
            children: [
              for (final preset in AppThemePreset.all)
                Expanded(
                  child: _Swatch(
                    preset: preset,
                    selected: preset.id == controller.preset.id,
                    onTap: () => controller.setPreset(preset),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Text('الخلفية', style: titleStyle),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final (i, background) in AppBackground.values.indexed) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(
                  child: _BackgroundTile(
                    background: background,
                    selected: background == controller.background,
                    onTap: () => controller.setBackground(background),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 20),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: controller.resetLook,
              icon: const Icon(Icons.restart_alt_rounded),
              label: const Text('الرجوع للشكل الأصلي'),
            ),
          ),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  final AppThemePreset preset;
  final bool selected;
  final VoidCallback onTap;

  const _Swatch({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: preset.name,
      child: InkResponse(
        onTap: onTap,
        radius: 36,
        child: SizedBox(
          child: Column(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: preset.accent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? scheme.onSurface : scheme.outlineVariant,
                    width: selected ? 3 : 1,
                  ),
                ),
                child: selected
                    ? Icon(Icons.check_rounded, color: preset.onAccent)
                    : null,
              ),
              const SizedBox(height: 4),
              Text(
                preset.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BackgroundTile extends StatelessWidget {
  final AppBackground background;
  final bool selected;
  final VoidCallback onTap;

  const _BackgroundTile({
    required this.background,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: background.label,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: SizedBox(
          child: Column(
            children: [
              Container(
                width: double.infinity,
                height: 56,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected ? scheme.primary : scheme.outlineVariant,
                    width: selected ? 3 : 1,
                  ),
                ),
                child: CustomPaint(
                  painter: BackdropPainter(
                    background: background,
                    color: scheme.primary.withValues(alpha: 0.55),
                    scale: 0.55,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                background.label,
                maxLines: 1,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
