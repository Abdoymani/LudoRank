// Schema 14 (replays, tournament rules, teams): every row of every older
// schema survives the upgrade, and the new tables and columns survive
// everything the app already does (edits, deletes, running the upgrade
// again).
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rank/core/database/database.dart';
import 'package:ludo_rank/features/match_players/data/repositories/match_player_repository_impl.dart';
import 'package:ludo_rank/features/tournaments/data/repositories/tournament_repository_impl.dart';
import 'package:ludo_rank/features/tournaments/data/services/tournament_management_service_impl.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import 'generated/schema.dart';

const _tables = [
  'players',
  'tournaments',
  'tournament_players',
  'matches',
  'match_players',
  'match_player_stats',
];

/// Values for the columns that must agree with each other, by table. Any
/// other column gets a value of its own, so a lost one shows.
const _fixed = <String, List<Map<String, Object?>>>{
  'players': [
    {'id': 'p1', 'name': 'Ali', 'normalized_name': 'ali', 'is_active': 1},
    {'id': 'p2', 'name': 'Mona', 'normalized_name': 'mona', 'is_active': 0},
  ],
  'tournaments': [
    {'id': 't1', 'status': 'running', 'game_modes': 'fast,hunter'},
  ],
  'tournament_players': [
    {'id': 'tp1', 'tournament_id': 't1', 'player_id': 'p1'},
    {'id': 'tp2', 'tournament_id': 't1', 'player_id': 'p2'},
  ],
  'matches': [
    {
      'id': 'm1',
      'tournament_id': 't1',
      'match_number': 1,
      'status': 'finished',
      'created_at': 100,
      'players_count': 2,
      'game_state_json': null,
      'game_mode': 'hunter',
    },
    {
      'id': 'm2',
      'tournament_id': 't1',
      'match_number': 2,
      'status': 'playing',
      'created_at': 200,
      'players_count': 0,
      'game_mode': 'fast',
    },
  ],
  'match_players': [
    {'id': 'mp1', 'match_id': 'm1', 'player_id': 'p1', 'seat': 1},
    {'id': 'mp2', 'match_id': 'm1', 'player_id': 'p2', 'seat': 2},
  ],
  'match_player_stats': [
    {'match_id': 'm1', 'player_id': 'p1'},
    {'match_id': 'm1', 'player_id': 'p2'},
  ],
};

/// Fills every column of every table [raw] has and returns the rows.
Map<String, List<Map<String, Object?>>> _fill(sqlite.Database raw) {
  final written = <String, List<Map<String, Object?>>>{};
  var next = 1000;
  for (final table in _tables) {
    final columns = raw.select('PRAGMA table_info("$table")');
    if (columns.isEmpty) continue;
    written[table] = [
      for (final fixed in _fixed[table]!)
        {
          for (final column in columns)
            column['name'] as String: fixed.containsKey(column['name'])
                ? fixed[column['name']]
                : switch ('${column['name']}: ${column['type']}') {
                    final c
                        when c.startsWith('is_') ||
                            c.startsWith('finished') ||
                            c.startsWith('withdrawn') =>
                      1,
                    final c when c.endsWith('TEXT') => 'text ${next++}',
                    _ => next++,
                  },
        },
    ];
    for (final row in written[table]!) {
      raw.execute(
        'INSERT INTO "$table" (${row.keys.map((c) => '"$c"').join(', ')}) '
        'VALUES (${row.keys.map((_) => '?').join(', ')})',
        [...row.values],
      );
    }
  }
  return written;
}

/// One team tournament with a recorded match, as later versions will
/// write it, plus a cancelled match in a tournament of its own.
Future<void> _seedNewData(AppDatabase db) async {
  final at = DateTime.utc(2026, 12, 22);
  for (final id in ['p1', 'p2']) {
    await db
        .into(db.players)
        .insert(
          PlayersCompanion.insert(
            id: id,
            name: id,
            normalizedName: id,
            createdAt: at,
            updatedAt: at,
          ),
        );
  }
  for (final (t, status) in [('t1', 'finished'), ('t2', 'cancelled')]) {
    await db
        .into(db.tournaments)
        .insert(
          TournamentsCompanion.insert(
            id: t,
            name: t,
            status: 'running',
            createdAt: at,
            updatedAt: at,
            teamMode: const Value(true),
            rulesJson: const Value('{"enterOn":[1,6]}'),
          ),
        );
    await db
        .into(db.tournamentTeams)
        .insert(
          TournamentTeamsCompanion.insert(
            id: '$t-team',
            tournamentId: t,
            name: 'النسور',
            createdAt: at,
          ),
        );
    await db
        .into(db.tournamentPlayers)
        .insert(
          TournamentPlayersCompanion.insert(
            id: '$t-tp',
            tournamentId: t,
            playerId: 'p1',
            teamId: Value('$t-team'),
          ),
        );
    await db
        .into(db.matches)
        .insert(
          MatchesCompanion.insert(
            id: '$t-m',
            tournamentId: t,
            matchNumber: 1,
            status: status,
            initialStateJson: const Value('{"formatVersion":2}'),
            engineVersion: const Value(1),
          ),
        );
    for (final (seat, p) in [(1, 'p1'), (2, 'p2')]) {
      await db
          .into(db.matchPlayers)
          .insert(
            MatchPlayersCompanion.insert(
              id: '$t-m-$p',
              matchId: '$t-m',
              playerId: p,
              seat: seat,
              teamId: Value('$t-team'),
            ),
          );
    }
    await db
        .into(db.matchPlayerStats)
        .insert(
          MatchPlayerStatsCompanion.insert(matchId: '$t-m', playerId: 'p1'),
        );
    await db
        .into(db.matchActions)
        .insert(
          MatchActionsCompanion.insert(
            matchId: '$t-m',
            seq: 1,
            kind: 'roll',
            seat: const Value(1),
            dice: const Value(6),
          ),
        );
  }
}

