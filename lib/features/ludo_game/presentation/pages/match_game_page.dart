import 'package:ludo_rank/core/ui/keep_screen_on.dart';
import 'package:ludo_rank/shared/widgets/arabic_text.dart';
import 'package:ludo_rank/core/errors/user_message.dart';
import 'package:flutter/material.dart';
import 'package:ludo_rank/shared/widgets/app_backdrop.dart';
import 'package:ludo_rank/features/matches/presentation/widgets/cancel_match_dialog.dart';
import 'package:ludo_rank/features/matches/presentation/widgets/by_progress_badge.dart';
import 'package:provider/provider.dart';
import 'package:ludo_rank/shared/widgets/sound_toggle_button.dart';
import 'package:ludo_rank/shared/widgets/theme_mode_button.dart';
import 'package:ludo_rank/core/ui/system_bars.dart';

import 'package:ludo_rank/core/dependency_injection/injection_container.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_token.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/position.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/available_rolls.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/turn_state.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/move_option.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_rules.dart';
import 'package:ludo_rank/features/ludo_game/presentation/widgets/game_mode_widgets.dart';
import 'package:ludo_rank/features/ludo_game/presentation/widgets/ludo_game_result_overlay.dart';
import 'package:ludo_rank/features/ludo_game/presentation/widgets/match_ui/ludo_match_board.dart';
import 'package:ludo_rank/features/ludo_game/presentation/widgets/match_ui/ludo_match_player_section.dart';
import 'package:ludo_rank/features/matches/presentation/providers/match_game_provider.dart';
import 'package:ludo_rank/features/match_players/domain/entities/match_player.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:ludo_rank/features/ludo_game/presentation/widgets/match_ui/match_die_face.dart';
import 'package:ludo_rank/features/ludo_game/presentation/widgets/match_ui/match_seat_layout.dart';
import 'package:ludo_rank/features/matches/domain/use_cases/cancel_match.dart';

class MatchGamePage extends StatefulWidget {
  /// Database match ID.
  final String matchId;

  /// Key = playerId, value = name.
  final Map<String, String> playerNames;
  final bool resumeExisting;

  /// What the page returns when the players asked for "same players
  /// again" on the result.
  static const String rematch = 'rematch';

  const MatchGamePage({
    super.key,
    required this.matchId,
    required this.playerNames,
    this.resumeExisting = false,
  });

  @override
  State<MatchGamePage> createState() => _MatchGamePageState();
}

class _MatchGamePageState extends State<MatchGamePage> {
  /// Largest text scale used inside the match screen.
  static const double maxTextScale = 1.3;

  late final MatchGameProvider provider;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();

    provider = sl<MatchGameProvider>();

    // A time limit counts, and the computer plays, only while the match is
    // on screen: not with the app in the background, nor while a sheet or
    // dialog of this page covers it.
    _updateRunning();
    _lifecycle = AppLifecycleListener(
      onHide: () {
        _appVisible = false;
        _updateRunning();
        // The app may be closed in the background: keep the play time.
        // Not while leaving: [_leave] saves it itself, and a cancelled
        // match must get no snapshot written after the cancel.
        if (!provider.isLeaving) unawaited(provider.saveProgress());
      },
      onShow: () {
        _appVisible = true;
        _updateRunning();
      },
    );

    // Long matches with the phone lying on the table: no screen timeout.
    keepScreenOn(true);

    if (widget.resumeExisting) {
      provider.resumeMatch(matchId: widget.matchId);
    } else {
      provider.startMatch(
        matchId: widget.matchId,
        playerNames: widget.playerNames,
      );
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    keepScreenOn(false);
    provider.dispose();
    super.dispose();
  }

  Future<void> _onTokenTap(LudoToken token) async {
    await provider.handleTokenTap(token);
  }

  Future<void> _executeMove(MoveOption move) async {
    await provider.executeMove(move);
  }

  // Whether the match runs is decided here only, from these three facts,
  // so no way of closing a sheet or dialog can leave it stopped (or
  // running behind a sheet when the app comes back).
  bool _appVisible = true;
  int _covers = 0;

  void _updateRunning() {
    provider.setClockRunning(
      _appVisible && _covers == 0 && !provider.isLeaving,
    );
  }

  void _setLeaving(bool leaving) {
    provider.setLeaving(leaving);
    _updateRunning();
  }

  /// A sheet or dialog of this page opens ([covered] true) or closes.
  void _setCovered(bool covered) {
    _covers += covered ? 1 : -1;
    if (mounted) _updateRunning();
  }

  /// Runs [body] with the match covered, and uncovers it however [body]
  /// ends (a choice, Android back, a tap outside, an error).
  Future<void> _whileCovered(Future<void> Function() body) async {
    _setCovered(true);
    try {
      await body();
    } finally {
      _setCovered(false);
    }
  }

