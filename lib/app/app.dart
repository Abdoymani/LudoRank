import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:ludo_rank/app/app_provider.dart';
import 'package:ludo_rank/app/app_router.dart';
import 'package:ludo_rank/app/theme_controller.dart';
import 'package:ludo_rank/core/audio/sound_controller.dart';
import 'package:ludo_rank/core/audio/ui_sounds.dart';
import 'package:ludo_rank/core/theme/app_theme.dart';
import 'package:ludo_rank/core/ui/system_bars.dart';

class LudoRankApp extends StatelessWidget {
  const LudoRankApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: AppProviders.providers,
      child: Consumer<ThemeController>(
        builder: (context, themeController, child) {
          final sounds = context.read<SoundController>();
          final uiSoundsOn = context.select<SoundController, bool>(
            (controller) => controller.uiSoundsOn,
          );
          ThemeData look(Brightness brightness) => withUiSounds(
            AppTheme.forPreset(
              themeController.presetFor(brightness),
              brightness,
            ),
            sounds,
            on: uiSoundsOn,
          );
          return MaterialApp.router(
            debugShowCheckedModeBanner: false,
            routerConfig: appRouter,

            // Light and Dark Themes
            // Buttons click when pressed (interface sounds).
            theme: look(Brightness.light),
            darkTheme: look(Brightness.dark),

            // Current Theme Mode
            themeMode: themeController.themeMode,

            // Android's bars follow the app's colours (no grey bar).
            builder: (context, child) =>
                AppSystemBars(child: child ?? const SizedBox.shrink()),
          );
        },
      ),
    );
  }
}
