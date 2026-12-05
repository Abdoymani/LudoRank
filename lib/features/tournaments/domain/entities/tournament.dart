import 'package:equatable/equatable.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';

enum TournamentStatus {
  draft,
  ready,
  running,
  finished,
  cancelled,

  /// Read-only placeholder for a stored status this app version does not
  /// know. It is never written: every write path rejects it, so the
  /// original value stays in the database.
  unknown,
}

class Tournament extends Equatable {
  /// Input limit for the tournament name field.
  static const int maxNameLength = 30;

  /// Input limit for the organiser's notes.
  static const int maxNotesLength = 500;

  final String id;

  final String name;

  final TournamentStatus status;

  final DateTime createdAt;

  final DateTime updatedAt;

  /// The game modes matches of this tournament may use (never empty).
  /// One mode: every match uses it. Several: each match picks one.
  final Set<GameMode> gameModes;

  /// The organiser's free notes, or null when there are none. Never an
  /// empty or untrimmed string once read back (see [cleanNotes]).
  final String? notes;

  const Tournament({
    required this.id,
    required this.name,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.gameModes = const {GameMode.fast},
    this.notes,
  });

  /// Trimmed notes, or null when they are empty.
  static String? cleanNotes(String? notes) {
    final trimmed = notes?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  /// The only allowed mode, or null when a match must pick one.
  GameMode? get singleGameMode =>
      gameModes.length == 1 ? gameModes.first : null;

  Tournament copyWith({
    String? id,
    String? name,
    TournamentStatus? status,
    DateTime? createdAt,
    DateTime? updatedAt,
    Set<GameMode>? gameModes,
  }) {
    return Tournament(
      id: id ?? this.id,
      name: name ?? this.name,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      gameModes: gameModes ?? this.gameModes,
      notes: notes,
    );
  }

  /// A copy with [notes] (cleaned; null or blank clears them).
  Tournament withNotes(String? notes, {DateTime? updatedAt}) {
    return Tournament(
      id: id,
      name: name,
      status: status,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      gameModes: gameModes,
      notes: cleanNotes(notes),
    );
  }

  @override
  List<Object?> get props => [
    id,
    name,
    status,
    createdAt,
    updatedAt,
    gameModes,
    notes,
  ];
}

/// How many players joined a tournament and how many matches it has
/// (cancelled ones included, like the tournament details page).
class TournamentCounts extends Equatable {
  final int players;
  final int matches;

  const TournamentCounts({required this.players, required this.matches});

  static const TournamentCounts zero = TournamentCounts(players: 0, matches: 0);

  @override
  List<Object?> get props => [players, matches];
}
