import 'game_rules.dart';

/// The game modes a tournament can allow and a match can be played in.
///
/// [id] is what the database stores: never rename an id. A new mode gets a
/// new id at the end of the enum.
enum GameMode {
  fast(
    id: 'fast',
    name: 'سريع',
    description: 'قطعة برّه من الأول، أكلة تفتح البيت، وأول قطعة توصل تكسب.',
    rules: GameRules.fast,
  ),
  classic(
    id: 'classic',
    name: 'كلاسيك',
    description: 'كل القطع في البيت، والبيت مفتوح، ولازم الأربع قطع يوصلوا.',
    rules: GameRules.classic,
  ),
  twoTokens(
    id: 'two_tokens',
    name: 'سباق القطعتين',
    description: 'زي السريع، بس لازم قطعتين يوصلوا.',
    rules: GameRules.twoTokens,
  ),
  hunter(
    id: 'hunter',
    name: 'الصياد',
    description:
        'أكلة تفتح قفل البيت وأكلتين تفتح قفل النهاية، '
        'ولو اتاكلت يتقفل قفل تاني.',
    rules: GameRules.hunter,
  );

  const GameMode({
    required this.id,
    required this.name,
    required this.description,
    required this.rules,
  });

  final String id;

  /// Arabic display name.
  final String name;

  /// One Arabic sentence that explains the mode.
  final String description;

  final GameRules rules;

  static const GameMode defaultMode = GameMode.fast;

  /// null for an id this app version does not know.
  static GameMode? fromId(String id) {
    for (final mode in values) {
      if (mode.id == id) return mode;
    }
    return null;
  }

  /// The mode whose preset equals [rules], or null for custom rules.
  static GameMode? forRules(GameRules rules) {
    for (final mode in values) {
      if (mode.rules == rules) return mode;
    }
    return null;
  }
}

/// Stores a set of modes as one text column: ids in enum order,
/// comma separated ("fast,hunter").
abstract final class GameModeSet {
  static String encode(Iterable<GameMode> modes) {
    final set = modes.toSet();
    return GameMode.values.where(set.contains).map((mode) => mode.id).join(',');
  }

  /// Unknown ids (from a newer app version) are skipped. An empty or
  /// unreadable value falls back to the default mode, so a tournament
  /// always allows at least one mode.
  static Set<GameMode> decode(String? value) {
    final modes = <GameMode>{};

    for (final part in (value ?? '').split(',')) {
      final mode = GameMode.fromId(part.trim());
      if (mode != null) modes.add(mode);
    }

    if (modes.isEmpty) return {GameMode.defaultMode};

    return sorted(modes);
  }

  /// [modes] in enum order (the order the UI lists them).
  static Set<GameMode> sorted(Iterable<GameMode> modes) {
    final set = modes.toSet();
    return {
      for (final mode in GameMode.values)
        if (set.contains(mode)) mode,
    };
  }
}
