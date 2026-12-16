/// When regenerating `test/fixtures/engine_fingerprints.json` may write,
/// kept apart from the 2,520 games so every case has a fast test
/// (`fingerprint_guard_test.dart`). Rule: docs/08_Decisions.md,
/// "Engine version".
library;

/// The key that holds the engine version in the fingerprint file.
const fingerprintVersionKey = 'engineVersion';

/// The only way a version is written: a whole number from 1, no sign, no
/// leading zero, no spaces ("1", "12"; not "01", "+1", " 1" or "1.0").
final _versionFormat = RegExp(r'^[1-9][0-9]*$');

/// [text] as a version, or null when it is not one ([_versionFormat]).
int? parseFingerprintVersion(String? text) =>
    text != null && _versionFormat.hasMatch(text) ? int.parse(text) : null;

/// Why the regenerated fingerprints must not be written, or null when they
/// may.
///
/// - [previous]: the file as it was (empty when there was none).
/// - [actual]: the groups this run regenerated (all of them, or a few
///   with --plain-name; the caller writes nothing when none ran).
/// - [version]: `LudoGameEngine.engineVersion` now.
/// - [failed]: a group test of this run failed. Then nothing is written,
///   whichever group failed, so the file stays as it was byte for byte.
String? fingerprintWriteRefusal({
  required Map<String, String> previous,
  required Map<String, String> actual,
  required int version,
  required bool failed,
}) {
  if (failed) {
    return 'a group failed in this run';
  }
  // The first generation: no file yet. A partial first run is caught by
  // the next normal run ("has no fingerprint yet").
  if (previous.isEmpty) return null;

  final storedText = previous[fingerprintVersionKey];
  final stored = parseFingerprintVersion(storedText);
  if (stored == null) {
    return 'the file has ${storedText == null ? 'no' : 'a malformed'} '
        '$fingerprintVersionKey (${storedText ?? 'missing'}): delete the '
        'file and regenerate every group';
  }
  if (version < stored) {
    return 'engineVersion is $version but the fingerprints are from '
        'version $stored: the version never goes down';
  }
  if (version > stored) {
    // A new version stamps every group, so every group must be new.
    final missing = [
      for (final key in previous.keys)
        if (key != fingerprintVersionKey && !actual.containsKey(key)) key,
    ];
    if (missing.isNotEmpty) {
      return 'engineVersion went from $stored to $version: regenerate '
          'every group (no --plain-name). Not run: ${missing.join(', ')} '
          '(a group that no longer exists: delete its line by hand)';
    }
    return null;
  }
  final changed = [
    for (final MapEntry(:key, :value) in actual.entries)
      if (previous.containsKey(key) && previous[key] != value) key,
  ];
  if (changed.isNotEmpty) {
    return 'fingerprints changed (${changed.join(', ')}) but engineVersion '
        'is still $version: raise it';
  }
  return null;
}

/// [previous] with [actual] merged in and the version set, sorted by key:
/// what the file holds after a run that may write.
Map<String, String> mergedFingerprints({
  required Map<String, String> previous,
  required Map<String, String> actual,
  required int version,
}) {
  final merged = {...previous, ...actual, fingerprintVersionKey: '$version'};
  return Map.fromEntries(
    merged.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
  );
}
