// lib/core/network/operation_senders.dart
//
// One sender for every queued write path in the rep app. Each
// PendingOperation carries the full RPC name mapping in its `type` and the
// exact `params` map the repository would have sent, so sending is a single
// RPC call and the queue stays independent of the feature code.

import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/logger.dart';
import 'operation_processor.dart';
import 'pending_operation.dart';

class SupabaseOperationSender implements PendingOperationSender {
  SupabaseOperationSender({required SupabaseClient client}) : _client = client;

  final SupabaseClient _client;

  /// Maps a queued operation type to the live RPC it must call.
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

  /// True when the live RPC accepts `p_client_uuid`, i.e. the server itself
  /// rejects a duplicate send. The other three paths are not idempotent on
  /// the server and must not be retried blindly after a timeout.
  static bool isServerIdempotent(PendingOperationType type) =>
      type.isServerIdempotent;

  /// True when resending [type] after [error] could create a second row.
  ///
  /// Two things have to hold: the server cannot deduplicate the write, and the
  /// failure does not prove the request never left the device.
  static bool retryCouldDuplicate(PendingOperationType type, Object error) =>
      !isServerIdempotent(type) &&
      OperationProcessor.isTransientError(error) &&
      !OperationProcessor.isPreDispatchFailure(error);

  @override
  Future<void> send(PendingOperation operation) async {
    final String rpc = rpcFor(operation.type);
    final Map<String, dynamic> params =
        operation.payload.map((k, v) => MapEntry(k, v));

    try {
      await _client.rpc(rpc, params: params);
    } on PostgrestException catch (error) {
      // 23505 = unique violation. For an idempotent path this means the
      // operation already landed on a previous attempt, which is success.
      if (error.code == '23505' && isServerIdempotent(operation.type)) {
        AppLogger.info(
          'OfflineQueue: ${operation.type.name} already applied '
          '(${operation.clientUuid}).',
        );
        return;
      }
      _throwIfRetryCouldDuplicate(operation.type, error);
      rethrow;
    } on Object catch (error) {
      _throwIfRetryCouldDuplicate(operation.type, error);
      rethrow;
    }
  }

  /// Turns a resend that could duplicate a row into a [DeliveryUncertain], so
  /// the processor parks the operation instead of retrying it.
  static void _throwIfRetryCouldDuplicate(
    PendingOperationType type,
    Object error,
  ) {
    if (retryCouldDuplicate(type, error)) {
      throw DeliveryUncertain(type: type, cause: error);
    }
  }
}
