import 'package:ludo_rank/core/errors/user_message.dart';
import 'package:flutter/material.dart';

import '../../domain/entities/match.dart';
import '../../domain/repositories/match_repository.dart';

class MatchProvider extends ChangeNotifier {
  final MatchRepository repository;

  MatchProvider(this.repository);

  final List<Match> _matches = [];

  List<Match> get matches => List.unmodifiable(_matches);

  final Map<String, CancelledMatchRoster> _deletedPlayers = {};

  /// Set for a cancelled match that lost players (they were deleted).
  CancelledMatchRoster? deletedPlayers(String matchId) =>
      _deletedPlayers[matchId];

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String? _error;
  String? get error => _error;

  Future<void> loadMatches(String tournamentId) async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      final result = await repository.getTournamentMatches(tournamentId);
      final deleted = await repository.deletedPlayers(tournamentId);

      _matches
        ..clear()
        ..addAll(result);
      _deletedPlayers
        ..clear()
        ..addAll(deleted);
    } catch (e) {
      _error = userMessage(e, 'حصلت مشكلة في تحميل المباريات، جرّب تاني.');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadAllMatches() async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      final result = await repository.getAllMatches();

      _matches
        ..clear()
        ..addAll(result);
      _deletedPlayers.clear();
    } catch (e) {
      _error = userMessage(e, 'حصلت مشكلة في حفظ التغيير، جرّب تاني.');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> createMatch(Match match) async {
    try {
      _isLoading = true;
      notifyListeners();

      await repository.create(match);

      await loadMatches(match.tournamentId);
    } catch (e) {
      _error = userMessage(e, 'حصلت مشكلة في حفظ التغيير، جرّب تاني.');
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> updateMatch(Match match) async {
    try {
      _isLoading = true;
      notifyListeners();

      await repository.update(match);

      await loadMatches(match.tournamentId);
    } catch (e) {
      _error = userMessage(e, 'حصلت مشكلة في حفظ التغيير، جرّب تاني.');
      _isLoading = false;
      notifyListeners();
    }
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }
}
