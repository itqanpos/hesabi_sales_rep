import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/errors/user_message.dart';
import '../../../core/local/snapshot_cache.dart';
import '../../../core/network/offline_queue.dart';
import '../../../core/network/operation_processor.dart';
import '../../../core/network/operation_queue.dart';
import '../../../core/network/pending_operation.dart';
import '../../../core/telemetry/telemetry.dart';
import '../../sales/domain/sales_models.dart';
import '../../sales/data/local_invoices_repository.dart';
import '../../sales/domain/local_invoice.dart';
import '../domain/pos_models.dart';
import '../domain/catalogue_freshness.dart';
import '../domain/sale_payload.dart';
import 'balance_payment_queue.dart';

/// What a completed sale left behind.
class SaleCreationResult {
  const SaleCreationResult({
    required this.saleId,
    required this.balancePendingAmount,
    this.collectedAmount = 0,
    this.balancePaidAmount = 0,
    this.isPending = false,
    this.localDetail,
    this.localRef,
  });

  /// The server's sale id, or — when [isPending] — the client uuid the sale
  /// was queued under. That uuid is the sale's reference until it syncs, and
  /// it is what the receipt prints.
  final String saleId;

  /// The part of the payment that goes to the customer's balance and that the
  /// server has NOT accepted yet. Zero when everything was recorded.
  final double balancePendingAmount;

  /// Every pound collected in this operation. The sale row only keeps the
  /// invoice part of it (a CHECK forbids paid_amount above the invoice
  /// total); this is the number the receipt must print as "المدفوع".
  final double collectedAmount;

  /// The part of [collectedAmount] that settled an old balance instead of the
  /// invoice.
  final double balancePaidAmount;

  /// True when the sale is on the device only: the server has not accepted it
  /// yet. It will be sent again on the next app open or resume.
  final bool isPending;

  /// The receipt built from the cart, for a sale that is still queued. The
  /// server cannot return it, because the sale does not exist there yet.
  final SaleDetail? localDetail;

  /// المرجع اللي الفاتورة اتطبع بيه على الجهاز قبل المزامنة (مثال: م-12).
  final String? localRef;

  bool get hasPendingBalance => balancePendingAmount > 0;
}

/// What the receipt needs from the company profile.
class CompanyHeader {
  const CompanyHeader({
    required this.name,
    required this.phone,
    this.timezone,
  });

  final String name;
  final String phone;

  /// `companies.timezone` — بيتقرا مع نفس النداء المحفوظ على الجهاز، فالإيصال
  /// بيطبع بتوقيت الشركة حتى وهو أوفلاين.
  final String? timezone;
}

class PosRepository {
  final SupabaseClient _client;
  PosRepository(this._client);

  /// مفتاح نسخة الجهاز من الأصناف. بيتكتب في نفس المكان اللي بيتقري منه،
  /// والتحميل المسبق بيتأكد بيه إن النسخة اتحفظت فعلًا.
  /// v2: the catalogue now comes from the rep's own custody
  /// (`get_rep_pos_catalogue`). The key is bumped so a device does not keep
  /// serving the branch-wide catalogue it cached before the change.
  /// مفتاح نسخة الجهاز من الأصناف.
  ///
  /// v3: المفتاح بقى فيه المستخدم. قبل كده كان (شركة + فرع) بس، فجهاز
  /// بيستخدمه أكتر من مندوب كان بياخد كتالوج زميله من الكاش لما الشبكة تقع —
  /// يعني مندوب عهدته فاضية يشوف أصناف مش في عهدته. دلوقتي كل مستخدم ليه
  /// نسخته.
  static String catalogueKey(
    String companyId,
    String branchId, {
    String userId = 'unknown',
  }) =>
      // v4: البحث بالباركود والكود بيحتاج العمودين في النسخة المحفوظة. أي
      // نسخة قديمة على الجهاز (من غير `barcode`) بتتحول لبيانات ميتة.
      'pos.catalogue.v4.$companyId.$branchId.$userId';

  /// هوية المستخدم الحالي، جزء من مفتاح الكاش.
  String get userId => _client.auth.currentUser?.id ?? 'unknown';

  /// مفتاح نسخة الجهاز من العملاء.
  static String customersKey(String companyId) => 'pos.customers.$companyId';

