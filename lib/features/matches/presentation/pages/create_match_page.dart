import 'package:ludo_rank/core/errors/user_message.dart';
import 'package:ludo_rank/shared/widgets/arabic_text.dart';

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/shared/widgets/app_ui.dart';
import 'package:uuid/uuid.dart';

import 'package:ludo_rank/core/dependency_injection/injection_container.dart';

import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/ludo_game/presentation/widgets/game_mode_widgets.dart';
import 'package:ludo_rank/features/matches/domain/entities/match.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/matches/domain/repositories/match_repository.dart';
import 'package:ludo_rank/features/match_players/domain/repositories/match_player_repository.dart';
import 'package:ludo_rank/features/match_players/domain/entities/match_player.dart';
import 'package:ludo_rank/features/matches/domain/Use-cases/create_match.dart';
import 'package:ludo_rank/features/matches/domain/services/seat_draw.dart';
import 'package:ludo_rank/features/matches/presentation/seat_colors.dart';
import 'package:ludo_rank/features/matches/presentation/widgets/seat_order_dialog.dart';
import 'package:ludo_rank/features/ludo_game/presentation/pages/match_game_page.dart';
import 'package:ludo_rank/features/tournament_players/presentation/providers/tournament_player_provider.dart';
import 'package:ludo_rank/features/tournaments/domain/repositories/tournament_repository.dart';
import 'package:ludo_rank/features/players/data/bot_player_store.dart';
import 'package:ludo_rank/features/players/domain/bot_players.dart';
import 'package:ludo_rank/features/players/presentation/providers/player_provider.dart';
import 'package:ludo_rank/shared/widgets/app_scaffold.dart';

/// A match to start again with the same players ("نفس اللاعبين تاني").
class MatchSetup {
  /// In seat order.
  final List<String> playerIds;
  final String gameModeId;
  final MatchLimit limit;

  /// The tournament's final (see [Match.isFinal]).
  final bool isFinal;

  const MatchSetup({
    required this.playerIds,
    required this.gameModeId,
    this.limit = MatchLimit.none,
    this.isFinal = false,
  });

  /// Reads [matchId]'s players (seat order), mode and limit.
  static Future<MatchSetup?> ofMatch(String matchId) async {
    final match = await sl<MatchRepository>().getById(matchId);
    if (match == null) return null;
    final players = await sl<MatchPlayerRepository>().getMatchPlayers(matchId);
    players.sort((a, b) => a.seat.compareTo(b.seat));
    return MatchSetup(
      playerIds: [for (final p in players) p.playerId],
      gameModeId: match.gameModeId,
      // One limit per match: an old match with both keeps its rounds.
      limit: match.limit.isSingle
          ? match.limit
          : MatchLimit(rounds: match.limit.rounds),
    );
  }
}

/// Opens [CreateMatchPage] with [matchId]'s players already picked.
/// Returns when that page closes.
Future<void> openRematch(BuildContext context, String matchId) async {
  final match = await sl<MatchRepository>().getById(matchId);
  final setup = await MatchSetup.ofMatch(matchId);
  if (match == null || setup == null || !context.mounted) return;
  await Navigator.of(context).push<bool>(
    MaterialPageRoute<bool>(
      builder: (_) =>
          CreateMatchPage(tournamentId: match.tournamentId, initial: setup),
    ),
  );
}

class CreateMatchPage extends StatefulWidget {
  final String tournamentId;

  /// Players, mode and limit to start with (a rematch).
  final MatchSetup? initial;

  /// Source for the seat draw. Defaults to `Random.secure()`; tests pass a
  /// seeded one.
  final Random? random;

  const CreateMatchPage({
    super.key,
    required this.tournamentId,
    this.random,
    this.initial,
  });

  @override
  State<CreateMatchPage> createState() => _CreateMatchPageState();
}

class _CreateMatchPageState extends State<CreateMatchPage> {
  final TournamentPlayerProvider tournamentPlayerProvider =
      sl<TournamentPlayerProvider>();

  final CreateMatch createMatch = sl<CreateMatch>();
  final PlayerProvider playerProvider = sl<PlayerProvider>();
  final Uuid uuid = const Uuid();

  int? _playersCount;

  /// Seats filled by computer players (the rest are people).
  int _botCount = 0;

