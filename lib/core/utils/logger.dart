// lib/core/utils/logger.dart
//
// Minimal logger for the rep app. Kept intentionally small: the offline
// queue only needs info/warning/error with an optional error + stack.

import 'package:flutter/foundation.dart';

abstract final class AppLogger {
  static void info(String message) {
    debugPrint('[INFO] $message');
  }

  static void warning(String message) {
    debugPrint('[WARN] $message');
  }

  static void error(String message, [Object? error, StackTrace? stackTrace]) {
    debugPrint('[ERROR] $message');
    if (error != null) debugPrint('  cause: $error');
    if (stackTrace != null) debugPrint('  $stackTrace');
  }
}
