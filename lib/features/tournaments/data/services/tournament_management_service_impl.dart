import 'package:characters/characters.dart';
import 'package:drift/drift.dart';

import 'package:ludo_rank/core/database/database.dart' hide Tournament;
import 'package:ludo_rank/core/errors/user_facing_error.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/tournaments/data/models/tournament_model.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart';
import 'package:ludo_rank/features/tournaments/domain/services/tournament_lifecycle_service.dart';
import 'package:ludo_rank/core/database/status_values.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';

import 'package:ludo_rank/features/tournaments/domain/services/tournament_management_service.dart';

/// Renaming, editing, cancelling and deleting tournaments, and removing
/// players who never played. Every change that touches more than one
/// table runs in one transaction, and every refusal is a
/// [UserFacingError] with an Arabic message.
class TournamentManagementServiceImpl implements TournamentManagementService {
  final AppDatabase _db;
  final DateTime Function() _now;

  TournamentManagementServiceImpl(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  Future<Tournament> _load(String id) async {
    final row = await (_db.select(
      _db.tournaments,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (row == null) throw UserFacingError('البطولة دي مش موجودة.');
    return TournamentModel.fromDrift(row);
  }

  Future<int> _matchCount(String tournamentId) async {
    final count = _db.matches.id.count();
    final row =
        await (_db.selectOnly(_db.matches)
              ..addColumns([count])
              ..where(
                _db.matches.tournamentId.equals(tournamentId) &
                    _db.matches.status
                        .equals(MatchStatus.cancelled.dbValue)
                        .not(),
              ))
            .getSingle();
    return row.read(count) ?? 0;
  }

  /// Deletes the given matches with their players, stats and actions.
  Future<void> _deleteMatches(List<String> matchIds) async {
    if (matchIds.isEmpty) return;
    await (_db.delete(
      _db.matchActions,
    )..where((t) => t.matchId.isIn(matchIds))).go();
    await (_db.delete(
      _db.matchPlayerStats,
    )..where((t) => t.matchId.isIn(matchIds))).go();
    await (_db.delete(
      _db.matchPlayers,
    )..where((t) => t.matchId.isIn(matchIds))).go();
    await (_db.delete(_db.matches)..where((t) => t.id.isIn(matchIds))).go();
  }

  @override
  Future<TournamentPermissions> permissions(String tournamentId) async {
    final tournament = await _load(tournamentId);
    return TournamentPermissions.of(
      tournament.status,
      await _matchCount(tournamentId),
    );
  }

  Future<void> _write(Tournament tournament) {
    return (_db.update(_db.tournaments)
          ..where((t) => t.id.equals(tournament.id)))
        .write(TournamentModel.fromEntity(tournament).toCompanion());
  }

  @override
  Future<Tournament> rename(String tournamentId, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw UserFacingError('اكتب اسم البطولة.');
    if (trimmed.length > Tournament.maxNameLength) {
      throw UserFacingError(
        'الاسم طويل، أقصى حاجة ${Tournament.maxNameLength} حرف.',
      );
    }

    final tournament = await _load(tournamentId);
    if (!TournamentPermissions.of(tournament.status, 0).canRename) {
      throw UserFacingError('مينفعش تعدّل البطولة دي.');
    }

    final updated = tournament.copyWith(name: trimmed, updatedAt: _now());
    await _write(updated);
    return updated;
  }

  /// Saves the organiser's notes (trimmed; blank clears them). Allowed in
  /// every status, finished and cancelled included: it is only a note.
  @override
  Future<Tournament> updateNotes(String tournamentId, String? notes) async {
    final cleaned = Tournament.cleanNotes(notes);
    // Counted like the text field counts: what the user sees as one
    // character (an emoji or a letter with its tashkeel).
    if (cleaned != null &&
        cleaned.characters.length > Tournament.maxNotesLength) {
      throw UserFacingError(
        'الملاحظات طويلة، أقصى حاجة ${Tournament.maxNotesLength} حرف.',
      );
    }

    final tournament = await _load(tournamentId);
    if (tournament.status == TournamentStatus.unknown) {
      throw UserFacingError('مينفعش تعدّل البطولة دي.');
    }
    if (cleaned == tournament.notes) return tournament;

    final updated = tournament.withNotes(cleaned, updatedAt: _now());
    await _write(updated);
    return updated;
  }

  /// Only before the first match: matches keep the mode they were made in.
  @override
  Future<Tournament> updateGameModes(String tournamentId, Set<GameMode> modes) {
    if (modes.isEmpty) {
      throw UserFacingError('اختار نمط واحد على الأقل.');
    }
    return _db.transaction(() async {
      final tournament = await _load(tournamentId);
      final allowed = TournamentPermissions.of(
        tournament.status,
        await _matchCount(tournamentId),
      );
      if (!allowed.canEditModes) {
        throw UserFacingError(
          'الأنماط بتتعدّل قبل أول مباراة بس، عشان المباريات اللي اتعملت '
          'تفضل بنمطها.',
        );
      }
      final updated = tournament.copyWith(
        gameModes: GameModeSet.sorted(modes),
        updatedAt: _now(),
      );
      await _write(updated);
      return updated;
    });
  }

  /// Cancels the tournament and every match of it that has not finished.
  /// Finished matches and their points stay as they are.
  @override
  Future<Tournament> cancel(String tournamentId) {
    return _db.transaction(() async {
      final tournament = await _load(tournamentId);
      if (!TournamentStatusTransitions.canTransition(
        tournament.status,
        TournamentStatus.cancelled,
      )) {
        throw UserFacingError('البطولة دي خلصت أو اتلغت قبل كده.');
      }

      final now = _now();
      final open =
          _db.matches.tournamentId.equals(tournamentId) &
          _db.matches.status.isIn([
            MatchStatus.pending.dbValue,
            MatchStatus.playing.dbValue,
          ]);
      // Like CancelMatch: neither a board nor a recording stays.
      final openIds = _db.selectOnly(_db.matches)
        ..addColumns([_db.matches.id])
        ..where(open);
      await (_db.delete(
        _db.matchActions,
      )..where((a) => a.matchId.isInQuery(openIds))).go();
      await (_db.update(_db.matches)..where((_) => open)).write(
        MatchesCompanion(
          status: Value(MatchStatus.cancelled.dbValue),
          gameStateJson: const Value(null),
          initialStateJson: const Value(null),
          engineVersion: const Value(null),
          updatedAt: Value(now),
        ),
      );

      final updated = tournament.copyWith(
        status: TournamentStatus.cancelled,
        updatedAt: now,
      );
      await _write(updated);
      return updated;
    });
  }

  /// Deletes a tournament that never had a match that counts (its player
  /// list and its cancelled matches go with it).
  @override
  Future<void> delete(String tournamentId) {
    return _db.transaction(() async {
      final tournament = await _load(tournamentId);
      final allowed = TournamentPermissions.of(
        tournament.status,
        await _matchCount(tournamentId),
      );
      if (!allowed.canDelete) {
        throw UserFacingError(
          'البطولة دي فيها مباريات، فمينفعش تتمسح. تقدر تلغيها بدل كده.',
        );
      }
      final cancelled =
          await (_db.selectOnly(_db.matches)
                ..addColumns([_db.matches.id])
                ..where(_db.matches.tournamentId.equals(tournamentId)))
              .map((row) => row.read(_db.matches.id)!)
              .get();
      await _deleteMatches(cancelled);
      await (_db.delete(
        _db.tournamentPlayers,
      )..where((t) => t.tournamentId.equals(tournamentId))).go();
      await (_db.delete(
        _db.tournamentTeams,
      )..where((t) => t.tournamentId.equals(tournamentId))).go();
      await (_db.delete(
        _db.tournaments,
      )..where((t) => t.id.equals(tournamentId))).go();
    });
  }

  /// Ids of the tournament's players who have a match in it that was not
  /// cancelled (they cannot be removed).
  @override
  Future<Set<String>> playersWithMatches(String tournamentId) async {
    final rows = await _db
        .customSelect(
          'SELECT DISTINCT mp.player_id AS id FROM match_players mp '
          'JOIN matches m ON m.id = mp.match_id '
          'WHERE m.tournament_id = ? AND ${countedMatchSql()}',
          variables: [Variable<String>(tournamentId)],
          readsFrom: {_db.matchPlayers, _db.matches},
        )
        .get();
    return {for (final row in rows) row.read<String>('id')};
  }

  /// Takes a player out of an open tournament they never played in.
  @override
  Future<void> removePlayer(String tournamentId, String playerId) {
    return _db.transaction(() async {
      final tournament = await _load(tournamentId);
      if (!TournamentStatusTransitions.isOpen(tournament.status)) {
        throw UserFacingError('البطولة مقفولة، مينفعش تغيّر لاعبينها.');
      }
      if ((await playersWithMatches(tournamentId)).contains(playerId)) {
        throw UserFacingError(
          'اللاعب ده لعب في البطولة (أو عنده مباراة لسه ما خلصتش)، '
          'فمينفعش يتشال.',
        );
      }
      await (_db.delete(_db.tournamentPlayers)..where(
            (t) =>
                t.tournamentId.equals(tournamentId) &
                t.playerId.equals(playerId),
          ))
          .go();
    });
  }

  /// Why [playerId] cannot be deleted (the message shown), or null when
  /// they can: they have a match that was not cancelled, or they are in
  /// the player list of a finished tournament (deleting them would change
  /// it).
  Future<String?> _whyUndeletable(String playerId) async {
    final played = await _db
        .customSelect(
          'SELECT 1 FROM match_players mp '
          'JOIN matches m ON m.id = mp.match_id '
          'WHERE mp.player_id = ? AND ${countedMatchSql()} LIMIT 1',
          variables: [Variable.withString(playerId)],
          readsFrom: {_db.matchPlayers, _db.matches},
        )
        .get();
    if (played.isNotEmpty) {
      return 'اللاعب ده ليه مباريات متسجلة، فمينفعش يتمسح عشان النتايج '
          'ما تبوظش. لو مش عايزه يظهر، أرشفه.';
    }
    final inFinished = await _db
        .customSelect(
          'SELECT 1 FROM tournament_players tp '
          'JOIN tournaments t ON t.id = tp.tournament_id '
          'WHERE tp.player_id = ? AND t.status = ? LIMIT 1',
          variables: [
            Variable.withString(playerId),
            Variable.withString(TournamentStatus.finished.dbValue),
          ],
          readsFrom: {_db.tournamentPlayers, _db.tournaments},
        )
        .get();
    if (inFinished.isNotEmpty) {
      return 'اللاعب ده في بطولة خلصت، ومسحه هيغيّرها. لو مش عايزه يظهر، '
          'أرشفه.';
    }
    return null;
  }

  @override
  Future<bool> canDeletePlayer(String playerId) async =>
      await _whyUndeletable(playerId) == null;

  /// Deletes a player who never played a match that counts and is not in a
  /// finished tournament, and takes them out of every tournament they
  /// joined. In their cancelled matches only their own rows go: the match
  /// stays in the history for the others (cancelled matches stay stored,
  /// 01 §15) and keeps its original player count, so its card can say a
  /// player was deleted (decision 08, 2026-12-06). A cancelled match left
  /// with nobody is deleted with its last player.
  @override
  Future<void> deletePlayer(String playerId) {
    return _db.transaction(() async {
      final why = await _whyUndeletable(playerId);
      if (why != null) throw UserFacingError(why);
      final matchRows =
          await (_db.selectOnly(_db.matchPlayers)
                ..addColumns([_db.matchPlayers.matchId])
                ..where(_db.matchPlayers.playerId.equals(playerId)))
              .get();
      final matchIds = {
        for (final row in matchRows) row.read(_db.matchPlayers.matchId)!,
      };
      await (_db.delete(
        _db.matchPlayerStats,
      )..where((t) => t.playerId.equals(playerId))).go();
      await (_db.delete(
        _db.matchPlayers,
      )..where((t) => t.playerId.equals(playerId))).go();
      if (matchIds.isNotEmpty) {
        // No saved board that still names them (cancelling clears it
        // already; this covers older data), and no recording that starts
        // from such a board.
        await (_db.update(
          _db.matches,
        )..where((m) => m.id.isIn(matchIds))).write(
          const MatchesCompanion(
            gameStateJson: Value(null),
            initialStateJson: Value(null),
            engineVersion: Value(null),
          ),
        );
        await (_db.delete(
          _db.matchActions,
        )..where((t) => t.matchId.isIn(matchIds))).go();
      }
      await _dropEmptyCancelledMatches();
      await (_db.delete(
        _db.tournamentPlayers,
      )..where((t) => t.playerId.equals(playerId))).go();
      await (_db.delete(_db.players)..where((t) => t.id.equals(playerId))).go();
    });
  }

  /// Deletes every cancelled match with nobody left in it: it has nothing
  /// to show. Run after a player is deleted, so it takes the match whose
  /// last player that was, and also any such match left by older versions
  /// (outside finished tournaments: those never change).
  Future<void> _dropEmptyCancelledMatches() async {
    final empty = await _db
        .customSelect(
          'SELECT m.id AS id FROM matches m '
          'JOIN tournaments t ON t.id = m.tournament_id '
          'WHERE m.status = ? AND t.status != ? AND NOT EXISTS '
          '(SELECT 1 FROM match_players mp WHERE mp.match_id = m.id)',
          variables: [
            Variable.withString(MatchStatus.cancelled.dbValue),
            Variable.withString(TournamentStatus.finished.dbValue),
          ],
          readsFrom: {_db.matches, _db.matchPlayers, _db.tournaments},
        )
        .get();
    await _deleteMatches([for (final row in empty) row.read<String>('id')]);
  }
}
