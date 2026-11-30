import 'dart:math';

/// Seat draw ("قرعة المقاعد"): returns [players] in a random seat order,
/// index 0 being seat 1.
///
/// The draw decides colours; who plays first is chosen separately
/// ([drawStartingSeat], or tapped by hand). The app passes
/// `Random.secure()`; tests pass a seeded one.
List<T> drawSeats<T>(Iterable<T> players, Random random) {
  return players.toList()..shuffle(random);
}

/// A random seat (1..[playersCount]) to play first. Drawn once when the
/// match is made and saved with it, so a resumed match keeps it.
int drawStartingSeat(int playersCount, Random random) {
  if (playersCount < 1) {
    throw ArgumentError.value(playersCount, 'playersCount');
  }
  return random.nextInt(playersCount) + 1;
}
