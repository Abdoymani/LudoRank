import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/shared/widgets/arabic_text.dart';

void main() {
  testWidgets('reads right-to-left but stays on the left of the screen', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Align(child: ArabicText('3 مباراة • 2 فوز'))),
      ),
    );
    final text = tester.widget<Text>(find.byType(Text));
    expect(text.textDirection, TextDirection.rtl);
    expect(text.textAlign, TextAlign.left);
  });

  testWidgets('a short line sits at the left edge', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 300,
            child: ArabicText('3 مباراة • 2 فوز', textAlign: TextAlign.left),
          ),
        ),
      ),
    );
    expect(tester.getTopLeft(find.byType(Text)).dx, 0);
  });

  test('text with an Arabic letter reads right-to-left', () {
    expect(textDirectionOf('3 مباراة • 2 فوز'), TextDirection.rtl);
    expect(textDirectionOf('Sara 17 · هادي 17'), TextDirection.rtl);
  });

  test('numbers, symbols and Latin letters read left-to-right', () {
    expect(textDirectionOf('50% (1/2)'), TextDirection.ltr);
    expect(textDirectionOf('Mo.'), TextDirection.ltr);
    expect(textDirectionOf('Team A!'), TextDirection.ltr);
    expect(textDirectionOf(''), TextDirection.ltr);
    expect(textDirectionOf(null), TextDirection.ltr);
  });

  testWidgets('a number-only line keeps its order', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ArabicText('50% (1/2)'))),
    );
    final text = tester.widget<Text>(find.byType(Text));
    expect(text.textDirection, TextDirection.ltr);
  });

  test('a text field types in the direction of its text', () {
    expect(inputDirectionOf(''), TextDirection.rtl);
    expect(inputDirectionOf('Mo.'), TextDirection.ltr);
    expect(inputDirectionOf('12'), TextDirection.ltr);
    expect(inputDirectionOf('محمد'), TextDirection.rtl);
    expect(inputDirectionOf('Mo محمد'), TextDirection.rtl);
  });
}
