import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ludo_rank/features/backup/presentation/weekly_backup_platform.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('the weekly copy runs on phones only', () {
    for (final platform in TargetPlatform.values) {
      debugDefaultTargetPlatformOverride = platform;
      expect(
        weeklyBackupSupported,
        platform == TargetPlatform.android || platform == TargetPlatform.iOS,
        reason: platform.name,
      );
    }
  });
}