void main() {
  group('upgrade', () {
    late SchemaVerifier verifier;
    setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

    for (var from = 2; from < 14; from++) {
      test('every row and value of schema $from is still there', () async {
        final schema = await verifier.schemaAt(from);
        addTearDown(schema.rawDatabase.close);
        final before = _fill(schema.rawDatabase);
        final db = AppDatabase.forTesting(schema.newConnection());
        addTearDown(db.close);

        for (final MapEntry(key: table, value: rows) in before.entries) {
          final after = [
            for (final row
                in await db
                    .customSelect('SELECT * FROM "$table" ORDER BY rowid')
                    .get())
              row.data,
          ];
          expect(after, hasLength(rows.length), reason: table);
          for (final (i, row) in rows.indexed) {
            for (final MapEntry(key: column, :value) in row.entries) {
              // Dropped by schema 8 (never used).
              if (table == 'tournaments' && column == 'rounds') continue;
              expect(after[i][column], value, reason: '$table.$column');
            }
          }
        }

        final tournament = await db.select(db.tournaments).getSingle();
        expect(tournament.teamMode, isFalse);
        expect(tournament.rulesJson, isNull);
        for (final match in await db.select(db.matches).get()) {
          expect(match.initialStateJson, isNull);
          expect(match.engineVersion, isNull);
        }
        for (final row in await db.select(db.matchPlayers).get()) {
          expect(row.teamId, isNull);
        }
        for (final row in await db.select(db.tournamentPlayers).get()) {
          expect(row.teamId, isNull);
        }
        expect(await db.select(db.tournamentTeams).get(), isEmpty);
        expect(await db.select(db.matchActions).get(), isEmpty);
        expect(
          await db.customSelect('PRAGMA foreign_key_check').get(),
          isEmpty,
        );
        final integrity = await db
            .customSelect('PRAGMA integrity_check')
            .getSingle();
        expect(integrity.data.values.single, 'ok');
      });
    }

    test('running the 13 -> 14 step again changes nothing', () async {
      final schema = await verifier.schemaAt(14);
      addTearDown(schema.rawDatabase.close);
      final first = AppDatabase.forTesting(schema.newConnection());
      await _seedNewData(first);
      await first.customStatement('PRAGMA user_version = 13');
      await first.close();

      final db = AppDatabase.forTesting(schema.newConnection());
      addTearDown(db.close);
      expect(await db.select(db.matchActions).get(), hasLength(2));
      expect(await db.select(db.tournamentTeams).get(), hasLength(2));
      final tournament = (await db.select(db.tournaments).get()).first;
      expect(tournament.teamMode, isTrue);
      expect(tournament.rulesJson, '{"enterOn":[1,6]}');
    });
  });

  group('the rest of the app keeps schema 14 data', () {
    late AppDatabase db;
    late TournamentManagementServiceImpl management;

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      await _seedNewData(db);
      management = TournamentManagementServiceImpl(db);
    });
    tearDown(() => db.close());

    test('saving a tournament keeps its team mode and rules', () async {
      final repository = TournamentRepositoryImpl(db.tournamentDao);
      final loaded = (await repository.getTournamentById('t1'))!;
      await repository.updateTournament(loaded.copyWith(name: 'New name'));

      final row = await db.tournamentDao.getTournamentById('t1');
      expect(row!.name, 'New name');
      expect(row.teamMode, isTrue);
      expect(row.rulesJson, isNotNull);
    });

    test('saving a match player keeps their team', () async {
      // Drift documents that replace() resets columns the companion leaves
      // out; today it does so only when they have a default. This fails if
      // an update changes that.
      final repository = MatchPlayerRepositoryImpl(db.matchPlayerDao);
      final player = (await repository.getMatchPlayer('t1-m-p1'))!;
      await repository.updateMatchPlayer(player.copyWith(points: 2));

      final row = await db.matchPlayerDao.getMatchPlayer('t1-m-p1');
      expect(row!.points, 2);
      expect(row.teamId, 't1-team');
    });

    test('deleting a tournament takes its teams and actions', () async {
      await management.delete('t2');
      expect((await db.select(db.tournamentTeams).get()).map((t) => t.id), [
        't1-team',
      ]);
      expect((await db.select(db.matchActions).get()).map((a) => a.matchId), [
        't1-m',
      ]);

      await db.tournamentDao.deleteTournament('t1');
      expect(await db.select(db.tournamentTeams).get(), isEmpty);
      expect(await db.select(db.matchActions).get(), isEmpty);
    });

    test('deleting a player drops the recording of a cancelled match they '
        'were in', () async {
      await db.customStatement(
        "DELETE FROM match_players WHERE match_id = 't1-m'",
      );
      await management.deletePlayer('p2');
      final match = await (db.select(
        db.matches,
      )..where((t) => t.id.equals('t2-m'))).getSingle();
      expect(match.initialStateJson, isNull);
      expect(match.engineVersion, isNull);
      expect((await db.select(db.matchActions).get()).map((a) => a.matchId), [
        't1-m',
      ]);
    });
  });
}
