part of 'tournament_details_page.dart';

// The rename, edit-modes and notes dialogs of the tournament page.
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

/// The organiser's notes, edited from the tournament menu. Pops the new
/// text (blank clears the notes), or null when cancelled.
class _TournamentNotesDialog extends StatefulWidget {
  final String? initialNotes;

  const _TournamentNotesDialog({required this.initialNotes});

  @override
  State<_TournamentNotesDialog> createState() => _TournamentNotesDialogState();
}

class _TournamentNotesDialogState extends State<_TournamentNotesDialog> {
  late final _controller = TextEditingController(text: widget.initialNotes);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        'ملاحظات البطولة',
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.left,
      ),
      content: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) => TextField(
          key: const ValueKey('tournament-notes-field'),
          textDirection: inputDirectionOf(_controller.text),
          textAlign: TextAlign.left,
          controller: _controller,
          autofocus: true,
          minLines: 3,
          maxLines: 8,
          maxLength: Tournament.maxNotesLength,
          keyboardType: TextInputType.multiline,
          decoration: const InputDecoration(
            hintText: 'مثلًا: القواعد اللي اتفقتوا عليها، أو مكان اللعب',
            border: OutlineInputBorder(),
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
          key: const ValueKey('save-notes'),
          onPressed: () => Navigator.pop(context, _controller.text),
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

/// The notes under the tournament's header. Tapping edits them.
class _NotesCard extends StatelessWidget {
  final String notes;
  final VoidCallback onTap;

  const _NotesCard({required this.notes, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: const ValueKey('tournament-notes'),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.sticky_note_2_outlined,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ArabicText(
                  notes,
                  maxLines: 6,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "اتقدّم بالمكسب": why a player is above the next one on equal points.
String tieBreakerLabel(TieBreaker by) => switch (by) {
  TieBreaker.wins => 'اتقدّم بالمكسب',
  TieBreaker.bestRank => 'اتقدّم بأحسن مركز',
  TieBreaker.headToHead => 'اتقدّم بالمواجهة المباشرة',
};
