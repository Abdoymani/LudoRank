import 'package:ludo_rank/core/errors/user_facing_error.dart';
import 'package:ludo_rank/core/transactions/transaction_runner.dart';

import '../entities/match.dart';
import '../entities/match_status.dart';
import '../repositories/match_game_state_repository.dart';
import '../repositories/match_repository.dart';

/// Cancels a match that has not finished yet.
///
/// - Only pending or playing matches can be cancelled.
/// - The saved board snapshot is removed.
/// - Cancelled matches do not count in standings (only finished ones do).
class CancelMatch {
  final MatchRepository matchRepository;
  final MatchGameStateRepository gameStateRepository;

  /// Status change and snapshot removal are saved together or not at all.
  final TransactionRunner transactionRunner;

  const CancelMatch({
    required this.matchRepository,
    required this.gameStateRepository,
    this.transactionRunner = const NoTransactionRunner(),
  });

  static bool canCancel(MatchStatus status) {
    return status == MatchStatus.pending || status == MatchStatus.playing;
  }

  Future<Match> call(String matchId) async {
    final match = await matchRepository.getById(matchId);

    if (match == null) {
      throw StateError('المباراة $matchId غير موجودة.');
    }

    if (!canCancel(match.status)) {
      throw UserFacingError(
        match.status == MatchStatus.finished
            ? 'المباراة دي خلصت، مينفعش تتلغي.'
            : 'المباراة دي اتلغت خلاص.',
      );
    }

    final cancelled = match.copyWith(
      status: MatchStatus.cancelled,
      updatedAt: DateTime.now(),
    );

    await transactionRunner.run(() async {
      await matchRepository.update(cancelled);
      await gameStateRepository.clearGameState(matchId);
    });

    return cancelled;
  }
}
