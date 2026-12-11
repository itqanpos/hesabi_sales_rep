// lib/features/shifts/data/shifts_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/local/snapshot_cache.dart';
import '../domain/shift_models.dart';

class ShiftsException implements Exception {
  const ShiftsException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// وردية المندوب: فتح، قفل بمعدود وفرق، وقراءة الوردية المفتوحة.
///
/// الفتح والقفل بيكتبوا على نفس جدول `shifts` اللي بيستخدمه الويب، والقفل
/// بيمر على `close_shift_with_count` عشان المتوقع والفرق يتحسبوا في الداتابيز
/// مش في التطبيق.
class ShiftsRepository {
  ShiftsRepository(this._client);

  final SupabaseClient _client;

  /// الوردية المفتوحة، من السيرفر أو من نسخة الجهاز لو النت قاطع.
  ///
  /// «مفيش وردية» إجابة، فبتتخزن زي أي إجابة: الجهاز لازم يفرّق بين «مفيش
  /// وردية» و«مش عارف».
  Future<CachedResult<Shift?>> currentOpenShift({
    required String companyId,
    required String userId,
  }) async {
    final SnapshotCache cache = await LocalSnapshots.instance();
    final CachedResult<Object?> result = await loadJsonCached(
      cache: cache,
      key: _openShiftKey(companyId, userId),
      what: 'الوردية المفتوحة',
      fetch: () async {
        final dynamic rows = await _client
            .from('shifts')
            .select()
            .eq('company_id', companyId)
            .eq('user_id', userId)
            .eq('status', 'open')
            .order('opened_at', ascending: false)
            .limit(1);
        if ((rows as List).isEmpty) return null;
        return (rows.first as Map).cast<String, dynamic>();
      },
    );

    final Object? raw = result.data;
    return CachedResult<Shift?>(
      data: raw is Map ? Shift.fromMap(raw.cast<String, dynamic>()) : null,
      savedAt: result.savedAt,
      fromCache: result.fromCache,
    );
  }

  /// آخر الورديات، من السيرفر أو من نسخة الجهاز.
  Future<CachedResult<List<Shift>>> recentShifts({
    required String companyId,
    required String userId,
    int limit = 20,
  }) async {
    final SnapshotCache cache = await LocalSnapshots.instance();
    final CachedResult<Object?> result = await loadJsonCached(
      cache: cache,
      key: 'shift.recent.$companyId.$userId.$limit',
      what: 'آخر الورديات',
      fetch: () => _client
          .from('shifts')
          .select()
          .eq('company_id', companyId)
          .eq('user_id', userId)
          .order('opened_at', ascending: false)
          .limit(limit),
    );

    final Object? raw = result.data;
    return CachedResult<List<Shift>>(
      data: <Shift>[
        if (raw is List)
          for (final Object? row in raw)
            if (row is Map) Shift.fromMap(row.cast<String, dynamic>()),
      ],
      savedAt: result.savedAt,
      fromCache: result.fromCache,
    );
  }

  static String _openShiftKey(String companyId, String userId) =>
      'shift.open.$companyId.$userId';

  Future<Shift> openShift({
    required String companyId,
    required String userId,
    String? branchId,
    required double openingFloat,
  }) async {
    if (openingFloat < 0) {
      throw const ShiftsException('الرصيد الافتتاحي لا يكون سالباً.');
    }

    final String? memberId = await _resolveMemberId(companyId, userId);
    if (memberId == null) {
      throw const ShiftsException(
          'حسابك مش مربوط بعضوية في الشركة. تواصل مع المدير.');
    }

    final String? branch = branchId ?? await _resolveBranchId(companyId, userId);
    final DateTime now = DateTime.now();
    final String businessDate = '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';

    final dynamic inserted = await _client
        .from('shifts')
        .insert(<String, dynamic>{
          'company_id': companyId,
          'cashier_id': memberId,
          'user_id': userId,
          if (branch != null) 'branch_id': branch,
          'opening_balance': openingFloat,
          'opening_float': openingFloat,
          'business_date': businessDate,
          'status': 'open',
        })
        .select()
        .single();

    final Map<String, dynamic> row = (inserted as Map).cast<String, dynamic>();
    // الجهاز يعرف إن الوردية بقت مفتوحة، حتى لو النت قطع بعد كده.
    final SnapshotCache cache = await LocalSnapshots.instance();
    await cache.write(_openShiftKey(companyId, userId), row);
    await cache.clear('shift.recent.$companyId.$userId.20');

    return Shift.fromMap(row);
  }

  Future<Shift> closeShift({
    required String shiftId,
    required double countedCash,
    String? notes,
    String? companyId,
    String? userId,
  }) async {
    if (countedCash < 0) {
      throw const ShiftsException('المعدود لا يكون سالباً.');
    }
    final dynamic res = await _client.rpc(
      'close_shift_with_count',
      params: <String, dynamic>{
        'p_shift_id': shiftId,
        'p_counted_cash': countedCash,
        'p_notes': notes,
      },
    );
    if (res is Map) {
      final Map<String, dynamic> row = res.cast<String, dynamic>();
      // مفيش وردية مفتوحة بعد القفل — نسخة الجهاز لازم تقول كده على طول،
      // وإلا الشاشة تفضل تعرض وردية مقفولة كأنها مفتوحة.
      final String? company = companyId ?? row['company_id'] as String?;
      final String? user = userId ?? row['user_id'] as String?;
      if (company != null && user != null) {
        final SnapshotCache cache = await LocalSnapshots.instance();
        await cache.write(_openShiftKey(company, user), null);
        await cache.clear('shift.recent.$company.$user.20');
      }
      return Shift.fromMap(row);
    }
    throw const ShiftsException('تعذّر قفل الوردية.');
  }

  /// الكاش اللي في عهدة المندوب دلوقتي — الرصيد الافتراضي لفتح الوردية.
  /// بيرجع `null` لو الحساب مش مندوب عهدة (يعني مفيش رصيد نبدأ بيه).
  Future<double?> custodyCashBalance({required String companyId}) async {
    try {
      final dynamic res = await _client.rpc(
        'get_rep_custody_dashboard',
        params: <String, dynamic>{'p_company_id': companyId},
      );
      if (res is Map && res['cash_balance'] is num) {
        return (res['cash_balance'] as num).toDouble();
      }
    } on PostgrestException catch (error) {
      if (!error.message.contains('Not an active rep')) rethrow;
    }
    return null;
  }

  /// معرّف العضوية اللي `shifts.cashier_id` بيشاور عليه.
  /// الجدول في النسخة الحية اسمه `members`، وفي نسخ تانية `company_members`،
  /// فبنجرّب الاتنين بدل ما نفترض.
  Future<String?> _resolveMemberId(String companyId, String userId) async {
    for (final String table in const <String>['members', 'company_members']) {
      try {
        final dynamic rows = await _client
            .from(table)
            .select('id')
            .eq('company_id', companyId)
            .eq('user_id', userId)
            .limit(1);
        if ((rows as List).isNotEmpty) {
          return rows.first['id'] as String?;
        }
      } on PostgrestException {
        // الجدول أو العمود مش موجود في النسخة اللي على السيرفر — جرّب التاني.
      }
    }
    return null;
  }

  Future<String?> _resolveBranchId(String companyId, String userId) async {
    try {
      final dynamic rows = await _client
          .from('sales_reps')
          .select('branch_id')
          .eq('company_id', companyId)
          .eq('user_id', userId)
          .limit(1);
      if ((rows as List).isNotEmpty) {
        return rows.first['branch_id'] as String?;
      }
    } on PostgrestException {
      return null;
    }
    return null;
  }
}
