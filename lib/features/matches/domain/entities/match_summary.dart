import 'dart:convert';

import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';

/// The log of one finished match.
class MatchSummary {
  final int rounds;
  final int turns;
  final int playSeconds;
  final bool endedByLimit;
  final MatchLimit limit;
  final List<MatchEvent> events;

  /// Counts per player id.
  final Map<String, PlayerTally> tallies;

  const MatchSummary({
    required this.rounds,
    required this.turns,
    required this.playSeconds,
    required this.endedByLimit,
    required this.limit,
    required this.events,
    required this.tallies,
  });

  /// The JSON stored in matches.summary_json (no tallies: those have
  /// their own table).
  static String encode({
    required MatchRecord record,
    required MatchLimit limit,
    required bool endedByLimit,
  }) {
    return jsonEncode({
      'version': 1,
      'rounds': record.rounds,
      'turns': record.turns,
      'playSeconds': record.playSeconds,
      'endedByLimit': endedByLimit,
      if (!limit.isNone) 'limit': limit.toJson(),
      'events': [for (final event in record.events) event.toJson()],
    });
  }

  /// Reads [json]; unreadable parts fall back to empty values (a log is
  /// extra information, it never blocks the results).
  static MatchSummary decode(
    String json, {
    Map<String, PlayerTally> tallies = const {},
  }) {
    try {
      final data = jsonDecode(json) as Map<String, dynamic>;
      final record = MatchRecord.fromJson(data);
      final limit = data['limit'] is Map
          ? MatchLimit.fromJson(Map<String, dynamic>.from(data['limit'] as Map))
          : MatchLimit.none;
      return MatchSummary(
        rounds: record.rounds,
        turns: record.turns,
        playSeconds: record.playSeconds,
        endedByLimit: data['endedByLimit'] == true,
        limit: limit,
        events: record.events,
        tallies: tallies,
      );
    } catch (_) {
      return MatchSummary(
        rounds: 0,
        turns: 0,
        playSeconds: 0,
        endedByLimit: false,
        limit: MatchLimit.none,
        events: const [],
        tallies: tallies,
      );
    }
  }
}
