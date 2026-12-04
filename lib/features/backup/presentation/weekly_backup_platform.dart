import 'package:flutter/foundation.dart';

/// The weekly copy runs on Android and iOS only (decision 08): on a
/// computer the copies would fill the user's own Documents folder without
/// telling them.
bool get weeklyBackupSupported =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);
