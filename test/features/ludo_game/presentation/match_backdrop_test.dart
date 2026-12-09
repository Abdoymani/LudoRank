import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/core/theme/app_background.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/shared/widgets/app_backdrop.dart';

import 'match_screen_harness.dart';

/// The background pattern chosen in the look sheet shows behind the match
/// too, not only on the other pages (it used to be plain during a match).
void main() {
  late MatchScreenHarness harness;

  setUp(() => harness = MatchScreenHarness());
  tearDown(() => sl.reset());

  List<LudoPlayer> players() => [
    ludoPlayer('a', 1, LudoPlayerColor.green),
    ludoPlayer('b', 2, LudoPlayerColor.blue),
  ];

  Finder patternOf(AppBackground background) => find.byWidgetPredicate(
    (widget) =>
        widget is CustomPaint &&
        widget.painter is BackdropPainter &&
        (widget.painter! as BackdropPainter).background == background,
  );

  for (final background in AppBackground.values.where(
    (value) => value != AppBackground.none,
  )) {
    testWidgets('${background.id} is drawn behind the match', (tester) async {
      await harness.setUp(players: players());
      await harness.themeSettings.setThemeBackground(background.id);
      await harness.pump(tester);

      expect(patternOf(background), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('no pattern when none is chosen', (tester) async {
    await harness.setUp(players: players());
    await harness.pump(tester);

    expect(find.byType(AppBackdrop), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.painter is BackdropPainter,
      ),
      findsNothing,
    );
  });
}
