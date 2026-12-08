import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';

/// Which board colour each seat of a match plays: the one place this rule
/// is written (the match service deals it to the board, every list and
/// dialog shows it).
///
/// Stored on the match as colour names in seat order ("yellow,red"), or
/// null for the default colours. Only a 2-player match can choose today:
/// one of [twoPlayerPairs]. Both pairs are opposite corners, so the two
/// players sit on opposite sides of the phone; seat 1 gets the colour in
/// the row above the board, like green in the default pair.
abstract final class SeatColors {
  /// Green and blue (the default), or yellow and red.
  static const List<List<LudoPlayerColor>> twoPlayerPairs = [
    [LudoPlayerColor.green, LudoPlayerColor.blue],
    [LudoPlayerColor.yellow, LudoPlayerColor.red],
  ];

  /// The colours of seats 1..[playersCount] when the match chose none.
  static List<LudoPlayerColor> defaults(int playersCount) {
    if (playersCount == 2) return twoPlayerPairs.first;
    return const [
      LudoPlayerColor.green,
      LudoPlayerColor.yellow,
      LudoPlayerColor.blue,
      LudoPlayerColor.red,
    ].take(playersCount).toList(growable: false);
  }

  /// The stored value for [colors]: null when they are the default.
  /// Throws [ArgumentError] when the match may not play them.
  static String? encode(List<LudoPlayerColor> colors, int playersCount) {
    if (!isAllowed(colors, playersCount)) {
      throw ArgumentError('ألوان المقاعد غير مسموحة: $colors');
    }
    if (_same(colors, defaults(playersCount))) return null;
    return colors.map((color) => color.name).join(',');
  }

  /// The colours of seats 1..[playersCount] for a stored value, or null
  /// when the value is not one this app can play (from a newer version or
  /// damaged): such a match cannot be started.
  static List<LudoPlayerColor>? decode(String? stored, int playersCount) {
    if (stored == null) return defaults(playersCount);
    final colors = <LudoPlayerColor>[];
    for (final name in stored.split(',')) {
      final color = LudoPlayerColor.values
          .where((value) => value.name == name.trim())
          .firstOrNull;
      if (color == null) return null;
      colors.add(color);
    }
    return isAllowed(colors, playersCount) ? colors : null;
  }

  /// Whether a match of [playersCount] may play [colors] in seat order.
  static bool isAllowed(List<LudoPlayerColor> colors, int playersCount) {
    if (playersCount == 2) {
      return twoPlayerPairs.any((pair) => _same(pair, colors));
    }
    return _same(colors, defaults(playersCount));
  }

  /// The colour of [seat] (1-based) for a stored value. Falls back to the
  /// default colours when the value cannot be read, so lists never crash.
  static LudoPlayerColor colorOf(int seat, int playersCount, String? stored) {
    final colors = decode(stored, playersCount) ?? defaults(playersCount);
    if (seat < 1 || seat > colors.length) {
      throw ArgumentError('المقعد $seat خارج المدى.');
    }
    return colors[seat - 1];
  }

  static bool _same(List<LudoPlayerColor> a, List<LudoPlayerColor> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
