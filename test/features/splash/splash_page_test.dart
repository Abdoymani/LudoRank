import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:ludo_rank/app/app_routes.dart';
import 'package:ludo_rank/features/splash/presentation/pages/splash_page.dart';

void main() {
  Future<void> pumpSplash(
    WidgetTester tester,
    Future<void> Function() warmUp,
  ) async {
    final router = GoRouter(
      initialLocation: AppRoutes.splash,
      routes: [
        GoRoute(
          path: AppRoutes.splash,
          builder: (_, _) => SplashPage(warmUp: warmUp),
        ),
        GoRoute(
          path: AppRoutes.home,
          builder: (_, _) => const Scaffold(body: Text('home')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  }

  testWidgets('plays its introduction, then opens home once warm-up is '
      'done', (tester) async {
    await pumpSplash(tester, () async {});

    await tester.pump(const Duration(milliseconds: 1500));
    expect(find.text('home'), findsNothing);
    final bar = tester.widget<LinearProgressIndicator>(
      find.byKey(const ValueKey<String>('splash-progress')),
    );
    expect(bar.value, inExclusiveRange(.3, .9));

    await tester.pump(SplashPage.defaultDuration);
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('a tap skips the introduction once the app is ready', (
    tester,
  ) async {
    await pumpSplash(tester, () async {});
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byType(SplashPage));
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('a tap does nothing while the app is still loading', (
    tester,
  ) async {
    final warmUp = Completer<void>();
    await pumpSplash(tester, () => warmUp.future);
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byType(SplashPage));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('home'), findsNothing);

    warmUp.complete();
    await tester.pump();
    await tester.tap(find.byType(SplashPage));
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('reduced motion shows everything at once and stays 1 s', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pumpSplash(tester, () async {});

    // Frame by frame, as on a phone: one long pump would hide a splash
    // that ends after its first frame.
    for (var ms = 100; ms <= 900; ms += 100) {
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('home'), findsNothing, reason: 'home at $ms ms');
      expect(find.text('LudoRank'), findsOneWidget);
    }

    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('waits for a slow warm-up, and still opens home if it fails', (
    tester,
  ) async {
    final warmUp = Completer<void>();
    await pumpSplash(tester, () => warmUp.future);

    await tester.pump(const Duration(seconds: 4));
    expect(find.text('home'), findsNothing);
    final bar = tester.widget<LinearProgressIndicator>(
      find.byKey(const ValueKey<String>('splash-progress')),
    );
    expect(bar.value, .95, reason: 'holds near the end until ready');

    warmUp.completeError(StateError('disk'));
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });
}
