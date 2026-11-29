import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ludo_rank/app/theme_controller.dart';
import 'package:ludo_rank/core/settings/app_settings.dart';
import 'package:ludo_rank/core/theme/app_background.dart';
import 'package:ludo_rank/shared/widgets/app_backdrop.dart';

Future<ThemeController> _controller(AppBackground background) async {
  SharedPreferences.setMockInitialValues({});
  final controller = ThemeController(settings: await AppSettings.load());
  await controller.setBackground(background);
  return controller;
}

void main() {
  for (final background in AppBackground.values) {
    for (final size in const [Size(320, 568), Size(412, 850), Size(800, 400)]) {
      testWidgets('${background.id} paints at $size and stays static', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final controller = await _controller(background);

        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: controller,
            child: const MaterialApp(
              home: Scaffold(body: AppBackdrop(child: Text('محتوى'))),
            ),
          ),
        );
        // No running animation: this would time out otherwise.
        await tester.pumpAndSettle();
        expect(find.text('محتوى'), findsOneWidget);
        expect(tester.takeException(), isNull);
        expect(
          find.descendant(
            of: find.byType(AppBackdrop),
            matching: find.byType(CustomPaint),
          ),
          background == AppBackground.none ? findsNothing : findsWidgets,
        );
      });
    }
  }
}
