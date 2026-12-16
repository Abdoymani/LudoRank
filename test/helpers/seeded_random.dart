import 'dart:math';

/// A seeded [Random] whose numbers are fixed by this file, not by the Dart
/// SDK (`Random(seed)` may change between SDK versions). The engine
/// fingerprints and the match screen scripts use it, so a Flutter upgrade
/// cannot change them.
///
/// SplitMix64 (Steele, Lea, Flood 2014), on the VM's 64-bit ints.
class SeededRandom implements Random {
  int _state;

  SeededRandom(int seed) : _state = seed;

  int _next() {
    _state = _state + 0x9E3779B97F4A7C15;
    var z = _state;
    z = (z ^ (z >>> 30)) * 0xBF58476D1CE4E5B9;
    z = (z ^ (z >>> 27)) * 0x94D049BB133111EB;
    return z ^ (z >>> 31);
  }

  @override
  int nextInt(int max) {
    if (max <= 0) throw RangeError.range(max, 1, null, 'max');
    return (_next() >>> 1) % max;
  }

  @override
  bool nextBool() => _next() < 0;

  @override
  double nextDouble() => (_next() >>> 11) / (1 << 53);
}
