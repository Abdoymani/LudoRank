import 'package:flutter/material.dart';
import 'package:ludo_rank/shared/widgets/arabic_text.dart';
import 'package:provider/provider.dart';

import 'package:ludo_rank/app/theme_controller.dart';
import 'package:ludo_rank/core/audio/sound_controller.dart';
import 'package:ludo_rank/core/theme/app_background.dart';
import 'package:ludo_rank/core/theme/app_theme_preset.dart';
import 'package:ludo_rank/shared/widgets/app_backdrop.dart';

/// App bar button that opens the look sheet: light/dark, colour,
/// background and the sound switches (all saved across restarts and
/// applied live).
class ThemeModeButton extends StatelessWidget {
  /// Told true when the sheet opens and false when it closes (the match
  /// screen stops its play clock meanwhile).
  final ValueChanged<bool>? onSheetOpen;

  const ThemeModeButton({super.key, this.onSheetOpen});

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

  /// The app's sound controller, if this part of the tree has one.
  static SoundController? _soundsOf(BuildContext context) {
    try {
      return Provider.of<SoundController>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = context.select<ThemeController, ThemeMode>(
      (controller) => controller.themeMode,
    );
    return IconButton(
      tooltip: 'المظهر',
      icon: Icon(icons[current]),
      onPressed: () async {
        onSheetOpen?.call(true);
        try {
          await showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            showDragHandle: true,
            useSafeArea: true,
            builder: (_) => ChangeNotifierProvider.value(
              value: context.read<ThemeController>(),
              child: ThemeSheet(sounds: _soundsOf(context)),
            ),
          );
        } finally {
          onSheetOpen?.call(false);
        }
      },
    );
  }
}

/// The "المظهر" sheet.
class ThemeSheet extends StatefulWidget {
  /// Shows the sound switches when given.
  final SoundController? sounds;

  const ThemeSheet({super.key, this.sounds});

  @override
  State<ThemeSheet> createState() => _ThemeSheetState();
}

class _ThemeSheetState extends State<ThemeSheet> {
  /// The look whose colour and background the sheet changes: the one on
  /// screen (even when the mode changes in the sheet) until the user
  /// picks one with the switch.
  Brightness? _picked;

  static const Map<Brightness, String> _lookLabels = {
    Brightness.light: 'الفاتح',
    Brightness.dark: 'الغامق',
  };

  @override
  Widget build(BuildContext context) {
    final sounds = widget.sounds;
    final controller = context.watch<ThemeController>();
    final theme = Theme.of(context);
    final titleStyle = theme.textTheme.titleSmall;
    final editing = _picked ?? theme.brightness;
    final editedPreset = controller.presetFor(editing);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'المظهر',
            style: theme.textTheme.titleLarge,
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
          const SizedBox(height: 16),
          Text(
            'الوضع',
            style: titleStyle,
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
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
                    textDirection: textDirectionOf(
                      ThemeModeButton.labels[mode]!,
                    ),
                    textAlign: TextAlign.left,
                  ),
                ),
            ],
            selected: {controller.themeMode},
            onSelectionChanged: (s) => controller.setThemeMode(s.first),
          ),
          const SizedBox(height: 20),
          Text(
            'لون وخلفية كل وضع',
            style: titleStyle,
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
          const SizedBox(height: 4),
          Text(
            'في "تلقائي" التطبيق بيقلب بين الاتنين لوحده.',
            style: theme.textTheme.bodySmall,
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
          const SizedBox(height: 8),
          SegmentedButton<Brightness>(
            key: const ValueKey('look-being-edited'),
            showSelectedIcon: false,
            segments: [
              for (final look in const [Brightness.light, Brightness.dark])
                ButtonSegment<Brightness>(
                  value: look,
                  icon: Icon(
                    look == Brightness.dark
                        ? Icons.dark_mode_rounded
                        : Icons.light_mode_rounded,
                    size: 18,
                  ),
                  label: Text(
                    _lookLabels[look]!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.left,
                  ),
                ),
            ],
            selected: {editing},
            onSelectionChanged: (s) => setState(() => _picked = s.first),
          ),
          const SizedBox(height: 16),
          Text(
            'اللون',
            style: titleStyle,
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
          const SizedBox(height: 8),
          // One row: every colour fits on a phone, none drops to a lone
          // second line.
          Row(
            children: [
              for (final preset in AppThemePreset.all)
                Expanded(
                  child: _Swatch(
                    preset: preset,
                    selected: preset.id == editedPreset.id,
                    onTap: () => controller.setPreset(preset, only: editing),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            'الخلفية',
            style: titleStyle,
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final (i, background) in AppBackground.values.indexed) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(
                  child: _BackgroundTile(
                    background: background,
                    selected: background == controller.backgroundFor(editing),
                    // The preview shows the edited look's own colours.
                    fill: editedPreset.background(editing),
                    ink: editedPreset.accent,
                    onTap: () =>
                        controller.setBackground(background, only: editing),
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
              label: const Text(
                'الرجوع للشكل الأصلي',
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.left,
              ),
            ),
          ),
          if (sounds case final sounds?) ...[
            const SizedBox(height: 8),
            const Divider(),
            const SizedBox(height: 12),
            _SoundSection(sounds: sounds),
          ],
        ],
      ),
    );
  }
}

/// The two sound switches: everything, and the interface sounds.
class _SoundSection extends StatelessWidget {
  final SoundController sounds;

  const _SoundSection({required this.sounds});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: sounds,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'الصوت',
            style: theme.textTheme.titleSmall,
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: Icon(
              sounds.enabled
                  ? Icons.volume_up_rounded
                  : Icons.volume_off_rounded,
            ),
            title: const Text(
              'كل الأصوات',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
            subtitle: const Text(
              'أصوات اللعب والواجهة والاهتزاز',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
            value: sounds.enabled,
            onChanged: sounds.setEnabled,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.touch_app_rounded),
            title: const Text(
              'أصوات الأزرار والتنقل',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
            subtitle: const Text(
              'نقرة الأزرار، فتح الصفحات والقوائم، وأصوات البطولة',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
            value: sounds.uiEnabled,
            // Under the main switch: nothing plays while it is off.
            onChanged: sounds.enabled ? sounds.setUiEnabled : null,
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
                textDirection: textDirectionOf(preset.name),
                textAlign: TextAlign.left,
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
  final Color fill;
  final Color ink;
  final VoidCallback onTap;

  const _BackgroundTile({
    required this.background,
    required this.selected,
    required this.fill,
    required this.ink,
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
                  color: fill,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected ? scheme.primary : scheme.outlineVariant,
                    width: selected ? 3 : 1,
                  ),
                ),
                child: CustomPaint(
                  painter: BackdropPainter(
                    background: background,
                    color: ink.withValues(alpha: 0.55),
                    scale: 0.55,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                background.label,
                maxLines: 1,
                style: Theme.of(context).textTheme.labelSmall,
                textDirection: textDirectionOf(background.label),
                textAlign: TextAlign.left,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
