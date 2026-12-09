import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:ludo_rank/app/theme_controller.dart';
import 'package:ludo_rank/core/theme/app_background.dart';

/// Paints the chosen [AppBackground] softly behind a page.
///
/// It is static (no animation) and wrapped in a [RepaintBoundary], so it is
/// painted once and never costs frames while the page content changes.
class AppBackdrop extends StatelessWidget {
  final Widget child;

  const AppBackdrop({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final background = context.select<ThemeController, AppBackground>(
      (controller) => controller.backgroundFor(scheme.brightness),
    );
    if (background == AppBackground.none) return child;

    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: BackdropPainter(
                  background: background,
                  color: scheme.primary.withValues(alpha: dark ? 0.10 : 0.14),
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// Draws one pattern; also used (smaller) for the previews in the theme sheet.
class BackdropPainter extends CustomPainter {
  final AppBackground background;
  final Color color;
  final double scale;

  const BackdropPainter({
    required this.background,
    required this.color,
    this.scale = 1,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.clipRect(Offset.zero & size);
    final paint = Paint()..color = color;
    switch (background) {
      case AppBackground.none:
        return;
      case AppBackground.dots:
        _dots(canvas, size, paint);
      case AppBackground.diamonds:
        _diamonds(canvas, size, paint);
      case AppBackground.ludo:
        _ludo(canvas, size, paint);
    }
  }

  void _dots(Canvas canvas, Size size, Paint paint) {
    final step = 26.0 * scale;
    final radius = 2.2 * scale;
    var row = 0;
    for (var y = step / 2; y < size.height + step; y += step) {
      final shift = row.isOdd ? step / 2 : 0.0;
      for (var x = step / 2 + shift; x < size.width + step; x += step) {
        canvas.drawCircle(Offset(x, y), radius, paint);
      }
      row++;
    }
  }

  void _diamonds(Canvas canvas, Size size, Paint paint) {
    final step = 44.0 * scale;
    final half = 9.0 * scale;
    var row = 0;
    for (var y = step / 2; y < size.height + step; y += step / 2) {
      final shift = row.isOdd ? step / 2 : 0.0;
      for (var x = step / 2 + shift; x < size.width + step; x += step) {
        final path = Path()
          ..moveTo(x, y - half)
          ..lineTo(x + half, y)
          ..lineTo(x, y + half)
          ..lineTo(x - half, y)
          ..close();
        canvas.drawPath(path, paint);
      }
      row++;
    }
  }

  void _ludo(Canvas canvas, Size size, Paint paint) {
    final step = 64.0 * scale;
    var row = 0;
    for (var y = step / 2; y < size.height + step; y += step) {
      final shift = row.isOdd ? step / 2 : 0.0;
      var col = 0;
      for (var x = step / 2 + shift; x < size.width + step; x += step) {
        switch ((row + col) % 3) {
          case 0:
            _die(canvas, Offset(x, y), 11 * scale, paint);
          case 1:
            _token(canvas, Offset(x, y), 9 * scale, paint);
          default:
            _star(canvas, Offset(x, y), 10 * scale, paint);
        }
        col++;
      }
      row++;
    }
  }

  void _die(Canvas canvas, Offset c, double r, Paint paint) {
    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: c, width: r * 2, height: r * 2),
      Radius.circular(r * 0.35),
    );
    canvas.drawRRect(
      rect,
      Paint()
        ..color = paint.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6 * scale,
    );
    for (final d in const [
      Offset(-.5, -.5),
      Offset(.5, -.5),
      Offset(0, 0),
      Offset(-.5, .5),
      Offset(.5, .5),
    ]) {
      canvas.drawCircle(c + d * r, r * 0.13, paint);
    }
  }

  void _token(Canvas canvas, Offset c, double r, Paint paint) {
    canvas.drawCircle(c + Offset(0, r * 0.45), r * 0.7, paint);
    canvas.drawCircle(c - Offset(0, r * 0.45), r * 0.45, paint);
  }

  void _star(Canvas canvas, Offset c, double r, Paint paint) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final radius = i.isEven ? r : r * 0.45;
      final angle = -math.pi / 2 + i * math.pi / 5;
      final p = c + Offset(math.cos(angle), math.sin(angle)) * radius;
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path..close(), paint);
  }

  @override
  bool shouldRepaint(BackdropPainter old) =>
      old.background != background || old.color != color || old.scale != scale;
}
