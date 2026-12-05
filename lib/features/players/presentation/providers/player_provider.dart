import 'package:ludo_rank/core/errors/user_message.dart';
import 'package:ludo_rank/features/players/domain/bot_players.dart';
import 'package:flutter/material.dart';
import 'package:ludo_rank/features/players/domain/exceptions/duplicate_player_name_exception.dart';

import '../../domain/entities/player.dart';
import '../../domain/entities/player_stats.dart';
import '../../domain/repositories/player_repository.dart';

class PlayerProvider extends ChangeNotifier {
  final PlayerRepository repository;

  PlayerProvider(this.repository);

  final List<Player> _players = [];

  // ============================================================
  // Getters
  // ============================================================

  /// Every player, archived ones included (names in standings, history
  /// and stats still need them).
  List<Player> get players => List.unmodifiable(_players);

  /// The players that are not archived: the ones offered when picking
  /// players (adding them to a tournament).
  List<Player> get activePlayers =>
      List.unmodifiable(_players.where((player) => player.isActive));

  /// How many players are archived.
  int get archivedCount => _players.where((p) => !p.isActive).length;

  Map<String, PlayerStats> _stats = const {};

  /// [player]'s record over finished matches (zeros when none).
  PlayerStats statsFor(String playerId) =>
      _stats[playerId] ?? PlayerStats.empty;

  bool _isLoading = false;

  bool get isLoading => _isLoading;

  String? _error;

  String? get error => _error;

  // ============================================================
  // Player Lookup
  // ============================================================

  Player? getPlayerById(String id) {
    try {
      return _players.firstWhere((player) => player.id == id);
    } catch (_) {
      return null;
    }
  }

  String getPlayerName(String playerId) {
    final name = getPlayerById(playerId)?.name;
    if (name != null) return name;
    if (BotPlayers.isBot(playerId)) {
      final number = int.tryParse(
        playerId.substring(BotPlayers.idPrefix.length),
      );
      if (number != null) return BotPlayers.nameOf(number);
    }
    return 'لاعب غير معروف';
  }

  // ============================================================
  // Load Players
  // ============================================================

  Future<void> loadPlayers() async {
    try {
      _isLoading = true;
      _error = null;

      notifyListeners();

      final result = await repository.getAllPlayers();

      _players
        ..clear()
        ..addAll(result);

      try {
        _stats = await repository.getPlayerStats();
      } catch (e) {
        // Stats are extra: the list still shows without them.
        debugPrint('Player stats failed: $e');
        _stats = const {};
      }
    } catch (e) {
      _error = userMessage(e, 'حصلت مشكلة في تحميل اللاعبين، جرّب تاني.');
    } finally {
      _isLoading = false;

      notifyListeners();
    }
  }

  // ============================================================
  // Add Player
  // ============================================================

  Future<void> addPlayer(Player player) async {
    try {
      _isLoading = true;
      _error = null;

      notifyListeners();

      await repository.addPlayer(player);

      await loadPlayers();
    } catch (e) {
      _isLoading = false;

      if (e is! DuplicatePlayerNameException) {
        _error = 'حصلت مشكلة في إضافة اللاعب، جرّب تاني';
      }

      notifyListeners();

      rethrow;
    }
  }

  // ============================================================
  // Update Player
  // ============================================================

  Future<void> updatePlayer(Player player) async {
    try {
      _isLoading = true;
      _error = null;

      notifyListeners();

      await repository.updatePlayer(player);

      await loadPlayers();
    } catch (e) {
      _isLoading = false;

      if (e is! DuplicatePlayerNameException) {
        _error = 'حصلت مشكلة في حفظ اللاعب، جرّب تاني';
      }

      notifyListeners();

      rethrow;
    }
  }

  // ============================================================
  // Archive
  // ============================================================

  /// Archives [player] (or brings them back when [archived] is false).
  /// An archived player is only hidden from the players list and the
  /// player pickers: their matches, standings and stats stay as they are.
  /// Throws when it could not be saved (the list stays as it was).
  Future<void> setArchived(Player player, {required bool archived}) async {
    await repository.updatePlayer(
      player.copyWith(isActive: !archived, updatedAt: DateTime.now()),
    );
    await loadPlayers();
  }

  // ============================================================
  // Error
  // ============================================================

  void clearError() {
    _error = null;

    notifyListeners();
  }
}
