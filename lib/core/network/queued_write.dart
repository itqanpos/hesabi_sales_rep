// lib/core/network/queued_write.dart

import 'package:supabase_flutter/supabase_flutter.dart';

import 'offline_queue.dart';
import 'operation_processor.dart';
import '../utils/logger.dart';
import 'operation_senders.dart';
import 'operation_queue.dart';
import 'pending_operation.dart';

/// The outcome of a write that may have been kept on the device.
class QueuedWriteOutcome {
  const QueuedWriteOutcome({required this.result, required this.isPending});

  /// What the RPC returned, or null when the write is still queued.
  final dynamic result;

  /// True when the server has not accepted the write yet. It is on the device
  /// and will be sent again on the next app open or resume.
  final bool isPending;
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
      // A unique violation on an idempotent path means the server already has
      // this operation: the duplicate was refused, the write is not lost.
      if (error is PostgrestException &&
          error.code == '23505' &&
          SupabaseOperationSender.isServerIdempotent(type)) {
        AppLogger.info('Queued write ${type.name} was already applied.');
        await queue.remove(clientUuid);
        return const QueuedWriteOutcome(result: null, isPending: false);
      }
      if (!OperationProcessor.isTransientError(error)) {
        await queue.remove(clientUuid);
        rethrow;
      }
      return const QueuedWriteOutcome(result: null, isPending: true);
    }
  }

  /// The live RPC behind each queued type.
  static String rpcFor(PendingOperationType type) {
    switch (type) {
      case PendingOperationType.sale:
        return 'create_rep_sale';
      case PendingOperationType.customerPayment:
        return 'create_rep_customer_payment';
      case PendingOperationType.saleReturn:
        return 'create_rep_sale_return_v2';
      case PendingOperationType.customer:
        return 'create_rep_customer';
      case PendingOperationType.visit:
        return 'create_rep_visit';
      case PendingOperationType.stockRequest:
        return 'create_stock_request';
      case PendingOperationType.offlineCustomerPayment:
        return 'create_offline_customer_payment';
    }
  }
}
