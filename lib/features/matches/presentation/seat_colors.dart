import 'package:flutter/material.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/ludo_game/presentation/widgets/match_ui/match_ui_colors.dart';
import 'package:ludo_rank/features/matches/domain/entities/seat_colors.dart';

/// Board colour of a seat, as the match deals them (see [SeatColors]):
/// [stored] is the match's seat colours, null for the default ones (two
/// players: green and blue; three or four: green, yellow, blue, red).
Color seatColor(int seat, int playersCount, String? stored) {
  return boardColor(SeatColors.colorOf(seat, playersCount, stored));
}

/// Arabic name of [seatColor].
String seatColorName(int seat, int playersCount, String? stored) {
  return boardColorName(SeatColors.colorOf(seat, playersCount, stored));
}

/// The colour shown for [color] outside the board (lists, dialogs): the
/// board's own colour, so a seat looks the same everywhere.
Color boardColor(LudoPlayerColor color) => matchUiColorFor(color);

/// Arabic name of [color].
String boardColorName(LudoPlayerColor color) {
  return switch (color) {
    LudoPlayerColor.green => 'أخضر',
    LudoPlayerColor.yellow => 'أصفر',
    LudoPlayerColor.blue => 'أزرق',
    LudoPlayerColor.red => 'أحمر',
  };
}

/// Readable text colour on top of [background]. The cut-off sits below
/// the board green (luminance about 0.42, white on it is only about 2:1),
/// so green and yellow get dark text and red and blue keep white.
Color onSeatColor(Color background) {
  return background.computeLuminance() > 0.35 ? Colors.black87 : Colors.white;
}

/// [seat] as a text colour that stays readable on the page: darker in a
/// light theme (the board yellow and green are too pale for text there),
/// lighter in a dark one. Same hue, so it still reads as the seat colour.
Color seatTextColor(Color seat, Brightness brightness) {
  final hsl = HSLColor.fromColor(seat);
  final lightness = brightness == Brightness.light
      ? (hsl.lightness < 0.27 ? hsl.lightness : 0.27)
      : (hsl.lightness > 0.64 ? hsl.lightness : 0.64);
  return hsl.withLightness(lightness).toColor();
}
