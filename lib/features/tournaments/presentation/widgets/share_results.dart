import 'dart:io';

import 'package:ludo_rank/shared/widgets/arabic_text.dart';

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'package:ludo_rank/core/errors/user_message.dart';
import 'package:ludo_rank/features/tournaments/domain/services/tournament_standings_calculator.dart';
import 'package:ludo_rank/shared/widgets/app_ui.dart';

/// Sends the results to another app (WhatsApp and the like): the text
/// alone, or the text with a picture of the standings.
typedef ShareResults =
    Future<void> Function({required String text, File? image});

Future<void> _shareWithSystemSheet({required String text, File? image}) async {
  await SharePlus.instance.share(
    ShareParams(
      text: text,
      files: image == null ? null : [XFile(image.path, mimeType: 'image/png')],
    ),
  );
}

ShareResults _shareImpl = _shareWithSystemSheet;

/// Replaces the system share sheet (tests).
@visibleForTesting
set shareResultsImpl(ShareResults? impl) =>
    _shareImpl = impl ?? _shareWithSystemSheet;

/// Where the picture is written before sharing (tests replace it).
@visibleForTesting
Future<Directory> Function() shareImageDirectory = getTemporaryDirectory;

/// The standings as plain text, ready for a chat.
String standingsShareText({
  required String tournamentName,
  required bool finished,
  required int completedMatches,
  required List<TournamentStanding> standings,
  required String Function(String playerId) nameOf,
  String? finalWinnerId,
}) {
  final lines = <String>['🏆 $tournamentName'];
  final line = championLine(
    finished: finished,
    standings: standings,
    nameOf: nameOf,
    finalWinnerId: finalWinnerId,
  );
  if (line != null) lines.add(line);
  lines.add(
    finished
        ? 'الترتيب النهائي بعد ${matchesLabel(completedMatches)}:'
        : 'الترتيب بعد ${matchesLabel(completedMatches)}:',
  );
  for (final s in standings) {
    final medal = switch (s.position) {
      1 => '🥇',
      2 => '🥈',
      3 => '🥉',
      _ => '${s.position}.',
    };
    lines.add(
      '$medal ${nameOf(s.playerId)}: ${pointsLabel(s.points)}'
      ' · ${matchesLabel(s.matchesPlayed)}'
      '${s.wins > 0 ? ' · ${s.wins} فوز' : ''}',
    );
  }
  lines.add('');
  lines.add('LudoRank');
  return lines.join('\n');
}

/// "البطل: ..." for the shared text and picture, or null while there is
/// no champion yet. Ties at the top name every champion.
String? championLine({
  required bool finished,
  required List<TournamentStanding> standings,
  required String Function(String playerId) nameOf,
  String? finalWinnerId,
}) {
  final champions = tournamentChampionIds(
    finished: finished,
    standings: standings,
    finalWinnerId: finalWinnerId,
  );
  if (champions.isEmpty) return null;
  if (finalWinnerId != null) {
    return 'البطل: ${nameOf(finalWinnerId)} (كسب النهائي)';
  }
  final points = standings
      .firstWhere((s) => s.playerId == champions.first)
      .points;
  return '${champions.length > 1 ? 'الأبطال' : 'البطل'}: '
      '${champions.map(nameOf).join(' و')} '
      '(${pointsLabel(points)})';
}

Future<void> showShareResultsDialog(
  BuildContext context, {
  required String tournamentName,
  required bool finished,
  required int completedMatches,
  required List<TournamentStanding> standings,
  required String Function(String playerId) nameOf,
  String? finalWinnerId,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => ShareResultsDialog(
      tournamentName: tournamentName,
      finished: finished,
      completedMatches: completedMatches,
      standings: standings,
      nameOf: nameOf,
      finalWinnerId: finalWinnerId,
    ),
  );
}

/// A preview card of the results and the two ways to share them.
class ShareResultsDialog extends StatelessWidget {
  final String tournamentName;
  final bool finished;
  final int completedMatches;
  final List<TournamentStanding> standings;
  final String Function(String playerId) nameOf;

  /// The final's winner: the champion, whatever the standings say.
  final String? finalWinnerId;

  const ShareResultsDialog({
    super.key,
    required this.tournamentName,
    required this.finished,
    required this.completedMatches,
    required this.standings,
    required this.nameOf,
    this.finalWinnerId,
  });