  /// People to pick: the match's players minus the computer ones.
  int get _humans => (_playersCount ?? 0) - _botCount;

  void _setBotCount(int count) {
    final players = _playersCount;
    if (players == null) return;
    setState(() {
      _botCount = count.clamp(0, players - 1);
      while (_selectedPlayerIds.length > _humans) {
        _selectedPlayerIds.remove(_selectedPlayerIds.last);
      }
    });
  }

  final Set<String> _selectedPlayerIds = {};

  bool _isCreating = false;

  /// Seat draw (on by default): seats are dealt at random when the match
  /// is created. Off: seats follow the order the players were picked in.
  bool _drawSeats = true;

  late final Random _random = widget.random ?? Random.secure();

  /// The tournament's allowed modes (null while loading).
  Set<GameMode>? _allowedModes;
  bool _modesLoadFailed = false;

  /// The match's mode: set automatically when the tournament allows one
  /// mode, otherwise null until the user picks one.
  GameMode? _gameMode;

  /// Optional length limit: off unless the organiser picks one.
  MatchLimit _limit = MatchLimit.none;

  /// Finished matches each player played in this tournament (for "who
  /// plays next"). Empty until loaded.
  Map<String, int> _played = const {};

  @override
  void initState() {
    super.initState();

    final initial = widget.initial;
    if (initial != null) {
      _playersCount = initial.playerIds.length;
      _botCount = initial.playerIds.where(BotPlayers.isBot).length;
      _selectedPlayerIds.addAll(
        initial.playerIds.where((id) => !BotPlayers.isBot(id)),
      );
      _limit = initial.limit;
    }

    tournamentPlayerProvider.loadPlayers(widget.tournamentId);
    playerProvider.loadPlayers();
    _loadGameModes();
    _loadPlayedCounts();
  }

  Future<void> _loadPlayedCounts() async {
    try {
      final results = await sl<MatchPlayerRepository>()
          .getFinishedTournamentMatchPlayers(widget.tournamentId);
      final counts = <String, int>{};
      final seen = <String>{};
      for (final result in results) {
        if (!seen.add('${result.matchId}:${result.playerId}')) continue;
        counts[result.playerId] = (counts[result.playerId] ?? 0) + 1;
      }
      if (mounted) setState(() => _played = counts);
    } catch (e) {
      debugPrint('Played counts load failed: $e');
    }
  }

  int _playedBy(String playerId) => _played[playerId] ?? 0;

  /// The tournament's players, the ones who played the fewest matches
  /// first (the list order otherwise).
  List<T> _byLeastPlayed<T>(List<T> players, String Function(T) idOf) {
    final order = [for (var i = 0; i < players.length; i++) i];
    order.sort((a, b) {
      final byPlayed = _playedBy(
        idOf(players[a]),
      ).compareTo(_playedBy(idOf(players[b])));
      return byPlayed != 0 ? byPlayed : a.compareTo(b);
    });
    return [for (final i in order) players[i]];
  }

  /// Picks every player when the tournament has exactly as many as the
  /// match needs, otherwise the ones who played the fewest matches.
  void _quickPick(List<String> orderedIds) {
    if (_playersCount == null) return;
    final count = _humans;
    setState(() {
      _selectedPlayerIds
        ..clear()
        ..addAll(orderedIds.take(count));
    });
  }

  Future<void> _loadGameModes() async {
    if (_modesLoadFailed) setState(() => _modesLoadFailed = false);

    Set<GameMode>? modes;
    try {
      final tournament = await sl<TournamentRepository>().getTournamentById(
        widget.tournamentId,
      );
      modes = tournament?.gameModes;
    } catch (e) {
      debugPrint('Tournament game modes load failed: $e');
    }

    if (!mounted) return;
    setState(() {
      // No guessing on failure: the match waits until the real modes load.
      _modesLoadFailed = modes == null;
      _allowedModes = modes;
      _gameMode = modes != null && modes.length == 1 ? modes.single : null;
      final wanted = GameMode.fromId(widget.initial?.gameModeId ?? '');
      if (_gameMode == null && wanted != null && modes != null) {
        if (modes.contains(wanted)) _gameMode = wanted;
      }
    });
  }

