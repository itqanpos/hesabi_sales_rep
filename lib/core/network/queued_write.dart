// lib/core/network/queued_write.dart

import 'package:supabase_flutter/supabase_flutter.dart';

import 'offline_queue.dart';
import 'operation_processor.dart';
import 'operation_queue.dart';
import 'operation_senders.dart';
import 'pending_operation.dart';

/// The outcome of a write that may have been kept on the device.
class QueuedWriteOutcome {
  const QueuedWriteOutcome({
    required this.result,
    required this.isPending,
    this.needsReview = false,
  });

  /// What the RPC returned, or null when the write is still queued.
  final dynamic result;

  /// True when the server has not accepted the write yet. It is on the device
  /// and will be sent again on the next app open or resume.
  final bool isPending;

  /// True when nobody can tell whether the server applied the write: the
  /// request left the device and the answer did not come back, on a path the
  /// server cannot deduplicate. The write stays on the device but is not
  /// retried by itself, so the rep confirms it from the pending screen.
  final bool needsReview;
}

/// Sends a write, or keeps it on the device when the server could not be
/// reached.
///
/// The rule, and it is the same one the sale and the balance payment follow:
///
/// 1. **Write ahead.** The operation is on disk before the first send, so an
///    app killed mid-send does not lose it.
/// 2. **Only environment failures are queued.** A rejection by the server
///    itself (bad payload, insufficient stock, permissions) is not something
///    a retry can fix: the operation is removed and the error is rethrown, so
///    the screen can tell the cashier what actually went wrong.
/// 3. **A lost answer is not a retry.** On the paths the server cannot
///    deduplicate (customer, visit, stock request) an operation whose answer
///    never came back is parked for review instead of resent, because a resend
///    would create a second row.
abstract final class QueuedWrite {
  static Future<QueuedWriteOutcome> send({
    required SupabaseClient client,
    required String companyId,
    required String clientUuid,
    required PendingOperationType type,
    required Map<String, Object?> params,
  }) async {
    final OperationQueue queue = await OfflineQueue.instance();
    final PendingOperation operation = PendingOperation(
      clientUuid: clientUuid,
      type: type,
      companyId: companyId,
      payload: params,
      createdAt: DateTime.now(),
    );

    // Write ahead: on disk first.
    await queue.enqueue(operation);

    try {
      final dynamic result = await client.rpc(
        rpcFor(type),
        params: params.map((String k, Object? v) => MapEntry(k, v)),
      );
      await queue.remove(clientUuid);
      return QueuedWriteOutcome(result: result, isPending: false);
    } on Object catch (error) {
      if (!OperationProcessor.isTransientError(error)) {
        await queue.remove(clientUuid);
        rethrow;
      }

      if (SupabaseOperationSender.retryCouldDuplicate(type, error)) {
        await queue.update(
          operation.copyWith(
            status: PendingOperationStatus.failed,
            lastError: uncertainDeliveryMessage,
          ),
        );
        return const QueuedWriteOutcome(
          result: null,
          isPending: true,
          needsReview: true,
        );
      }

      return const QueuedWriteOutcome(result: null, isPending: true);
    }
  }

  /// The live RPC behind each queued type.
  static String rpcFor(PendingOperationType type) =>
      SupabaseOperationSender.rpcFor(type);
}