  @override
  Widget build(BuildContext context) {
    return ShareCardDialog(
      text: standingsShareText(
        tournamentName: tournamentName,
        finished: finished,
        completedMatches: completedMatches,
        standings: standings,
        nameOf: nameOf,
        finalWinnerId: finalWinnerId,
      ),
      fileName: 'ludorank-results',
      card: ResultsShareCard(
        tournamentName: tournamentName,
        finished: finished,
        completedMatches: completedMatches,
        standings: standings,
        nameOf: nameOf,
        finalWinnerId: finalWinnerId,
      ),
    );
  }
}

/// Shows [card] and shares it as a picture (with [text]) or [text] alone.
class ShareCardDialog extends StatefulWidget {
  final String text;
  final Widget card;

  /// The picture's file name, without the time stamp and extension.
  final String fileName;

  const ShareCardDialog({
    super.key,
    required this.text,
    required this.card,
    this.fileName = 'ludorank',
  });

  @override
  State<ShareCardDialog> createState() => _ShareCardDialogState();
}

class _ShareCardDialogState extends State<ShareCardDialog> {
  final _cardKey = GlobalKey();
  bool _busy = false;

  Future<File> _renderImage() async {
    final boundary =
        _cardKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 3);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final dir = await shareImageDirectory();
    final file = File(
      '${dir.path}/${widget.fileName}-${DateTime.now().millisecondsSinceEpoch}.png',
    );
    await file.writeAsBytes(bytes!.buffer.asUint8List(), flush: true);
    return file;
  }

  Future<void> _share({required bool withImage}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final image = withImage ? await _renderImage() : null;
      await _shareImpl(text: widget.text, image: image);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            userMessage(e, 'حصلت مشكلة في مشاركة النتيجة.'),
            textDirection: textDirectionOf(
              userMessage(e, 'حصلت مشكلة في مشاركة النتيجة.'),
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('مشاركة النتيجة', textDirection: TextDirection.rtl),
      contentPadding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      content: SingleChildScrollView(
        child: RepaintBoundary(key: _cardKey, child: widget.card),
      ),
      actions: [
        TextButton(
          key: const ValueKey('share-results-text'),
          onPressed: _busy ? null : () => _share(withImage: false),
          child: const Text('نص بس', textDirection: TextDirection.rtl),
        ),
        FilledButton.icon(
          key: const ValueKey('share-results-image'),
          onPressed: _busy ? null : () => _share(withImage: true),
          icon: const Icon(Icons.image_outlined),
          label: const Text('صورة', textDirection: TextDirection.rtl),
        ),
      ],
    );
  }
}

/// The picture that is shared: its own fixed colours, so it looks the
/// same in any theme.
class ResultsShareCard extends StatelessWidget {
  final String tournamentName;
  final bool finished;
  final int completedMatches;
  final List<TournamentStanding> standings;
  final String Function(String playerId) nameOf;
  final String? finalWinnerId;

  const ResultsShareCard({
    super.key,
    required this.tournamentName,
    required this.finished,
    required this.completedMatches,
    required this.standings,
    required this.nameOf,
    this.finalWinnerId,
  });

  static const _background = Color(0xFF1F1A26);
  static const _gold = Color(0xFFF2B33D);
  static const _text = Colors.white;
  static const _muted = Color(0xFFB9AFC6);

  @override
  Widget build(BuildContext context) {
    final champion = championLine(
      finished: finished,
      standings: standings,
      nameOf: nameOf,
      finalWinnerId: finalWinnerId,
    );
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        width: 320,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: _background,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _gold.withValues(alpha: 0.6)),
        ),
        child: DefaultTextStyle(
          style: const TextStyle(color: _text, fontSize: 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.emoji_events_rounded, color: _gold, size: 40),
              const SizedBox(height: 6),
              Text(
                tournamentName,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),
              if (champion != null) ...[
                const SizedBox(height: 4),
                Text(
                  champion,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: _gold,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ],
              const SizedBox(height: 4),
              Text(
                finished
                    ? 'الترتيب النهائي · ${matchesLabel(completedMatches)}'
                    : 'الترتيب الحالي · ${matchesLabel(completedMatches)}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
              const SizedBox(height: 12),
              for (final s in standings)
                Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: s.position == 1
                        ? _gold.withValues(alpha: 0.18)
                        : Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 28,
                        child: Text(
                          '${s.position}',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: s.position == 1 ? _gold : _text,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              nameOf(s.playerId),
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${matchesLabel(s.matchesPlayed)} · '
                              '${s.wins} فوز',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _muted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        pointsLabel(s.points),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 6),
              const Text(
                'LudoRank',
                textAlign: TextAlign.center,
                style: TextStyle(color: _muted, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
