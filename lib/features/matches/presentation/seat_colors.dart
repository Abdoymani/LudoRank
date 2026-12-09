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

/// Readable text colour on top of [background].
Color onSeatColor(Color background) {
  return background.computeLuminance() > 0.5 ? Colors.black87 : Colors.white;
}
