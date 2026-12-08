import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/progress_ranking.dart';

void main() {
  const all = ['a', 'b', 'bot-1', 'bot-2'];

  test('a normal end: nobody is ranked by progress', () {
    expect(
      rankedByProgress(
        playerIds: all,
        finished: {'a', 'b', 'bot-1'},
        withdrawn: {},
        endedByLimit: false,
      ),
      isEmpty,
    );
  });

  test('the length limit: everyone still unranked', () {
    expect(
      rankedByProgress(
        playerIds: all,
        finished: {'a'},
        withdrawn: {'b'},
        endedByLimit: true,
      ),
      {'bot-1', 'bot-2'},
    );
  });

  test('the last person withdrew: the computer players left', () {
    expect(
      rankedByProgress(
        playerIds: all,
        finished: {'a'},
        withdrawn: {'b'},
        endedByLimit: false,
      ),
      {'bot-1', 'bot-2'},
    );
  });

  test('one player left after withdrawals is simply last, not by progress', () {
    expect(
      rankedByProgress(
        playerIds: all,
        finished: {'a', 'bot-1'},
        withdrawn: {'b'},
        endedByLimit: false,
      ),
      isEmpty,
    );
  });
}
