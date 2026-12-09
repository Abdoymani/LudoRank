import 'package:flutter/material.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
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

/// The colour shown for [color] outside the board (lists, dialogs).
Color boardColor(LudoPlayerColor color) {
  return switch (color) {
    LudoPlayerColor.green => Colors.green,
    LudoPlayerColor.yellow => Colors.yellow.shade700,
    LudoPlayerColor.blue => Colors.blue,
    LudoPlayerColor.red => Colors.red,
  };
}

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
