import 'package:flutter/material.dart';

final RegExp _arabicLetter = RegExp(
  '[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]',
);

/// The direction to read [text] in.
///
/// Right-to-left when it has an Arabic letter, so a line mixing Arabic,
/// numbers and separators keeps its order. Text with only Latin letters,
/// numbers and symbols ("50% (1/2)", "Mo.") reads left-to-right, or the
/// bidi algorithm would move its punctuation to the wrong end.
TextDirection textDirectionOf(String? text) =>
    text != null && _arabicLetter.hasMatch(text)
    ? TextDirection.rtl
    : TextDirection.ltr;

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
      textDirection: textDirectionOf(text),
    );
  }
}

/// The direction to type in a text field: the text's own
/// ([textDirectionOf]), so "Mo." stays "Mo." while it is typed, and
/// right-to-left while the field is empty so the Arabic hint reads right.
TextDirection inputDirectionOf(String text) =>
    text.isEmpty ? TextDirection.rtl : textDirectionOf(text);
