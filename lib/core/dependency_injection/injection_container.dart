import 'package:flutter/foundation.dart' show debugPrint;
import 'package:ludo_rank/features/players/data/repositories/bot_player_repository_impl.dart';
import 'package:ludo_rank/features/players/data/services/player_insights_service_impl.dart';
import 'package:ludo_rank/features/tournaments/data/services/honours_service_impl.dart';
import 'package:ludo_rank/features/tournaments/data/services/tournament_management_service_impl.dart';
import 'package:ludo_rank/features/players/domain/repositories/bot_player_repository.dart';
import 'package:ludo_rank/features/players/domain/services/player_insights_service.dart';
import 'dart:async';
import 'dart:io';

import 'package:ludo_rank/core/database/drift_transaction_runner.dart';
import 'package:get_it/get_it.dart';
import 'package:ludo_rank/core/audio/sound_controller.dart';
import 'package:ludo_rank/core/settings/app_settings.dart';
import 'package:ludo_rank/features/matches/domain/use_cases/cancel_match.dart';
import 'package:ludo_rank/features/tournaments/domain/services/tournament_lifecycle_service.dart';
import 'package:ludo_rank/features/tournaments/domain/services/tournament_management_service.dart';

import 'package:ludo_rank/core/database/database.dart';
import 'package:ludo_rank/core/database/database_checkpointer.dart';
import 'package:ludo_rank/features/backup/data/backup_restore_service.dart';
import 'package:ludo_rank/features/tournaments/domain/services/honours_service.dart';
import 'package:ludo_rank/features/backup/data/data_export_service.dart';
import 'package:ludo_rank/features/error_log/data/file_error_log.dart';
import 'package:ludo_rank/features/error_log/domain/error_log.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:ludo_rank/features/home/data/data_sources/local/home_dao.dart';
import 'package:ludo_rank/features/home/data/repositories/home_repository_impl.dart';
import 'package:ludo_rank/features/home/domain/repositories/home_repository.dart';
import 'package:ludo_rank/features/home/domain/use_cases/get_dashboard.dart';
import 'package:ludo_rank/features/home/presentation/providers/home_provider.dart';

import 'package:ludo_rank/features/match_players/data/data_sources/local/match_player_dao.dart';
import 'package:ludo_rank/features/match_players/data/repositories/match_player_repository_impl.dart';
import 'package:ludo_rank/features/match_players/domain/repositories/match_player_repository.dart';
import 'package:ludo_rank/features/match_players/presentation/providers/match_player_provider.dart';
import 'package:ludo_rank/features/matches/data/repositories/match_game_state_repository_impl.dart';
import 'package:ludo_rank/features/matches/domain/repositories/match_game_state_repository.dart';
import 'package:ludo_rank/features/matches/data/repositories/match_record_repository_impl.dart';
import 'package:ludo_rank/features/matches/domain/repositories/match_record_repository.dart';
import 'package:ludo_rank/features/matches/domain/services/match_game_service.dart';
import 'package:ludo_rank/features/matches/presentation/providers/match_game_provider.dart';

import 'package:ludo_rank/features/players/data/data_sources/local/player_dao.dart';
import 'package:ludo_rank/features/players/data/repositories/player_repository_impl.dart';

import 'package:ludo_rank/features/players/domain/repositories/player_repository.dart';

import 'package:ludo_rank/features/players/presentation/providers/player_provider.dart';

import 'package:ludo_rank/features/tournaments/data/repositories/tournament_repository_impl.dart';
import 'package:ludo_rank/features/tournaments/data/data_sources/local/tournament_dao.dart';

import 'package:ludo_rank/features/tournaments/domain/repositories/tournament_repository.dart';
import 'package:ludo_rank/features/tournaments/presentation/providers/tournament_provider.dart';

// Tournament Players.
import 'package:ludo_rank/features/tournament_players/data/data_sources/local/tournament_player_dao.dart';
import 'package:ludo_rank/features/tournament_players/data/repositories/tournament_player_repository_impl.dart';
import 'package:ludo_rank/features/tournament_players/domain/repositories/tournament_player_repository.dart';
import 'package:ludo_rank/features/tournament_players/presentation/providers/tournament_player_provider.dart';
// Match
import 'package:ludo_rank/features/matches/data/data_sources/local/match_dao.dart';
import 'package:ludo_rank/features/matches/data/repositories/match_actions_repository_impl.dart';
import 'package:ludo_rank/features/matches/data/repositories/match_repository_impl.dart';
import 'package:ludo_rank/features/matches/domain/repositories/match_actions_repository.dart';
import 'package:ludo_rank/features/matches/domain/repositories/match_repository.dart';
import 'package:ludo_rank/features/matches/presentation/providers/match_provider.dart';
import 'package:ludo_rank/features/matches/domain/use_cases/create_match.dart';
// Standings
import 'package:ludo_rank/features/tournaments/domain/services/tournament_standings_calculator.dart';
import 'package:ludo_rank/features/tournaments/domain/services/tournament_standings_service.dart';
import 'package:ludo_rank/features/tournaments/presentation/providers/tournament_standings_provider.dart';

