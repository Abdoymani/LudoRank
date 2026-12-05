import 'package:drift/drift.dart';

import 'package:ludo_rank/core/database/database.dart';
import 'package:ludo_rank/features/players/domain/bot_players.dart';
import 'package:ludo_rank/features/players/domain/repositories/bot_player_repository.dart';
import 'package:ludo_rank/features/players/domain/services/player_name_normalizer.dart';

/// Creates the computer players' rows the first time a match needs them.
class BotPlayerRepositoryImpl implements BotPlayerRepository {
  final AppDatabase _db;

  BotPlayerRepositoryImpl(this._db);

  @override
  Future<void> ensure(int count) async {
    for (final number in BotPlayers.numbers.take(count)) {
      final id = BotPlayers.idOf(number);
      final existing = await (_db.select(
        _db.players,
      )..where((p) => p.id.equals(id))).getSingleOrNull();
      if (existing != null) continue;

      // A person may already be called that: add a robot to the name.
      var name = BotPlayers.nameOf(number);
      if (await _nameTaken(name)) name = '🤖 $name';
      final now = DateTime.now();
      await _db
          .into(_db.players)
          .insert(
            PlayersCompanion.insert(
              id: id,
              name: name,
              normalizedName: normalizePlayerName(name),
              createdAt: now,
              updatedAt: now,
            ),
          );
    }
  }

  Future<bool> _nameTaken(String name) async {
    final normalized = normalizePlayerName(name);
    final row =
        await (_db.select(_db.players)..where(
              (p) => p.name.equals(name) | p.normalizedName.equals(normalized),
            ))
            .getSingleOrNull();
    return row != null;
  }
}
