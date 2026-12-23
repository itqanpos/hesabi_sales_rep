// lib/core/local/master_data_warmup.dart

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/pos/data/pos_repository.dart';
import '../../features/pos/domain/pos_models.dart' show PosCustomer, PosProduct;
import '../utils/logger.dart';
import 'connection_status.dart';
import 'snapshot_cache.dart';

/// نتيجة التحميل المسبق: إيه اللي بقى على الجهاز فعلًا.
class WarmupReport {
  const WarmupReport({
    required this.catalogueStored,
    required this.customersStored,
    this.catalogueCount = 0,
    this.customersCount = 0,
    this.error,
    this.unauthorized = false,
  });

  /// الأصناف محفوظة على الجهاز (مش بس اتقرأت).
  final bool catalogueStored;
  final bool customersStored;
  final int catalogueCount;
  final int customersCount;

  /// أول فشل، لو حصل. السجل فيه التفاصيل.
  final String? error;

  /// السيرفر رفض النداء بصلاحية (42501): النداء اتبعت بدور anon قبل ما
  /// الجلسة تتأسس. مش معناه إن المندوب مش مسموح له، فبنعيد مرة واحدة بعد
  /// ما الجلسة تبقى جاهزة بدل ما نسيب الجهاز من غير كتالوج.
  final bool unauthorized;

  bool get ok => catalogueStored && customersStored;

  @override
  String toString() =>
      'WarmupReport(catalogue: $catalogueStored/$catalogueCount, '
      'customers: $customersStored/$customersCount, error: $error)';
}

/// بيحمّل الماستر داتا اللي البيع محتاجها (أصناف وأسعار، وعملاء) على الجهاز
/// قبل ما النت يقطع.
///
/// من غير كده الكاش بيتملى بالاستخدام: مندوب نزّل التطبيق وفتح نقطة البيع
/// أول مرة وهو مش على النت، مش هيلاقي حاجة يبيعها. التحضير ده بيخلي الجهاز
/// جاهز أول ما يدخل، وبعد كده بيتأكد إن الكتابة نجحت فعلًا.
abstract final class MasterDataWarmup {
  /// آخر شركة وفرع اشتغل عليهم المندوب — بنستخدمهم للتحضير عند فتح التطبيق
  /// وقبل ما الشاشات تحمّل حاجة.
  static const String sessionKey = 'hesabi.rep.last_session';

  /// النسخة تعتبر طازة لو اتكتبت في آخر المدة دي؛ بعدها بنحدّثها في الخلفية.
  static const Duration maxAge = Duration(hours: 6);

  /// بينسجل إن ده آخر فرع اشتغل عليه، ويحمّل بياناته.
  static Future<WarmupReport?> warmSession({
    required String companyId,
    required String branchId,
    PosRepository? repository,
  }) async {
    await rememberSession(companyId: companyId, branchId: branchId);
    return run(
      companyId: companyId,
      branchId: branchId,
      repository: repository,
    );
  }

