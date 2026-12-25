// lib/core/local/connection_status.dart

import 'package:flutter/foundation.dart';

/// Whether the last server call got an answer.
///
/// The app has no separate network plugin: the honest signal is whether a
/// request actually reached the server. Every read through
/// [loadJsonCached] and every queued send moves this, so the screens can show
/// a banner that reflects what happened rather than what a radio says.
class ConnectionStatus {
  ConnectionStatus._();

  static final ConnectionStatus instance = ConnectionStatus._();

  /// True after the last call failed for an environment reason, until a call
  /// succeeds again.
  final ValueNotifier<bool> offline = ValueNotifier<bool>(false);

  /// وقت آخر قراءة نجحت من السيرفر. الشارة في الهيدر بتعرضه للمندوب عشان
  /// يعرف بياناته قد إيه وقت ما يكون من غير نت.
  final ValueNotifier<DateTime?> lastSyncedAt = ValueNotifier<DateTime?>(null);

  void markReachable() {
    if (offline.value) offline.value = false;
    lastSyncedAt.value = DateTime.now();
  }

  void markUnreachable() {
    if (!offline.value) offline.value = true;
  }

  /// For tests.
  void reset() {
    offline.value = false;
    lastSyncedAt.value = null;
  }
}
