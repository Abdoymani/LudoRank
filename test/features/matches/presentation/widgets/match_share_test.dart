import 'dart:async';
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
    final directory = Directory.systemTemp.createTempSync('match_share');
    final sent = <(String, File?)>[];
    void Function()? onShared;
    shareResultsImpl = ({required text, image}) async {
      sent.add((text, image));
      onShared?.call();
    };
    final realDirectory = shareImageDirectory;
    shareImageDirectory = () async => directory;
    addTearDown(() {
      shareResultsImpl = null;
      shareImageDirectory = realDirectory;
      directory.deleteSync(recursive: true);
    });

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
      // Made in here: a Completer from outside belongs to the test's fake
      // clock, and would never wake this real wait.
      final shared = Completer<void>();
      onShared = shared.complete;
      await tester.tap(find.byKey(const ValueKey('share-results-image')));
      await tester.pump();
      // Drawing the picture and writing the file are real work, as slow as
      // the machine: wait for the share itself, not for a fixed time.
      await shared.future.timeout(
        const Duration(seconds: 30),
        onTimeout: () => fail('The picture was never shared'),
      );
    });
    await tester.pumpAndSettle();
    expect(sent, hasLength(1));
    expect(sent.single.$1, contains('مباراة رقم 4'));
    expect(sent.single.$2, isNotNull);
    // A real PNG: its fixed first four bytes, and more after them.
    final picture = sent.single.$2!.readAsBytesSync();
    expect(picture.take(4), [0x89, 0x50, 0x4E, 0x47]);
    expect(picture.length, greaterThan(1000));
    // Sent: the dialog closed itself.
    expect(find.byKey(const ValueKey('match-share-card')), findsNothing);
  });
}
