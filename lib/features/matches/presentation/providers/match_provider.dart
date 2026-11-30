import 'package:ludo_rank/core/errors/user_message.dart';
import 'package:flutter/material.dart';

import '../../domain/entities/match.dart';
import '../../domain/repositories/match_repository.dart';

class MatchProvider extends ChangeNotifier {
  final MatchRepository repository;

  MatchProvider(this.repository);

  final List<Match> _matches = [];

  List<Match> get matches => List.unmodifiable(_matches);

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

      _matches
        ..clear()
        ..addAll(result);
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

  Future<void> deleteMatch(String id, String tournamentId) async {
    try {
      _isLoading = true;
      notifyListeners();

      await repository.delete(id);

      await loadMatches(tournamentId);
    } catch (e) {
      _error = userMessage(e, 'حصلت مشكلة في تحميل البيانات، جرّب تاني.');
      _isLoading = false;
      notifyListeners();
    }
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }
}
