import 'package:ludo_rank/core/errors/user_message.dart';
import 'package:ludo_rank/shared/widgets/arabic_text.dart';

import 'dart:math';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:ludo_rank/features/ludo_game/domain/models/match_record.dart';
import 'package:ludo_rank/shared/widgets/app_ui.dart';
import 'package:uuid/uuid.dart';

import 'package:ludo_rank/core/dependency_injection/injection_container.dart';

import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/ludo_game/presentation/widgets/game_mode_widgets.dart';
import 'package:ludo_rank/features/matches/domain/entities/match.dart';
import 'package:ludo_rank/features/matches/domain/entities/match_status.dart';
import 'package:ludo_rank/features/matches/domain/entities/seat_colors.dart';
import 'package:ludo_rank/features/ludo_game/domain/entities/ludo_player.dart';
import 'package:ludo_rank/core/settings/app_settings.dart';
import 'package:ludo_rank/features/matches/domain/repositories/match_repository.dart';
import 'package:ludo_rank/features/match_players/domain/repositories/match_player_repository.dart';
import 'package:ludo_rank/features/match_players/domain/entities/match_player.dart';
import 'package:ludo_rank/features/matches/domain/use_cases/create_match.dart';
import 'package:ludo_rank/features/matches/domain/services/seat_draw.dart';
import 'package:ludo_rank/features/matches/presentation/seat_colors.dart';
import 'package:ludo_rank/features/matches/presentation/widgets/seat_order_dialog.dart';
import 'package:ludo_rank/features/ludo_game/presentation/pages/match_game_page.dart';
import 'package:ludo_rank/features/tournament_players/presentation/providers/tournament_player_provider.dart';
import 'package:ludo_rank/features/tournaments/domain/repositories/tournament_repository.dart';
import 'package:ludo_rank/features/players/domain/repositories/bot_player_repository.dart';
import 'package:ludo_rank/features/players/domain/bot_players.dart';
import 'package:ludo_rank/features/players/presentation/providers/player_provider.dart';
import 'package:ludo_rank/shared/widgets/app_scaffold.dart';

part 'create_match_widgets.dart';

/// A match to start again with the same players ("نفس اللاعبين تاني").
class MatchSetup {
  /// In seat order.
  final List<String> playerIds;
  final String gameModeId;
  final MatchLimit limit;

  /// The tournament's final (see [Match.isFinal]).
  final bool isFinal;

  /// The colours the match's seats played (a rematch keeps them); null
  /// for a new match, which starts with the pair used last.
  final List<LudoPlayerColor>? seatColors;

  const MatchSetup({
    required this.playerIds,
    required this.gameModeId,
    this.limit = MatchLimit.none,
    this.isFinal = false,
    this.seatColors,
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
      // A rematch plays the same colours.
      seatColors: SeatColors.decode(match.seatColors, match.playersCount),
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

  /// The chosen colours for 2 and 3 players (an index of
  /// SeatColors.choices(count)). Each starts with the one used last.
  final Map<int, int> _colorChoice = {2: 0, 3: 0};

  /// The colours the seats of the match being made play, seat 1 first.
  List<LudoPlayerColor>? get _colors {
    final count = _playersCount;
    if (count == null) return null;
    final options = SeatColors.choices(count);
    if (options.isEmpty) return null;
    final index = _colorChoice[count] ?? 0;
    return options[index < options.length ? index : 0];
  }

  /// The seat colours to store for the match being made (null = default).
  String? get _seatColors {
    final colors = _colors;
    return colors == null ? null : SeatColors.encode(colors, colors.length);
  }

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

    for (final count in _colorChoice.keys) {
      _colorChoice[count] = _initialColorChoice(count, initial);
    }

    tournamentPlayerProvider.loadPlayers(widget.tournamentId);
    playerProvider.loadPlayers();
    _loadGameModes();
    _loadPlayedCounts();
  }

  /// A rematch keeps its match's colours; anything else starts with the
  /// ones used last for [count] players.
  int _initialColorChoice(int count, MatchSetup? initial) {
    final options = SeatColors.choices(count);
    final colors = initial?.seatColors;
    if (colors != null && colors.length == count) {
      final index = options.indexWhere((option) => listEquals(option, colors));
      return index < 0 ? 0 : index;
    }
    if (!sl.isRegistered<AppSettings>()) return 0;
    final settings = sl<AppSettings>();
    final last = count == 2
        ? settings.twoPlayerColorPair
        : settings.threePlayerColorSet;
    return last >= 0 && last < options.length ? last : 0;
  }

  /// Next colour choice for the current player count.
  void _nextColors() {
    final count = _playersCount;
    if (count == null) return;
    final options = SeatColors.choices(count).length;
    if (options < 2) return;
    setState(() {
      _colorChoice[count] = ((_colorChoice[count] ?? 0) + 1) % options;
    });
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
        seatColors: _seatColors,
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
        seatColors: _seatColors,
      );

      await sl<BotPlayerRepository>().ensure(_botCount);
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

      await _rememberColorChoice();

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

  /// Keeps the colour choice for the next match. The match is already
  /// saved here, so a failed write must not look like a failed create
  /// (the user would make the match again).
  Future<void> _rememberColorChoice() async {
    if (!sl.isRegistered<AppSettings>()) return;
    try {
      final settings = sl<AppSettings>();
      final choice = _colorChoice[_playersCount] ?? 0;
      if (_playersCount == 2) await settings.setTwoPlayerColorPair(choice);
      if (_playersCount == 3) await settings.setThreePlayerColorSet(choice);
    } catch (e) {
      debugPrint('Colour choice not saved: $e');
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

                _StepTitle(
                  number: 3,
                  title: 'ترتيب المقاعد',
                  trailing: _playersCount == 2 || _playersCount == 3
                      ? _ColorPairChip(colors: _colors!, onTap: _nextColors)
                      : null,
                ),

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
                        ? seatColor(seat, _playersCount!, _seatColors)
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
                            color: selected
                                ? seatTextColor(
                                    tileColor,
                                    Theme.of(context).brightness,
                                  )
                                : null,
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
