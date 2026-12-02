import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/features/matches/presentation/widgets/match_share.dart';
import 'package:ludo_rank/features/tournaments/presentation/widgets/share_results.dart';

void main() {
  const data = MatchShareData(
    tournamentName: 'كأس الشتاء',
    matchNumber: 4,
    modeName: 'الصياد',
    rows: [
      MatchShareRow(name: 'علي', rank: 1, points: 3, color: Colors.green),
      MatchShareRow(
        name: 'منى',
        rank: 2,
        points: 1,
        color: Colors.red,
        byProgress: true,
      ),
    ],
    length: '30 دورة · 61 دور',
    endedByLimit: true,
  );

  test('the text has the match, every player and the length', () {
    final text = matchShareText(data);
    expect(text, startsWith('🎲 كأس الشتاء · مباراة رقم 4 (الصياد)'));
    expect(text, contains('🥇 علي: 3 نقاط'));
    expect(text, contains('🥈 منى: نقطة 1'.replaceAll('نقطة 1', '1 نقطة')));
    expect(text, contains('(بالتقدّم)'));
    expect(text, contains('المدة: 30 دورة · 61 دور'));
  });

  testWidgets('shares the picture of the match', (tester) async {
    final sent = <(String, File?)>[];
    shareResultsImpl = ({required text, image}) async =>
        sent.add((text, image));
    shareImageDirectory = () async => Directory.systemTemp.createTemp();
    addTearDown(() => shareResultsImpl = null);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showMatchShareDialog(context, data),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('match-share-card')), findsOneWidget);
    expect(find.text('الكسبان: علي'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('share-results-image')));
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
    expect(sent, hasLength(1));
    expect(sent.single.$1, contains('مباراة رقم 4'));
    expect(sent.single.$2, isNotNull);
  });
}