  static Future<void> rememberSession({
    required String companyId,
    required String branchId,
  }) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        sessionKey,
        jsonEncode(<String, String>{
          'company_id': companyId,
          'branch_id': branchId,
        }),
      );
    } on Object catch (error) {
      AppLogger.warning('MasterDataWarmup: could not remember the session — $error');
    }
  }

  static Future<({String companyId, String branchId})?> lastSession() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(sessionKey);
      if (raw == null || raw.isEmpty) return null;
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final Object? companyId = decoded['company_id'];
      final Object? branchId = decoded['branch_id'];
      if (companyId is! String || branchId is! String) return null;
      return (companyId: companyId, branchId: branchId);
    } on Object catch (_) {
      return null;
    }
  }

  /// تحضير لآخر فرع اشتغل عليه. [onlyIfStale] بيتخطى لو النسخة المحفوظة
  /// لسه جديدة — عشان المؤقت بتاع التطبيق ما يضربش السيرفر كل دقيقة.
  static Future<WarmupReport?> runForLastSession({
    bool onlyIfStale = true,
    PosRepository? repository,
  }) async {
    final ({String companyId, String branchId})? session = await lastSession();
    if (session == null) return null;
    if (onlyIfStale && await isFresh(session.companyId, session.branchId)) {
      return null;
    }
    // آخر محاولة كانت فشل شبكة: ما نضربش السيرفر كل دقيقة وهي قاطعة. أول
    // قراءة ناجحة في أي شاشة بترجّع الحالة، والتحضير بيكمل ساعتها.
    if (onlyIfStale && ConnectionStatus.instance.offline.value) return null;
    return run(
      companyId: session.companyId,
      branchId: session.branchId,
      repository: repository,
    );
  }

  /// هل الأصناف والعملاء محفوظين على الجهاز وحديثين؟
  static Future<bool> isFresh(
    String companyId,
    String branchId, {
    String userId = 'unknown',
  }) async {
    final SnapshotCache cache = await LocalSnapshots.instance();
    final String resolvedUserId =
        userId == 'unknown' ? _currentUserId() : userId;
    final DateTime? catalogue = await cache.savedAt(
      PosRepository.catalogueKey(
        companyId,
        branchId,
        userId: resolvedUserId,
      ),
    );
    final DateTime? customers = await cache.savedAt(
      PosRepository.customersKey(companyId),
    );
    if (catalogue == null || customers == null) return false;
    final DateTime now = DateTime.now();
    return now.difference(catalogue) < maxAge &&
        now.difference(customers) < maxAge;
  }

  /// هوية المستخدم الحالي لمفتاح الكاش. لو Supabase مش مهيّأة (تست أو
  /// تشغيل من غير تهيئة) بنرجع 'unknown' زي مفتاح الكاش الافتراضي.
  static String _currentUserId() {
    try {
      return Supabase.instance.client.auth.currentUser?.id ?? 'unknown';
    } on Object {
      return 'unknown';
    }
  }

  /// رفض صلاحية من السيرفر (42501): معناها النداء اتبعت بدور anon قبل ما
  /// الجلسة تتأسس — مش إن المستخدم مش مسموح له.
  static bool isUnauthorized(Object error) {
    if (error is PostgrestException) {
      return error.code == '42501' ||
          error.message.contains('permission denied');
    }
    final String text = error.toString();
    return text.contains('42501') || text.contains('permission denied');
  }

  /// هل فيه جلسة مسجّلة فعلاً؟
  ///
  /// `get_rep_pos_catalogue` و`get_pos_customers` مسحوب منهم EXECUTE من
  /// `anon` بالتصميم (ميجريشن 075)، فأي نداء قبل الجلسة بيرجع 42501.
  static bool hasSignedInSession() {
    try {
      return Supabase.instance.client.auth.currentSession != null;
    } on Object {
      return false;
    }
  }

  /// بيستنى جلسة تبقى جاهزة، بسقف زمني. بيرجع false لو ما جاتش.
  static Future<bool> waitForSession({
    Duration timeout = const Duration(seconds: 10),
  }) async {
    try {
      final GoTrueClient auth = Supabase.instance.client.auth;
      if (auth.currentSession != null) return true;
      await auth.onAuthStateChange
          .firstWhere((AuthState state) => state.session != null)
          .timeout(timeout);
      return auth.currentSession != null;
    } on Object {
      return false;
    }
  }

  /// تحضير لآخر فرع، بشرطين:
  ///   1. ما يشتغلش غير لما يكون فيه جلسة مسجّلة (مش anon).
  ///   2. لو السيرفر رفض بـ42501 رغم وجود جلسة، يستنى الجلسة تتأسس ويعيد
  ///      **مرة واحدة** — مش يعيد في حلقة ولا يبلع الرفض.
  static Future<WarmupReport?> runForLastSessionWhenSignedIn({
    PosRepository? repository,
  }) async {
    if (!hasSignedInSession()) return null;
    final WarmupReport? first =
        await runForLastSession(repository: repository);
    if (first == null || !first.unauthorized) return first;
    if (!await waitForSession()) return first;
    return runForLastSession(
      repository: repository,
      onlyIfStale: false,
    );
  }

  /// بيقرا الأصناف والعملاء من السيرفر (وبيكتب نسخة الجهاز)، وبيتأكد بعدها
  /// إن النسخة موجودة فعلًا. أي فشل بيتسجل، والجزء التاني بيكمل.
  static Future<WarmupReport> run({
    required String companyId,
    required String branchId,
    PosRepository? repository,
  }) async {
    final PosRepository repo =
        repository ?? PosRepository(Supabase.instance.client);
    final SnapshotCache cache = await LocalSnapshots.instance();

    bool catalogueStored = false;
    int catalogueCount = 0;
    String? error;
    bool unauthorized = false;

    try {
      final CachedResult<List<PosProduct>> products =
          await repo.loadProducts(companyId, branchId);
      catalogueCount = products.data.length;
      catalogueStored = await cache.savedAt(
            PosRepository.catalogueKey(
              companyId,
              branchId,
              userId: repo.userId,
            ),
          ) !=
          null;
      if (!catalogueStored) {
        error = 'الأصناف اتقرأت (${products.data.length}) لكن مش متحفوظة على الجهاز.';
      }
      AppLogger.info(
        'MasterDataWarmup: catalogue ${products.data.length} '
        '(${products.fromCache ? "from device" : "from server"}), '
        'stored: $catalogueStored',
      );
    } on Object catch (e, st) {
      error = 'الأصناف: $e';
      unauthorized = isUnauthorized(e);
      AppLogger.error('MasterDataWarmup: catalogue failed.', e, st);
    }

    bool customersStored = false;
    int customersCount = 0;
    try {
      final CachedResult<List<PosCustomer>> customers =
          await repo.loadCustomers(companyId);
      customersCount = customers.data.length;
      customersStored = await cache.savedAt(
            PosRepository.customersKey(companyId),
          ) !=
          null;
      if (!customersStored && error == null) {
        error = 'العملاء اتقروا (${customers.data.length}) لكن مش متحفظين على الجهاز.';
      }
      AppLogger.info(
        'MasterDataWarmup: customers ${customers.data.length} '
        '(${customers.fromCache ? "from device" : "from server"}), '
        'stored: $customersStored',
      );
    } on Object catch (e, st) {
      error ??= 'العملاء: $e';
      unauthorized = unauthorized || isUnauthorized(e);
      AppLogger.error('MasterDataWarmup: customers failed.', e, st);
    }

    return WarmupReport(
      catalogueStored: catalogueStored,
      customersStored: customersStored,
      catalogueCount: catalogueCount,
      customersCount: customersCount,
      error: error,
      unauthorized: unauthorized,
    );
  }
}
