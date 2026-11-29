import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:ludo_rank/app/app_provider.dart';
import 'package:ludo_rank/app/app_router.dart';
import 'package:ludo_rank/app/theme_controller.dart';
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
          return MaterialApp.router(
            debugShowCheckedModeBanner: false,
            routerConfig: appRouter,

            // Light and Dark Themes
            theme: AppTheme.forPreset(themeController.preset, Brightness.light),
            darkTheme: AppTheme.forPreset(
              themeController.preset,
              Brightness.dark,
            ),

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
