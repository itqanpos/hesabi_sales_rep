import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/network/pending_operation.dart';
import '../../../core/network/queued_write.dart';
import '../domain/visit_models.dart';

class VisitsRepository {
  final SupabaseClient _sb;
  VisitsRepository(this._sb);

  Future<List<VisitEntry>> listVisits({
    required String companyId,
    required String salesRepId,
    DateTime? from,
    DateTime? to,
  }) async {
    final res = await _sb.rpc('get_rep_visits', params: {
      'p_company_id': companyId,
      'p_sales_rep_id': salesRepId,
      'p_from_date': from == null ? null : _dateStr(from),
      'p_to_date': to == null ? null : _dateStr(to),
    });
    return (res as List)
        .map((e) => VisitEntry.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<VisitCustomer>> searchCustomers({
    required String companyId,
    String query = '',
  }) async {
    final res = await _sb.rpc('get_pos_customers', params: {
      'p_company_id': companyId,
    });
    final q = query.trim().toLowerCase();
    return (res as List)
        .cast<Map<String, dynamic>>()
        .map(VisitCustomer.fromJson)
        .where((c) {
          if (q.isEmpty) return true;
          return c.name.toLowerCase().contains(q) ||
              (c.phone ?? '').toLowerCase().contains(q);
        })
        .toList();
  }

  /// Records a visit, or keeps it on the device when the server cannot be
  /// reached.
  ///
  /// A rep standing in front of a shop with no signal is the normal case for
  /// this screen, so the visit is written to disk first and sent later. The
  /// visit RPC takes no `client_uuid`, so a write whose answer was lost is
  /// parked for review instead of resent.
  Future<QueuedWriteOutcome> createVisit({
    required String companyId,
    required String salesRepId,
    String? customerId,
    required String purpose,
    String? notes,
    double? latitude,
    double? longitude,
  }) async {
    final String clientUuid = const Uuid().v4();
    return QueuedWrite.send(
      client: _sb,
      companyId: companyId,
      clientUuid: clientUuid,
      type: PendingOperationType.visit,
      params: <String, Object?>{
        'p_company_id': companyId,
        'p_sales_rep_id': salesRepId,
        'p_customer_id': customerId,
        'p_purpose': purpose,
        'p_notes': notes,
        'p_latitude': latitude,
        'p_longitude': longitude,
      },
    );
  }

  String _dateStr(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}
