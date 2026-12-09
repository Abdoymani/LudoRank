import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_rules.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_summary.dart';

void main() {
  String encode({GameRules? rules}) => MatchSummary.encode(
    record: const MatchRecord(rounds: 7, turns: 20, playSeconds: 90),
    limit: MatchLimit.none,
    endedByLimit: false,
    rules: rules,
  );

  test('the rules survive the log codec', () {
    for (final rules in [
      for (final mode in GameMode.values) mode.rules,
      GameRules.hunterV1,
    ]) {
      final summary = MatchSummary.decode(encode(rules: rules));
      expect(summary.rules, rules);
      expect(summary.rounds, 7);
    }
  });

  test('an old log without rules still reads, with null rules', () {
    final summary = MatchSummary.decode(encode());
    expect(summary.rules, isNull);
    expect(summary.turns, 20);
  });

  test('bad rules never wipe the rest of the log', () {
    final data =
        jsonDecode(encode(rules: GameRules.hunter)) as Map<String, dynamic>;
    data['rules'] = {'startTokensOut': 'x'};
    final summary = MatchSummary.decode(jsonEncode(data));
    expect(summary.rules, isNull);
    expect(summary.rounds, 7);
    expect(summary.playSeconds, 90);
  });
}
