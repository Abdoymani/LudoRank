import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/ludo_game/presentation/widgets/game_mode_widgets.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: Center(child: child)),
    ),
  );

  testWidgets('a mode label shows the plain name', (tester) async {
    await pump(tester, const GameModeLabel(mode: GameMode.hunter));
    expect(find.text('الصياد'), findsOneWidget);
  });

  testWidgets('an old-rules match is marked "(القديم)"', (tester) async {
    await pump(
      tester,
      const GameModeLabel(mode: GameMode.hunter, legacy: true),
    );
    expect(find.text('الصياد (القديم)'), findsOneWidget);
  });

  test('old Hunter rules map to Hunter but are not its rules', () {
    final mode = GameMode.forRules(GameMode.hunter.legacyRules.first);
    expect(mode, GameMode.hunter);
    expect(mode!.rules == GameMode.hunter.legacyRules.first, isFalse);
  });

  test('pickers get the short summary, the guide keeps the long text', () {
    for (final mode in GameMode.values) {
      expect(mode.summary.length, lessThan(mode.description.length));
      expect(mode.summary.length, lessThanOrEqualTo(40));
    }
    expect(GameMode.twoTokens.name, 'قطعتين');
    expect(GameMode.twoTokens.id, 'two_tokens');
  });
}
