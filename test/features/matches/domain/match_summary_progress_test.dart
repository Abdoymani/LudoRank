import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_summary.dart';

MatchSummary _summary(List<MatchEvent> events, {bool endedByLimit = false}) =>
    MatchSummary(
      rounds: 3,
      turns: 9,
      playSeconds: 0,
      endedByLimit: endedByLimit,
      limit: MatchLimit.none,
      events: events,
      tallies: const {},
    );

MatchEvent _e(MatchEventType type, String id) =>
    MatchEvent(type: type, turn: 1, playerId: id);

void main() {
  const players = ['p', 'bot-1', 'bot-2'];

  test('the computer players are ranked by progress after the last person '
      'withdrew', () {
    final s = _summary([_e(MatchEventType.withdrew, 'p')]);
    expect(s.rankedByProgress('bot-1', players), isTrue);
    expect(s.rankedByProgress('bot-2', players), isTrue);
    expect(s.rankedByProgress('p', players), isFalse);
  });

  test('a normal end after a withdrawal ranks nobody by progress', () {
    final s = _summary([
      _e(MatchEventType.withdrew, 'p'),
      _e(MatchEventType.playerFinished, 'bot-1'),
    ]);
    expect(s.rankedByProgress('bot-2', players), isFalse);
  });

  test('the limit ranks everyone unfinished by progress', () {
    final s = _summary([
      _e(MatchEventType.playerFinished, 'bot-1'),
    ], endedByLimit: true);
    expect(s.rankedByProgress('p', players), isTrue);
    expect(s.rankedByProgress('bot-1', players), isFalse);
  });
}
