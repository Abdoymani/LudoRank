import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ludo_rank/app/theme_controller.dart';
import 'package:ludo_rank/core/settings/app_settings.dart';
import 'package:ludo_rank/core/theme/app_background.dart';
import 'package:ludo_rank/core/theme/app_theme_preset.dart';
import 'package:ludo_rank/shared/widgets/theme_mode_button.dart';

Future<ThemeController> _pump(
  WidgetTester tester, {
  Map<String, Object> prefs = const {},
  double textScale = 1,
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final controller = ThemeController(settings: await AppSettings.load());
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: controller,
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(appBar: AppBar(actions: const [ThemeModeButton()])),
      ),
    ),
  );
  await tester.tap(find.byTooltip('المظهر'));
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  testWidgets('picks system, light or dark and saves it', (tester) async {
    final controller = await _pump(tester, prefs: {'theme_mode': 'dark'});
    expect(find.text('حسب النظام'), findsOneWidget);

    await tester.tap(find.text('حسب النظام'));
    await tester.pumpAndSettle();

    expect(controller.themeMode, ThemeMode.system);
    expect((await AppSettings.load()).themeMode, 'system');
  });

  testWidgets('picks a colour and a background and saves them', (tester) async {
    final controller = await _pump(tester);

    await tester.tap(find.text(AppThemePreset.ocean.name));
    await tester.pumpAndSettle();
    expect(controller.preset.id, 'ocean');

    await tester.tap(find.text(AppBackground.dots.label));
    await tester.pumpAndSettle();
    expect(controller.background, AppBackground.dots);

    final saved = await AppSettings.load();
    expect(saved.themePreset, 'ocean');
    expect(saved.themeBackground, 'dots');
  });

  testWidgets('reset brings the original look back', (tester) async {
    final controller = await _pump(
      tester,
      prefs: {'theme_preset': 'ruby', 'theme_background': 'ludo'},
    );
    await tester.ensureVisible(find.text('الرجوع للشكل الأصلي'));
    await tester.tap(find.text('الرجوع للشكل الأصلي'));
    await tester.pumpAndSettle();
    expect(controller.preset.id, 'gold');
    expect(controller.background, AppBackground.none);
  });

  testWidgets('fits a small phone with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _pump(tester, textScale: 1.6);
    expect(tester.takeException(), isNull);
  });
}
