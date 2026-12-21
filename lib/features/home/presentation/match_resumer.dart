import 'package:flutter/material.dart';
import 'package:ludo_rank/shared/widgets/arabic_text.dart';

import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/features/home/domain/entities/dashboard_summary.dart';
import 'package:ludo_rank/features/home/domain/repositories/home_repository.dart';
import 'package:ludo_rank/features/ludo_game/presentation/pages/match_game_page.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/matches/domain/repositories/match_repository.dart';
import 'package:ludo_rank/features/matches/presentation/pages/create_match_page.dart';

/// Opens the game page of a started match from outside its tournament
/// (the home shortcut). Returns when the game page closes.
Future<void> resumeMatch(BuildContext context, MatchOverview match) async {
  final messenger = ScaffoldMessenger.of(context);

  void tell(String message) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            textDirection: textDirectionOf(message),
            textAlign: TextAlign.left,
          ),
        ),
      );
  }

  final Map<String, String> playerNames;
  try {
    // The shortcut can be older than the database.
    final current = await sl<MatchRepository>().getById(match.matchId);
    if (current?.status != MatchStatus.playing) {
      tell('المباراة دي مش متوقفة دلوقتي. افتحها من صفحة البطولة.');
      return;
    }

    playerNames = await sl<HomeRepository>().getMatchPlayerNames(match.matchId);
    if (playerNames.length != current!.playersCount) {
      throw StateError('missing players');
    }
  } catch (error) {
    debugPrint('Resume match ${match.matchId} failed: $error');
    tell('حصلت مشكلة في فتح المباراة، جرّب تاني.');
    return;
  }

  if (!context.mounted) return;
  // A second quick tap: the first one already opened the match, and two
  // pages playing it would overwrite each other's saves.
  if (ModalRoute.of(context)?.isCurrent == false) return;

  final closed = await Navigator.of(context).push<Object?>(
    MaterialPageRoute<Object?>(
      builder: (_) => MatchGamePage(
        matchId: match.matchId,
        playerNames: playerNames,
        resumeExisting: true,
      ),
    ),
  );

  if (closed == MatchGamePage.rematch && context.mounted) {
    await openRematch(context, match.matchId);
  }
}
