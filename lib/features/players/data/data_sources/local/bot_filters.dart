import 'package:drift/drift.dart';

import 'package:ludo_rank/features/players/domain/bot_players.dart';

/// Drift filters for the computer players' reserved ids.
extension BotIdFilter on Expression<String> {
  /// The id is a person's, not one of [BotPlayers].
  Expression<bool> get isNotBot => like('${BotPlayers.idPrefix}%').not();
}
