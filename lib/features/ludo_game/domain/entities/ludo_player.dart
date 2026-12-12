import 'package:equatable/equatable.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_token.dart';

class LudoPlayer extends Equatable {
  final String id;

  /// الـ playerId الأصلي من LudoRank
  final String playerId;

  /// اسم اللاعب للعرض
  final String name;

  /// لون اللاعب داخل اللعبة
  final LudoPlayerColor color;

  /// ترتيب اللاعب في المباراة
  final int seat;

  /// الـ tokens الخاصة باللاعب
  final List<LudoToken> tokens;

  /// Captures that count toward the home locks, kept between 0 and the
  /// match rules' captureCap (GameRules.clampCaptures). Whether a lock is
  /// open depends on the rules: use LudoGameState.homeLaneOpenFor /
  /// finishOpenFor, never this number alone.
  final int captureCount;

  /// A computer player (it never withdraws, and a match where only
  /// computers are left ends). Set when the match is made and when a saved
  /// match is read; never written to the saved JSON.
  final bool isBot;

  const LudoPlayer({
    required this.id,
    required this.playerId,
    required this.name,
    required this.color,
    required this.seat,
    required this.tokens,
    this.captureCount = 0,
    this.isBot = false,
  });

  LudoPlayer copyWith({
    String? id,
    String? playerId,
    String? name,
    LudoPlayerColor? color,
    int? seat,
    List<LudoToken>? tokens,
    int? captureCount,
    bool? isBot,
  }) {
    return LudoPlayer(
      id: id ?? this.id,
      playerId: playerId ?? this.playerId,
      name: name ?? this.name,
      color: color ?? this.color,
      seat: seat ?? this.seat,
      tokens: tokens ?? this.tokens,
      captureCount: captureCount ?? this.captureCount,
      isBot: isBot ?? this.isBot,
    );
  }

  @override
  List<Object?> get props => [
    id,
    playerId,
    name,
    color,
    seat,
    tokens,
    captureCount,
    isBot,
  ];
}

enum LudoPlayerColor { red, green, yellow, blue }
