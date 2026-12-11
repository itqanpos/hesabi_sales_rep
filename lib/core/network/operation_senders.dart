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
  static bool isServerIdempotent(PendingOperationType type) {
    switch (type) {
      case PendingOperationType.sale:
      case PendingOperationType.customerPayment:
      case PendingOperationType.saleReturn:
      case PendingOperationType.offlineCustomerPayment:
        return true;
      case PendingOperationType.customer:
      case PendingOperationType.visit:
        return false;
      case PendingOperationType.stockRequest:
        // The server blocks an identical pending request from the same rep
        // inside a short window with a unique violation, so a retry after a
        // lost answer lands on 23505 instead of a second request.
        return true;
    }
  }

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
      rethrow;
    }
  }
}