  /// The catalogue the POS sells from.
  ///
  /// For a rep with custody this is his custody stock, not the branch: the
  /// products he does not carry are not in the list at all, because a sale of
  /// one of them would drive the custody balance negative instead of being
  /// refused.
  ///
  /// Read through the device's copy: with no network the rep still gets the
  /// last catalogue that was loaded, and [CachedResult.fromCache] says so, so
  /// the screen can show how old it is instead of an error.
  Future<CachedResult<List<PosProduct>>> loadProducts(
      String companyId, String branchId) async {
    final SnapshotCache cache = await LocalSnapshots.instance();
    final CachedResult<Object?> result = await loadJsonCached(
      cache: cache,
      key: catalogueKey(companyId, branchId, userId: userId),
      what: 'الأصناف',
      // Custody-aware: a rep with custody gets only the products in his own
      // custody warehouse; a rep without one gets the branch catalogue, which
      // is what the server decides. See migration 202612130053.
      fetch: () => _client.rpc('get_rep_pos_catalogue', params: {
        'p_company_id': companyId,
        'p_branch_id': branchId,
      }),
    );
    CatalogueClock.record(
        savedAt: result.savedAt, fromDevice: result.fromCache);
    final List<PosProduct> products = (result.data as List)
        .cast<Map<String, dynamic>>()
        .map(PosProduct.fromJson)
        .toList();
    return CachedResult<List<PosProduct>>(
      data: products,
      savedAt: result.savedAt,
      fromCache: result.fromCache,
    );
  }

  /// هل المستخدم الحالي مندوب وعليه عهدة مفعّلة؟
  ///
  /// `true`: مندوب وله مستودع عهدة. `false`: مندوب مفعّل من غير عهدة
  /// (`warehouse_id` فاضي أو `rep_type = no_custody`). `null`: السؤال مش له
  /// معنى أو ما قدرناش نسأله — مستخدم مش مندوب (مدير بيفتح نقطة البيع)، أو
  /// القاعدة أقدم من الدالة. `null` معناه «ما نغيّرش السلوك»، مش «مفيش عهدة»:
  /// لو خلّيناها كده كان المدير هيفقد الكتالوج.
  ///
  /// best-effort: أي فشل بيرجع null، والشاشة بتكمل بمصدر السيرفر.
  Future<bool?> hasActiveCustody(String companyId) async {
    try {
      final dynamic row = await _client
          .rpc('get_rep_custody_dashboard', params: <String, dynamic>{
        'p_company_id': companyId,
      }).timeout(const Duration(seconds: 5));
      if (row is! Map) return false;
      final Object? warehouse = row['warehouse_id'];
      final Object? repType = row['rep_type'];
      return warehouse is String &&
          warehouse.isNotEmpty &&
          repType != 'no_custody';
    } on PostgrestException {
      // 'Not an active rep': المستخدم مش مندوب. الدالة مش موجودة: قاعدة أقدم.
      return null;
    } on Object {
      return null;
    }
  }

  /// مصدر كتالوج البيع للشهر الحالي: 'custody' (عهدة المندوب) أو 'branch'.
  ///
  /// بيتنادى بس لما الأصناف تيجي فاضية، لأن العمود اللي بيرجع مع الصفوف
  /// مفيش صف يحمله في الحالة دي. best-effort: لو فشل النداء بنرجع null
  /// والشاشة بتقول «مفيش أصناف» من غير ما تدّعي إن العهدة فاضية.
  Future<String?> catalogueSource(String companyId) async {
    try {
      final dynamic result = await _client
          .rpc('rep_pos_catalogue_source', params: <String, dynamic>{
        'p_company_id': companyId,
      }).timeout(const Duration(seconds: 5));
      return result is String ? result : null;
    } on Object {
      return null;
    }
  }

  /// The customers the rep can attach to an invoice, with their balances.
  Future<CachedResult<List<PosCustomer>>> loadCustomers(
      String companyId) async {
    final SnapshotCache cache = await LocalSnapshots.instance();
    final CachedResult<Object?> result = await loadJsonCached(
      cache: cache,
      key: customersKey(companyId),
      what: 'العملاء',
      fetch: () => _client.rpc('get_pos_customers', params: {
        'p_company_id': companyId,
      }),
    );
    final List<PosCustomer> customers = (result.data as List)
        .cast<Map<String, dynamic>>()
        .map(PosCustomer.fromJson)
        .toList();
    return CachedResult<List<PosCustomer>>(
      data: customers,
      savedAt: result.savedAt,
      fromCache: result.fromCache,
    );
  }

  /// The company name and phone that go on the printed receipt.
  Future<CachedResult<CompanyHeader>> loadCompanyHeader({
    required String companyId,
    required String userId,
  }) async {
    final SnapshotCache cache = await LocalSnapshots.instance();
    final CachedResult<Object?> result = await loadJsonCached(
      cache: cache,
      key: 'company.header.$companyId.$userId',
      what: 'بيانات الشركة',
      fetch: () => _client
          .from('company_members')
          .select('companies(name, phone, timezone)')
          .eq('user_id', userId)
          .eq('company_id', companyId)
          .eq('is_active', true)
          .limit(1)
          .maybeSingle(),
    );
    final Object? raw = result.data;
    final Map<String, dynamic>? member =
        raw is Map ? raw.cast<String, dynamic>() : null;
    final Map? company = member?['companies'] as Map?;
    return CachedResult<CompanyHeader>(
      data: CompanyHeader(
        name: (company?['name'] as String?) ?? '',
        phone: (company?['phone'] as String?) ?? '',
        timezone: company?['timezone'] as String?,
      ),
      savedAt: result.savedAt,
      fromCache: result.fromCache,
    );
  }

