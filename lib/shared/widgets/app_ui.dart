import 'package:flutter/material.dart';
import 'package:ludo_rank/shared/widgets/arabic_text.dart';

/// Small building blocks shared by the pages, so every screen uses the same
/// spacing, tiles and badges, and follows the chosen colour preset.

/// "5 نقاط", "11 نقطة": a number with the Arabic noun form that fits it:
/// [few] (the plural) for 3–10, [one] (the singular) otherwise. The number
/// always stays visible, as the app writes "2 مباراة".
String arabicCount(int n, {required String one, required String few}) {
  final mod100 = n % 100;
  if (mod100 >= 3 && mod100 <= 10) return '$n $few';
  return '$n $one';
}

String pointsLabel(int n) => arabicCount(n, one: 'نقطة', few: 'نقاط');

String matchesLabel(int n) => arabicCount(n, one: 'مباراة', few: 'مباريات');

String playersLabel(int n) => arabicCount(n, one: 'لاعب', few: 'لاعبين');

/// The theme's accent as a foreground colour (icons, small text): the
/// accent itself on dark backgrounds, its darker shade on light ones, where
/// the light accents (gold, emerald) would be too pale to read.
Color accentInk(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  return scheme.brightness == Brightness.dark
      ? scheme.primary
      : scheme.secondary;
}

/// A number with its label and icon in a card; tappable when [onTap] is set.
class StatTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color? accent;
  final VoidCallback? onTap;

  const StatTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.accent,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = accent ?? accentInk(context);

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 21, color: color),
              ),
              const SizedBox(height: 8),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  height: 1.1,
                ),
                textDirection: textDirectionOf(value),
                textAlign: TextAlign.left,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
                textDirection: textDirectionOf(label),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A section title with an icon in the accent colour and an optional
/// trailing widget (a count, a link).
class SectionTitle extends StatelessWidget {
  final IconData icon;
  final String title;
  final Widget? trailing;

  const SectionTitle({
    super.key,
    required this.icon,
    required this.title,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      children: [
        Icon(icon, size: 22, color: accentInk(context)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
            textDirection: textDirectionOf(title),
            textAlign: TextAlign.left,
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// A small rounded pill with an icon and text ("2 مباراة").
class StatPill extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? color;

  const StatPill({
    super.key,
    required this.icon,
    required this.text,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fg = color ?? scheme.onSurfaceVariant;

    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(6, 3, 8, 3),
      decoration: BoxDecoration(
        color: (color ?? scheme.onSurface).withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 4),
          Text(
            text,
            textDirection: textDirectionOf(text),
            style: theme.textTheme.labelSmall?.copyWith(
              color: fg,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Medal colours for the first three places.
abstract final class MedalColors {
  static const Color gold = Color(0xFFF2B630);
  static const Color silver = Color(0xFFB4BCC8);
  static const Color bronze = Color(0xFFCD8A4E);

  /// null after third place.
  static Color? forPosition(int position) => switch (position) {
    1 => gold,
    2 => silver,
    3 => bronze,
    _ => null,
  };
}

/// A round badge with a standings position: a medal for 1–3, a plain
/// number after that.
class RankBadge extends StatelessWidget {
  final int position;
  final double size;

  const RankBadge({super.key, required this.position, this.size = 38});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final medal = MedalColors.forPosition(position);

    if (medal == null) {
      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: scheme.onSurface.withValues(alpha: 0.06),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Text(
          '$position',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: scheme.onSurface,
          ),
        ),
      );
    }

    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(medal, Colors.white, 0.35)!, medal],
        ),
        boxShadow: [
          BoxShadow(
            color: medal.withValues(alpha: 0.35),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: position == 1
          ? Icon(
              Icons.emoji_events_rounded,
              size: size * 0.55,
              color: const Color(0xFF4A3300),
            )
          : Text(
              '$position',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: size * 0.42,
                color: const Color(0xFF2A2A2A),
              ),
            ),
    );
  }
}

/// A slim rounded progress bar with a caption ("3 من 4 مباريات خلصت").
class ProgressLine extends StatelessWidget {
  final double value;
  final String caption;

  const ProgressLine({super.key, required this.value, required this.caption});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: value.clamp(0, 1).toDouble(),
            minHeight: 7,
            backgroundColor: theme.colorScheme.onSurface.withValues(
              alpha: 0.08,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          caption,
          textDirection: textDirectionOf(caption),
          textAlign: TextAlign.left,
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}
