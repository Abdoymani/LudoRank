import 'package:flutter/material.dart';

import 'package:ludo_rank/core/audio/game_sound.dart';
import 'package:ludo_rank/core/audio/sound_controller.dart';
import 'package:ludo_rank/core/dependency_injection/injection_container.dart';

/// Plays an interface sound for an app event (saved, removed, finished).
/// Does nothing when the app's sound controller is not set up (some
/// widget tests pump a single page).
void playUiSound(GameSound sound) {
  if (sl.isRegistered<SoundController>()) sl<SoundController>().play(sound);
}

/// The app's [theme] with interface sounds: every ink response (buttons,
/// icon buttons, tiles, chips, segments) clicks when pressed.
///
/// While the sounds are [on], the system click those widgets would also
/// play (Android "touch sounds") is turned off for buttons and tiles, so a
/// press is never heard twice.
ThemeData withUiSounds(
  ThemeData theme,
  GameSoundPlayer sounds, {
  required bool on,
}) {
  final withClick = theme.copyWith(
    splashFactory: TapSoundSplashFactory(theme.splashFactory, sounds),
  );
  if (!on) return withClick;

  ButtonStyle quiet(ButtonStyle? style) =>
      (style ?? const ButtonStyle()).copyWith(enableFeedback: false);

  return withClick.copyWith(
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: quiet(theme.elevatedButtonTheme.style),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: quiet(theme.filledButtonTheme.style),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: quiet(theme.outlinedButtonTheme.style),
    ),
    textButtonTheme: TextButtonThemeData(
      style: quiet(theme.textButtonTheme.style),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: quiet(theme.iconButtonTheme.style),
    ),
    segmentedButtonTheme: theme.segmentedButtonTheme.copyWith(
      style: quiet(theme.segmentedButtonTheme.style),
    ),
    listTileTheme: theme.listTileTheme.copyWith(enableFeedback: false),
  );
}

/// Draws the [base] splash and plays the tap sound with it. Every material
/// ink response asks the theme's splash factory for its splash when it is
/// pressed (not when a scroll starts on it), so this one hook gives every
/// button a click without touching each button.
class TapSoundSplashFactory extends InteractiveInkFeatureFactory {
  final InteractiveInkFeatureFactory base;
  final GameSoundPlayer sounds;

  const TapSoundSplashFactory(this.base, this.sounds);

  @override
  InteractiveInkFeature create({
    required MaterialInkController controller,
    required RenderBox referenceBox,
    required Offset position,
    required Color color,
    required TextDirection textDirection,
    bool containedInkWell = false,
    RectCallback? rectCallback,
    BorderRadius? borderRadius,
    ShapeBorder? customBorder,
    double? radius,
    VoidCallback? onRemoved,
  }) {
    sounds.play(GameSound.uiTap);
    return base.create(
      controller: controller,
      referenceBox: referenceBox,
      position: position,
      color: color,
      textDirection: textDirection,
      containedInkWell: containedInkWell,
      rectCallback: rectCallback,
      borderRadius: borderRadius,
      customBorder: customBorder,
      radius: radius,
      onRemoved: onRemoved,
    );
  }

  // Equal when built again from the same parts, so rebuilding the theme
  // does not count as a theme change.
  @override
  bool operator ==(Object other) =>
      other is TapSoundSplashFactory &&
      other.base == base &&
      identical(other.sounds, sounds);

  @override
  int get hashCode => Object.hash(base, identityHashCode(sounds));
}

/// Plays the page and sheet sounds as the app navigates: a page opening or
/// closing, a dialog or bottom sheet opening or closing.
///
/// The first page and the move from the splash to home stay quiet (the
/// splash's intro is still playing). Menus and dropdowns only get the tap.
class UiSoundObserver extends NavigatorObserver {
  /// Looked up on each event, so tests can swap the app's sound player.
  final GameSoundPlayer? Function() sounds;

  /// The splash route's name (its sounds are its own).
  final String splashRouteName;

  UiSoundObserver({required this.sounds, this.splashRouteName = 'splash'});

  static bool _isSheet(Route<dynamic> route) =>
      route is RawDialogRoute || route is ModalBottomSheetRoute;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute == null) return;
    if (previousRoute.settings.name == splashRouteName) return;
    if (_isSheet(route)) {
      sounds()?.play(GameSound.uiSheetOpen);
    } else if (route is PageRoute) {
      sounds()?.play(GameSound.uiForward);
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_isSheet(route)) {
      sounds()?.play(GameSound.uiSheetClose);
    } else if (route is PageRoute) {
      sounds()?.play(GameSound.uiBack);
    }
  }
}
