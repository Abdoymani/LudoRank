import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/core/theme/app_theme.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/ludo_game/presentation/widgets/game_mode_widgets.dart';
import 'package:ludo_rank/shared/widgets/app_ui.dart';

void main() {
  test('Arabic counts use the plural for 3 to 10 only', () {
    expect(pointsLabel(1), '1 نقطة');
    expect(pointsLabel(2), '2 نقطة');
    expect(pointsLabel(3), '3 نقاط');
    expect(pointsLabel(10), '10 نقاط');
    expect(pointsLabel(11), '11 نقطة');
    expect(pointsLabel(105), '105 نقاط');
    expect(matchesLabel(5), '5 مباريات');
    expect(playersLabel(4), '4 لاعبين');
    expect(playersLabel(12), '12 لاعب');
  });

  test('medals for the first three places only', () {
    expect(MedalColors.forPosition(1), MedalColors.gold);
    expect(MedalColors.forPosition(2), MedalColors.silver);
    expect(MedalColors.forPosition(3), MedalColors.bronze);
    expect(MedalColors.forPosition(4), isNull);
  });

  test('every mode has its own icon and colour, and rule facts', () {
    final icons = GameMode.values.map((m) => m.icon).toSet();
    final colors = GameMode.values.map((m) => m.color).toSet();
    expect(icons.length, GameMode.values.length);
    expect(colors.length, GameMode.values.length);
    expect(GameMode.fast.facts, contains('أول قطعة توصل تكسب'));
    expect(GameMode.classic.facts, contains('البيت مفتوح'));
    expect(GameMode.classic.facts, contains('الأربع قطع لازم يوصلوا'));
    expect(GameMode.twoTokens.facts, contains('قطعتين لازم يوصلوا'));
    expect(GameMode.hunter.facts, contains('أكلتين تفتح البيت'));
    expect(GameMode.hunter.facts, contains('لو اتاكلت مش بتخسر أكلاتك'));
    expect(GameMode.hunter.facts, contains('قطعتين لازم يوصلوا'));
  });

  testWidgets('the modes guide lists every mode, the highlighted first', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () =>
                    showGameModesGuide(context, highlight: {GameMode.hunter}),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('أنماط اللعب'), findsOneWidget);
    for (final mode in GameMode.values) {
      expect(find.text(mode.name), findsOneWidget);
    }
    expect(find.text('في البطولة دي'), findsOneWidget);
    final hunterY = tester.getTopLeft(find.text(GameMode.hunter.name)).dy;
    final fastY = tester.getTopLeft(find.text(GameMode.fast.name)).dy;
    expect(hunterY, lessThan(fastY));
  });

  testWidgets('choosing a match mode by tapping its card', (tester) async {
    GameMode? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => GameModeChoice(
              allowed: {GameMode.fast, GameMode.hunter},
              selected: picked,
              onChanged: (mode) => setState(() => picked = mode),
            ),
          ),
        ),
      ),
    );

    expect(find.text('اختار نمط المباراة.'), findsOneWidget);
    expect(find.text(GameMode.classic.name), findsNothing);

    await tester.tap(find.byKey(const ValueKey('match-mode-hunter')));
    await tester.pump();

    expect(picked, GameMode.hunter);
    expect(find.text('اختار نمط المباراة.'), findsNothing);
  });

  testWidgets('RankBadge shows a trophy for first and numbers after', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Row(
          children: [
            RankBadge(position: 1),
            RankBadge(position: 2),
            RankBadge(position: 7),
          ],
        ),
      ),
    );
    expect(find.byIcon(Icons.emoji_events_rounded), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
  });
}
