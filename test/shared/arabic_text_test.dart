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
}
