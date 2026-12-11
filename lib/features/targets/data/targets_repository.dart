import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/local/snapshot_cache.dart';
import '../domain/targets_models.dart';

class TargetsRepository {
  final SupabaseClient _sb;
  TargetsRepository(this._sb);

  static String key(String companyId, String salesRepId) =>
      'targets.$companyId.$salesRepId';

  /// الأهداف والعمولات، من السيرفر أو من نسخة الجهاز لو النت قاطع.
  Future<CachedResult<RepTargetInfo?>> load({
    required String companyId,
    required String salesRepId,
  }) async {
    final SnapshotCache cache = await LocalSnapshots.instance();
    final CachedResult<Object?> result = await loadJsonCached(
      cache: cache,
      key: key(companyId, salesRepId),
      what: 'الأهداف والعمولات',
      fetch: () => _sb.rpc('get_rep_targets_commissions', params: {
        'p_company_id': companyId,
        'p_sales_rep_id': salesRepId,
      }),
    );
    final Object? raw = result.data;
    return CachedResult<RepTargetInfo?>(
      data: raw is Map ? RepTargetInfo.fromJson(raw.cast<String, dynamic>()) : null,
      savedAt: result.savedAt,
      fromCache: result.fromCache,
    );
  }
}
