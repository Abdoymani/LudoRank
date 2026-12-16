import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:ludo_rank/app/app_routes.dart';
import 'package:ludo_rank/core/audio/game_sound.dart';
import 'package:ludo_rank/core/audio/ui_sounds.dart';
import 'package:ludo_rank/core/database/database.dart';
import 'package:ludo_rank/core/dependency_injection/injection_container.dart';

class SplashPage extends StatefulWidget {
  /// Work the splash waits for before opening home. Defaults to opening
  /// the database (which runs any schema upgrade), so home's first query
  /// does not pay for it.
  final Future<void> Function() warmUp;

  /// How long the splash plays its introduction (the loading bar fills
  /// over this time). Home opens after it, once [warmUp] is done too.
  final Duration minimumDuration;

  /// With "remove animations" on, the introduction is skipped and the
  /// splash only stays this long.
  final Duration reducedMotionDuration;

  static const Duration defaultDuration = Duration(milliseconds: 2600);

  const SplashPage({
    super.key,
    this.warmUp = openDatabase,
    this.minimumDuration = defaultDuration,
    this.reducedMotionDuration = const Duration(seconds: 1),
  });

  static Future<void> openDatabase() async {
    await sl<AppDatabase>().customSelect('SELECT 1').get();
  }

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage>
    with SingleTickerProviderStateMixin {
  static const Color navy = Color(0xFF06183A);
  static const Color gold = Color(0xFFD9B45F);
  static const Color frameGold = Color(0xFFAD805F);

  late final AnimationController _intro;
  bool _warmUpDone = false;
  bool _introDone = false;
  bool _opened = false;
  bool _reducedMotion = false;

  /// Stage of the introduction: [begin]..[end] of the whole duration.
  Animation<double> _stage(double begin, double end, Curve curve) {
    return CurvedAnimation(
      parent: _intro,
      curve: Interval(begin, end, curve: curve),
    );
  }

  static const Animation<double> _shown = AlwaysStoppedAnimation<double>(1);

  // With reduced motion everything is simply there.
  late final Animation<double> _brandFade = _reducedMotion
      ? _shown
      : _stage(0, .2, Curves.easeIn);
  late final Animation<double> _logoFade = _reducedMotion
      ? _shown
      : _stage(.12, .4, Curves.easeOut);
  late final Animation<double> _logoScale = _reducedMotion
      ? _shown
      : Tween<double>(
          begin: .86,
          end: 1,
        ).animate(_stage(.12, .45, Curves.easeOutBack));
  late final Animation<double> _titleIn = _reducedMotion
      ? _shown
      : _stage(.35, .6, Curves.easeOutCubic);

  @override
  void initState() {
    super.initState();

    _intro =
        AnimationController(
          vsync: this,
          duration: widget.minimumDuration,
          // The intro's length is a promise (1 s with reduced motion), not an
          // effect: without this, Flutter runs it 20x faster when animations
          // are turned off, and the splash flashed for about 50 ms. Under
          // reduced motion only the progress bar moves (real progress);
          // the logo and titles stay still (see _shown).
          animationBehavior: AnimationBehavior.preserve,
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed) {
            _introDone = true;
            _openHomeWhenReady();
          }
        });

    unawaited(_warmUp());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_intro.isAnimating || _intro.isCompleted) return;

    // Read once, when the splash starts.
    _reducedMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (_reducedMotion) {
      _intro.duration = widget.reducedMotionDuration;
    }
    _intro.forward();
    playUiSound(GameSound.uiIntro);
  }

  Future<void> _warmUp() async {
    try {
      await widget.warmUp();
    } catch (error) {
      // Home shows its own error and retry if the database is unusable.
      debugPrint('Splash warm-up failed: $error');
    }
    _warmUpDone = true;
    if (mounted) {
      setState(() {});
      _openHomeWhenReady();
    }
  }

  void _openHomeWhenReady() {
    if (_opened || !_introDone || !_warmUpDone || !mounted) return;
    _opened = true;
    context.go(AppRoutes.home);
  }

  /// A tap skips the rest of the introduction once the app is ready.
  void _skip() {
    if (!_warmUpDone) return;
    _introDone = true;
    _openHomeWhenReady();
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: navy,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: navy,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: navy,
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _skip,
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final double logoWidth = math.min(
                  constraints.maxWidth * 0.72,
                  155,
                );

                final double gameLogoSize = math.min(
                  constraints.maxWidth * 0.88,
                  350,
                );

                final pixelRatio = MediaQuery.devicePixelRatioOf(context);

                return SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          // Iso Developers brand
                          FadeTransition(
                            opacity: _brandFade,
                            child: Image.asset(
                              'assets/images/branding/iso_developers.png',
                              width: logoWidth,
                              fit: BoxFit.contain,
                            ),
                          ),

                          const SizedBox(height: 28),

                          // LudoRank logo frame
                          FadeTransition(
                            opacity: _logoFade,
                            child: ScaleTransition(
                              scale: _logoScale,
                              child: Container(
                                width: gameLogoSize,
                                height: gameLogoSize,
                                padding: const EdgeInsets.all(9),
                                decoration: BoxDecoration(
                                  color: frameGold,
                                  borderRadius: BorderRadius.circular(25),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(18),
                                  child: Image.asset(
                                    'assets/images/branding/ludorank_logo.png',
                                    fit: BoxFit.cover,
                                    // The asset is 512px; decode no larger than
                                    // what is shown.
                                    cacheWidth: math.min(
                                      512,
                                      (gameLogoSize * pixelRatio).round(),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 24),

                          // Game name and tagline slide up together.
                          FadeTransition(
                            opacity: _titleIn,
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: const Offset(0, .25),
                                end: Offset.zero,
                              ).animate(_titleIn),
                              child: const Column(
                                children: [
                                  Text(
                                    'LudoRank',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: gold,
                                      fontSize: 48,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1,
                                    ),
                                  ),
                                  SizedBox(height: 8),
                                  Text(
                                    'PLAY • COMPETE • RANK',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 19,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 1,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          const SizedBox(height: 28),

                          // Loading: fills over the introduction and waits at
                          // the end for the app if it is not ready yet.
                          Column(
                            children: [
                              SizedBox(
                                width: 150,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(20),
                                  child: AnimatedBuilder(
                                    animation: _intro,
                                    builder: (context, _) {
                                      final value = _warmUpDone
                                          ? _intro.value
                                          : math.min(_intro.value, .95);
                                      return LinearProgressIndicator(
                                        key: const ValueKey<String>(
                                          'splash-progress',
                                        ),
                                        value: value,
                                        minHeight: 9,
                                        backgroundColor: const Color(
                                          0xFF23375B,
                                        ),
                                        valueColor:
                                            const AlwaysStoppedAnimation<Color>(
                                              gold,
                                            ),
                                      );
                                    },
                                  ),
                                ),
                              ),

                              const SizedBox(height: 14),

                              const Text(
                                'Loading...',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
