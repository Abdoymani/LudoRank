import 'package:flutter/foundation.dart';

import 'package:ludo_rank/features/ludo_game/domain/models/ludo_game_state.dart';

/// Same board and turn. The play clock of a time limit changes the state
/// every second, and that alone must not cancel a move that is waiting.
bool samePosition(LudoGameState a, LudoGameState b) =>
    identical(a, b) ||
    (a.turnState == b.turnState &&
        listEquals(a.players, b.players) &&
        a.currentPlayerIndex == b.currentPlayerIndex &&
        a.isFinished == b.isFinished);
