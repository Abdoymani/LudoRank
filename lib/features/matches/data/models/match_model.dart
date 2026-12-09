import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import 'package:ludo_rank/core/database/database.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/features/matches/domain/entities/match.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/core/database/status_values.dart';

class MatchModel extends Match {
  const MatchModel({
    required super.id,
    required super.tournamentId,
    super.matchNumber,
    required super.playersCount,
    required super.status,
    required super.createdAt,
    required super.updatedAt,
    super.gameModeId,
    super.limit,
    super.startingSeat,
    super.isFinal,
    super.seatColors,
  });

  factory MatchModel.fromDrift(MatchData row) {
    return MatchModel(
      id: row.id,
      tournamentId: row.tournamentId,
      matchNumber: row.matchNumber,
      //playersCount: 0,  سيتم حسابها من MatchPlayers
      playersCount: row.playersCount,
      status: parseStatus(row.status),
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      gameModeId: row.gameMode,
      limit: MatchLimit(rounds: row.limitRounds, minutes: row.limitMinutes),
      startingSeat: row.startingSeat,
      isFinal: row.isFinal,
      seatColors: row.seatColors,
    );
  }

  /// Unknown stored values become [MatchStatus.unknown] instead of
  /// crashing the whole list.
  static MatchStatus parseStatus(String value) {
    final status = MatchStatusDb.parse(value);
    if (status != MatchStatus.unknown) return status;
    debugPrint('Unknown match status "$value"; shown as unknown.');
    return MatchStatus.unknown;
  }

  factory MatchModel.fromEntity(Match match) {
    return MatchModel(
      id: match.id,
      tournamentId: match.tournamentId,
      matchNumber: match.matchNumber,
      playersCount: match.playersCount,
      status: match.status,
      createdAt: match.createdAt,
      updatedAt: match.updatedAt,
      gameModeId: match.gameModeId,
      limit: match.limit,
      startingSeat: match.startingSeat,
      isFinal: match.isFinal,
      seatColors: match.seatColors,
    );
  }

  MatchesCompanion toCompanion() {
    if (status == MatchStatus.unknown) {
      throw StateError('لا يمكن حفظ مباراة حالتها غير معروفة.');
    }

    return MatchesCompanion(
      id: Value(id),
      tournamentId: Value(tournamentId),
      matchNumber: Value(matchNumber),
      playersCount: Value(playersCount),
      status: Value(status.dbValue),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      gameMode: Value(gameModeId),
      limitRounds: Value(limit.rounds),
      limitMinutes: Value(limit.minutes),
      startingSeat: Value(startingSeat),
      isFinal: Value(isFinal),
      seatColors: Value(seatColors),
    );
  }
}
