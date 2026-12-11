// lib/core/network/offline_queue.dart

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/sales/data/sale_sync_recorder.dart';
import 'operation_processor.dart';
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
    return processor(queue: queue).processAllCompanies();
  }

  /// A processor wired the way the app needs it: every delivery is also
  /// recorded locally, so a queued sale knows its server id once it lands.
  static OperationProcessor processor({required OperationQueue queue}) =>
      OperationProcessor(
        queue: queue,
        sender: sender(),
        onDelivered: SaleSyncRecorder.record,
      );

  /// The sender the app uses. Exposed so screens can retry one operation
  /// without rebuilding the wiring.
  static PendingOperationSender sender() =>
      SupabaseOperationSender(client: Supabase.instance.client);

  /// For tests and for signing out.
  static void reset(OperationQueue queue) {
    _queue = queue;
    _loading = null;
  }
}
