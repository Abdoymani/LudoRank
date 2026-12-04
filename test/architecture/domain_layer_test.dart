import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// docs/11: the domain layer is pure Dart. No domain file may reach
/// Drift, Flutter or the data / presentation layers, directly or through
/// a file it imports.
void main() {
  const forbiddenPackages = [
    'package:drift/',
    'package:flutter/',
    'package:sqlite3/',
    'package:path_provider/',
    'package:shared_preferences/',
    'package:get_it/',
    'dart:ui',
    'dart:io',
  ];
  final importPattern = RegExp(
    r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
    multiLine: true,
  );

  String? resolve(String from, String target) {
    if (target.startsWith('package:ludo_rank/')) {
      return 'lib/${target.substring('package:ludo_rank/'.length)}';
    }
    if (target.contains(':')) return null;
    return Uri.file(from).resolve(target).toFilePath();
  }

  test('domain files reach no Drift, Flutter, data or presentation', () {
    final domainFiles = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .map((f) => f.path)
        .where((p) => p.endsWith('.dart') && p.contains('/domain/'))
        .toList();
    expect(domainFiles, isNotEmpty);

    final problems = <String>[];
    for (final start in domainFiles) {
      final seen = <String>{};
      final queue = [
        (start, <String>[start]),
      ];
      while (queue.isNotEmpty) {
        final (path, chain) = queue.removeLast();
        if (!seen.add(path)) continue;
        final source = File(path).readAsStringSync();
        for (final match in importPattern.allMatches(source)) {
          final target = match.group(1)!;
          final bad =
              forbiddenPackages.any(target.startsWith) ||
              target.contains('/data/') ||
              target.contains('/presentation/');
          if (bad) {
            problems.add('${[...chain, target].join(' -> ')}');
            continue;
          }
          final next = resolve(path, target);
          if (next != null && File(next).existsSync()) {
            queue.add((next, [...chain, next]));
          }
        }
      }
    }
    expect(problems.toSet(), isEmpty, reason: problems.toSet().join('\n'));
  });
}
