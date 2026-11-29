import '../constants/ludo_paths.dart';
import '../constants/safe_cells.dart';
import '../entities/ludo_player.dart';
import '../entities/ludo_token.dart';
import '../models/ludo_game_state.dart';
import '../rules/game_rules.dart';

/// Recomputes the fields of a saved state that follow from token positions,
/// so a restored match never stops on a value it can derive itself.
///
/// Run on load, before validation. Real engine states come back unchanged;
/// only snapshots written by older versions (or edited by hand) change:
/// - a token on the board is `safe` on a safe cell or in its home lane,
///   otherwise `normal` (this also replaces the old `safeInPair`);
/// - `homeEntryPending` only stays on a main-loop token of a player whose
///   home lane is open (the only case where the engine sets it);
/// - `captureCount` is kept inside the rules' range;
/// - token ids follow `playerId-token-index`.
///
/// Contradictions that cannot be derived (two colours on one plain cell,
/// a third own token on a block, ...) are left for the validator to reject.
abstract final class LudoGameStateNormalizer {
  static LudoGameState normalize(LudoGameState state) {
    var changed = false;

    final players = state.players
        .map((player) {
          final normalized = _normalizePlayer(state.rules, player);
          if (!identical(normalized, player)) changed = true;
          return normalized;
        })
        .toList(growable: false);

    return changed ? state.copyWith(players: players) : state;
  }

  static LudoPlayer _normalizePlayer(GameRules rules, LudoPlayer player) {
    final path = LudoPaths.forColor(player.color);
    final captureCount = rules.clampCaptures(player.captureCount);
    final homeLaneOpen = rules.homeLaneOpen(captureCount);
    var changed = captureCount != player.captureCount;

    final tokens = player.tokens
        .map((token) {
          final normalized = _normalizeToken(player, path, token, homeLaneOpen);
          if (normalized != token) changed = true;
          return normalized;
        })
        .toList(growable: false);

    return changed
        ? player.copyWith(tokens: tokens, captureCount: captureCount)
        : player;
  }

  static LudoToken _normalizeToken(
    LudoPlayer player,
    LudoPath path,
    LudoToken token,
    bool homeLaneOpen,
  ) {
    final id = '${player.playerId}-token-${token.tokenIndex}';

    if (token.isInitial || token.isFinished) {
      return token.copyWith(id: id, homeEntryPending: false);
    }

    final inHomeLane = path.isInsideHomeLane(
      step: token.positionInPath,
      position: token.position,
    );
    final state = inHomeLane || SafeCells.contains(token.position)
        ? LudoTokenState.safe
        : LudoTokenState.normal;

    return token.copyWith(
      id: id,
      state: state,
      homeEntryPending: token.homeEntryPending && !inHomeLane && homeLaneOpen,
    );
  }
}