  /// نداء إنشاء البيعة لوحده، عشان المحاولة التانية على فشل الشبكة.
  Future<String> _createRepSale(Map<String, Object?> params) async {
    final dynamic result = await _client.rpc('create_rep_sale', params: params);
    return result as String;
  }

  Future<SaleCreationResult> createSale({
    required String companyId,
    required String? customerId,
    required List<PosCartLine> lines,
    required List<PaymentEntry> payments,
    required double discount,
    String? notes,
    SaleDetail Function(String clientUuid, String localRef)? buildLocalDetail,
  }) async {
    if (lines.isEmpty) throw Exception('السلة فارغة');

    final isCredit = payments.isEmpty;
    final totalPaid =
        isCredit ? 0.0 : payments.fold<double>(0, (s, p) => s + p.amount);
    final primaryMethod = isCredit ? null : payments.first.method;

    // ─── حساب الفاتورة ───
    final subtotal = lines.fold(0.0, (s, l) => s + l.lineTotal);
    final saleTotal = subtotal - discount;

    // ═══════════════════════════════════════════════════════════════════
    // 🔴 الحماية الحرجة: paid_amount لا يتجاوز total أبداً
    // (يمنع CHECK constraint: sales_paid_amount_not_exceeding_total)
    // ═══════════════════════════════════════════════════════════════════
    final double appliedToSale =
        (totalPaid > saleTotal) ? saleTotal : totalPaid;
    final double appliedToBalance =
        (totalPaid > saleTotal) ? (totalPaid - saleTotal) : 0.0;

    // One id for the whole operation: the sale RPC and the balance payment
    // share it, so a retry of either one cannot duplicate anything.
    final String clientUuid = const Uuid().v4();

    // مرجع الفاتورة على الجهاز. بيتطبع على الورق لحد ما السيرفر يدّي الفاتورة
    // رقمها الرسمي بعد المزامنة.
    final LocalInvoices invoices = await LocalInvoices.instance();
    final String localRef = await invoices.nextRef(companyId);

    // ─── إنشاء الفاتورة ───
    final Map<String, Object?> saleParams = <String, Object?>{
      'p_company_id': companyId,
      'p_client_uuid': clientUuid,
      'p_payload': buildRepSalePayload(
        customerId: customerId,
        items: lines.map((l) => l.toSaleItem()).toList(),
        payments: <PaymentEntryLeg>[
          for (final PaymentEntry p in payments)
            PaymentEntryLeg(method: p.method, amount: p.amount),
        ],
        paidAmount: appliedToSale, // لا يتجاوز saleTotal
        discount: discount,
        notes: notes,
        // علامة السعر: البيعة بتتم بالسعر المحفوظ على الجهاز زي ما هي، بس
        // بتتحفظ معاها حقيقة إن الكتالوج كان قديم ووقت الكتالوج نفسه — عشان
        // المزامنة تحوّلها لقايمة «محتاج مراجعة» لو السعر اتغير بعد كده.
        priceStale: isCatalogueStale(
          fromDevice: CatalogueClock.fromDevice,
          savedAt: CatalogueClock.savedAt,
          now: DateTime.now(),
        ),
        catalogueAt: CatalogueClock.savedAt?.toUtc().toIso8601String(),
      ),
    };

    final OperationQueue queue = await OfflineQueue.instance();

    // نفس السلة محفوظة في الطابور خلاص؟ (محاولة سابقة فشلت بسبب الشبكة،
    // والكاشير دوس تاني.) مش بنبعت بيعة تانية: بنرجّع اللي في الطابور
    // بنفس رقمه. كده البيع ميتكررش، ومفيش عمليتين لنفس الفاتورة يضربوا
    // تعارض على السيرفر.
    for (final PendingOperation queued
        in queue.forCompanyAndType(companyId, PendingOperationType.sale)) {
      if (queued.status == PendingOperationStatus.failed) continue;
      if (_sameSalePayload(queued.payload, saleParams)) {
        return SaleCreationResult(
          saleId: queued.clientUuid,
          balancePendingAmount: 0,
          collectedAmount: totalPaid,
          balancePaidAmount: 0,
          isPending: true,
          localDetail: buildLocalDetail?.call(queued.clientUuid, localRef),
        );
      }
    }

    // كتابة قبل الإرسال: الفاتورة بتتحفظ على الجهاز الأول. لو التطبيق مات
    // والإرسال في الطريق، الفاتورة موجودة لما يفتح تاني.
    final PendingOperation operation = PendingOperation(
      clientUuid: clientUuid,
      type: PendingOperationType.sale,
      companyId: companyId,
      payload: saleParams,
      createdAt: DateTime.now(),
    );
    await queue.enqueue(operation);

    // الفاتورة على الجهاز بتتسجل قبل ما نكلّم السيرفر — لو التطبيق مات
    // والإرسال في الطريق، الفاتورة موجودة والجهاز يقدر يطبعها. ولو السيرفر
    // رفض البيعة نفسها، بنشيلها تاني تحت.
    final SaleDetail? localDetail =
        buildLocalDetail?.call(clientUuid, localRef);
    if (localDetail != null) {
      await invoices.save(
        LocalInvoice.fromDetail(
          localDetail,
          companyId: companyId,
          localRef: localRef,
          isPending: true,
        ),
      );
    }

    String saleId;
    bool isPending = false;
    try {
      saleId = await _createRepSale(saleParams);
      await queue.remove(clientUuid);
    } on Object catch (error, stackTrace) {
      if (!OperationProcessor.isTransientError(error)) {
        // رفض من القاعدة: بنسجّل SQLSTATE واسم العملية عشان نعرف القيد اللي
        // وقف البيعة من غير ما نفتح لوج Postgres. مفيش بيانات عميل.
        //
        // رفض العهدة رفض متوقع (المندوب طلب أكتر من اللي معاه) وبيوصل له
        // كرسالة عربي، فبيتسجّل كـwarning بنفس البصمة — عشان يفضل ظاهر في
        // التليمتري من غير ما يتعدّ خطأ برمجي.
        Telemetry.reportSaleFailure(
          error,
          stackTrace,
          operation: 'create_rep_sale',
          severity: isCustodyShortfall(error) ? 'warning' : 'error',
        );
        // الخادم رفض البيعة نفسها (مخزون مش كفاية، صلاحيات، قيد). البيعة
        // محصلتش، فمش بنحطها في الطابور — بنشيلها وبنطلّع الغلط للكاشير.
        await queue.remove(clientUuid);
        await invoices.remove(clientUuid);
        rethrow;
      }
      // فشل شبكة عابر. بنجرّب مرة تانية على طول قبل ما نعتبرها معلّقة:
      // الـRPC idempotent على client_uuid، وكتير من الحالات دي السيرفر
      // سجّل البيعة والرد هو اللي ضاع — فالمحاولة التانية بترجّع نفس رقم
      // الفاتورة بدل ما نقول للكاشير إنها «هتتبعت لما النت يرجع» وهو متصل.
      try {
        saleId = await _createRepSale(saleParams);
        await queue.remove(clientUuid);
      } on Object {
        saleId = clientUuid;
        isPending = true;
      }
    }

    // البيعة وصلت على طول: الفاتورة اللي على الجهاز بقت متزامنة بمعرّفها.
    if (!isPending && localDetail != null) {
      await invoices.markSynced(clientUuid, saleId: saleId);
    }

    // ─── تسجيل الزيادة على رصيد العميل ───
    // لو الخادم رفضها، بتتحفظ على الجهاز وبتتحاول تاني — مش بتضيع ومش
    // بنقول للكاشير إن كل حاجة اتسجلت.
    double pendingBalance = 0;
    if (appliedToBalance > 0 && customerId != null) {
      final bool recorded = await BalancePaymentQueue.instance.record(
        companyId: companyId,
        clientUuid: clientUuid,
        customerId: customerId,
        amount: appliedToBalance,
        method: primaryMethod ?? 'cash',
        notes: 'دفعة زيادة من فاتورة رقم: ${saleId.substring(0, 6)}',
      );
      if (!recorded) pendingBalance = appliedToBalance;
    }

    return SaleCreationResult(
      saleId: saleId,
      balancePendingAmount: pendingBalance,
      collectedAmount: totalPaid,
      balancePaidAmount: appliedToBalance,
      isPending: isPending,
      localDetail: isPending ? localDetail : null,
      localRef: localRef,
    );
  }
}

/// True when two sale payloads describe the same cart: same customer, same
/// discount, same money, same lines. Used to recognise a retried save instead
/// of sending the sale twice.
bool _sameSalePayload(Map<String, Object?> a, Map<String, Object?> b) {
  final Object? pa = a['p_payload'];
  final Object? pb = b['p_payload'];
  if (pa is! Map || pb is! Map) return false;
  return _deepEquals(pa, pb);
}

/// Structural equality that treats numbers by value (1 == 1.0), because a
/// payload that went to disk and came back may hold `0` where it held `0.0`.
bool _deepEquals(Object? a, Object? b) {
  if (a is num && b is num) return a == b;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final Object? key in a.keys) {
      if (!b.containsKey(key)) return false;
      if (!_deepEquals(a[key], b[key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (!_deepEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}
