import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/core/theme/app_background.dart';
import 'package:ludo_rank/core/theme/app_theme.dart';
import 'package:ludo_rank/core/theme/app_theme_preset.dart';

double _luminance(Color c) => c.computeLuminance();

/// WCAG contrast ratio between two opaque colours.
double contrast(Color a, Color b) {
  final l1 = _luminance(a);
  final l2 = _luminance(b);
  return (math.max(l1, l2) + .05) / (math.min(l1, l2) + .05);
}

void main() {
  test('the default preset is exactly the look the app always had', () {
    final dark = AppTheme.dark.colorScheme;
    final light = AppTheme.light.colorScheme;

    expect(dark.primary, const Color(0xFFF2C46D));
    expect(dark.onPrimary, const Color(0xFF0B1220));
    expect(dark.secondary, const Color(0xFF8B651B));
    expect(dark.primaryContainer, const Color(0xFF493B25));
    expect(dark.onPrimaryContainer, const Color(0xFFFFE8B8));
    expect(AppTheme.dark.scaffoldBackgroundColor, const Color(0xFF0B1220));
    expect(dark.surface, const Color(0xFF151F32));
    expect(dark.outline, const Color(0xFF2A3850));

    expect(light.primaryContainer, const Color(0xFFFFE8B8));
    expect(light.onPrimaryContainer, const Color(0xFF493B25));
    expect(AppTheme.light.scaffoldBackgroundColor, const Color(0xFFF5F7FB));
    expect(light.surface, const Color(0xFFFFFFFF));
  });

  group('every preset stays readable in light and dark', () {
    for (final preset in AppThemePreset.all) {
      for (final brightness in Brightness.values) {
        test('${preset.id} ${brightness.name}', () {
          final theme = AppTheme.forPreset(preset, brightness);
          final scheme = theme.colorScheme;
          final background = theme.scaffoldBackgroundColor;

          expect(contrast(scheme.onSurface, background), greaterThan(7));
          expect(contrast(scheme.onSurface, scheme.surface), greaterThan(7));
          expect(
            contrast(theme.textTheme.bodyMedium!.color!, scheme.surface),
            greaterThan(4.5),
            reason: 'secondary text on cards',
          );
          expect(contrast(scheme.onPrimary, scheme.primary), greaterThan(4.5));
          expect(
            contrast(scheme.onPrimaryContainer, scheme.primaryContainer),
            greaterThan(4.5),
          );
          // In light mode the accent is only a button fill (dark text on it
          // is checked above); the default gold must stay unchanged.
          if (brightness == Brightness.dark) {
            expect(
              contrast(scheme.primary, background),
              greaterThan(3),
              reason: 'the accent must stand out from the page',
            );
          }
          expect(scheme.brightness, brightness);
        });
      }
    }
  });

  test('preset and background ids are unique, unknown ids fall back', () {
    final presetIds = AppThemePreset.all.map((p) => p.id).toSet();
    expect(presetIds, hasLength(AppThemePreset.all.length));
    final backgroundIds = AppBackground.values.map((b) => b.id).toSet();
    expect(backgroundIds, hasLength(AppBackground.values.length));

    expect(AppThemePreset.byId('nope'), AppThemePreset.gold);
    expect(AppThemePreset.byId(null), AppThemePreset.gold);
    expect(AppThemePreset.byId('ocean'), AppThemePreset.ocean);
    expect(AppBackground.byId('nope'), AppBackground.none);
    expect(AppBackground.byId('ludo'), AppBackground.ludo);
  });
}