  /// Sets how many play and fills the seats right away with the players
  /// who played the fewest matches ([orderedIds] is least-played first;
  /// ties keep the list order). The organiser can still swap anyone.
  void _selectPlayersCount(int count, List<String> orderedIds) {
    setState(() {
      _playersCount = count;
      _botCount = _botCount.clamp(0, count - 1);
      _selectedPlayerIds
        ..clear()
        ..addAll(orderedIds.take(_humans));
    });
  }

  void _togglePlayer(String playerId) {
    if (_playersCount == null) {
      return;
    }

    setState(() {
      if (_selectedPlayerIds.contains(playerId)) {
        _selectedPlayerIds.remove(playerId);
        return;
      }

      if (_selectedPlayerIds.length >= _humans) {
        return;
      }

      _selectedPlayerIds.add(playerId);
    });
  }

  bool get _canCreateMatch {
    return _playersCount != null &&
        _selectedPlayerIds.length == _humans &&
        _gameMode != null &&
        !_isCreating;
  }

  Future<void> _createNewMatch() async {
    if (!_canCreateMatch) {
      return;
    }

    final picked = [
      ..._selectedPlayerIds,
      for (final number in BotPlayers.numbers.take(_botCount))
        BotPlayers.idOf(number),
    ];
    final seating = await showDialog<SeatOrderResult>(
      context: context,
      builder: (_) => SeatOrderDialog(
        initialOrder: _drawSeats ? drawSeats(picked, _random) : picked,
        playerName: playerProvider.getPlayerName,
        redraw: _drawSeats ? () => drawSeats(picked, _random) : null,
        random: _random,
      ),
    );

    if (seating == null || !mounted) {
      return;
    }

    final selectedPlayers = seating.order;

    setState(() {
      _isCreating = true;
    });

    try {
      final now = DateTime.now();

      final match = Match(
        id: uuid.v4(),
        tournamentId: widget.tournamentId,
        playersCount: _playersCount!,
        status: MatchStatus.pending,
        createdAt: now,
        updatedAt: now,
        gameModeId: _gameMode!.id,
        limit: _limit,
        startingSeat: seating.startingSeat,
        isFinal: _isFinal,
      );

      await sl<BotPlayerStore>().ensure(_botCount);
      await playerProvider.loadPlayers();

      final playerNames = <String, String>{
        for (final playerId in selectedPlayers)
          playerId: playerProvider.getPlayerName(playerId),
      };

      if (playerNames.values.any((name) => name == 'لاعب غير معروف')) {
        throw StateError('حصلت مشكلة في تحميل أسماء كل اللاعبين المختارين.');
      }
      final matchPlayers = <MatchPlayer>[];

      for (var i = 0; i < selectedPlayers.length; i++) {
        matchPlayers.add(
          MatchPlayer(
            id: uuid.v4(),
            matchId: match.id,
            playerId: selectedPlayers[i],
            seat: i + 1,
            rank: null,
            points: 0,
            finished: false,
          ),
        );
      }

      await createMatch(match: match, players: matchPlayers);

      if (!mounted) {
        return;
      }

      // Wait for the game page to close before returning to the match list,
      // so the list reloads with the match's real status. (pushReplacement
      // returned to the list immediately, while the match was still pending,
      // and a paused match then showed "start" instead of "resume".)
      final closed = await Navigator.of(context).push<Object?>(
        MaterialPageRoute<Object?>(
          builder: (_) =>
              MatchGamePage(matchId: match.id, playerNames: playerNames),
        ),
      );

      if (!mounted) return;
      if (closed == MatchGamePage.rematch && !_isFinal) {
        // Same players again: they stay picked, only the seats are new.
        setState(() => _isCreating = false);
        // The match just played counts now: refresh "who played least".
        await _loadPlayedCounts();
        if (!mounted) return;
        await _createNewMatch();
        return;
      }
      Navigator.of(context).pop(true);
      return;
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            userMessage(e, 'حصلت مشكلة في إنشاء المباراة، جرّب تاني.'),
            textDirection: textDirectionOf(
              userMessage(e, 'حصلت مشكلة في إنشاء المباراة، جرّب تاني.'),
            ),
            textAlign: TextAlign.left,
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isCreating = false;
        });
      }
    }
  }

  bool get _isFinal => widget.initial?.isFinal ?? false;

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: _isFinal ? 'النهائي' : 'إنشاء مباراة',
      body: ListenableBuilder(
        listenable: tournamentPlayerProvider,
        builder: (context, _) {
          if (tournamentPlayerProvider.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          if (tournamentPlayerProvider.error != null) {
            return Center(
              child: Text(
                tournamentPlayerProvider.error!,
                textDirection: textDirectionOf(tournamentPlayerProvider.error!),
                textAlign: TextAlign.left,
              ),
            );
          }

          final players = _byLeastPlayed(
            tournamentPlayerProvider.players,
            (p) => p.playerId,
          );
          final fewest = players.isEmpty
              ? 0
              : _playedBy(players.first.playerId);
          final someoneAhead = players.any(
            (p) => _playedBy(p.playerId) > fewest,
          );

          if (players.isEmpty) {
            return const Center(
              child: Text(
                'لسه مفيش لاعبين في البطولة',
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.left,
              ),
            );
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_isFinal) ...[
                  const FinalBanner(),
                  const SizedBox(height: 16),
                ],
                const _StepTitle(number: 1, title: 'عدد اللاعبين في المباراة'),

                const SizedBox(height: 12),

                Row(
                  children: [
                    Expanded(
                      child: _PlayersCountButton(
                        count: 2,
                        selected: _playersCount == 2,
                        onTap: () {
                          _selectPlayersCount(2, [
                            for (final p in players) p.playerId,
                          ]);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _PlayersCountButton(
                        count: 3,
                        selected: _playersCount == 3,
                        onTap: () {
                          _selectPlayersCount(3, [
                            for (final p in players) p.playerId,
                          ]);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _PlayersCountButton(
                        count: 4,
                        selected: _playersCount == 4,
                        onTap: () {
                          _selectPlayersCount(4, [
                            for (final p in players) p.playerId,
                          ]);
                        },
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 24),

                _StepTitle(
                  number: 2,
                  title: 'نمط المباراة',
                  trailing: GameModesGuideButton(highlight: _allowedModes),
                ),

                const SizedBox(height: 10),

                _GameModeSection(
                  allowed: _allowedModes,
                  loadFailed: _modesLoadFailed,
                  onRetry: _loadGameModes,
                  selected: _gameMode,
                  onChanged: (mode) => setState(() => _gameMode = mode),
                ),

                const SizedBox(height: 16),

                const _StepTitle(number: 3, title: 'ترتيب المقاعد'),

                const SizedBox(height: 12),

                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: true,
                      icon: Icon(Icons.casino_outlined),
                      label: Text(
                        'قرعة',
                        textDirection: TextDirection.rtl,
                        textAlign: TextAlign.left,
                      ),
                    ),
                    ButtonSegment(
                      value: false,
                      icon: Icon(Icons.format_list_numbered),
                      label: Text(
                        'ترتيب يدوي',
                        textDirection: TextDirection.rtl,
                        textAlign: TextAlign.left,
                      ),
                    ),
                  ],
                  selected: {_drawSeats},
                  onSelectionChanged: (selection) {
                    setState(() => _drawSeats = selection.single);
                  },
                ),

                const SizedBox(height: 8),

                Text(
                  _drawSeats
                      ? 'المقاعد هتتوزع بالقرعة لما تدوس إنشاء، '
                            'وهناك تختار مين يبدأ أو تخليها عشوائي.'
                      : 'المقاعد بترتيب اختيارك، '
                            'وقبل البداية تختار مين يبدأ أو تخليها عشوائي.',
                  style: Theme.of(context).textTheme.bodySmall,
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.left,
                ),

                const SizedBox(height: 24),

                if (_playersCount != null && !_isFinal) ...[
                  _BotCountRow(
                    count: _botCount,
                    max: _playersCount! - 1,
                    onChanged: _setBotCount,
                  ),
                  const SizedBox(height: 16),
                ],

                if (_playersCount == null) const _ChooseCountHint(),

                if (_playersCount != null) ...[
                  _StepTitle(
                    number: 4,
                    title: _humans == 1
                        ? 'اختار لاعب'
                        : 'اختار $_humans لاعبين',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (players.length >= _humans && _humans > 0)
                          TextButton.icon(
                            key: const ValueKey('quick-pick-players'),
                            onPressed: () => _quickPick([
                              for (final p in players) p.playerId,
                            ]),
                            icon: Icon(
                              players.length == _humans
                                  ? Icons.select_all_rounded
                                  : Icons.hourglass_bottom_rounded,
                              size: 18,
                            ),
                            label: Text(
                              players.length == _humans
                                  ? 'اختار الكل'
                                  : 'الأقل لعبًا',
                              textDirection: TextDirection.rtl,
                            ),
                          ),
                        Text(
                          '${_selectedPlayerIds.length}/$_humans',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: accentInk(context),
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                      ],
                    ),
                  ),

                  if (someoneAhead) ...[
                    const SizedBox(height: 6),
                    Text(
                      'اللي لعبوا أقل في البطولة فوق، وعليهم علامة ⏳.',
                      style: Theme.of(context).textTheme.bodySmall,
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.left,
                    ),
                  ],

                  const SizedBox(height: 12),

                  ...players.map((tournamentPlayer) {
                    final playerId = tournamentPlayer.playerId;

                    final selected = _selectedPlayerIds.contains(playerId);

                    final disabled =
                        !selected && _selectedPlayerIds.length >= _humans;

                    final seat = selected ? _getSeat(playerId) : 0;

                    final played = _playedBy(playerId);
                    final behind = someoneAhead && played == fewest;

                    final showSeat = selected && !_drawSeats;

                    final tileColor = !selected
                        ? Theme.of(context).colorScheme.surfaceContainerHighest
                        : showSeat
                        ? seatColor(seat, _playersCount!)
                        : Theme.of(context).colorScheme.primary;

                    final backgroundColor = selected
                        ? tileColor.withValues(alpha: 0.16)
                        : Theme.of(context).colorScheme.surface;

                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      color: backgroundColor,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: selected
                              ? tileColor
                              : Theme.of(context).colorScheme.outlineVariant,
                          width: selected ? 1.5 : 0.7,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: CheckboxListTile(
                        value: selected,
                        onChanged: disabled
                            ? null
                            : (_) {
                                _togglePlayer(playerId);
                              },
                        activeColor: selected ? tileColor : null,
                        secondary: showSeat
                            ? CircleAvatar(
                                backgroundColor: tileColor,
                                child: Text(
                                  '$seat',
                                  style: TextStyle(
                                    color: onSeatColor(tileColor),
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              )
                            : CircleAvatar(
                                child: Icon(
                                  selected
                                      ? Icons.casino_outlined
                                      : Icons.person_outline,
                                ),
                              ),
                        title: Text(
                          playerProvider.getPlayerName(playerId),
                          style: TextStyle(
                            fontWeight: selected
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                          textDirection: textDirectionOf(
                            playerProvider.getPlayerName(playerId),
                          ),
                          textAlign: TextAlign.left,
                        ),
                        subtitle: Text(
                          [
                            '${behind ? '⏳ ' : ''}لعب ${matchesLabel(played)}',
                            if (selected)
                              showSeat ? 'المقعد: $seat' : 'المقعد بالقرعة',
                          ].join(' · '),
                          style: TextStyle(
                            color: selected ? tileColor : null,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.normal,
                          ),
                          textDirection: textDirectionOf(
                            !selected
                                ? 'مش مختار'
                                : showSeat
                                ? 'المقعد: $seat'
                                : 'المقعد بالقرعة',
                          ),
                          textAlign: TextAlign.left,
                        ),
                      ),
                    );
                  }),

                  const SizedBox(height: 24),

                  const _StepTitle(number: 5, title: 'طول المباراة (اختياري)'),

                  const SizedBox(height: 12),

                  MatchLimitPicker(
                    value: _limit,
                    onChanged: (limit) => setState(() => _limit = limit),
                  ),

                  const SizedBox(height: 20),

                  Text(
                    'اخترت ${_selectedPlayerIds.length} '
                    'من $_humans'
                    '${_botCount > 0 ? ' + ${_botCount == 1 ? 'الكمبيوتر' : '$_botCount كمبيوتر'}' : ''}',
                    textAlign: TextAlign.center,
                    textDirection: textDirectionOf(
                      'اخترت ${_selectedPlayerIds.length} '
                      'من $_playersCount',
                    ),
                  ),

                  const SizedBox(height: 16),

                  ElevatedButton.icon(
                    onPressed: _canCreateMatch ? _createNewMatch : null,
                    icon: _isCreating
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.add),
                    label: Text(
                      _isCreating ? 'بنجهّز المباراة...' : 'إنشاء المباراة',
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.left,
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  int _getSeat(String playerId) {
    final index = _selectedPlayerIds.toList().indexOf(playerId);

    return index == -1 ? 0 : index + 1;
  }
}

class _PlayersCountButton extends StatelessWidget {
  final int count;
  final bool selected;
  final VoidCallback onTap;

  const _PlayersCountButton({
    required this.count,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final padding = const EdgeInsets.symmetric(vertical: 16);
    final label = Text(
      '$count لاعبين',
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.left,
    );

    if (selected) {
      return FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(padding: padding),
        child: label,
      );
    }

    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(padding: padding),
      child: label,
    );
  }
}

/// The match's game mode: a fixed line when the tournament allows one
/// mode, a required choice when it allows several.
class _GameModeSection extends StatelessWidget {
  final Set<GameMode>? allowed;
  final bool loadFailed;
  final VoidCallback onRetry;
  final GameMode? selected;
  final ValueChanged<GameMode> onChanged;

  const _GameModeSection({
    required this.allowed,
    required this.loadFailed,
    required this.onRetry,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final modes = allowed;
    if (modes == null) {
      if (!loadFailed) return const SizedBox.shrink();
      final theme = Theme.of(context);
      return Row(
        children: [
          Expanded(
            child: Text(
              'معرفناش نحمّل أنماط البطولة.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
          ),
          TextButton(
            onPressed: onRetry,
            child: const Text(
              'حاول تاني',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
          ),
        ],
      );
    }

    if (modes.length > 1) {
      return GameModeChoice(
        allowed: modes,
        selected: selected,
        onChanged: onChanged,
      );
    }

    final mode = modes.single;
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: mode.color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: mode.color.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          GameModeIcon(mode: mode, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'نمط المباراة: ${mode.name}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.left,
                ),
                const SizedBox(height: 2),
                Text(
                  mode.description,
                  style: theme.textTheme.bodySmall,
                  textDirection: textDirectionOf(mode.description),
                  textAlign: TextAlign.left,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A numbered step heading ("1  عدد اللاعبين في المباراة").
class _StepTitle extends StatelessWidget {
  final int number;
  final String title;
  final Widget? trailing;

  const _StepTitle({required this.number, required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      children: [
        Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: scheme.primary,
            shape: BoxShape.circle,
          ),
          child: Text(
            '$number',
            style: TextStyle(
              color: scheme.onPrimary,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
            textDirection: textDirectionOf(title),
            textAlign: TextAlign.left,
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// Shown instead of the player list until a players count is chosen.
class _ChooseCountHint extends StatelessWidget {
  const _ChooseCountHint();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        children: [
          Icon(Icons.groups_2_outlined, size: 40, color: accentInk(context)),
          const SizedBox(height: 8),
          const Text(
            'اختار عدد اللاعبين أولاً',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.bold),
            textDirection: TextDirection.rtl,
          ),
          const SizedBox(height: 4),
          Text(
            'بعدها هتختار مين هيلعب من لاعبين البطولة.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
            textDirection: TextDirection.rtl,
          ),
        ],
      ),
    );
  }
}

enum _LimitKind { none, rounds, minutes }

/// Picks an optional match length limit: none (the default), a number of
/// rounds, or minutes of play.
class MatchLimitPicker extends StatelessWidget {
  final MatchLimit value;
  final ValueChanged<MatchLimit> onChanged;

  const MatchLimitPicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  _LimitKind get _kind => value.rounds != null
      ? _LimitKind.rounds
      : value.minutes != null
      ? _LimitKind.minutes
      : _LimitKind.none;

  @override
  Widget build(BuildContext context) {
    final kind = _kind;
    final choices = kind == _LimitKind.rounds
        ? MatchLimit.roundChoices
        : MatchLimit.minuteChoices;
    final current = kind == _LimitKind.rounds ? value.rounds : value.minutes;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<_LimitKind>(
          key: const ValueKey('match-limit-kind'),
          segments: const [
            ButtonSegment(
              value: _LimitKind.none,
              label: Text(
                'بدون حد',
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.left,
              ),
            ),
            ButtonSegment(
              value: _LimitKind.rounds,
              label: Text(
                'دورات',
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.left,
              ),
            ),
            ButtonSegment(
              value: _LimitKind.minutes,
              label: Text(
                'وقت',
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.left,
              ),
            ),
          ],
          selected: {kind},
          onSelectionChanged: (selection) {
            switch (selection.single) {
              case _LimitKind.none:
                onChanged(MatchLimit.none);
              case _LimitKind.rounds:
                onChanged(MatchLimit(rounds: MatchLimit.roundChoices[1]));
              case _LimitKind.minutes:
                onChanged(MatchLimit(minutes: MatchLimit.minuteChoices[1]));
            }
          },
        ),
        if (kind != _LimitKind.none) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final choice in choices)
                ChoiceChip(
                  key: ValueKey('match-limit-$choice'),
                  label: Text(
                    kind == _LimitKind.rounds
                        ? '$choice دورة'
                        : '$choice دقيقة',
                    textDirection: textDirectionOf(
                      kind == _LimitKind.rounds
                          ? '$choice دورة'
                          : '$choice دقيقة',
                    ),
                    textAlign: TextAlign.left,
                  ),
                  selected: current == choice,
                  onSelected: (_) => onChanged(
                    kind == _LimitKind.rounds
                        ? MatchLimit(rounds: choice)
                        : MatchLimit(minutes: choice),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        Text(
          switch (kind) {
            _LimitKind.none => 'المباراة بتكمل لحد ما الترتيب يكمل، زي العادي.',
            _LimitKind.rounds =>
              'لما الدورات تخلص، المباراة بتقفل في آخر الدور، '
                  'واللي ما خلّصوش بيترتبوا حسب تقدّم قطعهم.',
            _LimitKind.minutes =>
              'الوقت بيتحسب وشاشة المباراة مفتوحة بس. لما يخلص، '
                  'المباراة بتقفل في آخر الدور، واللي ما خلّصوش بيترتبوا '
                  'حسب تقدّم قطعهم.',
          },
          style: Theme.of(context).textTheme.bodySmall,
          textDirection: textDirectionOf(switch (kind) {
            _LimitKind.none => 'المباراة بتكمل لحد ما الترتيب يكمل، زي العادي.',
            _LimitKind.rounds =>
              'لما الدورات تخلص، المباراة بتقفل في آخر الدور، '
                  'واللي ما خلّصوش بيترتبوا حسب تقدّم قطعهم.',
            _LimitKind.minutes =>
              'الوقت بيتحسب وشاشة المباراة مفتوحة بس. لما يخلص، '
                  'المباراة بتقفل في آخر الدور، واللي ما خلّصوش بيترتبوا '
                  'حسب تقدّم قطعهم.',
          }),
          textAlign: TextAlign.left,
        ),
      ],
    );
  }
}

/// How many seats the computer plays (0 to all but one).
class _BotCountRow extends StatelessWidget {
  final int count;
  final int max;
  final ValueChanged<int> onChanged;

  const _BotCountRow({
    required this.count,
    required this.max,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const ValueKey('bot-count'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(Icons.smart_toy_outlined, color: accentInk(context)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'لاعبين كمبيوتر',
                  style: TextStyle(fontWeight: FontWeight.bold),
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.left,
                ),
                Text(
                  count == 0
                      ? 'لو ناقصكم لاعب أو عايز تتدرّب'
                      : 'الكمبيوتر بيلعب لوحده، وبيلعب بذكاء',
                  style: theme.textTheme.bodySmall,
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.left,
                ),
              ],
            ),
          ),
          IconButton(
            key: const ValueKey('bot-count-minus'),
            onPressed: count > 0 ? () => onChanged(count - 1) : null,
            icon: const Icon(Icons.remove_circle_outline),
          ),
          Text(
            '$count',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          IconButton(
            key: const ValueKey('bot-count-plus'),
            onPressed: count < max ? () => onChanged(count + 1) : null,
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
    );
  }
}

/// Says what the final is, on the page that creates it.
class FinalBanner extends StatelessWidget {
  const FinalBanner({super.key});

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFE0A526);
    return Container(
      key: const ValueKey('final-banner'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: gold.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: gold.withValues(alpha: 0.5)),
      ),
      child: const Row(
        children: [
          Icon(Icons.emoji_events_rounded, color: gold),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'دي مباراة النهائي: اللي يكسبها هو بطل البطولة، '
              'ونقطها مش بتتزود على الترتيب.',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
          ),
        ],
      ),
    );
  }
}
