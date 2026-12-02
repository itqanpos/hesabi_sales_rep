// lib/features/custody/data/custody_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/entities/custody_dashboard.dart';
import '../domain/entities/custody_ledger_entry.dart';

class CustodyRepository {
  final SupabaseClient? _client;

  CustodyRepository(this._client);

  SupabaseClient get _supabase {
    final SupabaseClient? c = _client;
    if (c == null) {
      throw const CustodyException(
        message: 'تعذّر الاتصال بالخادم. تحقق من الاتصال ثم أعد المحاولة.',
      );
    }
    return c;
  }

  /// لوحة العهدة للمندوب الحالي.
  /// null إذا لم يكن المستخدم مندوباً نشطاً في الشركة (ليس خطأ).
  Future<CustodyDashboard?> getOwnDashboard(String companyId) async {
    try {
      final dynamic res = await _supabase.rpc(
        'get_rep_custody_dashboard',
        params: <String, dynamic>{'p_company_id': companyId},
      );
      if (res == null) return null;
      return CustodyDashboard.fromMap(res as Map<String, dynamic>);
    } on PostgrestException catch (e) {
      if (e.message.contains('Not an active rep')) return null;
      rethrow;
    }
  }

  /// سجل حركات المندوب الحالي.
  Future<List<CustodyLedgerEntry>> getOwnLedger({
    required String companyId,
    DateTime? from,
    DateTime? to,
  }) async {
    final dynamic res = await _supabase.rpc(
      'get_rep_custody_ledger_cash',
      params: <String, dynamic>{
        'p_company_id': companyId,
        'p_from': from?.toUtc().toIso8601String(),
        'p_to': to?.toUtc().toIso8601String(),
      },
    );
    return (res as List<dynamic>)
        .map((dynamic e) =>
            CustodyLedgerEntry.fromMap(e as Map<String, dynamic>))
        .toList(growable: false);
  }
}

class CustodyException implements Exception {
  final String message;
  const CustodyException({required this.message});
  @override
  String toString() => message;
}

String translateCustodyError(Object error) {
  final String msg = error is CustodyException
      ? error.message
      : error.toString();
  if (msg.contains('Permission denied')) {
    return 'لا تملك صلاحية لهذه العملية.';
  }
  if (msg.contains('Not an active rep')) {
    return 'هذا الحساب ليس مندوباً نشطاً.';
  }
  if (msg.contains('not found')) {
    return 'العنصر المطلوب غير موجود.';
  }
  if (msg.contains('Connection') ||
      msg.contains('network') ||
      msg.contains('SocketException')) {
    return 'تعذّر الاتصال بالخادم. تحقق من الاتصال.';
  }
  return 'حدث خطأ غير متوقع. حاول مرة أخرى.';
}
