import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/network/pending_operation.dart';
import '../../../core/network/queued_write.dart';
import '../domain/collection_models.dart';

class CollectionsRepository {
  final SupabaseClient _sb;
  CollectionsRepository(this._sb);

  Future<List<CollectionEntry>> listCollections({
    required String companyId,
    required String salesRepId,
    DateTime? from,
    DateTime? to,
  }) async {
    final res = await _sb.rpc('get_rep_collections', params: {
      'p_company_id': companyId,
      'p_sales_rep_id': salesRepId,
      'p_from_date': from == null ? null : _dateStr(from),
      'p_to_date': to == null ? null : _dateStr(to),
    });
    return (res as List)
        .map((e) => CollectionEntry.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<CollectionCustomer>> searchCustomers({
    required String companyId,
    String query = '',
  }) async {
    final res = await _sb.rpc('get_pos_customers', params: {
      'p_company_id': companyId,
    });
    final q = query.trim().toLowerCase();
    return (res as List)
        .cast<Map<String, dynamic>>()
        .map(CollectionCustomer.fromJson)
        .where((c) {
          if (q.isEmpty) return true;
          return c.name.toLowerCase().contains(q) ||
              (c.phone ?? '').toLowerCase().contains(q);
        })
        .toList();
  }

  Future<List<CustomerInvoice>> getCustomerInvoices({
    required String companyId,
    required String customerId,
    int limit = 20,
  }) async {
    final res = await _sb.rpc('get_customer_invoices', params: {
      'p_company_id': companyId,
      'p_customer_id': customerId,
      'p_limit': limit,
    });
    return (res as List)
        .map((e) => CustomerInvoice.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  // Deprecated (بس سايبينها عشان مفيش حاجة تكسر)
  Future<List<UnpaidInvoice>> getCustomerUnpaidInvoices({
    required String companyId,
    required String customerId,
  }) async {
    final res = await _sb.rpc('get_customer_unpaid_invoices', params: {
      'p_company_id': companyId,
      'p_customer_id': customerId,
    });
    return (res as List)
        .map((e) => UnpaidInvoice.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Records a customer payment. Returns true when the payment is only on the
  /// device: the server has not accepted it yet.
  Future<bool> createPayment({
    required String companyId,
    required String customerId,
    required double amount,
    required String method,
    String? reference,
    String? notes,
  }) async {
    final String clientUuid = const Uuid().v4();
    final QueuedWriteOutcome outcome = await QueuedWrite.send(
      client: _sb,
      companyId: companyId,
      clientUuid: clientUuid,
      type: PendingOperationType.customerPayment,
      params: <String, Object?>{
        'p_company_id': companyId,
        'p_client_uuid': clientUuid,
        'p_payload': <String, Object?>{
          'customer_id': customerId,
          'amount': amount,
          'method': method,
          if (reference != null && reference.trim().isNotEmpty)
            'reference': reference.trim(),
          if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
        },
      },
    );
    return outcome.isPending;
  }

  String _dateStr(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}
