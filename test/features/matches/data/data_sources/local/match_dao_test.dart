import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rank/core/database/database.dart';
import 'package:ludo_rank/features/matches/data/data_sources/local/match_dao.dart';

void main() {
  late AppDatabase database;
  late MatchDao dao;

  setUp(() async {
    database = AppDatabase.forTesting(NativeDatabase.memory());
    dao = database.matchDao;

    await database
        .into(database.tournaments)
        .insert(
          TournamentsCompanion.insert(
            id: 'tournament-1',
            name: 'Test Tournament',
            status: 'active',
            createdAt: DateTime(2026, 1, 1),
            updatedAt: DateTime(2026, 1, 1),
          ),
        );

    await dao.insertMatch(
      MatchesCompanion.insert(
        id: 'match-1',
        tournamentId: 'tournament-1',
        matchNumber: 1,
        status: 'playing',
        playersCount: const Value(2),
      ),
    );
  });

  tearDown(() async {
    await database.close();
  });

  group('MatchDao game state storage', () {
    test('saves game state JSON without changing match data', () async {
      const json = '{"formatVersion":1,"state":{}}';

      final updatedRows = await dao.saveGameStateJson(
        matchId: 'match-1',
        gameStateJson: json,
      );

      final match = await dao.getMatchById('match-1');

      expect(updatedRows, 1);
      expect(match, isNotNull);
      expect(match!.gameStateJson, json);
      expect(match.status, 'playing');
      expect(match.playersCount, 2);
      expect(match.matchNumber, 1);
    });

    test('returns null when no game state is saved', () async {
      final json = await dao.getGameStateJson('match-1');

      expect(json, isNull);
    });

    test('returns saved game state JSON', () async {
      const expectedJson = '{"formatVersion":1,"state":{}}';

      await dao.saveGameStateJson(
        matchId: 'match-1',
        gameStateJson: expectedJson,
      );

      final actualJson = await dao.getGameStateJson('match-1');

      expect(actualJson, expectedJson);
    });

    test('returns zero when saving for a missing match', () async {
      final updatedRows = await dao.saveGameStateJson(
        matchId: 'missing-match',
        gameStateJson: '{}',
      );

      expect(updatedRows, 0);
    });

    test('clears game state without deleting the match', () async {
      await dao.saveGameStateJson(
        matchId: 'match-1',
        gameStateJson: '{"saved":true}',
      );

      final updatedRows = await dao.clearGameStateJson('match-1');

      final match = await dao.getMatchById('match-1');

      expect(updatedRows, 1);
      expect(match, isNotNull);
      expect(match!.gameStateJson, isNull);
      expect(match.status, 'playing');
    });

    test('saving and clearing the board both move updated_at', () async {
      final old = DateTime(2026, 1, 1);
      Future<DateTime> updatedAtAfter(Future<int> Function() write) async {
        await dao.updateMatch(
          MatchesCompanion(id: const Value('match-1'), updatedAt: Value(old)),
        );
        await write();
        return (await dao.getMatchById('match-1'))!.updatedAt;
      }

      expect(
        await updatedAtAfter(
          () => dao.saveGameStateJson(matchId: 'match-1', gameStateJson: '{}'),
        ),
        isNot(old),
      );
      expect(
        await updatedAtAfter(() => dao.clearGameStateJson('match-1')),
        isNot(old),
      );
    });

    test('returns zero when clearing a missing match', () async {
      final updatedRows = await dao.clearGameStateJson('missing-match');

      expect(updatedRows, 0);
    });

    test('preserves game state JSON when updating match status', () async {
      const snapshot = '{"formatVersion":1,"state":{"turn":2}}';

      // نحفظ Snapshot للمباراة.
      await dao.saveGameStateJson(matchId: 'match-1', gameStateJson: snapshot);

      // نغيّر الحالة إلى pending لمحاكاة بداية المباراة.
      await dao.updateMatch(
        const MatchesCompanion(id: Value('match-1'), status: Value('pending')),
      );

      // نحدّث الحالة من pending إلى playing.
      final updated = await dao.updateMatch(
        const MatchesCompanion(id: Value('match-1'), status: Value('playing')),
      );

      final match = await dao.getMatchById('match-1');

      expect(updated, isTrue);
      expect(match, isNotNull);
      expect(match!.status, 'playing');
      expect(match.gameStateJson, snapshot);
    });
  });

  // Matches are deleted only with their tournament, or as an empty
  // cancelled match (TournamentManagementService); MatchDao has no delete.
  test('after a match is deleted the next number is max + 1 '
      '(audit probe P10)', () async {
    await dao.insertMatch(
      MatchesCompanion.insert(
        id: 'match-2',
        tournamentId: 'tournament-1',
        matchNumber: 0,
        status: 'pending',
      ),
    );
    expect((await dao.getMatchById('match-2'))!.matchNumber, 2);

    await database.customStatement("DELETE FROM matches WHERE id = 'match-2'");
    expect(await dao.nextMatchNumber('tournament-1'), 2);
  });
}
