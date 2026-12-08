import 'package:equatable/equatable.dart';

import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';

import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';

import 'match_status.dart';
import 'seat_colors.dart';

class Match extends Equatable {
  final String id;

  /// البطولة التى تنتمى إليها المباراة
  final String tournamentId;

  /// رقم المباراة داخل البطولة (1, 2, 3, ...).
  ///
  /// 0 يعنى "لم يُحدد بعد"، ويتم تعيين الرقم التالى تلقائيًا عند الحفظ.
  final int matchNumber;

  /// عدد اللاعبين فى المباراة
  /// (2 أو 3 أو 4)
  final int playersCount;

  /// حالة المباراة
  final MatchStatus status;

  final DateTime createdAt;
  final DateTime updatedAt;

  /// The stored GameMode id (kept as text so an id from a newer app
  /// version survives a save).
  final String gameModeId;

  /// The match's game mode, or null when [gameModeId] is unknown to this
  /// app version (such a match cannot be started here).
  GameMode? get gameMode => GameMode.fromId(gameModeId);

  /// Optional length limit (none by default).
  final MatchLimit limit;

  /// The seat that plays the first turn (1 = the old fixed rule).
  /// Chosen, or drawn at random, when the match is made and never changed
  /// afterwards.
  final int startingSeat;

  /// The tournament's final (see [Matches.isFinal]): its points are not
  /// added to the standings and its winner is the champion.
  final bool isFinal;

  /// The board colour of each seat, as stored (see [SeatColors]); null =
  /// the default colours.
  final String? seatColors;

  /// The board colour [seat] plays in this match.
  LudoPlayerColor colorOfSeat(int seat) =>
      SeatColors.colorOf(seat, playersCount, seatColors);

  const Match({
    required this.id,
    required this.tournamentId,
    this.matchNumber = 0,
    required this.playersCount,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.gameModeId = 'fast',
    this.limit = MatchLimit.none,
    this.startingSeat = 1,
    this.isFinal = false,
    this.seatColors,
  });

  Match copyWith({
    String? id,
    String? tournamentId,
    int? matchNumber,
    int? playersCount,
    MatchStatus? status,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? gameModeId,
    MatchLimit? limit,
    int? startingSeat,
    bool? isFinal,
    String? seatColors,
  }) {
    return Match(
      id: id ?? this.id,
      tournamentId: tournamentId ?? this.tournamentId,
      matchNumber: matchNumber ?? this.matchNumber,
      playersCount: playersCount ?? this.playersCount,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      gameModeId: gameModeId ?? this.gameModeId,
      limit: limit ?? this.limit,
      startingSeat: startingSeat ?? this.startingSeat,
      isFinal: isFinal ?? this.isFinal,
      seatColors: seatColors ?? this.seatColors,
    );
  }

  @override
  List<Object?> get props => [
    id,
    tournamentId,
    matchNumber,
    playersCount,
    status,
    createdAt,
    updatedAt,
    gameModeId,
    limit,
    startingSeat,
    isFinal,
    seatColors,
  ];
}
