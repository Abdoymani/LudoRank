import 'dart:math' as math;

import 'package:equatable/equatable.dart';

/// The rules of one match, fixed when the match starts.
///
/// Every game mode is one combination of these values (see GameMode).
/// The rules are saved inside the match snapshot, so a match always keeps
/// the rules it started with, even if a mode's preset changes later.
///
/// What is NOT here (the same in every mode): exit on 6, a 6 gives another
/// roll, three 6s in a row among the unused rolls cancel the turn, exact
/// finish, blocks, safe cells, the
/// capture bonus roll, and the match ends when all players but one finish.
class GameRules extends Equatable {
  /// Tokens that start on the starting cell (the rest start at home).
  final int startTokensOut;

  /// Captures needed to open the home lane (the lower lock).
  /// 0 = open from the start.
  final int capturesToOpenHomeLane;

  /// Captures needed to open the finish cell (the upper lock).
  /// 0 = no upper lock.
  final int capturesToFinish;

  /// Whether being captured lowers the player's capture count by one,
  /// which can close the locks again (Hunter).
  final bool loseCaptureWhenCaptured;

  /// Tokens a player must bring to the finish to finish the match.
  final int tokensToFinish;

  /// Whether a token reaching the finish gives an extra roll
  /// (when the player is not finished yet).
  final bool bonusRollOnTokenHome;

  const GameRules({
    required this.startTokensOut,
    required this.capturesToOpenHomeLane,
    required this.capturesToFinish,
    required this.loseCaptureWhenCaptured,
    required this.tokensToFinish,
    required this.bonusRollOnTokenHome,
  });

  /// Fast: one token out, one capture opens home, first token home wins.
  static const GameRules fast = GameRules(
    startTokensOut: 1,
    capturesToOpenHomeLane: 1,
    capturesToFinish: 0,
    loseCaptureWhenCaptured: false,
    tokensToFinish: 1,
    bonusRollOnTokenHome: false,
  );

  /// Classic: all tokens at home, home always open, all four must finish.
  static const GameRules classic = GameRules(
    startTokensOut: 0,
    capturesToOpenHomeLane: 0,
    capturesToFinish: 0,
    loseCaptureWhenCaptured: false,
    tokensToFinish: 4,
    bonusRollOnTokenHome: true,
  );

  /// Two tokens (قطعتين): like Fast, but two tokens must finish.
  static const GameRules twoTokens = GameRules(
    startTokensOut: 1,
    capturesToOpenHomeLane: 1,
    capturesToFinish: 0,
    loseCaptureWhenCaptured: false,
    tokensToFinish: 2,
    bonusRollOnTokenHome: false,
  );

  /// Hunter: the home lane opens after two captures and stays open (being
  /// captured takes nothing away); two tokens must reach the finish.
  static const GameRules hunter = GameRules(
    startTokensOut: 1,
    capturesToOpenHomeLane: 2,
    capturesToFinish: 0,
    loseCaptureWhenCaptured: false,
    tokensToFinish: 2,
    bonusRollOnTokenHome: false,
  );

  /// Hunter before 2026-12-08: one capture opened the home lane, a second
  /// opened the finish, being captured closed one lock again, and the
  /// first token home won. Matches started under these rules keep them
  /// until they end (see GameMode.legacyRules).
  static const GameRules hunterV1 = GameRules(
    startTokensOut: 1,
    capturesToOpenHomeLane: 1,
    capturesToFinish: 2,
    loseCaptureWhenCaptured: true,
    tokensToFinish: 1,
    bonusRollOnTokenHome: false,
  );

  /// Master (الأستاذ): Classic, but the home lane opens only after one
  /// capture. Being captured takes nothing away.
  static const GameRules master = GameRules(
    startTokensOut: 0,
    capturesToOpenHomeLane: 1,
    capturesToFinish: 0,
    loseCaptureWhenCaptured: false,
    tokensToFinish: 4,
    bonusRollOnTokenHome: true,
  );