final sl = GetIt.instance;

/// Registers every app dependency.
///
/// Tests pass an in-memory [database] and turn [preloadSounds] off (there
/// are no audio plugins in widget tests). main() passes the [errorLog] it
/// already hooked to the error handlers.
Future<void> initDependencies({
  AppDatabase? database,
  bool preloadSounds = true,
  ErrorLog? errorLog,
}) async {
  // The on-device error log (temporary, docs/08).
  sl.registerLazySingleton<ErrorLog>(
    () => errorLog ?? FileErrorLog(directory: getApplicationSupportDirectory),
  );

  // Settings (theme, sound) and app-wide sound effects.
  final settings = await AppSettings.load();
  sl.registerSingleton<AppSettings>(settings);
  // Without preloading (tests) nothing reaches the audio plugin.
  final soundController = SoundController(settings, playsAudio: preloadSounds);
  sl.registerSingleton<SoundController>(soundController);
  // Warm the sound pool in the background so game sounds start on time.
  if (preloadSounds) unawaited(soundController.preload());

  // Database

  sl.registerLazySingleton<AppDatabase>(() => database ?? AppDatabase());
  sl.registerLazySingleton<DatabaseCheckpointer>(
    () => DatabaseCheckpointer(() => sl<AppDatabase>().checkpointWal()),
  );
  sl.registerLazySingleton<DataExportService>(
    () => DataExportService(
      database: sl<AppDatabase>(),
      waitForPendingSaves: sl<DatabaseCheckpointer>().waitForPendingSaves,
      outputDirectory: getTemporaryDirectory,
    ),
  );
  sl.registerLazySingleton<BackupRestoreService>(
    () => BackupRestoreService(
      database: sl<AppDatabase>(),
      waitForPendingSaves: sl<DatabaseCheckpointer>().waitForPendingSaves,
      stagingDirectory: getApplicationSupportDirectory,
      safetyDirectory: () async => Directory(
        p.join((await getApplicationDocumentsDirectory()).path, 'backups'),
      ),
    ),
  );

  sl.registerLazySingleton<HonoursService>(
    () => HonoursServiceImpl(sl<AppDatabase>()),
  );
  sl.registerLazySingleton<PlayerInsightsService>(
    () => PlayerInsightsServiceImpl(
      sl<AppDatabase>(),
      honours: sl<HonoursService>(),
    ),
  );
  sl.registerLazySingleton<BotPlayerRepository>(
    () => BotPlayerRepositoryImpl(sl<AppDatabase>()),
  );
  sl.registerLazySingleton<TournamentManagementService>(
    () => TournamentManagementServiceImpl(sl<AppDatabase>()),
  );

  // UseCase
  sl.registerLazySingleton<GetDashboard>(
    () => GetDashboard(sl<HomeRepository>()),
  );

  // DAO

  sl.registerLazySingleton<PlayerDao>(() => PlayerDao(sl<AppDatabase>()));
  sl.registerLazySingleton<TournamentDao>(
    () => TournamentDao(sl<AppDatabase>()),
  );
  sl.registerLazySingleton<TournamentPlayerDao>(
    () => TournamentPlayerDao(sl<AppDatabase>()),
  );
  sl.registerLazySingleton<HomeDao>(() => HomeDao(sl<AppDatabase>()));
  sl.registerLazySingleton<MatchDao>(() => MatchDao(sl<AppDatabase>()));
  sl.registerLazySingleton<MatchGameStateRepository>(
    () => MatchGameStateRepositoryImpl(sl<MatchDao>()),
  );
  sl.registerLazySingleton<MatchPlayerDao>(
    () => MatchPlayerDao(sl<AppDatabase>()),
  );

  // Repository
  sl.registerLazySingleton<TournamentLifecycleService>(
    () => TournamentLifecycleService(
      tournamentRepository: sl<TournamentRepository>(),
      matchRepository: sl<MatchRepository>(),
      errorLog: sl<ErrorLog>(),
    ),
  );

  sl.registerLazySingleton<CreateMatch>(
    () => CreateMatch(
      matchRepository: sl<MatchRepository>(),
      matchPlayerRepository: sl<MatchPlayerRepository>(),
      tournamentLifecycle: sl<TournamentLifecycleService>(),
      tournamentPlayerRepository: sl<TournamentPlayerRepository>(),
      transactionRunner: DriftTransactionRunner(sl<AppDatabase>()),
    ),
  );

  sl.registerLazySingleton<CancelMatch>(
    () => CancelMatch(
      matchRepository: sl<MatchRepository>(),
      gameStateRepository: sl<MatchGameStateRepository>(),
      actionsRepository: sl<MatchActionsRepository>(),
      transactionRunner: DriftTransactionRunner(sl<AppDatabase>()),
    ),
  );

  sl.registerLazySingleton<PlayerRepository>(
    () => PlayerRepositoryImpl(sl<PlayerDao>()),
  );
  sl.registerLazySingleton<TournamentRepository>(
    () => TournamentRepositoryImpl(sl<TournamentDao>()),
  );
  sl.registerLazySingleton<TournamentPlayerRepository>(
    () => TournamentPlayerRepositoryImpl(sl<TournamentPlayerDao>()),
  );
  sl.registerLazySingleton<HomeRepository>(
    () => HomeRepositoryImpl(sl<HomeDao>()),
  );

  sl.registerLazySingleton<MatchRecordRepository>(
    () => MatchRecordRepositoryImpl(sl<AppDatabase>()),
  );

  sl.registerLazySingleton<MatchActionsRepository>(
    () => MatchActionsRepositoryImpl(sl<AppDatabase>()),
  );

  sl.registerLazySingleton<MatchGameService>(
    () => MatchGameService(
      recordRepository: sl<MatchRecordRepository>(),
      tournamentLifecycle: sl<TournamentLifecycleService>(),
      matchRepository: sl<MatchRepository>(),
      matchPlayerRepository: sl<MatchPlayerRepository>(),
      gameStateRepository: sl<MatchGameStateRepository>(),
      actionsRepository: sl<MatchActionsRepository>(),
      isRecordingOn: () => sl<AppSettings>().recordMatches,
      transactionRunner: DriftTransactionRunner(sl<AppDatabase>()),
      log: debugPrint,
    ),
  );

  sl.registerLazySingleton<MatchPlayerRepository>(
    () => MatchPlayerRepositoryImpl(sl<MatchPlayerDao>()),
  );

  sl.registerLazySingleton<MatchRepository>(
    () => MatchRepositoryImpl(sl<MatchDao>()),
  );

  // Provider

  sl.registerFactory<PlayerProvider>(
    () => PlayerProvider(sl<PlayerRepository>()),
  );

  sl.registerFactory<TournamentProvider>(
    () => TournamentProvider(sl<TournamentRepository>()),
  );
  sl.registerFactory<TournamentPlayerProvider>(
    () => TournamentPlayerProvider(sl<TournamentPlayerRepository>()),
  );
  sl.registerFactory<HomeProvider>(() => HomeProvider(sl<GetDashboard>()));

  sl.registerFactory<MatchProvider>(() => MatchProvider(sl<MatchRepository>()));
  sl.registerFactory<MatchPlayerProvider>(
    () => MatchPlayerProvider(sl<MatchPlayerRepository>()),
  );
  sl.registerFactory<MatchGameProvider>(
    () => MatchGameProvider(
      service: sl<MatchGameService>(),
      sounds: sl<SoundController>(),
      autoMoveDelay: const Duration(milliseconds: 450),
      diceAnimationDuration: const Duration(milliseconds: 400),
      checkpointer: sl<DatabaseCheckpointer>(),
      isAutoMoveOn: () => sl<AppSettings>().autoMove,
    ),
  );

  //standings_service

  sl.registerLazySingleton<TournamentStandingsCalculator>(
    () => const TournamentStandingsCalculator(),
  );

  sl.registerLazySingleton<TournamentStandingsService>(
    () => TournamentStandingsService(
      matchRepository: sl<MatchRepository>(),
      matchPlayerRepository: sl<MatchPlayerRepository>(),
      calculator: sl<TournamentStandingsCalculator>(),
    ),
  );

  sl.registerFactory<TournamentStandingsProvider>(
    () => TournamentStandingsProvider(sl<TournamentStandingsService>()),
  );
}
