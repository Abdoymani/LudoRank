import 'package:flutter/material.dart';
import 'package:ludo_rank/shared/widgets/arabic_text.dart';
import 'package:ludo_rank/core/errors/user_message.dart';
import 'package:ludo_rank/core/audio/game_sound.dart';
import 'package:ludo_rank/core/audio/ui_sounds.dart';
import 'package:ludo_rank/features/players/domain/exceptions/duplicate_player_name_exception.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import 'package:ludo_rank/features/players/domain/entities/player.dart';
import 'package:ludo_rank/features/players/presentation/providers/player_provider.dart';

/// Adds a player, or edits [player] (name, nickname, notes) when given.
class AddPlayerDialog extends StatefulWidget {
  final Player? player;

  /// Shows "مسح اللاعب" (edit mode only); called after the user confirms.
  /// Null when the player cannot be deleted (they played matches).
  final Future<void> Function()? onDelete;

  /// Says why there is no delete button and points to archiving: the
  /// player has a match that counts or is in a finished tournament.
  final bool deleteBlocked;

  const AddPlayerDialog({
    super.key,
    this.player,
    this.onDelete,
    this.deleteBlocked = false,
  });

  @override
  State<AddPlayerDialog> createState() => _AddPlayerDialogState();
}

class _AddPlayerDialogState extends State<AddPlayerDialog> {
  final _formKey = GlobalKey<FormState>();

  late final _nameController = TextEditingController(text: widget.player?.name);
  late final _nicknameController = TextEditingController(
    text: widget.player?.nickname,
  );
  late final _notesController = TextEditingController(
    text: widget.player?.notes,
  );

  bool get _editing => widget.player != null;

  /// Shown under the name field when the name is already taken.
  String? _nameError;
  bool _saving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _nicknameController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(
          'مسح اللاعب؟',
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.left,
        ),
        content: Text(
          '"${widget.player!.name}" هيتمسح من التطبيق ومن أي بطولة دخلها. '
          'ملوش مباريات متحسبة، فمفيش نتايج هتتأثر.',
          textDirection: textDirectionOf(
            '"${widget.player!.name}" هيتمسح من التطبيق ومن أي بطولة دخلها. '
            'ملوش مباريات متحسبة، فمفيش نتايج هتتأثر.',
          ),
          textAlign: TextAlign.left,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text(
              'رجوع',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
          ),
          FilledButton(
            key: const ValueKey('confirm-delete-player'),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text(
              'مسح',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.onDelete!();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              userMessage(e, 'حصلت مشكلة في مسح اللاعب، جرّب تاني.'),
              textDirection: textDirectionOf(
                userMessage(e, 'حصلت مشكلة في مسح اللاعب، جرّب تاني.'),
              ),
              textAlign: TextAlign.left,
            ),
          ),
        );
    }
  }

  Future<void> _save() async {
    // A taken name stays flagged until the user edits it (onChanged).
    if (_saving || _nameError != null) return;
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final provider = context.read<PlayerProvider>();

    final existing = widget.player;
    final now = DateTime.now();
    final player = Player(
      id: existing?.id ?? const Uuid().v4(),
      name: _nameController.text.trim(),
      nickname: _nicknameController.text.trim().isEmpty
          ? null
          : _nicknameController.text.trim(),
      avatar: existing?.avatar,
      notes: _notesController.text.trim().isEmpty
          ? null
          : _notesController.text.trim(),
      isActive: existing?.isActive ?? true,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    setState(() => _saving = true);
    try {
      if (_editing) {
        await provider.updatePlayer(player);
      } else {
        await provider.addPlayer(player);
      }

      if (!mounted) return;

      playUiSound(GameSound.uiSuccess);
      Navigator.pop(context);
    } on DuplicatePlayerNameException catch (e) {
      if (!mounted) return;

      // Inline, next to the field, so the dialog stays open for a fix.
      setState(() => _nameError = e.message);
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _editing
                ? 'حصلت مشكلة في حفظ اللاعب، جرّب تاني'
                : 'حصلت مشكلة في إضافة اللاعب، جرّب تاني',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  static const _deleteBlockedHint =
      'مينفعش يتمسح لأن ليه مباريات أو في بطولة خلصت. '
      'لو مش عايزه يظهر، أرشفه من زرار الأرشيف في القائمة.';

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        _editing ? 'تعديل اللاعب' : 'إضافة لاعب',
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.left,
      ),

      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListenableBuilder(
                listenable: _nameController,
                builder: (context, _) => TextFormField(
                  textDirection: inputDirectionOf(_nameController.text),
                  textAlign: TextAlign.left,
                  controller: _nameController,
                  autofocus: !_editing,
                  maxLength: Player.maxNameLength,
                  decoration: const InputDecoration(
                    labelText: 'اسم اللاعب',
                    errorMaxLines: 4,
                  ),
                  forceErrorText: _nameError,
                  onChanged: (_) {
                    if (_nameError != null) setState(() => _nameError = null);
                  },
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'الاسم مطلوب';
                    }

                    return null;
                  },
                ),
              ),

              const SizedBox(height: 16),

              ListenableBuilder(
                listenable: _nicknameController,
                builder: (context, _) => TextFormField(
                  textDirection: inputDirectionOf(_nicknameController.text),
                  textAlign: TextAlign.left,
                  controller: _nicknameController,
                  maxLength: Player.maxNicknameLength,
                  decoration: const InputDecoration(labelText: 'اللقب'),
                ),
              ),

              const SizedBox(height: 16),

              ListenableBuilder(
                listenable: _notesController,
                builder: (context, _) => TextFormField(
                  textDirection: inputDirectionOf(_notesController.text),
                  textAlign: TextAlign.left,
                  controller: _notesController,
                  maxLength: Player.maxNotesLength,
                  decoration: const InputDecoration(labelText: 'ملاحظات'),
                  maxLines: 3,
                ),
              ),
              if (_editing && widget.deleteBlocked) ...[
                const SizedBox(height: 8),
                Text(
                  _deleteBlockedHint,
                  key: const ValueKey('delete-blocked-hint'),
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.left,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
      ),

      actions: [
        if (_editing && widget.onDelete != null)
          TextButton(
            key: const ValueKey('delete-player'),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: _saving ? null : _delete,
            child: const Text(
              'مسح اللاعب',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
          ),
        TextButton(
          onPressed: () {
            Navigator.pop(context);
          },
          child: const Text(
            'إلغاء',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
        ),

        ElevatedButton(
          onPressed: _saving ? null : _save,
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
