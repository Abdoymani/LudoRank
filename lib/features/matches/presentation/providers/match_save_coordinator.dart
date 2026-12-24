import 'package:flutter/foundation.dart';

import 'package:ludo_rank/core/database/database_checkpointer.dart';
import 'package:ludo_rank/features/matches/domain/services/match_game_session.dart';

/// What the last failed save left unsaved.
enum UnsavedPart {
  /// The board of the last roll, move or withdrawal.
  board,

  /// Only the play time of [MatchSaveCoordinator.savePlayTime]: the board
  /// of the last roll or move is saved.
  playTime,
}

/// Writes the open match, one save after the other, and remembers whether
/// play must wait for a save or for its retry.
class MatchSaveCoordinator {
  MatchSaveCoordinator({
    required Future<void> Function(MatchGameSession session) write,
    required this.onStarted,
    DatabaseCheckpointer? checkpointer,
  }) : _write = write,
       _checkpointer = checkpointer {
    checkpointer?.addPendingSaveWaiter(waitForPending);
  }

  final Future<void> Function(MatchGameSession session) _write;

  /// A save that locks play has just started.
  final VoidCallback onStarted;

  /// Waits for this match's in-flight save before a WAL checkpoint.
  final DatabaseCheckpointer? _checkpointer;

  bool _isSaving = false;
  UnsavedPart? _unsaved;

  /// A save that locks play is running.
  bool get isSaving => _isSaving;

  /// Null when the last save worked. Kept while it is being retried.
  UnsavedPart? get unsaved => _unsaved;

  /// Play waits for a save, or for the retry of a failed one.
  bool get isBlocked => _isSaving || _unsaved != null;

  /// Saves the board after a roll, move or withdrawal, with play locked
  /// meanwhile. Throws when it fails; play then stays locked until [retry]
  /// works.
  Future<void> saveBoard(MatchGameSession session) async {
    _unsaved = null;
    await _saveLocked(session);
  }

  /// Writes the board again after a failed save. Throws if it fails again.
  Future<void> retry(MatchGameSession session) => _saveLocked(session);

  Future<void> _saveLocked(MatchGameSession session) async {
    _isSaving = true;
    onStarted();
    try {
      await track(() => _write(session));
      _unsaved = null;
    } catch (_) {
      _unsaved ??= UnsavedPart.board;
      rethrow;
    } finally {
      _isSaving = false;
    }
  }

  /// Saves the play time counted since the last board, without locking
  /// play. Throws when it fails, unless a newer save is on its way.
  Future<void> savePlayTime(MatchGameSession session) async {
    final save = track(() => _write(session));
    try {
      await save;
    } catch (_) {
      // A roll or move saved after this one holds the same play time and a
      // newer board: its result counts, not this older failure.
      if (!identical(_pending, save)) return;
      _unsaved = UnsavedPart.playTime;
      rethrow;
    }
  }

  /// Another match opens, or none.
  void reset() {
    _isSaving = false;
    _unsaved = null;
  }

  // The last save asked for.
  Future<void>? _pending;

  // Saves started and not ended yet.
  int _running = 0;

  /// Starts [save] once the save before it (if still running) ended, so
  /// saves land in the order they were asked for, and [waitForPending]
  /// ends only after all of them. Every write of the open match goes
  /// through here, the final result too.
  Future<T> track<T>(Future<T> Function() save) {
    final previous = _pending;
    final Future<T> next;
    if (previous == null || _running == 0) {
      next = save();
    } else {
      next = previous.then((_) {}, onError: (_) {}).then((_) => save());
    }
    _running++;
    _pending = next;
    next.then((_) {}, onError: (_) {}).whenComplete(() => _running--);
    return next;
  }

  /// Waits for an in-flight save (used before leaving the match). Never
  /// throws: whoever started the save shows its error.
  Future<void> waitForPending() async {
    try {
      await _pending;
    } catch (_) {}
  }

  void dispose() {
    _checkpointer?.removePendingSaveWaiter(waitForPending);
  }
}
