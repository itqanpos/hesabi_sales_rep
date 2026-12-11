import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/local/snapshot_cache.dart';
import '../domain/report_models.dart';

class ReportsRepository {
  final SupabaseClient _sb;
  ReportsRepository(this._sb);

  static String reportKey({
    required String companyId,
    required String salesRepId,
    required DateTime from,
    required DateTime to,
  }) =>
      'reports.$companyId.$salesRepId.${_dateStr(from)}.${_dateStr(to)}';

  /// التقرير، من السيرفر أو من نسخة الجهاز لو النت قاطع.
  Future<CachedResult<RepReport?>> loadReport({
    required String companyId,
    required String salesRepId,
    required DateTime from,
    required DateTime to,
  }) async {
    final SnapshotCache cache = await LocalSnapshots.instance();
    final CachedResult<Object?> result = await loadJsonCached(
      cache: cache,
      key: reportKey(
        companyId: companyId,
        salesRepId: salesRepId,
        from: from,
        to: to,
      ),
      what: 'التقرير',
      fetch: () => _sb.rpc('get_rep_reports', params: {
        'p_company_id': companyId,
        'p_sales_rep_id': salesRepId,
        'p_from_date': _dateStr(from),
        'p_to_date': _dateStr(to),
      }),
    );
    final Object? raw = result.data;
    return CachedResult<RepReport?>(
      data: raw is Map ? RepReport.fromJson(raw.cast<String, dynamic>()) : null,
      savedAt: result.savedAt,
      fromCache: result.fromCache,
    );
  }

  static String _dateStr(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}