  bool get _canPopFreely => provider.isGameFinished && provider.isFinished;

  /// Back arrow and Android back both land here: the player chooses to keep
  /// playing, pause (the match is saved after every roll and move and can be
  /// resumed from the tournament's match list), or cancel the match. A
  /// finished match whose result is not saved asks its own question.
  Future<void> _handleBack() async {
    if (provider.isLeaving) return;
    // The match just finished and its result is being saved: it shows next.
    if (provider.isGameFinished && provider.isLoading) return;

    if (_canPopFreely) {
      if (mounted) Navigator.pop(context, true);
      return;
    }

    // Nothing started (e.g. loading failed): just leave.
    if (provider.session == null) {
      if (mounted) Navigator.pop(context, true);
      return;
    }

    await _whileCovered(
      provider.isGameFinished ? _askLeaveUnsavedResult : _askLeave,
    );
  }

  /// The match ended but its result could not be saved. Leaving stays
  /// possible (the phone may never save it), but not by one press.
  Future<void> _askLeaveUnsavedResult() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(
          'النتيجة لسه ما اتحفظتش',
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.left,
        ),
        content: const Text(
          'لو خرجت دلوقتي المباراة هتفضل «متوقفة»، وممكن تلعبوا آخر حركة '
          'تاني لما تكملوها.',
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.left,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('الخروج رغم ذلك'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إعادة الحفظ'),
          ),
        ],
      ),
    );
    if (!mounted || leave == null) return;
    if (leave) {
      Navigator.pop(context, true);
    } else {
      await provider.retryFinishPersistence();
    }
  }

  Future<void> _askLeave() async {
    final choice = await showModalBottomSheet<_LeaveChoice>(
      context: context,
      showDragHandle: true,
      // Follows the provider: a save still running when the sheet opened
      // can fail (or finish) while it is open.
      builder: (sheetContext) => ListenableBuilder(
        listenable: provider,
        builder: (_, _) => _LeaveMatchSheet(
          saveFailed: provider.hasSnapshotSaveError,
          onlyPlayTime: provider.onlyPlayTimeUnsaved,
          saving: provider.isSavingSnapshot,
          canWithdraw: provider.withdrawablePlayers.isNotEmpty,
        ),
      ),
    );

    if (!mounted) return;
    if (choice == null || choice == _LeaveChoice.stay) return;

    if (choice == _LeaveChoice.pause) {
      await _leave(cancel: false);
      return;
    }

    if (choice == _LeaveChoice.withdraw) {
      await _withdraw();
      return;
    }

    final confirmed = await confirmCancelMatch(
      context,
      title: 'إلغاء المباراة نهائيًا؟',
    );

    if (confirmed && mounted) await _leave(cancel: true);
  }

  /// A person leaves this match only: last place with that place's
  /// normal points (decision 08, 2026-12-02).
  Future<void> _withdraw() async {
    final players = provider.withdrawablePlayers;
    if (players.isEmpty) return;

    final String? playerId = players.length == 1
        ? players.single.playerId
        : await showDialog<String>(
            context: context,
            builder: (dialogContext) => SimpleDialog(
              title: const Text(
                'مين هينسحب؟',
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.left,
              ),
              children: [
                for (final player in players)
                  SimpleDialogOption(
                    key: ValueKey('withdraw-${player.playerId}'),
                    onPressed: () =>
                        Navigator.pop(dialogContext, player.playerId),
                    child: Text(
                      player.name,
                      textDirection: textDirectionOf(player.name),
                      textAlign: TextAlign.left,
                    ),
                  ),
              ],
            ),
          );
    if (playerId == null || !mounted) return;

    final name = players.firstWhere((p) => p.playerId == playerId).name;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          'انسحاب $name؟',
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.left,
        ),
        content: const Text(
          'هياخد آخر مركز ونقطه العادية، وقطعه هتتشال من اللوحة، '
          'والدور هيعدّيه. ده للمباراة دي بس، وهيفضل في البطولة. '
          'لو ما فضلش غير الكمبيوتر، المباراة هتخلص على طول.',
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.left,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('رجوع'),
          ),
          FilledButton(
            key: const ValueKey('confirm-withdraw'),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('انسحاب'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    // Their last move landed behind the dialogs. If it ended the match, the
    // result is on screen.
    if (provider.isGameFinished) return;
    if (!provider.withdrawablePlayers.any((p) => p.playerId == playerId)) {
      _showMessage('اللاعب ده خلّص خلاص، مينفعش ينسحب.');
      return;
    }

    final done = await provider.withdrawPlayer(playerId);
    if (!mounted || done) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          provider.onlyPlayTimeUnsaved
              ? 'وقت اللعب الأخير ما اتحفظش: دوس «إعادة المحاولة» الأول.'
              : provider.hasSnapshotSaveError
              ? 'آخر حركة ما اتحفظتش: دوس «إعادة المحاولة» الأول.'
              : provider.error ?? 'استنى الحركة تخلص وجرّب تاني.',
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.left,
        ),
      ),
    );
  }

  Future<void> _leave({required bool cancel}) async {
    // From here nothing more is played: a roll or a move during the waits
    // below would be written after the player left.
    _setLeaving(true);
    try {
      // Let the last roll, move or result finish saving.
      await provider.waitForPendingSave();
      if (!mounted) return;
      // The last move landed behind the sheet and ended the match: there is
      // nothing to pause or cancel, the result is on screen.
      if (provider.isGameFinished) {
        _setLeaving(false);
        if (cancel) _showMessage('المباراة خلصت قبل ما تتلغي.');
        return;
      }
      if (cancel) {
        await sl<CancelMatch>()(widget.matchId);
      } else {
        // Keeps the play time counted since the last roll or move.
        await provider.saveProgress();
      }
      if (!mounted) return;
      // Never claim a save that did not happen: the match goes on later
      // from the last board that was saved.
      final unsaved = !cancel && provider.hasSnapshotSaveError;
      final onlyPlayTime = provider.onlyPlayTimeUnsaved;

      final messenger = ScaffoldMessenger.maybeOf(context);
      // Close this page, not whatever opened over it while leaving.
      final navigator = Navigator.of(context);
      final page = ModalRoute.of(context);
      if (page != null && !page.isCurrent) {
        navigator.popUntil((route) => route == page);
      }
      navigator.pop(true);
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              cancel
                  ? 'المباراة اتلغت.'
                  : unsaved && onlyPlayTime
                  ? 'المباراة اتحفظت، بس وقت اللعب الأخير ما اتحفظش. تقدر تكملها بزرار «كمّل».'
                  : unsaved
                  ? 'آخر حركة ما اتحفظتش. المباراة هتكمل من آخر حالة محفوظة بزرار «كمّل».'
                  : 'المباراة اتحفظت. تقدر تكملها من قائمة المباريات بزرار «كمّل».',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
          ),
        );
    } catch (e) {
      if (!mounted) return;
      _setLeaving(false);
      // The app went to the background during the cancel, when [onHide]
      // left the play time to this.
      if (!_appVisible) unawaited(provider.saveProgress());
      _showMessage(
        userMessage(
          e,
          cancel
              ? cancelMatchFailedMessage
              : 'حصلت مشكلة في إيقاف المباراة، جرّب تاني.',
        ),
      );
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            textDirection: textDirectionOf(message),
            textAlign: TextAlign.left,
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    // No Consumer around the page: each part below listens to just the
    // values it shows (context.select), so a roll or a move rebuilds the
    // card and the board that changed, not the whole Scaffold.
    return ChangeNotifierProvider<MatchGameProvider>.value(
      value: provider,
      // A bigger system font is honoured up to 1.3x here: beyond that the
      // cards would eat the board on a phone.
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: maxTextScale,
        child: _MatchPopGuard(
          onBack: _handleBack,
          // Players sit around the phone: the system bars are hidden so a
          // hand on the edge never presses Home or Back by accident.
          child: ImmersiveSystemBars(
            child: Scaffold(
              appBar: AppBar(
                toolbarHeight: 48,
                centerTitle: true,
                title: const _MatchTitle(),
                leading: _BackButton(onBack: _handleBack),
                actions: <Widget>[_AppBarAction(onSheetOpen: _setCovered)],
                bottom: const PreferredSize(
                  preferredSize: Size.fromHeight(1),
                  child: Divider(
                    height: 1,
                    thickness: 1,
                    color: Color(0xFF51465E),
                  ),
                ),
              ),
              // The chosen background pattern, like every other page.
              body: AppBackdrop(
                child: SafeArea(
                  top: false,
                  child: Stack(
                    children: <Widget>[
                      _LiveMatchLayout(
                        onTokenTap: _onTokenTap,
                        onMove: _executeMove,
                      ),
                      const _LimitLayer(),
                      const _RollNoticeLayer(),
                      const _ErrorLayer(),
                      _ResultLayer(
                        playerNames: widget.playerNames,
                        onClose: () => Navigator.pop(context, true),
                        onRematch: () =>
                            Navigator.pop(context, MatchGamePage.rematch),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MatchPopGuard extends StatelessWidget {
  final VoidCallback onBack;
  final Widget child;

  const _MatchPopGuard({required this.onBack, required this.child});

  @override
  Widget build(BuildContext context) {
    final canPop = context.select<MatchGameProvider, bool>(
      (p) => p.isGameFinished && p.isFinished,
    );
    return PopScope<Object?>(
      canPop: canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onBack();
      },
      child: child,
    );
  }
}

class _BackButton extends StatelessWidget {
  final VoidCallback onBack;

  const _BackButton({required this.onBack});

  @override
  Widget build(BuildContext context) {
    final blocked = context.select<MatchGameProvider, bool>(
      (p) => p.isLoading || p.isLeaving,
    );
    return IconButton(
      onPressed: blocked ? null : onBack,
      tooltip: 'رجوع',
      icon: const Icon(Icons.arrow_back_rounded),
    );
  }
}

/// App name plus the match's game mode, so players always know which
/// rules they are playing.
class _MatchTitle extends StatelessWidget {
  const _MatchTitle();

  @override
  Widget build(BuildContext context) {
    final rules = context.select<MatchGameProvider, GameRules?>(
      (p) => p.state?.rules,
    );
    final mode = rules == null ? null : GameMode.forRules(rules);

    // Scales down on narrow phones so the title never pushes the
    // app bar buttons out.
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'LudoRank',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
          ),
          // Both locals are final, so the check promotes them (no `!`).
          if (rules != null && mode != null) ...[
            const SizedBox(width: 8),
            GameModeLabel(
              key: const ValueKey('match-mode-label'),
              mode: mode,
              // A match saved under the mode's older rules (old Hunter).
              legacy: mode.isLegacy(rules),
            ),
          ],
        ],
      ),
    );
  }
}

/// The match length limit, when the match has one: rounds played or time
/// left, and a note on the last turn.
class _LimitLayer extends StatelessWidget {
  const _LimitLayer();

  @override
  Widget build(BuildContext context) {
    final (limit, rounds, lastTurn, finished) = context
        .select<MatchGameProvider, (MatchLimit, int, bool, bool)>(
          (p) => (p.limit, p.roundsPlayed, p.isLastTurn, p.isGameFinished),
        );
    if (limit.isNone || finished) return const SizedBox.shrink();
    final seconds = context.read<MatchGameProvider>().playSeconds;

    return Positioned(
      top: 4,
      left: 0,
      right: 0,
      child: IgnorePointer(
        child: Center(
          // Its own layer: the clock ticking every second must not repaint
          // the board under it.
          child: RepaintBoundary(
            child: ValueListenableBuilder<int>(
              valueListenable: seconds,
              builder: (context, played, _) => MatchLimitChip(
                limit: limit,
                roundsPlayed: rounds,
                playSeconds: played,
                lastTurn: lastTurn,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Small pill with the match's limit progress.
class MatchLimitChip extends StatelessWidget {
  final MatchLimit limit;
  final int roundsPlayed;
  final int playSeconds;
  final bool lastTurn;

  const MatchLimitChip({
    super.key,
    required this.limit,
    required this.roundsPlayed,
    required this.playSeconds,
    required this.lastTurn,
  });

  static String text({
    required MatchLimit limit,
    required int roundsPlayed,
    required int playSeconds,
    required bool lastTurn,
  }) {
    if (lastTurn) return 'آخر دور: الحد خلص';
    final parts = <String>[];
    if (limit.rounds != null) {
      final current = math.min(roundsPlayed + 1, limit.rounds!);
      parts.add('الدورة $current من ${limit.rounds}');
    }
    if (limit.minutes != null) {
      final left = math.max(0, limit.minutes! * 60 - playSeconds);
      final mm = (left ~/ 60).toString().padLeft(2, '0');
      final ss = (left % 60).toString().padLeft(2, '0');
      parts.add('باقي $mm:$ss');
    }
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('match-limit-chip'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: lastTurn ? const Color(0xFF8A3B12) : const Color(0xCC2B2433),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xFF51465E)),
      ),
      child: Text(
        text(
          limit: limit,
          roundsPlayed: roundsPlayed,
          playSeconds: playSeconds,
          lastTurn: lastTurn,
        ),
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
        textDirection: textDirectionOf(
          text(
            limit: limit,
            roundsPlayed: roundsPlayed,
            playSeconds: playSeconds,
            lastTurn: lastTurn,
          ),
        ),
        textAlign: TextAlign.left,
      ),
    );
  }
}

class _AppBarAction extends StatelessWidget {
  /// The look sheet opened (true) or closed (false).
  final ValueChanged<bool> onSheetOpen;

  const _AppBarAction({required this.onSheetOpen});

  @override
  Widget build(BuildContext context) {
    final (needsRetry, loading, leaving) = context
        .select<MatchGameProvider, (bool, bool, bool)>(
          (p) => (p.isGameFinished && !p.isFinished, p.isLoading, p.isLeaving),
        );
    if (!needsRetry) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SoundToggleButton(),
          // Same look sheet as every other page. The match waits while it
          // is open, like with the leave sheet.
          // Nothing opens over the match once it is being left.
          IgnorePointer(
            ignoring: leaving,
            child: ThemeModeButton(onSheetOpen: onSheetOpen),
          ),
        ],
      );
    }
    return IconButton(
      onPressed: loading
          ? null
          : context.read<MatchGameProvider>().retryFinishPersistence,
      tooltip: 'إعادة حفظ النتيجة',
      icon: const Icon(Icons.sync),
    );
  }
}

class _RollNoticeLayer extends StatelessWidget {
  const _RollNoticeLayer();

  @override
  Widget build(BuildContext context) {
    final notice = context.select<MatchGameProvider, RollNotice?>(
      (p) => p.rollNotice,
    );
    if (notice == null) return const SizedBox.shrink();

    // A notice about a top-row player's roll faces that player.
    var facesFarSide = false;
    for (final player in context.read<MatchGameProvider>().players) {
      if (player.playerId == notice.playerId) {
        facesFarSide = MatchSeatLayout.facesFarSide(player.color);
      }
    }

    return Positioned.fill(
      child: IgnorePointer(
        child: Center(
          child: RotatedBox(
            quarterTurns: facesFarSide ? 2 : 0,
            child: _RollNoticeBanner(notice: notice),
          ),
        ),
      ),
    );
  }
}

class _ErrorLayer extends StatelessWidget {
  const _ErrorLayer();

  @override
  Widget build(BuildContext context) {
    final (error, saveFailed, saving) = context
        .select<MatchGameProvider, (String?, bool, bool)>(
          (p) => (p.error, p.hasSnapshotSaveError, p.isSavingSnapshot),
        );
    if (error == null && !saveFailed) return const SizedBox.shrink();
    final provider = context.read<MatchGameProvider>();
    return Positioned(
      left: 10,
      right: 10,
      bottom: 8,
      // A failed save blocks play until it is saved: the message stays,
      // with the one button that unblocks it, instead of a close button.
      child: _ErrorBanner(
        message: error ?? 'آخر حركة ما اتحفظتش. دوس "إعادة المحاولة".',
        onClose: saveFailed ? null : provider.clearError,
        onRetry: saveFailed ? provider.retrySnapshotSave : null,
        retrying: saveFailed && saving,
      ),
    );
  }
}

class _ResultLayer extends StatelessWidget {
  final Map<String, String> playerNames;
  final VoidCallback onClose;
  final VoidCallback onRematch;

  const _ResultLayer({
    required this.playerNames,
    required this.onClose,
    required this.onRematch,
  });

  @override
  Widget build(BuildContext context) {
    // completedPlayers is filled exactly when the match becomes finished,
    // so the status flags are enough to know when to rebuild.
    final (finished, saved, loading) = context
        .select<MatchGameProvider, (bool, bool, bool)>(
          (p) => (p.isGameFinished, p.isFinished, p.isLoading),
        );
    if (!finished) return const SizedBox.shrink();

    final provider = context.read<MatchGameProvider>();
    return Positioned.fill(
      child: IgnorePointer(
        ignoring: loading,
        child: LudoGameResultOverlay(
          players: provider.completedPlayers,
          playerNames: playerNames,
          isSaved: saved,
          isLoading: loading,
          onRetry: provider.retryFinishPersistence,
          onClose: saved ? onClose : null,
          onRematch: saved ? onRematch : null,
          gameResult: provider.result,
          matchPlayers: provider.session?.matchPlayers ?? const <MatchPlayer>[],
          gamePlayers: provider.players,
          sounds: provider.sounds,
          endedByLimit: provider.endedByLimit,
          lengthLabel: matchLengthLabel(
            rounds: provider.roundsPlayed,
            turns: provider.session?.state.record.turns ?? 0,
            playSeconds: provider.playSeconds.value,
          ),
        ),
      ),
    );
  }
}

class _LiveMatchLayout extends StatelessWidget {
  final ValueChanged<LudoToken> onTokenTap;
  final Future<void> Function(MoveOption) onMove;

  const _LiveMatchLayout({required this.onTokenTap, required this.onMove});

  @override
  Widget build(BuildContext context) {
    // Only the seating changes this layout: which colours play, and
    // whether the match is loaded. Turns and moves rebuild the parts.
    final (loaded, error, colors) = context
        .select<MatchGameProvider, (bool, String?, String)>(
          (p) => (
            p.players.isNotEmpty && p.currentPlayer != null,
            p.players.isEmpty ? p.error : null,
            p.players.map((player) => player.color.name).join(','),
          ),
        );

    if (!loaded) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            error ?? 'جارٍ تحميل المباراة...',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
            textDirection: textDirectionOf(error ?? 'جارٍ تحميل المباراة...'),
          ),
        ),
      );
    }

    bool plays(LudoPlayerColor color) => colors.split(',').contains(color.name);

    return LayoutBuilder(
      builder: (context, constraints) {
        final shortScreen = constraints.maxHeight < 630;
        // Card heights follow the (clamped) text size instead of fixed
        // numbers, so a bigger font never pushes text out of a card.
        final textScaler = MediaQuery.textScalerOf(context);
        final heights = (
          active: LudoMatchPlayerSection.activeHeightFor(textScaler),
          inactive: LudoMatchPlayerSection.inactiveHeightFor(textScaler),
        );
        // A small space between the cards and the board.
        final rowGap = shortScreen ? 8.0 : 12.0;
        final sidePadding = constraints.maxWidth < 360 ? 8.0 : 12.0;
        // The board reaches closer to the screen edges than the cards
        // (6dp, 4 on a small phone): a 412dp phone gets a 400dp board.
        // Everything on it is sized from its cells, so it all grows too.
        final boardPadding = constraints.maxWidth < 360 ? 4.0 : 6.0;

        final topHasPlayers = MatchSeatLayout.topRow.any(plays);
        final bottomHasPlayers = MatchSeatLayout.bottomRow.any(plays);

        // The cards, the board and the gaps between them form one group
        // that is centred on the screen: the cards always touch the board,
        // and any spare height goes above and below the whole group.
        const verticalPadding = 5.0;
        final width = math.min(constraints.maxWidth, 560.0) - sidePadding * 2;
        final boardWidth = math.min(
          constraints.maxWidth - boardPadding * 2,
          560.0,
        );
        final rowsHeight =
            (topHasPlayers ? heights.active + rowGap : 0) +
            (bottomHasPlayers ? heights.active + rowGap : 0);
        final boardSide = math.max(
          0.0,
          math.min(
            boardWidth,
            constraints.maxHeight - verticalPadding * 2 - rowsHeight,
          ),
        );

        Widget row(List<LudoPlayerColor> colors, {required bool top}) {
          return SizedBox(
            width: width,
            height: heights.active,
            child: _buildHomeSideRow(
              colors: colors,
              facesFarSide: top,
              plays: plays,
              activeHeight: heights.active,
              inactiveHeight: heights.inactive,
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: verticalPadding),
          child: Center(
            child: Column(
              key: const ValueKey<String>('match-seat-group'),
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (topHasPlayers) ...<Widget>[
                  row(MatchSeatLayout.topRow, top: true),
                  SizedBox(height: rowGap),
                ],
                SizedBox.square(
                  dimension: boardSide,
                  child: _BoardSlot(onTokenTap: onTokenTap, onMove: onMove),
                ),
                if (bottomHasPlayers) ...<Widget>[
                  SizedBox(height: rowGap),
                  row(MatchSeatLayout.bottomRow, top: false),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  /// The two slots follow the physical homes and never reorder the colors.
  /// LTR slots preserve green/yellow and red/blue board-side positioning;
  /// each player's own contents stay RTL Arabic.
  ///
  /// [facesFarSide] is the row above the board: its cards are turned 180°
  /// so those players read them from their side ([MatchSeatLayout]).
  Widget _buildHomeSideRow({
    required List<LudoPlayerColor> colors,
    required bool facesFarSide,
    required bool Function(LudoPlayerColor) plays,
    required double activeHeight,
    required double inactiveHeight,
  }) {
    Widget slot(LudoPlayerColor color) {
      if (!plays(color)) return const SizedBox.shrink();
      return _PlayerSlot(
        color: color,
        facesFarSide: facesFarSide,
        activeHeight: activeHeight,
        inactiveHeight: inactiveHeight,
      );
    }

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        children: <Widget>[
          Expanded(child: slot(colors[0])),
          const SizedBox(width: 7),
          Expanded(child: slot(colors[1])),
        ],
      ),
    );
  }
}

/// One player's card. Rebuilds only when what this card shows changes:
/// a waiting player's card ignores the other players' rolls and moves.
class _PlayerSlot extends StatelessWidget {
  final LudoPlayerColor color;
  final bool facesFarSide;
  final double activeHeight;
  final double inactiveHeight;

  const _PlayerSlot({
    required this.color,
    required this.facesFarSide,
    required this.activeHeight,
    required this.inactiveHeight,
  });

  @override
  Widget build(BuildContext context) {
    final card = context.select<MatchGameProvider, _CardData?>((p) {
      LudoPlayer? player;
      for (final candidate in p.players) {
        if (candidate.color == color) player = candidate;
      }
      if (player == null) return null;

      // While the die tumbles, the roller's card stays the active one with
      // their pre-roll turn, even if the roll already passed the turn.
      final dice = p.diceRoll;
      final shownCurrent = dice?.playerId ?? p.currentPlayerId;
      final isCurrent = player.playerId == shownCurrent;
      if (!isCurrent) {
        return _CardData.waiting(
          player,
          withdrawn: p.state?.isWithdrawn(player.playerId) ?? false,
        );
      }

      if (dice != null) {
        return _CardData(
          player: player,
          isCurrent: true,
          turnState: dice.turnStateBefore,
          availableRolls: const AvailableRolls(),
          canRoll: false,
          selectedRollSequence: null,
          dice: dice,
        );
      }

      return _CardData(
        player: player,
        isCurrent: true,
        turnState: p.turnState,
        availableRolls: p.availableRolls,
        canRoll: p.canRollDice,
        selectedRollSequence: p.selectedRollSequence,
      );
    });
    if (card == null) return const SizedBox.shrink();

    final provider = context.read<MatchGameProvider>();
    final height = card.isCurrent ? activeHeight : inactiveHeight;

    // A card that grows or shrinks with the turn stays against the board.
    return Align(
      alignment: facesFarSide ? Alignment.bottomCenter : Alignment.topCenter,
      child: SizedBox(
        width: double.infinity,
        height: height,
        child: RotatedBox(
          quarterTurns: facesFarSide ? 2 : 0,
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: LudoMatchPlayerSection(
              isBot: card.player.isBot,
              withdrawn: card.withdrawn,
              player: card.player,
              isCurrent: card.isCurrent,
              turnState: card.turnState,
              availableRolls: card.availableRolls,
              canRoll: card.canRoll,
              onRoll: () {
                unawaited(provider.rollDice());
              },
              height: height,
              onAvailableRollTap: provider.handleAvailableRollTap,
              selectedRollSequence: card.selectedRollSequence,
              rollingDie: switch (card.dice) {
                final dice? => (
                  id: dice.id,
                  value: dice.value,
                  duration: dice.duration,
                ),
                null => null,
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// What one card shows; equal data means the card does not rebuild.
@immutable
class _CardData {
  final LudoPlayer player;
  final bool isCurrent;
  final TurnState? turnState;
  final AvailableRolls availableRolls;
  final bool canRoll;
  final int? selectedRollSequence;
  final DiceRollAnimation? dice;
  final bool withdrawn;

  const _CardData({
    required this.player,
    required this.isCurrent,
    required this.turnState,
    required this.availableRolls,
    required this.canRoll,
    required this.selectedRollSequence,
    this.dice,
  }) : withdrawn = false;

  const _CardData.waiting(this.player, {this.withdrawn = false})
    : isCurrent = false,
      turnState = null,
      availableRolls = const AvailableRolls(),
      canRoll = false,
      selectedRollSequence = null,
      dice = null;

  @override
  bool operator ==(Object other) =>
      other is _CardData &&
      other.player == player &&
      other.isCurrent == isCurrent &&
      other.turnState == turnState &&
      other.availableRolls == availableRolls &&
      other.canRoll == canRoll &&
      other.selectedRollSequence == selectedRollSequence &&
      other.dice == dice &&
      other.withdrawn == withdrawn;

  @override
  int get hashCode => Object.hash(
    player,
    isCurrent,
    turnState,
    availableRolls,
    canRoll,
    selectedRollSequence,
    dice,
    withdrawn,
  );
}

/// The board, rebuilt only when what it draws or accepts changes.
class _BoardSlot extends StatelessWidget {
  final ValueChanged<LudoToken> onTokenTap;
  final Future<void> Function(MoveOption) onMove;

  const _BoardSlot({required this.onTokenTap, required this.onMove});

  @override
  Widget build(BuildContext context) {
    final provider = context.read<MatchGameProvider>();
    final board = context.select<MatchGameProvider, _BoardData>(
      (p) => (
        players: p.boardPlayers,
        rules: p.rules,
        currentPlayerId: p.currentPlayerId,
        moves: p.availableMoves,
        selectedTokenId: p.selectedTokenId,
        selectedRoll: p.selectedRollSequence,
        // Held while the match does not run (a sheet or dialog over it,
        // the app in the background), and played once it runs again.
        pending: p.isSnapshotSaveBlocked || !p.isRunning
            ? null
            : p.pendingAutoMove,
        destinations: p.selectedMoveDestinations,
        selectableRolls: p.selectableRolls,
        inputLocked: p.isDiceRolling || p.isLeaving || p.hasSnapshotSaveError,
      ),
    );

    return LudoMatchBoard(
      players: board.players,
      rules: board.rules,
      currentPlayerId: board.currentPlayerId,
      availableMoves: board.moves,
      selectedTokenId: board.selectedTokenId,
      selectedRollSequence: board.selectedRoll,
      pendingAutoMove: board.pending,
      onTokenTap: onTokenTap,
      legalMoveDestinations: board.destinations,
      rollValueForMove: provider.rollValueForMove,
      onMoveTap: onMove,
      // الرميات التي تناسب التوكن المحدد فقط.
      selectableRolls: board.selectableRolls,
      onAvailableRollTap: provider.handleAvailableRollTap,
      sounds: provider.sounds,
      inputLocked: board.inputLocked,
      onAnimatingChanged: provider.setBoardAnimating,
    );
  }
}

/// What the board shows; records compare field by field (lists by
/// identity, which the provider keeps stable per engine state).
typedef _BoardData = ({
  List<LudoPlayer> players,
  GameRules rules,
  String? currentPlayerId,
  List<MoveOption> moves,
  String? selectedTokenId,
  int? selectedRoll,
  MoveOption? pending,
  Map<Position, List<MoveOption>> destinations,
  AvailableRolls selectableRolls,
  bool inputLocked,
});

class _ErrorBanner extends StatelessWidget {
  final String message;

  /// Hides the message. Null when it must stay.
  final VoidCallback? onClose;

  /// Saves again after a failed save. Shown instead of [onClose].
  final VoidCallback? onRetry;

  /// The retry is saving now.
  final bool retrying;

  const _ErrorBanner({
    required this.message,
    this.onClose,
    this.onRetry,
    this.retrying = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(14),
      color: Theme.of(context).colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: <Widget>[
            Icon(
              Icons.error_outline,
              color: Theme.of(context).colorScheme.onErrorContainer,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onErrorContainer,
                ),
                textDirection: textDirectionOf(message),
                textAlign: TextAlign.left,
              ),
            ),
            if (onRetry != null)
              TextButton(
                key: const ValueKey('retry-save'),
                onPressed: retrying ? null : onRetry,
                child: Text(
                  retrying ? 'بيحفظ...' : 'إعادة المحاولة',
                  textDirection: TextDirection.rtl,
                ),
              )
            else if (onClose != null)
              IconButton(
                onPressed: onClose,
                icon: const Icon(Icons.close),
                color: Theme.of(context).colorScheme.onErrorContainer,
              ),
          ],
        ),
      ),
    );
  }
}

enum _LeaveChoice { stay, pause, withdraw, cancel }

class _LeaveMatchSheet extends StatelessWidget {
  final bool saveFailed;

  /// The failed save held only the play time: the board is saved.
  final bool onlyPlayTime;

  /// The last roll or move is being saved now.
  final bool saving;

  /// A person can still withdraw from this match.
  final bool canWithdraw;

  const _LeaveMatchSheet({
    required this.saveFailed,
    this.onlyPlayTime = false,
    this.saving = false,
    this.canWithdraw = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'الخروج من المباراة',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
              textDirection: TextDirection.rtl,
            ),
            const SizedBox(height: 6),
            Text(
              saveFailed && onlyPlayTime
                  ? 'خد بالك: وقت اللعب الأخير ما اتحفظش. لو خرجت، هيتحسب من آخر وقت محفوظ.'
                  : saveFailed
                  ? 'خد بالك: آخر حركة ما اتحفظتش. لو خرجت، المباراة هتكمل من آخر حالة محفوظة.'
                  : saving
                  ? 'بيحفظ آخر حركة...'
                  : 'المباراة محفوظة بعد كل رمية وحركة.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: saveFailed ? scheme.error : scheme.onSurfaceVariant,
              ),
              textDirection: TextDirection.rtl,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => Navigator.pop(context, _LeaveChoice.stay),
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text(
                'كمّل اللعب',
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.left,
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => Navigator.pop(context, _LeaveChoice.pause),
              icon: const Icon(Icons.pause_rounded),
              label: const Text(
                'إيقاف مؤقت والخروج (تكملها بعدين)',
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.left,
              ),
            ),
            if (canWithdraw) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const ValueKey('leave-withdraw'),
                onPressed: () => Navigator.pop(context, _LeaveChoice.withdraw),
                icon: const Icon(Icons.logout_rounded),
                label: const Text(
                  'انسحاب لاعب من المباراة دي',
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.left,
                ),
              ),
            ],
            const SizedBox(height: 8),
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: scheme.error),
              onPressed: () => Navigator.pop(context, _LeaveChoice.cancel),
              icon: const Icon(Icons.cancel_outlined),
              label: const Text(
                'إلغاء المباراة نهائيًا',
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.left,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows a roll that ended the turn without a move, so players see what
/// was rolled before the next player's card takes over.
class _RollNoticeBanner extends StatelessWidget {
  final RollNotice notice;

  const _RollNoticeBanner({required this.notice});

  @override
  Widget build(BuildContext context) {
    final message = notice.turnCancelled
        ? 'تالت 6 في نفس الدور: الدور اتلغى'
        : 'مفيش حركة متاحة';

    return Material(
      elevation: 10,
      color: const Color(0xEE1B1524),
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            MatchDieFace(value: notice.value, size: 40),
            const SizedBox(width: 12),
            // A long name or a big font wraps instead of overflowing.
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    notice.playerName,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                    textDirection: textDirectionOf(notice.playerName),
                    textAlign: TextAlign.left,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    message,
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                    textDirection: textDirectionOf(message),
                    textAlign: TextAlign.left,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
