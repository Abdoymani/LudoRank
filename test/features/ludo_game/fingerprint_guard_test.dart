import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fingerprint_guard.dart';

/// When regenerating the engine fingerprints may write the file
/// (docs/08_Decisions.md, "Engine version"), without playing the games.
void main() {
  const file = {
    fingerprintVersionKey: '1',
    'random/classic/2': 'aaa',
    'events/classic/2': 'bbb',
  };

  String? refusal({
    Map<String, String> previous = file,
    required Map<String, String> actual,
    int version = 1,
    bool failed = false,
  }) => fingerprintWriteRefusal(
    previous: previous,
    actual: actual,
    version: version,
    failed: failed,
  );

  group('the version format', () {
    test('a whole number from 1', () {
      expect(parseFingerprintVersion('1'), 1);
      expect(parseFingerprintVersion('12'), 12);
    });

    test('anything else is not a version', () {
      for (final text in [
        null,
        '',
        '0',
        '01',
        '+1',
        '-1',
        ' 1',
        '1 ',
        '1.0',
        'abc',
      ]) {
        expect(parseFingerprintVersion(text), isNull, reason: '"$text"');
      }
    });
  });

  group('may write', () {
    test('the first generation (no file), even a partial one', () {
      expect(
        refusal(previous: const {}, actual: {'random/classic/2': 'x'}),
        isNull,
      );
    });

    test('the same version, a few groups, nothing changed', () {
      expect(refusal(actual: {'random/classic/2': 'aaa'}), isNull);
    });

    test('the same version, a new group', () {
      expect(refusal(actual: {'bot/classic/2': 'ccc'}), isNull);
    });

    test('a higher version with every group regenerated', () {
      expect(
        refusal(
          version: 2,
          actual: {'random/classic/2': 'x', 'events/classic/2': 'y'},
        ),
        isNull,
      );
    });
  });

  group('refuses', () {
    test('when a group of the run failed, whatever else holds', () {
      expect(
        refusal(failed: true, actual: {'random/classic/2': 'aaa'}),
        contains('failed'),
      );
      expect(
        refusal(
          previous: const {},
          failed: true,
          actual: {'random/classic/2': 'x'},
        ),
        contains('failed'),
      );
    });

    for (final (what, stored) in [
      ('missing', null),
      ('malformed "01"', '01'),
      ('malformed "abc"', 'abc'),
      ('malformed " 1"', ' 1'),
    ]) {
      test('a file whose version is $what', () {
        final previous = {...file}..remove(fingerprintVersionKey);
        if (stored != null) previous[fingerprintVersionKey] = stored;
        // Even when nothing changed: the file itself is broken.
        for (final actual in [
          {'random/classic/2': 'aaa'},
          {'random/classic/2': 'changed'},
        ]) {
          expect(
            refusal(previous: previous, actual: actual),
            contains('regenerate every group'),
            reason: '$actual',
          );
        }
      });
    }

    test('a lower version', () {
      expect(
        refusal(
          previous: {...file, fingerprintVersionKey: '2'},
          actual: {'random/classic/2': 'aaa', 'events/classic/2': 'bbb'},
        ),
        contains('never goes down'),
      );
    });

    test('a changed group under the same version', () {
      expect(
        refusal(actual: {'random/classic/2': 'changed'}),
        allOf(contains('random/classic/2'), contains('raise it')),
      );
    });

    test('a higher version when not every group ran', () {
      expect(
        refusal(version: 2, actual: {'random/classic/2': 'aaa'}),
        allOf(contains('Not run: events/classic/2'), isNot(contains('random'))),
      );
    });
  });

  test('the written file: merged, version set, sorted by key', () {
    final merged = mergedFingerprints(
      previous: file,
      actual: {'bot/classic/2': 'ccc', 'random/classic/2': 'aaa'},
      version: 1,
    );
    expect(merged.keys, [
      'bot/classic/2',
      fingerprintVersionKey,
      'events/classic/2',
      'random/classic/2',
    ]);
    expect(merged[fingerprintVersionKey], '1');
  });
}
