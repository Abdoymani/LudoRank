import 'dart:math';
import 'package:ludo_rank/shared/widgets/arabic_text.dart';

import 'package:flutter/material.dart';

import 'package:ludo_rank/features/matches/domain/services/seat_draw.dart';
import 'package:ludo_rank/features/matches/presentation/seat_colors.dart';

/// What [SeatOrderDialog] confirms: the seat order (index 0 = seat 1) and
/// the seat that plays first.
class SeatOrderResult {
  final List<String> order;
  final int startingSeat;

  const SeatOrderResult({required this.order, required this.startingSeat});
}

/// Shows the seat order (and colours) a new match will use, before it is
/// created, and who plays first. Pops with a [SeatOrderResult], or null.
///
/// Who starts takes no room of its own: tapping a seat moves the "starts"
/// badge to it, and the small "عشوائي" button spins the badge round the
/// seats and stops on one at random. Seat 1 starts by default.
///
/// With [redraw] (seat draw on), the order can be drawn again; the
/// starting seat stays where it is.
class SeatOrderDialog extends StatefulWidget {
  final List<String> initialOrder;
  final String Function(String playerId) playerName;
  final List<String> Function()? redraw;

  /// Source for the random starter. Defaults to `Random.secure()`; tests
  /// pass a seeded one.
  final Random? random;

  /// The match's seat colours as stored (see SeatColors); null = default.
  final String? seatColors;

  const SeatOrderDialog({
    super.key,
    required this.initialOrder,
    required this.playerName,
    this.redraw,
    this.random,
    this.seatColors,
  });

  @override
  State<SeatOrderDialog> createState() => _SeatOrderDialogState();
}

