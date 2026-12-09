import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';

/// Which board colour each seat of a match plays: the one place this rule
/// is written (the match service deals it to the board, every list and
/// dialog shows it).
///
/// Stored on the match as colour names in seat order ("yellow,red"), or
/// null for the default colours. A 2-player match picks one of
/// [twoPlayerPairs]: both are opposite corners, so the two players sit on
/// opposite sides of the phone; seat 1 gets the colour in the row above
/// the board, like green in the default pair. A 3-player match picks the
/// colour that sits out ([threePlayerSets]); the other three keep their
/// order around the board. A 4-player match plays all four.
abstract final class SeatColors {
  /// Green and blue (the default), or yellow and red.
  static const List<List<LudoPlayerColor>> twoPlayerPairs = [
    [LudoPlayerColor.green, LudoPlayerColor.blue],
    [LudoPlayerColor.yellow, LudoPlayerColor.red],
  ];

  /// Three players: red sits out (the default), then blue, yellow, green.
  static const List<List<LudoPlayerColor>> threePlayerSets = [
    [LudoPlayerColor.green, LudoPlayerColor.yellow, LudoPlayerColor.blue],
    [LudoPlayerColor.green, LudoPlayerColor.yellow, LudoPlayerColor.red],
    [LudoPlayerColor.green, LudoPlayerColor.blue, LudoPlayerColor.red],
    [LudoPlayerColor.yellow, LudoPlayerColor.blue, LudoPlayerColor.red],
  ];

  static const List<LudoPlayerColor> _all = [
    LudoPlayerColor.green,
    LudoPlayerColor.yellow,
    LudoPlayerColor.blue,
    LudoPlayerColor.red,
  ];

  /// The colour sets a match of [playersCount] may pick from, the default
  /// first. Empty for a count no match can have.
  static List<List<LudoPlayerColor>> choices(int playersCount) {
    return switch (playersCount) {
      2 => twoPlayerPairs,
      3 => threePlayerSets,
      4 => const [_all],
      _ => const [],
    };
  }

  /// The colour that sits out of a 3-player [colors], or null.
  static LudoPlayerColor? sittingOut(List<LudoPlayerColor> colors) {
    if (colors.length != 3) return null;
    return _all.firstWhere((color) => !colors.contains(color));
  }

  /// The colours of seats 1..[playersCount] when the match chose none.
  static List<LudoPlayerColor> defaults(int playersCount) {
    final options = choices(playersCount);
    if (options.isNotEmpty) return options.first;
    return _all.take(playersCount.clamp(0, 4)).toList(growable: false);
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
    return choices(playersCount).any((choice) => _same(choice, colors));
  }

  /// The colour of [seat] (1-based) for a stored value. Falls back to the
  /// default colours when the value cannot be read, and to the board order
  /// for a seat past the count (an old match repaired by a migration can
  /// keep seats 1 and 4 with a count of 2), so lists never crash.
  static LudoPlayerColor colorOf(int seat, int playersCount, String? stored) {
    final colors = decode(stored, playersCount) ?? defaults(playersCount);
    if (seat >= 1 && seat <= colors.length) return colors[seat - 1];
    return _all[(seat - 1) % _all.length];
  }

  static bool _same(List<LudoPlayerColor> a, List<LudoPlayerColor> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
