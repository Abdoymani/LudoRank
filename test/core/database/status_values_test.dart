import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/core/database/status_values.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart'
    show TournamentStatus;

/// The stored status texts. Changing one needs a migration, so this test
/// fails on purpose if an enum rename would change them.
void main() {
  test('match statuses are stored as these exact texts', () {
    expect(
      {
        for (final s in MatchStatus.values)
          if (s != MatchStatus.unknown) s: s.dbValue,
      },
      {
        MatchStatus.pending: 'pending',
        MatchStatus.playing: 'playing',
        MatchStatus.finished: 'finished',
        MatchStatus.cancelled: 'cancelled',
      },
    );
    expect(() => MatchStatus.unknown.dbValue, throwsStateError);
    expect(MatchStatusDb.parse('finished'), MatchStatus.finished);
    expect(MatchStatusDb.parse('archived'), MatchStatus.unknown);
  });

  test('tournament statuses are stored as these exact texts', () {
    expect(
      {
        for (final s in TournamentStatus.values)
          if (s != TournamentStatus.unknown) s: s.dbValue,
      },
      {
        TournamentStatus.draft: 'draft',
        TournamentStatus.ready: 'ready',
        TournamentStatus.running: 'running',
        TournamentStatus.finished: 'finished',
        TournamentStatus.cancelled: 'cancelled',
      },
    );
    expect(() => TournamentStatus.unknown.dbValue, throwsStateError);
    expect(TournamentStatusDb.parse('running'), TournamentStatus.running);
    expect(TournamentStatusDb.parse(''), TournamentStatus.unknown);
  });

  test('a counted match is one that was not cancelled', () {
    expect(countedMatchSql(), "m.status != 'cancelled'");
    expect(countedMatchSql('x'), "x.status != 'cancelled'");
  });
}
