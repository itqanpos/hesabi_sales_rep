// lib/core/network/offline_queue.dart

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/sales/data/sale_sync_recorder.dart';
import 'operation_processor.dart';
import 'pending_operation.dart';
import 'operation_queue.dart';
import 'operation_senders.dart';

/// The app-wide offline queue.
///
/// Deliberately not a Riverpod provider: the queue has to work from `main()`
/// before a provider container exists (the cold-start flush), and from plain
/// repository code that is easier to test with an injected queue.
abstract final class OfflineQueue {
  static OperationQueue? _queue;
  static Future<OperationQueue>? _loading;

  /// Loads the queue once and returns the same instance afterwards.
  static Future<OperationQueue> instance() {
    final OperationQueue? loaded = _queue;
    if (loaded != null) return Future<OperationQueue>.value(loaded);
    return _loading ??= SharedPreferences.getInstance().then(
      (SharedPreferences prefs) async {
        final OperationQueue queue = OperationQueue(prefs);
        await queue.load();
        _queue = queue;
        _loading = null;
        return queue;
      },
    );
  }

  /// Tries every waiting operation of every company once. Safe to call from a
  /// cold start and from every app resume.
  static Future<int> flush() async {
    final OperationQueue queue = await instance();
    final int delivered = await processor(queue: queue).processAllCompanies();
    _scheduleRetry(queue);
    return delivered;
  }

  static Timer? _retryTimer;
  static int _retryAttempt = 0;

  /// False after [stopAutoRetry] until the next [reset]. A run that was already
  /// in flight when the caller stopped the retries must not schedule a new one.
  static bool _autoRetryEnabled = true;

  /// Backoff for the automatic retry after a run that ended because the device
  /// was offline. Without it the only triggers were a cold start and an app
  /// resume, so a sale made on a dead connection waited for the next launch
  /// even after the network came back.
  static const List<Duration> _retryBackoff = <Duration>[
    Duration(seconds: 5),
    Duration(seconds: 15),
    Duration(seconds: 30),
    Duration(seconds: 60),
  ];

  /// Schedules one retry when something is still waiting on the network.
  /// Idempotent: never stacks timers, and stops rescheduling once the queue is
  /// clear or only real failures are left.
  static void _scheduleRetry(OperationQueue queue) {
    if (!_autoRetryEnabled) return;
    final bool waiting = queue.all().any((PendingOperation op) =>
        op.isPending && op.lastErrorWasTransient);
    if (!waiting) {
      _retryTimer?.cancel();
      _retryTimer = null;
      _retryAttempt = 0;
      return;
    }
    if (_retryTimer != null) return;
    final Duration wait = _retryBackoff[
        _retryAttempt >= _retryBackoff.length
            ? _retryBackoff.length - 1
            : _retryAttempt];
    _retryAttempt++;
    _retryTimer = Timer(wait, () {
      _retryTimer = null;
      unawaited(flush());
    });
  }

  /// Stops the automatic retry (tests and sign-out).
  static void stopAutoRetry() {
    _autoRetryEnabled = false;
    _retryTimer?.cancel();
    _retryTimer = null;
    _retryAttempt = 0;
  }

  /// A processor wired the way the app needs it: every delivery is also
  /// recorded locally, so a queued sale knows its server id once it lands.
  static OperationProcessor processor({required OperationQueue queue}) =>
      OperationProcessor(
        queue: queue,
        sender: sender(),
        onDelivered: SaleSyncRecorder.record,
      );

  /// Test seam: when set, the automatic retry and every screen retry use this
  /// sender instead of the live Supabase client. Null in the app.
  @visibleForTesting
  static PendingOperationSender Function()? senderOverride;

  /// The sender the app uses. Exposed so screens can retry one operation
  /// without rebuilding the wiring.
  static PendingOperationSender sender() =>
      senderOverride?.call() ??
      SupabaseOperationSender(client: Supabase.instance.client);

  /// For tests and for signing out.
  static void reset(OperationQueue queue) {
    stopAutoRetry();
    _autoRetryEnabled = true;
    senderOverride = null;
    _queue = queue;
    _loading = null;
  }
}
