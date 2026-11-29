import 'package:flutter/material.dart';

/// A line of Arabic text that mixes numbers and separators ("3 مباراة • 2 فوز").
///
/// The app is laid out left-to-right, so such a line would be reordered
/// wrongly by the bidi algorithm. This reads the line as right-to-left but
/// keeps it aligned to the left like the rest of the screen.
class ArabicText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign textAlign;

  const ArabicText(
    this.text, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign = TextAlign.left,
  });

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: style,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
      textDirection: TextDirection.rtl,
    );
  }
}
