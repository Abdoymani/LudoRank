import 'package:flutter/material.dart';

import 'package:ludo_rank/shared/widgets/arabic_text.dart';
import 'package:ludo_rank/core/audio/game_sound.dart';
import 'package:ludo_rank/core/audio/ui_sounds.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import 'package:ludo_rank/app/app_routes.dart';
import 'package:ludo_rank/features/ludo_game/domain/rules/game_mode.dart';
import 'package:ludo_rank/features/ludo_game/presentation/widgets/game_mode_widgets.dart';
import 'package:ludo_rank/features/tournaments/domain/entities/tournament.dart';
import 'package:ludo_rank/features/tournaments/presentation/providers/tournament_provider.dart';

/// Shows [CreateTournamentDialog] and, once the tournament is saved, opens
/// its details page. Returns after that page is closed (or right away when
/// the dialog is dismissed), so callers can refresh what they show.
Future<void> createTournamentAndOpen(BuildContext context) async {
  final id = await showDialog<String>(
    context: context,
    builder: (_) => const CreateTournamentDialog(),
  );

  if (id == null || !context.mounted) return;

  await context.push('${AppRoutes.tournaments}/$id');
}

/// Asks for a name and saves a new draft tournament. Pops with the new
/// tournament's id, or null when cancelled.
class CreateTournamentDialog extends StatefulWidget {
  const CreateTournamentDialog({super.key});

  @override
  State<CreateTournamentDialog> createState() => _CreateTournamentDialogState();
}

class _CreateTournamentDialogState extends State<CreateTournamentDialog> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();

  Set<GameMode> _gameModes = {GameMode.defaultMode};

  bool _saving = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final tournament = Tournament(
      id: const Uuid().v4(),
      name: _nameController.text.trim(),
      status: TournamentStatus.draft,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      gameModes: _gameModes,
    );

    setState(() => _saving = true);
    final provider = context.read<TournamentProvider>();
    final saved = await provider.addTournament(tournament);
    if (!mounted) return;
    setState(() => _saving = false);

    if (saved) {
      playUiSound(GameSound.uiSuccess);
      Navigator.pop(context, tournament.id);
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            'حصلت مشكلة في إنشاء البطولة، جرّب تاني',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        "إنشاء بطولة",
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
                  autofocus: true,
                  maxLength: Tournament.maxNameLength,
                  decoration: const InputDecoration(labelText: "اسم البطولة"),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return "اكتب اسم البطولة";
                    }
                    return null;
                  },
                ),
              ),

              const SizedBox(height: 16),

              GameModesPicker(
                selected: _gameModes,
                onChanged: (modes) => setState(() => _gameModes = modes),
              ),
            ],
          ),
        ),
      ),

      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(
            "إلغاء",
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
        ),

        FilledButton(
          onPressed: _saving ? null : _save,
          child: const Text(
            "إنشاء",
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
        ),
      ],
    );
  }
}
