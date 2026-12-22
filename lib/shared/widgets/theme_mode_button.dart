import 'dart:async';

import 'package:flutter/material.dart';
import 'package:ludo_rank/shared/widgets/arabic_text.dart';
import 'package:provider/provider.dart';

import 'package:ludo_rank/app/theme_controller.dart';
import 'package:ludo_rank/core/audio/sound_controller.dart';
import 'package:ludo_rank/core/settings/app_settings.dart';
import 'package:ludo_rank/core/theme/app_background.dart';
import 'package:ludo_rank/core/theme/app_theme_preset.dart';
import 'package:ludo_rank/shared/widgets/app_backdrop.dart';

/// App bar button that opens the look sheet: light/dark, colour,
/// background, playing and the sound switches (all saved across restarts and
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

  /// The app's [T], if this part of the tree has one.
  static T? _find<T>(BuildContext context) {
    try {
      return Provider.of<T>(context, listen: false);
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
              child: ThemeSheet(
                sounds: _find<SoundController>(context),
                settings: _find<AppSettings>(context),
              ),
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
class ThemeSheet extends StatelessWidget {
  /// Shows the sound switches when given.
  final SoundController? sounds;

  /// Shows the switches of playing when given.
  final AppSettings? settings;

  const ThemeSheet({super.key, this.sounds, this.settings});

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
                    selected: preset.id == controller.preset.id,
                    onTap: () => controller.setPreset(preset),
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
              label: const Text(
                'الرجوع للشكل الأصلي',
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.left,
              ),
            ),
          ),
          if (settings case final settings?) ...[
            const SizedBox(height: 8),
            const Divider(),
            const SizedBox(height: 12),
            _PlaySection(settings: settings),
          ],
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

/// How the match is played on this phone.
class _PlaySection extends StatefulWidget {
  final AppSettings settings;

  const _PlaySection({required this.settings});

  @override
  State<_PlaySection> createState() => _PlaySectionState();
}

class _PlaySectionState extends State<_PlaySection> {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'اللعب',
          style: Theme.of(context).textTheme.titleSmall,
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.left,
        ),
        SwitchListTile(
          key: const ValueKey('auto-move-switch'),
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.fast_forward_rounded),
          title: const Text(
            'النقل التلقائي',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
          subtitle: const Text(
            'لو مفيش غير حركة واحدة، تتلعب لوحدها',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
          value: widget.settings.autoMove,
          onChanged: (value) {
            // The value is in memory at once; the write goes on behind.
            unawaited(widget.settings.setAutoMove(value));
            setState(() {});
          },
        ),
        SwitchListTile(
          key: const ValueKey('record-matches-switch'),
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.videocam_rounded),
          title: const Text(
            'تسجيل المباريات للإعادة',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
          subtitle: const Text(
            'للمباريات الجديدة بس، وبياخد مساحة أكبر. شاشة الإعادة جاية في '
            'تحديث بعدين',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
          value: widget.settings.recordMatches,
          onChanged: (value) {
            unawaited(widget.settings.setRecordMatches(value));
            setState(() {});
          },
        ),
      ],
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
