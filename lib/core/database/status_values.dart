import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart'
    show TournamentStatus;

/// The text stored in `matches.status`. Written out by hand so renaming an
/// enum value can never change what is stored (a rename would need a
/// migration). Past migrations keep their own literals on purpose.
extension MatchStatusDb on MatchStatus {
  String get dbValue => switch (this) {
    MatchStatus.pending => 'pending',
    MatchStatus.playing => 'playing',
    MatchStatus.finished => 'finished',
    MatchStatus.cancelled => 'cancelled',
    MatchStatus.unknown => throw StateError('unknown is never written'),
  };

  /// [value] as stored; anything else is [MatchStatus.unknown].
  static MatchStatus parse(String value) {
    for (final status in MatchStatus.values) {
      if (status != MatchStatus.unknown && status.dbValue == value) {
        return status;
      }
    }
    return MatchStatus.unknown;
  }
}

/// The text stored in `tournaments.status` (see [MatchStatusDb]).
extension TournamentStatusDb on TournamentStatus {
  String get dbValue => switch (this) {
    TournamentStatus.draft => 'draft',
    TournamentStatus.ready => 'ready',
    TournamentStatus.running => 'running',
    TournamentStatus.finished => 'finished',
    TournamentStatus.cancelled => 'cancelled',
    TournamentStatus.unknown => throw StateError('unknown is never written'),
  };

  /// [value] as stored; anything else is [TournamentStatus.unknown].
  static TournamentStatus parse(String value) {
    for (final status in TournamentStatus.values) {
      if (status != TournamentStatus.unknown && status.dbValue == value) {
        return status;
      }
    }
    return TournamentStatus.unknown;
  }
}

/// SQL condition on a matches table aliased [alias]: the match counts
/// (it was not cancelled).
String countedMatchSql([String alias = 'm']) =>
    "$alias.status != '${MatchStatus.cancelled.dbValue}'";
