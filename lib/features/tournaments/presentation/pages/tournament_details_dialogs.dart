part of 'tournament_details_page.dart';

// The rename and edit-modes dialogs of the tournament page (moved out
// unchanged).
class _RenameTournamentDialog extends StatefulWidget {
  final String initialName;

  const _RenameTournamentDialog({required this.initialName});

  @override
  State<_RenameTournamentDialog> createState() =>
      _RenameTournamentDialogState();
}

class _RenameTournamentDialogState extends State<_RenameTournamentDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _controller = TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(context, _controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        'تغيير اسم البطولة',
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.left,
      ),
      content: Form(
        key: _formKey,
        child: ListenableBuilder(
          listenable: _controller,
          builder: (context, _) => TextFormField(
            textDirection: inputDirectionOf(_controller.text),
            textAlign: TextAlign.left,
            controller: _controller,
            autofocus: true,
            maxLength: Tournament.maxNameLength,
            decoration: const InputDecoration(labelText: 'اسم البطولة'),
            onFieldSubmitted: (_) => _save(),
            validator: (value) => value == null || value.trim().isEmpty
                ? 'اكتب اسم البطولة'
                : null,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(
            'إلغاء',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text(
            'حفظ',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
        ),
      ],
    );
  }
}

class _EditModesDialog extends StatefulWidget {
  final Set<GameMode> initial;

  const _EditModesDialog({required this.initial});

  @override
  State<_EditModesDialog> createState() => _EditModesDialogState();
}

class _EditModesDialogState extends State<_EditModesDialog> {
  late Set<GameMode> _modes = widget.initial;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        'أنماط البطولة',
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.left,
      ),
      content: SingleChildScrollView(
        child: GameModesPicker(
          selected: _modes,
          onChanged: (modes) => setState(() => _modes = modes),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(
            'إلغاء',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
        ),
        FilledButton(
          key: const ValueKey('save-modes'),
          onPressed: () => Navigator.pop(context, _modes),
          child: const Text(
            'حفظ',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
        ),
      ],
    );
  }
}

/// "اتقدّم بالمكسب": why a player is above the next one on equal points.
String tieBreakerLabel(TieBreaker by) => switch (by) {
  TieBreaker.wins => 'اتقدّم بالمكسب',
  TieBreaker.bestRank => 'اتقدّم بأحسن مركز',
  TieBreaker.headToHead => 'اتقدّم بالمواجهة المباشرة',
};
