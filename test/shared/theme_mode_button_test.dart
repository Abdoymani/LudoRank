import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ludo_rank/app/theme_controller.dart';
import 'package:ludo_rank/core/audio/sound_controller.dart';
import 'package:ludo_rank/core/settings/app_settings.dart';
import 'package:ludo_rank/core/theme/app_background.dart';
import 'package:ludo_rank/core/theme/app_theme_preset.dart';
import 'package:ludo_rank/shared/widgets/theme_mode_button.dart';

Future<ThemeController> _pump(
  WidgetTester tester, {
  Map<String, Object> prefs = const {},
  double textScale = 1,
  SoundController? sounds,
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final controller = ThemeController(settings: await AppSettings.load());
  // The app follows the controller's mode, like the real one.
  final app = Consumer<ThemeController>(
    builder: (context, theme, _) => MaterialApp(
      themeMode: theme.themeMode,
      theme: ThemeData.light(),
      darkTheme: ThemeData.dark(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(appBar: AppBar(actions: const [ThemeModeButton()])),
    ),
  );
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: controller,
      child: sounds == null
          ? app
          : ChangeNotifierProvider.value(value: sounds, child: app),
    ),
  );
  await tester.tap(find.byTooltip('المظهر'));
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  testWidgets('picks system, light or dark and saves it', (tester) async {
    final controller = await _pump(tester, prefs: {'theme_mode': 'dark'});
    expect(find.text('تلقائي'), findsOneWidget);

    await tester.tap(find.text('تلقائي'));
    await tester.pumpAndSettle();

    expect(controller.themeMode, ThemeMode.system);
    expect((await AppSettings.load()).themeMode, 'system');
  });

  testWidgets('picks a colour and a background and saves them', (tester) async {
    final controller = await _pump(tester);

    await tester.tap(find.text(AppThemePreset.ocean.name));
    await tester.pumpAndSettle();
    expect(controller.presetFor(Brightness.light).id, 'ocean');

    await tester.tap(find.text(AppBackground.dots.label));
    await tester.pumpAndSettle();
    expect(controller.backgroundFor(Brightness.light), AppBackground.dots);

    final saved = await AppSettings.load();
    expect(saved.themePreset, 'ocean');
    expect(saved.themeBackground, 'dots');
  });

  testWidgets('the dark look gets its own colour and background', (
    tester,
  ) async {
    final controller = await _pump(tester);

    // The sheet starts on the look on screen (light here).
    await tester.tap(find.text('الغامق'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppThemePreset.violet.name));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(AppBackground.diamonds.label));
    await tester.tap(find.text(AppBackground.diamonds.label));
    await tester.pumpAndSettle();

    expect(controller.presetFor(Brightness.dark).id, 'violet');
    expect(controller.backgroundFor(Brightness.dark), AppBackground.diamonds);
    expect(controller.presetFor(Brightness.light).id, 'gold');
    expect(controller.backgroundFor(Brightness.light), AppBackground.none);

    final saved = await AppSettings.load();
    expect(saved.themePresetDark, 'violet');
    expect(saved.themePreset, 'gold');
  });

  testWidgets('the sheet edits the look on screen, also after the mode '
      'changes in it', (tester) async {
    final controller = await _pump(tester, prefs: {'theme_mode': 'light'});
    await tester.tap(find.text('داكن'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppThemePreset.emerald.name));
    await tester.pumpAndSettle();
    expect(controller.presetFor(Brightness.dark).id, 'emerald');
    expect(controller.presetFor(Brightness.light).id, 'gold');
  });

  testWidgets('reset brings the original look back', (tester) async {
    final controller = await _pump(
      tester,
      prefs: {'theme_preset': 'ruby', 'theme_background': 'ludo'},
    );
    await tester.ensureVisible(find.text('الرجوع للشكل الأصلي'));
    await tester.tap(find.text('الرجوع للشكل الأصلي'));
    await tester.pumpAndSettle();
    expect(controller.presetFor(Brightness.light).id, 'gold');
    expect(controller.backgroundFor(Brightness.light), AppBackground.none);
  });

  testWidgets('fits a small phone with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _pump(tester, textScale: 1.6);
    expect(tester.takeException(), isNull);
  });

  testWidgets('with the app\'s sounds, the sheet has both sound switches', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final sounds = SoundController(await AppSettings.load(), playsAudio: false);
    await _pump(tester, sounds: sounds);

    final ui = find.text('أصوات الأزرار والتنقل');
    await tester.ensureVisible(ui);
    await tester.tap(ui);
    await tester.pumpAndSettle();
    expect(sounds.uiEnabled, isFalse);
    await tester.tap(ui);
    await tester.pumpAndSettle();
    expect(sounds.uiEnabled, isTrue);

    // The main switch turns everything off and locks the second one.
    await tester.tap(find.text('كل الأصوات'));
    await tester.pumpAndSettle();
    expect(sounds.enabled, isFalse);
    final uiTile = tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, 'أصوات الأزرار والتنقل'),
    );
    expect(uiTile.onChanged, isNull);
  });

  testWidgets('without them (no sound controller) the sheet still opens', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.text('كل الأصوات'), findsNothing);
  });
}
