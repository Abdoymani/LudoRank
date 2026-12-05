import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import 'package:ludo_rank/core/database/database.dart' as db;
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart';
import 'package:ludo_rank/core/database/status_values.dart';

class TournamentModel extends Tournament {
  const TournamentModel({
    required super.id,
    required super.name,
    required super.status,
    required super.createdAt,
    required super.updatedAt,
    super.gameModes,
    super.notes,
  });

  factory TournamentModel.fromDrift(db.Tournament row) {
    return TournamentModel(
      id: row.id,
      name: row.name,
      status: parseStatus(row.status),
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      gameModes: GameModeSet.decode(row.gameModes),
      notes: Tournament.cleanNotes(row.notes),
    );
  }

  /// Unknown stored values become [TournamentStatus.unknown] instead of
  /// crashing the screen.
  static TournamentStatus parseStatus(String value) {
    final status = TournamentStatusDb.parse(value);
    if (status != TournamentStatus.unknown) return status;
    debugPrint('Unknown tournament status "$value"; shown as unknown.');
    return TournamentStatus.unknown;
  }

  factory TournamentModel.fromEntity(Tournament entity) {
    return TournamentModel(
      id: entity.id,
      name: entity.name,
      status: entity.status,
      createdAt: entity.createdAt,
      updatedAt: entity.updatedAt,
      gameModes: entity.gameModes,
      notes: entity.notes,
    );
  }

  db.TournamentsCompanion toCompanion() {
    if (status == TournamentStatus.unknown) {
      throw StateError('لا يمكن حفظ بطولة حالتها غير معروفة.');
    }

    if (gameModes.isEmpty) {
      throw StateError('البطولة لازم يكون لها نمط لعب واحد على الأقل.');
    }

    return db.TournamentsCompanion(
      id: Value(id),
      name: Value(name),
      status: Value(status.dbValue),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      gameModes: Value(GameModeSet.encode(gameModes)),
      notes: Value(Tournament.cleanNotes(notes)),
    );
  }
}
