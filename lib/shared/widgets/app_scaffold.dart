import 'package:flutter/material.dart';
import 'package:ludo_rank/shared/widgets/arabic_text.dart';

import 'package:ludo_rank/shared/widgets/app_backdrop.dart';
import 'package:ludo_rank/shared/widgets/sound_toggle_button.dart';
import 'package:ludo_rank/shared/widgets/theme_mode_button.dart';

class AppScaffold extends StatelessWidget {
  final String title;
  final Widget body;
  final Widget? floatingActionButton;
  final List<Widget>? actions;
  final Widget? drawer;
  final Widget? bottomNavigationBar;

  const AppScaffold({
    super.key,
    required this.title,
    required this.body,
    this.floatingActionButton,
    this.actions,
    this.drawer,
    this.bottomNavigationBar,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          title,
          textDirection: textDirectionOf(title),
          textAlign: TextAlign.left,
        ),
        centerTitle: true,
        actions: [
          ...?actions,

          const SoundToggleButton(),

          const ThemeModeButton(),
        ],
      ),
      drawer: drawer,
      body: AppBackdrop(child: SafeArea(child: body)),
      floatingActionButton: floatingActionButton,
      bottomNavigationBar: bottomNavigationBar,
    );
  }
}
