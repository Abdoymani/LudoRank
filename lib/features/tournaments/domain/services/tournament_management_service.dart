import 'package:ludo_rank/core/errors/user_facing_error.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart';
import 'package:ludo_rank/features/tournaments/domain/services/tournament_lifecycle_service.dart';

/// What the organiser may still change in a tournament.
class TournamentPermissions {
  final bool canRename;
  final bool canEditModes;
  final bool canCancel;
  final bool canDelete;

  const TournamentPermissions({
    required this.canRename,
    required this.canEditModes,
    required this.canCancel,
    required this.canDelete,
  });

  static const none = TournamentPermissions(
    canRename: false,
    canEditModes: false,
    canCancel: false,
    canDelete: false,
  );

  /// The rules, from the tournament's status and how many matches it has
  /// that were not cancelled (a cancelled match never counts).
  factory TournamentPermissions.of(TournamentStatus status, int matches) {
    if (status == TournamentStatus.unknown) return none;
    final open = TournamentStatusTransitions.isOpen(status);
    return TournamentPermissions(
      canRename: true,
      canEditModes: open && matches == 0,
      canCancel: open,
      canDelete: matches == 0,
    );
  }
}

/// Renaming, editing, cancelling and deleting tournaments, and removing
/// players who never played. Every change that touches more than one
/// table runs in one transaction, and every refusal is a
/// [UserFacingError] with an Arabic message.
abstract interface class TournamentManagementService {
  Future<TournamentPermissions> permissions(String tournamentId);

  Future<Tournament> rename(String tournamentId, String name);

  /// Saves the organiser's notes (trimmed; blank clears them). Allowed in
  /// every status, finished and cancelled included: it is only a note.
  Future<Tournament> updateNotes(String tournamentId, String? notes);

  /// Only before the first match: matches keep the mode they were made in.
  Future<Tournament> updateGameModes(String tournamentId, Set<GameMode> modes);

  /// Cancels the tournament and every match of it that has not finished.
  /// Finished matches and their points stay as they are.
  Future<Tournament> cancel(String tournamentId);

  /// Deletes a tournament that never had a match that counts (its player
  /// list and its cancelled matches go with it).
  Future<void> delete(String tournamentId);

  /// Ids of the tournament's players who have a match in it that was not
  /// cancelled (they cannot be removed).
  Future<Set<String>> playersWithMatches(String tournamentId);

  /// Takes a player out of an open tournament they never played in.
  Future<void> removePlayer(String tournamentId, String playerId);

  /// Players who appear in at least one match that was not cancelled:
  /// they cannot be deleted.
  Future<Set<String>> playersInAnyMatch();

  /// Players in the player list of a finished tournament: deleting them
  /// would change it, so they cannot be deleted (archive them instead).
  Future<Set<String>> playersInFinishedTournaments();

  /// Players who cannot be deleted: [playersInAnyMatch] and
  /// [playersInFinishedTournaments] together. The one rule the players
  /// list and [deletePlayer] both follow.
  Future<Set<String>> undeletablePlayers();

  /// Deletes a player who never played a match that counts and is not in a
  /// finished tournament, and takes them out of every tournament they
  /// joined. In their cancelled matches only their own rows go: the match
  /// stays in the history for the others (cancelled matches stay stored,
  /// 01 §15) with its original player count; a cancelled match left with
  /// nobody is deleted.
  Future<void> deletePlayer(String playerId);
}