class _SeatOrderDialogState extends State<SeatOrderDialog>
    with SingleTickerProviderStateMixin {
  static const _rowFade = Duration(milliseconds: 250);
  static const _rowGap = Duration(milliseconds: 150);

  late List<String> _order = widget.initialOrder;
  late final Random _random = widget.random ?? Random.secure();

  int _startingSeat = 1;

  /// The starter was drawn at random (shown on the badge).
  bool _drawn = false;

  /// The badge is spinning: nothing else can be pressed.
  bool _spinning = false;

  /// Reveals the drawn seats one after another.
  late final AnimationController _reveal = AnimationController(
    vsync: this,
    duration: _rowFade + _rowGap * (widget.initialOrder.length - 1),
  );

  bool get _isDraw => widget.redraw != null;

  @override
  void initState() {
    super.initState();
    if (_isDraw) {
      _reveal.forward();
    } else {
      _reveal.value = 1;
    }
  }

  @override
  void dispose() {
    _reveal.dispose();
    super.dispose();
  }

  void _pickStarter(int seat) {
    if (_spinning) return;
    setState(() {
      _startingSeat = seat;
      _drawn = false;
    });
  }

  /// Draws the starter once, then lets the badge run round the seats,
  /// slowing down, and stop on it.
  Future<void> _drawStarter() async {
    if (_spinning) return;

    final count = _order.length;
    final target = drawStartingSeat(count, _random);
    // At least eight hops (whole laps), then on to the drawn seat.
    final hops = (8 / count).ceil() * count + (target - _startingSeat) % count;

    setState(() => _spinning = true);

    for (var i = 1; i <= hops; i++) {
      await Future<void>.delayed(Duration(milliseconds: 45 + i * i * 2));
      if (!mounted) return;
      setState(() => _startingSeat = _startingSeat % count + 1);
    }

    if (!mounted) return;
    setState(() {
      _startingSeat = target;
      _drawn = true;
      _spinning = false;
    });
  }

  /// The part of the reveal in which row [index] fades in.
  Animation<double> _rowAnimation(int index) {
    final total = _reveal.duration!.inMilliseconds;
    final start = (_rowGap * index).inMilliseconds / total;
    final end = start + _rowFade.inMilliseconds / total;

    return CurvedAnimation(
      parent: _reveal,
      curve: Interval(start, end.clamp(0, 1), curve: Curves.easeOut),
    );
  }

  @override
  Widget build(BuildContext context) {
    final playersCount = _order.length;
    final theme = Theme.of(context);

    return AlertDialog(
      title: Text(
        _isDraw ? 'نتيجة القرعة' : 'ترتيب المقاعد',
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.left,
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Who starts: one hint line with the random button at its end.
            Row(
              children: [
                Expanded(
                  child: Text(
                    'دوس على لاعب عشان هو اللي يبدأ',
                    style: theme.textTheme.bodySmall,
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.left,
                  ),
                ),
                TextButton.icon(
                  key: const ValueKey('starter-random'),
                  onPressed: _spinning ? null : _drawStarter,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: const Icon(Icons.casino_outlined, size: 18),
                  label: const Text(
                    'عشوائي',
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.left,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            for (var i = 0; i < playersCount; i++)
              _SeatRow(
                key: ValueKey('seat-row-${i + 1}'),
                seat: i + 1,
                playersCount: playersCount,
                seatColors: widget.seatColors,
                name: widget.playerName(_order[i]),
                reveal: _rowAnimation(i),
                starts: _startingSeat == i + 1,
                drawn: _drawn,
                onTap: () => _pickStarter(i + 1),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _spinning ? null : () => Navigator.pop(context),
          child: const Text(
            'رجوع',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
        ),
        if (_isDraw)
          TextButton.icon(
            onPressed: _spinning
                ? null
                : () {
                    setState(() => _order = widget.redraw!());
                    _reveal.forward(from: 0);
                  },
            icon: const Icon(Icons.shuffle),
            label: const Text(
              'قرعة تاني',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
          ),
        FilledButton(
          onPressed: _spinning
              ? null
              : () => Navigator.pop(
                  context,
                  SeatOrderResult(order: _order, startingSeat: _startingSeat),
                ),
          child: const Text(
            'ابدأ المباراة',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
        ),
      ],
    );
  }
}

class _SeatRow extends StatelessWidget {
  final int seat;
  final int playersCount;
  final String? seatColors;
  final String name;
  final bool starts;
  final bool drawn;
  final VoidCallback onTap;

  final Animation<double> reveal;

  const _SeatRow({
    super.key,
    required this.seat,
    required this.playersCount,
    required this.seatColors,
    required this.name,
    required this.reveal,
    required this.starts,
    required this.drawn,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = seatColor(seat, playersCount, seatColors);
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(12);

    final row = Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        selected: starts,
        button: true,
        label: starts ? 'بيبدأ الأول' : 'خليه يبدأ الأول',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: starts ? 0.24 : 0.10),
                borderRadius: radius,
                border: Border.all(
                  color: color.withValues(alpha: starts ? 1 : 0.55),
                  width: starts ? 2 : 1,
                ),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: color,
                    child: Text(
                      '$seat',
                      style: TextStyle(
                        color: onSeatColor(color),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                          textDirection: textDirectionOf(name),
                          textAlign: TextAlign.left,
                        ),
                        Text(
                          seatColorName(seat, playersCount, seatColors),
                          style: theme.textTheme.bodySmall,
                          textDirection: textDirectionOf(
                            seatColorName(seat, playersCount, seatColors),
                          ),
                          textAlign: TextAlign.left,
                        ),
                      ],
                    ),
                  ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 120),
                    transitionBuilder: (child, animation) =>
                        ScaleTransition(scale: animation, child: child),
                    child: starts
                        ? _StartsBadge(
                            key: const ValueKey('starts-badge'),
                            color: color,
                            drawn: drawn,
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return FadeTransition(
      opacity: reveal,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, 0.25),
          end: Offset.zero,
        ).animate(reveal),
        child: row,
      ),
    );
  }
}

/// "بيبدأ" on the starting seat; a die on it when it was drawn.
class _StartsBadge extends StatelessWidget {
  final Color color;
  final bool drawn;

  const _StartsBadge({super.key, required this.color, required this.drawn});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            drawn ? Icons.casino : Icons.play_arrow_rounded,
            size: 16,
            color: onSeatColor(color),
          ),
          const SizedBox(width: 3),
          Text(
            'بيبدأ',
            style: TextStyle(
              color: onSeatColor(color),
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
        ],
      ),
    );
  }
}
