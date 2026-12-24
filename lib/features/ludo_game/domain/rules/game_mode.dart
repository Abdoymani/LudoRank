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
    summary: 'أول قطعة توصل تكسب.',
    rules: GameRules.fast,
  ),
  classic(
    id: 'classic',
    name: 'كلاسيك',
    description: 'كل القطع في البيت، والبيت مفتوح، ولازم الأربع قطع يوصلوا.',
    summary: 'الأربع قطع يوصلوا.',
    rules: GameRules.classic,
  ),
  twoTokens(
    id: 'two_tokens',
    name: 'قطعتين',
    description: 'زي السريع، بس لازم قطعتين يوصلوا.',
    summary: 'قطعتين يوصلوا.',
    rules: GameRules.twoTokens,
  ),
  hunter(
    id: 'hunter',
    name: 'الصياد',
    description:
        'أكلتين تفتح البيت، ولازم قطعتين يوصلوا. '
        'لو اتاكلت مش بتخسر أكلاتك.',
    summary: 'أكلتين تفتح البيت، وقطعتين يوصلوا.',
    rules: GameRules.hunter,
    legacyRules: [GameRules.hunterV1],
  ),
  master(
    id: 'master',
    name: 'الأستاذ',
    description: 'زي الكلاسيك، بس لازم تاكل مرة عشان البيت يتفتح.',
    summary: 'كلاسيك، وأكلة تفتح البيت.',
    rules: GameRules.master,
  );

  const GameMode({
    required this.id,
    required this.name,
    required this.description,
    required this.summary,
    required this.rules,
    this.legacyRules = const [],
  });

  final String id;

  /// Arabic display name.
  final String name;

  /// One Arabic sentence that explains the mode (the modes guide).
  final String description;

  /// A few words for the mode pickers (create tournament / match).
  final String summary;

  final GameRules rules;

  /// Earlier presets of this mode. A match saved while one of them was the
  /// preset keeps playing by it until it ends.
  final List<GameRules> legacyRules;

  /// Whether a match of this mode may be played by [other]: the current
  /// preset or one of the [legacyRules].
  bool acceptsRules(GameRules other) =>
      other == rules || legacyRules.contains(other);

  /// Whether [other] is one of this mode's earlier presets (an older
  /// match still playing by them, such as the old Hunter).
  bool isLegacy(GameRules other) =>
      other != rules && legacyRules.contains(other);

  static const GameMode defaultMode = GameMode.fast;

  /// null for an id this app version does not know.
  static GameMode? fromId(String id) {
    for (final mode in values) {
      if (mode.id == id) return mode;
    }
    return null;
  }

  /// The mode whose preset (current or legacy) equals [rules], or null for
  /// custom rules.
  static GameMode? forRules(GameRules rules) {
    for (final mode in values) {
      if (mode.acceptsRules(rules)) return mode;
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
