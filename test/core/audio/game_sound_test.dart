import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/core/audio/game_sound.dart';

void main() {
  test('the step tick is loud enough to hear on every square', () {
    expect(GameSound.step.volume, greaterThanOrEqualTo(0.8));
  });
}