  static const int tokensPerPlayer = 4;
  static const int maxStartTokensOut = 2;
  static const int maxCapturesToUnlock = 2;

  /// The capture count is kept between 0 and this value: captures above it
  /// open nothing more, so they are not stored (with
  /// [loseCaptureWhenCaptured], being captured once always closes the
  /// upper lock).
  int get captureCap => math.max(capturesToOpenHomeLane, capturesToFinish);

  /// Whether the player's tokens may enter the home lane.
  bool homeLaneOpen(int captureCount) => captureCount >= capturesToOpenHomeLane;

  /// Whether the player's tokens may step onto the finish cell.
  bool finishOpen(int captureCount) => captureCount >= capturesToFinish;

  /// Whether this mode draws a lock on the finish cell.
  bool get hasFinishLock => capturesToFinish > 0;

  /// Whether the captures toward the locks are part of the game itself
  /// (Hunter), not just Fast's single capture that opens the home: then
  /// opening a lock is logged, the board shows how many captures are
  /// still missing, and a match ended by its limit ranks by them.
  bool get capturesMatter =>
      loseCaptureWhenCaptured || capturesToOpenHomeLane > 1 || hasFinishLock;

  /// [count] kept inside 0..[captureCap].
  int clampCaptures(int count) => count.clamp(0, captureCap);

  /// Throws [ArgumentError] when the values cannot make a playable match.
  void validate() {
    if (startTokensOut < 0 || startTokensOut > maxStartTokensOut) {
      throw ArgumentError('startTokensOut خارج المدى: $startTokensOut');
    }
    if (capturesToOpenHomeLane < 0 ||
        capturesToOpenHomeLane > maxCapturesToUnlock) {
      throw ArgumentError(
        'capturesToOpenHomeLane خارج المدى: $capturesToOpenHomeLane',
      );
    }
    if (capturesToFinish < 0 || capturesToFinish > maxCapturesToUnlock) {
      throw ArgumentError('capturesToFinish خارج المدى: $capturesToFinish');
    }
    if (tokensToFinish < 1 || tokensToFinish > tokensPerPlayer) {
      throw ArgumentError('tokensToFinish خارج المدى: $tokensToFinish');
    }
  }

  bool get isValid {
    try {
      validate();
      return true;
    } on ArgumentError {
      return false;
    }
  }

  Map<String, dynamic> toJson() => {
    'startTokensOut': startTokensOut,
    'capturesToOpenHomeLane': capturesToOpenHomeLane,
    'capturesToFinish': capturesToFinish,
    'loseCaptureWhenCaptured': loseCaptureWhenCaptured,
    'tokensToFinish': tokensToFinish,
    'bonusRollOnTokenHome': bonusRollOnTokenHome,
  };

  /// Strict: every field must be present with the right type and the
  /// result must be valid, otherwise [FormatException].
  factory GameRules.fromJson(Map<String, dynamic> json) {
    int readInt(String key) {
      final value = json[key];
      if (value is! int) throw FormatException('rules.$key غير صالح');
      return value;
    }

    bool readBool(String key) {
      final value = json[key];
      if (value is! bool) throw FormatException('rules.$key غير صالح');
      return value;
    }

    final rules = GameRules(
      startTokensOut: readInt('startTokensOut'),
      capturesToOpenHomeLane: readInt('capturesToOpenHomeLane'),
      capturesToFinish: readInt('capturesToFinish'),
      loseCaptureWhenCaptured: readBool('loseCaptureWhenCaptured'),
      tokensToFinish: readInt('tokensToFinish'),
      bonusRollOnTokenHome: readBool('bonusRollOnTokenHome'),
    );

    if (!rules.isValid) {
      throw const FormatException('قواعد المباراة غير صالحة.');
    }

    return rules;
  }

  @override
  List<Object?> get props => [
    startTokensOut,
    capturesToOpenHomeLane,
    capturesToFinish,
    loseCaptureWhenCaptured,
    tokensToFinish,
    bonusRollOnTokenHome,
  ];
}
