// lib/core/network/operation_senders.dart
//
// One sender for every queued write path in the rep app. Each
// PendingOperation carries the full RPC name mapping in its `type` and the
// exact `params` map the repository would have sent, so sending is a single
// RPC call and the queue stays independent of the feature code.

import 'package:supabase_flutter/supabase_flutter.dart';

import '../local/snapshot_cache.dart';
import '../local/snapshot_keys.dart';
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
        return 'create_rep_visit_v2';
      case PendingOperationType.stockRequest:
        return 'create_stock_request';
      case PendingOperationType.offlineCustomerPayment:
        return 'create_offline_customer_payment';
      case PendingOperationType.shiftOpen:
        // مش RPC: صف في جدول shifts، وبيتكتب في [_sendShiftOpen].
        throw StateError('فتح الوردية بيتبعت كصف في جدول، مش RPC.');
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
      case PendingOperationType.stockRequest:
        return false;
      case PendingOperationType.visit:
        // create_rep_visit بقى بيدقق على (company_id, client_uuid) ويرجّع نفس
        // الصف لو العملية اتبعتت مرتين.
        return true;
      case PendingOperationType.shiftOpen:
        // الحماية هنا في السيرفر قبل الإرسال: مفيش وردية مفتوحة تانية.
        return true;
    }
  }

  @override
  Future<Object?> send(PendingOperation operation) async {
    if (operation.type == PendingOperationType.shiftOpen) {
      await _sendShiftOpen(operation);
      return null;
    }

    final String rpc = rpcFor(operation.type);
    final Map<String, dynamic> params =
        operation.payload.map((k, v) => MapEntry(k, v));

    try {
      return await _client.rpc(rpc, params: params);
    } on PostgrestException catch (error) {
      // 23505 = unique violation. For an idempotent path this means the
      // operation already landed on a previous attempt, which is success.
      if (error.code == '23505' && isServerIdempotent(operation.type)) {
        AppLogger.info(
          'OfflineQueue: ${operation.type.name} already applied '
          '(${operation.clientUuid}).',
        );
        return null;
      }
      rethrow;
    }
  }

  /// فتح الوردية صف في `shifts`، مش RPC.
  ///
  /// إعادة المحاولة بعد تايم أوت ما ينفعش تفتح درج تاني: قبل الإرسال بنشوف
  /// إذا كانت فيه وردية مفتوحة لنفس المستخدم — لو فيه، العملية خلصت خلاص
  /// وبنرجّع معرّفها.
  Future<void> _sendShiftOpen(PendingOperation operation) async {
    final Object? userId = operation.payload['user_id'];
    if (userId is! String) {
      throw StateError('طلب فتح وردية من غير user_id.');
    }

    final dynamic open = await _client
        .from('shifts')
        .select('id')
        .eq('company_id', operation.companyId)
        .eq('user_id', userId)
        .eq('status', 'open')
        .limit(1);

    if ((open as List).isNotEmpty) {
      // الوردية اتفتحت في محاولة سابقة (تايم أوت بعد ما السيرفر كتبها):
      // العملية خلصت، وبنحدّث نسخة الجهاز بالمعرّف الحقيقي.
      final Object? existing = (open.first as Map)['id'];
      await _rememberOpenShift(operation, existing is String ? existing : null);
      return;
    }

    try {
      final dynamic inserted = await _client
          .from('shifts')
          .insert(operation.payload)
          .select('id')
          .single();
      final Object? id = (inserted as Map)['id'];
      await _rememberOpenShift(operation, id is String ? id : null);
    } on PostgrestException catch (error) {
      // 23505 = نفس الـclient_uuid اتكتب قبل كده: الوردية اتفتحت في محاولة
      // سابقة، والعملية خلصت.
      if (error.code != '23505') rethrow;
      final dynamic rows = await _client
          .from('shifts')
          .select('id')
          .eq('company_id', operation.companyId)
          .eq('user_id', userId)
          .eq('status', 'open')
          .limit(1);
      final Object? id =
          (rows as List).isEmpty ? null : (rows.first as Map)['id'];
      await _rememberOpenShift(operation, id is String ? id : null);
    }
  }

  /// نسخة الجهاز من الوردية المفتوحة بتتحدث بالصف الحقيقي بعد ما السيرفر
  /// يقبله، عشان الشاشة تعرض الوردية بمعرّفها الرسمي بدل المحلي.
  Future<void> _rememberOpenShift(
    PendingOperation operation,
    String? id,
  ) async {
    final Object? userId = operation.payload['user_id'];
    if (userId is! String) return;
    final SnapshotCache cache = await LocalSnapshots.instance();
    await cache.write(
      SnapshotKeys.openShift(operation.companyId, userId),
      <String, Object?>{
        ...operation.payload,
        if (id != null) 'id': id,
        'opened_at': DateTime.now().toIso8601String(),
      },
    );
    await cache.clear(
      SnapshotKeys.recentShifts(operation.companyId, userId, 20),
    );
  }
}
