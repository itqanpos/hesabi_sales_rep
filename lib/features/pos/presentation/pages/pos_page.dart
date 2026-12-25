import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';
import '../../../../core/network/offline_queue.dart';
import '../../../../core/network/operation_processor.dart';
import '../../../../core/time/company_time.dart';

import '../../../../core/local/presentation/offline_banner.dart';
import '../../../../core/local/snapshot_cache.dart';
import '../../../returns/data/returns_repository.dart';
import '../../../returns/presentation/widgets/new_return_sheet.dart';
import '../../../sales/data/invoice_settings_repository.dart';
import '../../../sales/data/local_invoices_repository.dart';
import '../../../sales/domain/local_invoice.dart';
import '../../../sales/domain/receipt_settlement.dart';
import '../../../sales/domain/sales_models.dart';
import '../../../sales/data/sales_history_repository.dart';
import '../../../sales/presentation/widgets/invoice_printer.dart';
import '../../data/balance_payment_queue.dart';
import '../../data/draft_cart_store.dart';
import '../../data/held_cart_store.dart';
import '../../data/pos_repository.dart';
import '../../domain/catalogue_freshness.dart';
import '../../domain/barcode_input.dart';
import '../../domain/cart_catalogue_guard.dart';
import '../../domain/pos_product_filter.dart';
import '../../domain/pos_models.dart';
import '../../../customers/presentation/widgets/customer_balance_label.dart';
import '../../../visits/data/visits_repository.dart';
import '../../domain/quantity_input.dart';
import '../state/pos_cart_state.dart';
import '../widgets/catalogue_issues_dialog.dart';
import '../widgets/pos_actions_sheet.dart';
import '../widgets/pos_bottom_panel.dart';
import '../widgets/pos_cart_list.dart';
import '../widgets/pos_customer_bar.dart';
import '../widgets/pos_keyboard_dismiss.dart';
import '../widgets/pos_payment_sheet.dart';
import '../widgets/pos_results_list.dart';
import '../../../sales/domain/sales_revision.dart';
import '../../../shifts/presentation/shift_providers.dart';
import '../../../shifts/presentation/shift_sheets.dart';
import '../widgets/pos_search_field.dart';
import '../widgets/scanner_burst_capture.dart';
import '../widgets/pos_unit_selector_sheet.dart';
import 'pos_barcode_scanner_page.dart';
import '../../../../core/errors/user_message.dart';
import '../../../../core/live/data_revision.dart';
import '../widgets/catalogue_notice_card.dart';
import '../widgets/pos_section_label.dart';

enum _PostSaleAction { later, print, share }

/// بيتطبع على الورق لما الفاتورة لسه على الجهاز: المرجع اللي فوق مؤقت،
/// والرقم النهائي بييجي بعد المزامنة.
const String _temporaryRefNote =
    'مرجع مؤقت — الفاتورة هتاخد رقمها النهائي بعد المزامنة';

class PosPage extends StatefulWidget {
  final String companyId;
  final String branchId;
  final String? branchName;

  /// لو الشاشة اتفتحت من زيارة في تطبيق المندوب: الفاتورة اللي هتتعمل
  /// هتتربط بالزيارة دي.
  final String? visitId;

  /// العميل اللي الزيارة بتاعته، بيتحط في السلة على طول.
  final String? initialCustomerId;

  const PosPage({
    super.key,
    required this.companyId,
    required this.branchId,
    this.branchName,
    this.visitId,
    this.initialCustomerId,
  });

  @override
  State<PosPage> createState() => _PosPageState();
}

class _PosPageState extends State<PosPage> {
  late final PosRepository _repo;
  late final SalesHistoryRepository _salesRepo;
  final _cart = PosCartController();
  final _searchCtrl = TextEditingController();

  /// رسالة الشاشة: بانر مدمج فوق المحتوى (بيزق اللي تحته)، مش SnackBar طاير
  /// فوق الكنترولات. الأخطاء بتختفي لوحدها بعد 3 ثواني.
  String? _banner;
  Timer? _bannerTimer;

  /// كيبورد خانة البحث. بعد اختيار صنف النص بيفضل محدّد والتركيز بيرجع
  /// هنا، فأول حرف جديد بيمسح النص القديم ويكتب مكانه.
  final _searchFocus = FocusNode();

  /// النص اللي في خانة البحث محدد كله من اختيار صنف، ومستني أول دوسة على
  /// الخانة عشان يتحدد تاني قبل ما المستخدم يكتب.
  bool _pendingSearchSelectAll = false;

  /// مؤقت مسح الباركود: قارئ الباركود بيكتب الأرقام حرف ورا حرف، فلو ضفنا
  /// على أول تطابق كامل كنا هنضيف الصنف قبل ما آخر رقم يوصل.
  Timer? _barcodeDebounce;

  List<PosProduct> _allProducts = [];
  List<PosCustomer> _customers = [];
  PosCartState? _heldCart;

  String _companyName = 'شركة';
  String _companyPhone = '';
  String _repName = '';
  InvoiceSettings _invoiceSettings = InvoiceSettings.defaults();

  bool _loading = true;
  String? _error;

  /// عدد محاولات التحميل في الجولة دي. أول فتح للتطبيق بعد refresh ممكن
  /// يشوف الجلسة/الكاش لسه بيتجهزوا، والخطأ العابر ده ما يستاهلش شاشة
  /// «حصل خطأ غير متوقع» قدام كاشير واقف على العميل.
  int _loadAttempt = 0;

  /// When the products on screen were last read from the server. Set only
  /// when the copy is the device's, so the banner can date it.
  DateTime? _dataSavedAt;

  /// الكتالوج اللي على الشاشة جاي من نسخة الجهاز بعد فشل شبكة (مش من
  /// السيرفر). مهم عشان الشاشة تفرّق بين «عهدتك فاضية فعلاً» و«لسه ما
  /// عرفناش» — الاتنين فيهم صفر صفوف، بس التانية مش حقيقة.
  bool _catalogueFromDevice = false;
  String _searchQuery = '';

  /// مصدر الكتالوج اللي على الشاشة: 'custody' (عهدة المندوب) أو 'branch'
  /// (كتالوج الفرع) أو 'no_custody' (مندوب من غير عهدة) أو null (مش معروف).
  String? _catalogueSource;

  /// حالة عهدة المندوب نفسه من `sales_reps`: true عنده عهدة، false مندوب من
  /// غير عهدة، null السؤال مش له معنى (مش مندوب) أو ما قدرناش نسأله.
  bool? _hasCustody;
  String? _focusLineKey;

  RealtimeChannel? _customersChannel;
  Timer? _balanceRefreshTimer;
  bool _refreshingCustomers = false;

  /// حفظ تلقائي للسلة اللي المندوب لسه شغال عليها. السلة كانت في ذاكرة
  /// الشاشة بس، فأي خروج من نقطة البيع كان بيمسحها.
  Timer? _draftSaveTimer;
  bool _draftRestored = false;
  bool _refreshingCatalogue = false;

  /// مسحة شغالة على الشاشة دلوقتي: كل خانة بترفض الإدخال لحد ما تخلص.
  final ValueNotifier<bool> _scannerMode = ValueNotifier<bool>(false);

  /// الالتقاط من فوق الشاشة: بيعرف المسحة من سرعة الحروف مهما كان التركيز
  /// فين، وبيوجّهها لخانة البحث.
  late final ScannerBurstCapture _scannerCapture = ScannerBurstCapture(
    onBarcode: _deliverScan,
    onBurstChanged: (bool active) => _scannerMode.value = active,
    isPaused: () => _modalOpen,
  );

  /// فيه شاشة فوق (شيت الدفع): المسحة هناك بتاعته هو.
  bool _modalOpen = false;

  /// أرقام المسحة اللي وصلت من الخانات نفسها (لما الإدخال يجي مرة واحدة،
  /// أو أبطأ من نافذة الالتقاط).
  final StringBuffer _fieldScanBuf = StringBuffer();
  Timer? _fieldScanSettle;
  String? _lastDelivered;
  DateTime? _lastDeliveredAt;

  // Cache
  static DateTime? _lastLoad;
  static List<PosProduct>? _cachedProducts;
  static bool _cachedFromDevice = false;
  static List<PosCustomer>? _cachedCustomers;
  static String? _cachedSource;
  static bool? _cachedHasCustody;

  @override
  void initState() {
    super.initState();
    _repo = PosRepository(Supabase.instance.client);
    _salesRepo = SalesHistoryRepository(Supabase.instance.client);
    _loadData();
    // تكلفة الفرع لكل صنف — أرضية «ممنوع البيع بأقل من التكلفة»، ومحفوظة
    // على الجهاز فبتشتغل أوفلاين.
    _loadCostMap();
    _subscribeToBalances();
    _loadHeldCart();
    _restoreDraftCart();
    // السلة بتتحفظ مع كل تعديل، والشاشة بتقرا الكتالوج تاني لما حد يغيّر
    // المخزون أو رصيد عميل من برّه.
    _cart.addListener(_onCartChanged);
    dataRevision.addListener(_onExternalDataChanged);
    _scannerCapture.attach();
  }

  /// Follows `public.customers` for this company, so a balance that moves
  /// anywhere — a payment taken at the shop, a return, another rep's invoice —
  /// reaches this screen and the attached customer without a reload.
  void _subscribeToBalances() {
    _customersChannel = Supabase.instance.client
        .channel('rep-pos-customers:${widget.companyId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'customers',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'company_id',
            value: widget.companyId,
          ),
          callback: (_) {
            _balanceRefreshTimer?.cancel();
            _balanceRefreshTimer =
                Timer(const Duration(milliseconds: 600), _refreshCustomers);
          },
        )
        .subscribe();
  }

  Future<void> _refreshCustomers() async {
    if (_refreshingCustomers || !mounted) return;
    _refreshingCustomers = true;
    try {
      final CachedResult<List<PosCustomer>> loaded =
          await _repo.loadCustomers(widget.companyId);
      final List<PosCustomer> customers = loaded.data;
      if (!mounted) return;
      _cachedCustomers = customers;
      setState(() {
        _customers = customers;
        final attached = _cart.state.customer;
        if (attached != null) {
          for (final c in customers) {
            if (c.id == attached.id) {
              _cart.setCustomer(c);
              break;
            }
          }
        }
      });
    } catch (_) {
      // Keep the last list on screen; the next change or a manual reload
      // retries.
    } finally {
      _refreshingCustomers = false;
    }
  }

  @override
  void dispose() {
    _bannerTimer?.cancel();
    _balanceRefreshTimer?.cancel();
    _customersChannel?.unsubscribe();
    dataRevision.removeListener(_onExternalDataChanged);
    _cart.removeListener(_onCartChanged);
    // آخر حفظ قبل ما الشاشة تقفل: التعديل اللي لسه في نافذة الـdebounce
    // ما يضيعش لو المندوب خرج بسرعة.
    _draftSaveTimer?.cancel();
    unawaited(_persistDraft(_cart.state));
    _cart.dispose();
    _barcodeDebounce?.cancel();
    _fieldScanSettle?.cancel();
    _scannerCapture.detach();
    _scannerMode.dispose();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _loadData({bool force = false}) async {
    if (!force &&
        _lastLoad != null &&
        DateTime.now().difference(_lastLoad!).inMinutes < 5 &&
        _cachedProducts != null &&
        _cachedCustomers != null) {
      setState(() {
        _allProducts = _cachedProducts!;
        _customers = _cachedCustomers!;
        _catalogueSource = _cachedSource;
        _hasCustody = _cachedHasCustody;
        _catalogueFromDevice = _cachedFromDevice;
        _loading = false;
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final client = Supabase.instance.client;
      final userId = client.auth.currentUser?.id;

      // الأربعة مستقلين عن بعض، فبنجيبهم مع بعض بدل ما نستنى واحد ورا التاني:
      // كل نداء بياخد ~250ms على الشبكة، وأربعة ورا بعض معناهم ثانية كاملة
      // والشاشة لسه فاضية. `Future.wait` بيحط مستمع على كل مستقبل من الأول،
      // فأي فشل في واحد منهم بيوصل للـcatch اللي تحت من غير خطأ غير مُعالَج.
      final List<Object?> loaded = await Future.wait<Object?>(
        <Future<Object?>>[
          _repo.loadProducts(widget.companyId, widget.branchId),
          _repo.loadCustomers(widget.companyId),
          InvoiceSettingsRepository(client).loadEffective(widget.companyId),
          if (userId != null)
            _repo.loadCompanyHeader(
              companyId: widget.companyId,
              userId: userId,
            ),
          // آخر عنصر دايماً: حالة العهدة. best-effort، وnull معناها «ما نغيّرش
          // السلوك» مش «مفيش عهدة».
          _repo.hasActiveCustody(widget.companyId),
        ],
      );

      final CachedResult<List<PosProduct>> products =
          loaded[0] as CachedResult<List<PosProduct>>;
      final CachedResult<List<PosCustomer>> customers =
          loaded[1] as CachedResult<List<PosCustomer>>;
      _invoiceSettings = loaded[2] as InvoiceSettings;
      // سقف الخصم من إعدادات الشركة، مش 50% مثبتة في الكود.
      _cart.maxDiscountPercent = _invoiceSettings.maxDiscountPercent;

      final bool? hasCustody = loaded.last as bool?;

      if (userId != null && loaded.length > 4) {
        final CachedResult<CompanyHeader> header =
            loaded[3] as CachedResult<CompanyHeader>;
        _companyName = header.data.name.isEmpty ? 'شركة' : header.data.name;
        _companyPhone = header.data.phone;
        _repName =
            client.auth.currentUser?.userMetadata?['full_name'] as String? ??
                client.auth.currentUser?.email ??
                '';
        // كل وقت بيتعرض أو بيتطبع بعد كده بيتحسب بتوقيت الشركة.
        CompanyTime.use(header.data.timezone);
      }

      _cachedProducts = products.data;
      _cachedCustomers = customers.data;
      _cachedFromDevice = products.fromCache;
      _lastLoad = DateTime.now();

      if (!mounted) return;
      // مصدر الكتالوج: كل صف بيرجع من السيرفر ومعاه `catalogue_source`.
      // القائمة الفاضية مفيش صف يحمل العمود، فبنسأل الدالة اللي بترجّعه من
      // غير صفوف، عشان الشاشة تفرّق بين «عهدتك فاضية» و«مفيش عهدة» و«مفيش
      // أصناف» بدل شاشة فاضية من غير تفسير. النداء best-effort.
      final String? rowSource = products.data.isEmpty
          ? null
          : products.data.first.catalogueSource;
      final String? source =
          rowSource ?? await _repo.catalogueSource(widget.companyId);
      if (!mounted) return;

      _cachedSource = source;
      _cachedHasCustody = hasCustody;

      setState(() {
        _allProducts = products.data;
        _customers = customers.data;
        _dataSavedAt = products.fromCache ? products.savedAt : null;
        _catalogueSource = source;
        _hasCustody = hasCustody;
        _catalogueFromDevice = products.fromCache;
        _loading = false;
      });
      _preselectVisitCustomer();
    } catch (e) {
      if (!mounted) return;

      // محاولة تانية سريعة قبل ما نوري خطأ: السباق عند بداية التطبيق
      // (الجلسة أو كاش الجهاز لسه بيتفتحوا) بيتحل لوحده.
      if (_loadAttempt < 2 && _isTransientStartupError(e)) {
        _loadAttempt++;
        await Future<void>.delayed(const Duration(milliseconds: 400));
        if (!mounted) return;
        return _loadData();
      }

      setState(() {
        _error = userMessage(e);
        _loading = false;
      });
    }
  }

  /// أخطاء بداية التشغيل اللي بترجع لوحدها: مفيش جلسة لسه، كاش الجهاز
  /// بيتفتح، أو فشل شبكة عابر. غير كده (صلاحية، بيانات) بيظهر فوراً.
  static bool _isTransientStartupError(Object error) {
    if (OperationProcessor.isTransientError(error)) return true;
    final String text = error.toString();
    return text.contains('SnapshotMissingException') ||
        text.contains('database is locked') ||
        text.contains('TimeoutException') ||
        text.contains('SocketException') ||
        text.contains('ClientException');
  }

  /// نتائج البحث في كتالوج البيع. القسم بيفتح فاضي: مفيش أصناف قبل ما
  /// المندوب يكتب حرف أو يمسح باركود (طلب محمد بعد ما شاف النسخة المنشورة).
  ///
  /// كتالوج المخزن (مندوب بلا عهدة) بيتعرض زي كتالوج العهدة، بس باسم «أصناف
  /// المخزن» وشارة «مخزن» — قرار محمد إنه يبيع من المخزن مباشرة.
  List<PosProduct> get _filteredProducts => catalogueSearchResults(
        query: _searchQuery,
        all: _allProducts,
      );

  /// الكتالوج اللي على الشاشة كتالوج عهدة؟
  bool get _isCustodyCatalogue => isCustodyCatalogue(_effectiveSource);

  /// اسم القسم: «أصناف عهدتك» أو «أصناف المخزن».
  String get _catalogueTitle =>
      _isCustodyCatalogue ? 'أصناف عهدتك' : 'أصناف المخزن';

  /// مصدر الكتالوج اللي الشاشة بتشتغل بيه فعلاً: مصدر السيرفر، إلا لو المندوب
  /// نفسه مالوش عهدة فبيبقى 'branch' (كتالوج المخزن) مهما كان اللي جاي مع
  /// الصفوف.
  String? get _effectiveSource => effectiveCatalogueSource(
        serverSource: _catalogueSource,
        hasCustody: _hasCustody,
      );

  /// فيه أصناف تتفرّج عليها أصلاً؟ (الكتالوج مش فاضي)
  bool get _hasSearchableCatalogue => _allProducts.isNotEmpty;

  // ⬇️ إضافة المنتج للسلة.
  //
  // [afterAdd] بيحدد مصير خانة البحث والتركيز بعد الإضافة، والفرق ده هو اللي
  // بيخلي المسح المتكرر يشتغل:
  // - اختيار من النتايج: النص بيفضل محدّد والكيبورد على الخانة (قرار محمد
  //   16/12/2026: البحث ميتفضّاش بعد اختيار المنتج).
  // - باركود: الخانة بتتفضّى والكيبورد يفضل على البحث، لأن القارئ بيبعت
  //   أرقام المسح الجاي للمكان اللي عليه التركيز — لو راح للكمية، الكمية
  //   بتبقى غلط والمسح بيضيع.
  // - بحث بالاسم: الخانة بتتفضّى والتركيز يروح لحقل الكمية.
  Future<void> _addProduct(
    PosProduct product, {
    SearchAfterAdd afterAdd = SearchAfterAdd.keepText,
  }) async {
    // وحدة بيع واحدة: مفيش حاجة نسأل عنها، فبيتضاف على طول. المنتج اللي ليه
    // أكتر من وحدة بيفضل يفتح الشيت زي ما هو.
    PosUnitSelection? selection;
    final PosProductUnit? single = product.singleUnit;
    if (single != null) {
      selection = PosUnitSelection(
        unit: single,
        quantity: 1,
        price: single.effectivePrice(product.defaultPrice),
      );
    } else {
      selection = await PosUnitSelectorSheet.show(context, product);
    }
    if (selection == null) return;
    final PosProductUnit unit = selection.unit;

    final lineKey = '${product.id}::${unit.unitId}';
    final price = selection.price;

    // نفس حاجز حسابي عند الإضافة: الأرضية = max(حد الصنف الأدنى,
    // min(سعر الكتالوج, التكلفة)). السعر اللي تحت الأرضية مايدخلش السلة أصلاً.
    final double cataloguePrice = unit.effectivePrice(product.defaultPrice);
    final double? cost = _costByProduct[product.id];
    final double costFloor = (cost != null && cost < cataloguePrice)
        ? cost
        : cataloguePrice;
    final double minBound = unit.effectiveMin(product.minPrice) ?? 0;
    final double floor = minBound > costFloor ? minBound : costFloor;
    if (price < floor) {
      final String floorText = cost != null && cost < cataloguePrice
          ? 'ممنوع البيع بأقل من التكلفة ${cost == cost.roundToDouble() ? cost.toInt() : cost.toStringAsFixed(2)}'
          : 'أقل سعر ${floor == floor.roundToDouble() ? floor.toInt() : floor.toStringAsFixed(2)}';
      _snack(floorText);
      return;
    }

    final bool merged = _cart.addLine(
      productId: product.id,
      productName: product.name,
      unitId: unit.unitId,
      unitName: unit.unitName,
      quantity: selection.quantity,
      unitPrice: price,
      minPrice: unit.effectiveMin(product.minPrice),
      maxPrice: unit.effectiveMax(product.maxPrice),
      unitCost: _costByProduct[product.id],
      cataloguePrice: unit.effectivePrice(product.defaultPrice),
      // المتاح في العهدة بالوحدة الأساسية، ومعامل الوحدة المختارة — بيهم
      // تتحدد الحماية على كمية السطر.
      availableStock: product.stockQty,
      conversionFactor: unit.conversionFactor,
    );

    if (!mounted) return;

    // صنف كان في السلة أصلًا: addLine دمج الكمية، وبنقول للمندوب كام — من
    // غير ما نوقف المسح بدايلوج سؤال.
    if (merged) {
      PosCartLine? mergedLine;
      for (final PosCartLine l in _cart.value.lines) {
        if (l.key == lineKey) {
          mergedLine = l;
          break;
        }
      }
      if (mergedLine != null) {
        _snack(
          '«${mergedLine.productName}» موجود في السلة — الكمية بقت '
          '${_qtyText(mergedLine.quantity)} ${mergedLine.unitName}',
        );
      }
    }

    switch (afterAdd) {
      case SearchAfterAdd.keepText:
        // النص مش بيتفضّى (قرار محمد: البحث ميتفضّاش بعد اختيار المنتج)،
        // ومحدّد كله، والتركيز بيروح لحقل الكمية عشان الكاشير يكتب الرقم على
        // طول. أول دوسة على الخانة بعد كده بتحدد النص تاني، فأول حرف جديد
        // بيمسح القديم ويكتب مكانه.
        selectAllSearchText(_searchCtrl);
        setState(() {
          _focusLineKey = lineKey;
          _pendingSearchSelectAll = true;
        });
      case SearchAfterAdd.clearKeepSearchFocus:
        // الخانة بتتفضّى عشان المسح اللي بعده يبدأ نضيف، والتركيز بيرجع
        // عليها — المسح الجاي بيروح للمكان اللي عليه التركيز. على الويب
        // التركيز بيروح للـview بعد Enter، فالفصل والطلب التاني في الإطار
        // اللي بعده هو اللي بيفتح اتصال إدخال نضيف.
        setState(() {
          _searchQuery = '';
          _focusLineKey = null;
        });
        resetSearchField(
          controller: _searchCtrl,
          focusNode: _searchFocus,
          alive: () => mounted,
        );
      case SearchAfterAdd.clearFocusQuantity:
        // بحث بالاسم: اللي بيدوّر بالاسم بيكتب الكمية بعد ما يختار.
        _searchCtrl.clear();
        setState(() {
          _searchQuery = '';
          _focusLineKey = lineKey;
        });
    }
  }

  /// بيرجّع `false` لما الكمية تعدّي المتاح في العهدة، مع رسالة فيها المتاح
  /// — الخانة في السطر بترجع لآخر قيمة مقبولة.
  /// رقم الكمية بشكل مقروء: 22 مش 22.0.
  static String _qtyText(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  /// بيرجّع الكمية اللي اتطبّقت فعلاً.
  ///
  /// لو الرقم أكبر من المتاح بنثبّته على المتاح ونقول للمستخدم المتاح كام —
  /// بدل ما الخانة ترجع لأول رقم اتكتب (كاشير يكتب 23 ويبص يلاقي 2).
  double _onQuantityChanged(int i, double q) {
    final PosCartLine? line = (i >= 0 && i < _cart.value.lines.length)
        ? _cart.value.lines[i]
        : null;
    final double previous = line?.quantity ?? q;
    final double? max = line?.maxQuantity;

    final QuantityInput resolved =
        resolveQuantityInput(requested: q, maxQuantity: max);
    if (resolved.clamped && max != null) {
      _snack('المتاح ${_qtyText(max)} ${line!.unitName} بس.');
    }

    return _cart.updateQuantity(i, resolved.applied)
        ? resolved.applied
        : previous;
  }
  void _onPriceChanged(int i, double p) => _cart.updatePrice(i, p);
  /// حذف صنف من السلة — بعد تأكيد. زر X جنب خانة السعر، والضغطة الغلط
  /// بتشيل السطر كله من غير ما حد ياخد باله غير لما الإجمالي يطلع غلط.
  Future<void> _onRemoveLine(int i) async {
    if (i < 0 || i >= _cart.value.lines.length) return;
    final PosCartLine line = _cart.value.lines[i];
    final bool confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('حذف الصنف من السلة؟'),
            content: Text(
              '«${line.productName}» هيتشال من السلة '
              '(${_qtyText(line.quantity)} ${line.unitName}).',
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('تراجع')),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('حذف'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;
    _cart.removeLine(i);
  }
  void _onDiscountChanged(double d) {
    final double applied = _cart.setDiscount(d);
    // الخصم فوق السقف بيتقص — لازم الكاشير يشوف ده، مش يتفاجئ بالصافي.
    if (applied != d) {
      _snack(
        'الحد الأقصى للخصم ${_qtyText(applied)} ج.م '
        '(50% من إجمالي السلة).',
      );
    }
  }

  void _onClearCart() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إلغاء الفاتورة'),
        content: const Text('هل تريد حذف جميع الأصناف من السلة؟'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('تراجع')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () {
              _cart.clear();
              Navigator.pop(ctx);
            },
            child: const Text('نعم، إلغاء'),
          ),
        ],
      ),
    );
  }

  /// العميل اللي جاي من زيارة بيتحط في السلة، فالمندوب يبدأ يضيف أصناف على
  /// طول بدل ما يدور على العميل تاني.
  void _preselectVisitCustomer() {
    final String? id = widget.initialCustomerId;
    if (id == null) return;
    // سلة رجعت من آخر مرة بتاعة عميل تاني: الزيارة ما تخطفوش. العميل يتغيّر
    // بقرار المندوب، مش عشانه فتح الشاشة من زيارة.
    if (_cart.state.isNotEmpty) return;
    if (_cart.state.customer?.id == id) return;
    for (final PosCustomer c in _customers) {
      if (c.id == id) {
        _cart.setCustomer(c);
        return;
      }
    }
  }

  /// ربط الفاتورة بالزيارة اللي الشاشة اتفتحت منها. best-effort: لو فشل
  /// الربط الفاتورة نفسها زي ما هي.
  Future<void> _attachVisit(String saleId) async {
    final String? visitId = widget.visitId;
    if (visitId == null) return;
    try {
      await VisitsRepository(Supabase.instance.client)
          .attachResult(visitId: visitId, saleId: saleId);
    } catch (_) {
      // الربط مش حرج: الزيارة محفوظة، والسجل بيوريك النتيجة.
    }
  }

  /// فتح وردية من شاشة البيع (لما الشريط يقول مفيش وردية).
  /// متوسط تكلفة الفرع لكل صنف — أرضية «ممنوع البيع بأقل من التكلفة».
  /// بتتقري من `stock_valuation_detail` (SECURITY DEFINER، عضوية الشركة كافية)
  /// فمش محتاجة ميجريشن ولا صلاحية جدول جديدة.
  Map<String, double> _costByProduct = const {};

  Future<void> _loadCostMap() async {
    try {
      final SnapshotCache cache = await LocalSnapshots.instance();
      // نفس نمط الكتالوج: بنجيب من السيرفر وبنحفظ نسخة على الجهاز، ولو
      // الشبكة وقعت بنقرا آخر نسخة — فالأرضية بتفضل شغالة أوفلاين.
      final CachedResult<Object?> result = await loadJsonCached(
        cache: cache,
        key: 'pos.costmap.${widget.companyId}.${widget.branchId}',
        what: 'تكلفة الأصناف',
        fetch: () => Supabase.instance.client.rpc(
          'stock_valuation_detail',
          params: <String, dynamic>{
            'p_company_id': widget.companyId,
            'p_branch_id': widget.branchId,
          },
        ),
      );
      final Map<String, double> costs = <String, double>{};
      for (final dynamic row in (result.data as List<dynamic>)) {
        final Map<String, dynamic> m = row as Map<String, dynamic>;
        final double? cost = (m['average_cost'] as num?)?.toDouble();
        final String? id = m['product_id'] as String?;
        if (id != null && cost != null && cost > 0) costs[id] = cost;
      }
      if (!mounted) return;
      setState(() => _costByProduct = costs);
    } catch (_) {
      // مفيش تكلفة متاحة (دالة مش موجودة أو أول تشغيل بدون نت): السلة تكمل
      // بحدود الصنف بس بدل ما شاشة البيع تقف.
    }
  }

  /// ارتفاع البلوك السفلي المقاس — المحتوى بيقف فوقه لما الكيبورد مقفول.
  final GlobalKey _panelKey = GlobalKey();
  double _panelHeight = 0;

  void _measurePanel() {
    final BuildContext? ctx = _panelKey.currentContext;
    if (ctx == null || !mounted) return;
    final RenderBox? box = ctx.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final double h = box.size.height;
    if ((h - _panelHeight).abs() < 0.5) return;
    setState(() => _panelHeight = h);
  }

  Future<void> _openShift(WidgetRef ref) async {
    await ensureShiftOpen(context, companyId: widget.companyId);
    ref.invalidate(currentShiftProvider(widget.companyId));
  }

  // ⬇️ حفظ حالة السلة قبل التفريغ لاستخدامها في الطباعة
  Future<void> _openPayment() async {
    final cartBeforeClear = _cart.state;


    // الكتالوج بقى عهدة المندوب. صنف مش في عهدته أو كمية أكبر من المتاح
    // بتتمنع هنا قبل ما الفلوس تتقبض، مش وقت المزامنة: الفاتورة كانت بتترفض
    // على السيرفر بعد ما المندوب يكون قبض في الميدان ورجع بدون مبيعات.
    // كتالوج فاضي معناه إن مفيش حاجة اتحمّلت على الجهاز، فمفيش سطور أصلًا.
    if (_allProducts.isNotEmpty) {
      final List<CartCatalogueIssue> issues = cartCatalogueIssues(
        lines: cartBeforeClear.lines,
        catalogue: _allProducts,
      );
      if (issues.isNotEmpty) {
        await CatalogueIssuesDialog.show(context, issues);
        return;
      }
    }

    // صنف بسعر صفر: البيعة كانت بتتم في صمت والكاشير مش واخد باله. هنا
    // بنوقف قبل شيت الدفع ونطلب تأكيد صريح بالاسم.
    final List<PosCartLine> zeroPrice = cartBeforeClear.lines
        .where((PosCartLine l) => l.unitPrice <= 0)
        .toList();
    if (zeroPrice.isNotEmpty) {
      final bool? confirmed = await showDialog<bool>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          title: const Text('صنف بسعر صفر'),
          content: Text(
            '${zeroPrice.length == 1 ? 'الصنف ده' : '${zeroPrice.length} أصناف'} '
            'بسعر صفر:\n'
            '${zeroPrice.map((PosCartLine l) => '• ${l.productName}').join('\n')}\n\n'
            'متأكد إنك عايز تكمّل بالبيع؟',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('رجوع أعدّل السعر'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.warning),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('تأكيد وإتمام'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      if (!mounted) return;
    }

    _modalOpen = true;
    final SaleCreationResult? result = await PosPaymentSheet.show(
      context,
      companyId: widget.companyId,
      cart: cartBeforeClear,
      repo: _repo,
    ).whenComplete(() => _modalOpen = false);
    if (result != null) {
      _cart.clear();
      // البيعة بتحرّك النقد في الدرج، فالشريط يعيد قراءة الوردية.
      if (mounted) {
        ProviderScope.containerOf(context, listen: false)
            .invalidate(currentShiftProvider(widget.companyId));
      }
      // الرئيسية بتقرا أرقام اليوم مرة واحدة، فبعد البيع لازم تعيد القراءة.
      bumpSalesRevision();
      if (widget.visitId != null && !result.isPending && result.saleId.isNotEmpty) {
        unawaited(_attachVisit(result.saleId));
      }
      // أي دفعة زيادة قديمة لسه مش متسجلة على الخادم بتتحاول تاني دلوقتي.
      unawaited(BalancePaymentQueue.instance.flush());
      // الإيصال لازم يعرض كل اللي اتقبض، مش الجزء اللي على الفاتورة بس:
      // الزيادة بتتحفظ كدفعة رصيد لوحدها، لأن paid_amount مسقوف عند إجمالي
      // الفاتورة بشرط في قاعدة البيانات.
      final ReceiptSettlement settlement = ReceiptSettlement(
        previousBalance:
            cartBeforeClear.hasCustomer ? cartBeforeClear.customerBalance : 0,
        collected: result.collectedAmount,
        balancePaid: result.balancePaidAmount,
        pendingBalance: result.balancePendingAmount,
      );
      // البيعة اللي اتقال إنها معلّقة: بنحاول نتأكد قبل ما نقول للكاشير إنها
      // لسه ما اتزامنتش. كتير من الحالات دي السيرفر سجّلها والرد هو اللي ضاع،
      // والمزامنة بتحصل في ثانية — فالديالوج كان بيقول «معلّقة» والفاتورة
      // موجودة برقمها النهائي في القايمة.
      bool isPending = result.isPending;
      String saleId = result.saleId;
      SaleDetail? localDetail = result.localDetail;
      if (isPending) {
        final SaleDetail? synced = await _syncedDetailFor(result.saleId)
            .timeout(const Duration(seconds: 4), onTimeout: () => null);
        if (synced != null) {
          isPending = false;
          saleId = synced.id;
          localDetail = null;
        }
      }
      await _showSuccessDialog(
        saleId,
        pendingBalance: result.balancePendingAmount,
        pendingError: await _pendingBalanceError(result.balancePendingAmount),
        isPending: isPending,
        localDetail: localDetail,
        localRef: result.localRef,
        settlement: settlement,
      );
    }
  }

  /// آخر سبب رفض من السيرفر لدفعة الرصيد المستنية، لو فيه دفعة.
  Future<String?> _pendingBalanceError(double pendingBalance) async {
    if (pendingBalance <= 0) return null;
    try {
      final List<PendingBalancePayment> pending =
          await BalancePaymentQueue.instance.load();
      return pending.isEmpty ? null : pending.last.lastError;
    } on Object {
      return null;
    }
  }

  Future<void> _showSuccessDialog(
      String saleId,
      {double pendingBalance = 0,
      String? pendingError,
      bool isPending = false,
      SaleDetail? localDetail,
      String? localRef,
      ReceiptSettlement? settlement}) async {
    final action = await showDialog<_PostSaleAction>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(isPending ? Icons.cloud_off : Icons.check_circle,
                color: isPending ? AppColors.warning : AppColors.success, size: 28),
            SizedBox(width: 8),
            Flexible(
                child: Text(isPending ? 'اتحفظت على الجهاز' : 'تم البيع بنجاح')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(isPending
                ? 'الفاتورة على الجهاز ولسه ما اتزامنتش مع السيرفر. مرجعها '
                    'المؤقت ${localRef ?? saleId.substring(0, 8)} — وهو اللي '
                    'بيتطبع على الورق، ومكتوب عليه إنه مؤقت. أول ما تتزامن '
                    'بتاخد رقمها النهائي.'
                : 'هل تريد طباعة أو مشاركة الإيصال؟'),
            if (pendingBalance > 0) ...<Widget>[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.danger.withAlpha(20),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.danger),
                ),
                child: Text(
                  pendingError == null
                      ? 'الفاتورة تمت، لكن ${pendingBalance.toStringAsFixed(2)} ج.م '
                          'زيادة لسه مش متسجلة على حساب العميل. هتتحاول تلقائيًا لحد '
                          'ما تتسجل — متقفلش التطبيق قبل ما النت يرجع.'
                      : 'الفاتورة تمت، لكن ${pendingBalance.toStringAsFixed(2)} ج.م '
                          'زيادة لسه مش متسجلة على حساب العميل. آخر رفض من السيرفر: '
                          '$pendingError',
                  style: const TextStyle(
                    color: AppColors.danger,
                    fontSize: AppFontSize.s12,
                    height: 1.5,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => Navigator.pop(ctx, _PostSaleAction.print),
              icon: const Icon(Icons.print, size: 18),
              label: const Text('طباعة الإيصال'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => Navigator.pop(ctx, _PostSaleAction.share),
              icon: const Icon(Icons.share, size: 18),
              label: const Text('مشاركة الفاتورة'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
                foregroundColor: AppColors.primary,
                side: const BorderSide(color: AppColors.primary, width: 1.4),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, _PostSaleAction.later),
            child: const Text('لاحقاً'),
          ),
        ],
      ),
    );

    if (!mounted) return;
    if (action == _PostSaleAction.print) {
      await _printSale(saleId,
          localDetail: localDetail,
          settlement: settlement,
          isPending: isPending);
    } else if (action == _PostSaleAction.share) {
      await _shareSale(saleId,
          localDetail: localDetail,
          settlement: settlement,
          isPending: isPending);
    }
  }

  /// الفاتورة اللي هتطلع على الورق أو تتشارك، وهل الورقة شايلة مرجع مؤقت.
  ///
  /// البيعة اللي على السيرفر بنقراها منه (رقمها النهائي)، والبيعة اللي لسه
  /// على الجهاز بنحاول نزامنها الأول؛ ولو ما اتزامنتش بنطبع نسخة الجهاز،
  /// وعليها سطر بيقول إن المرجع مؤقت. سطر «مرجع مؤقت» بيتبع الورقة نفسها —
  /// مش الحالة اللي الكاشير شافها في الديالوج — عشان ما يطلعش مع رقم INV.
  Future<({SaleDetail? sale, bool temporary})> _detailToPrint(
    String saleId, {
    SaleDetail? localDetail,
    bool isPending = false,
  }) async {
    if (isPending) {
      // بنحاول نزامنها الأول: لو الرقم النهائي وصل، الورق يطلع بيه.
      final SaleDetail? synced = await _syncedDetailFor(saleId);
      if (synced != null) return (sale: synced, temporary: _isTemporary(synced));
      // لسه على الجهاز: بنطبع بالمرجع المؤقت ومعاه سطر بيقول إنه مؤقت.
      // منع الورقة خالص كان هيخلّي المندوب في الشارع من غير إيصال.
      return (sale: localDetail, temporary: localDetail != null);
    }
    try {
      final SaleDetail? fresh = (await _salesRepo.getSaleDetail(
        saleId: saleId,
        companyId: widget.companyId,
      ))
          .data;
      if (fresh != null) return (sale: fresh, temporary: _isTemporary(fresh));
    } on Object {
      // مفيش نت: بنكمل بالنسخة اللي معانا.
    }
    return (sale: localDetail, temporary: localDetail != null);
  }

  /// الورقة شايلة مرجع مؤقت؟ يعني مفيش رقم فاتورة نهائي عليها.
  static bool _isTemporary(SaleDetail sale) {
    final String? number = sale.invoiceNumber;
    return number == null || number.trim().isEmpty;
  }

  /// فاتورة لسه على الجهاز: بنحاول نزامنها، وبعد كده بنقراها من السيرفر
  /// عشان رقمها النهائي. null معناها لسه معلّقة.
  Future<SaleDetail?> _syncedDetailFor(String clientUuid) async {
    final LocalInvoices store = await LocalInvoices.instance();
    LocalInvoice? local = store.byClientUuid(clientUuid);
    if (local == null) return null;
    if (local.isPending) {
      try {
        await OfflineQueue.flush();
      } on Object {
        // لسه مفيش نت.
      }
      local = store.byClientUuid(clientUuid) ?? local;
    }
    final String? serverId = local.saleId;
    if (local.isPending || serverId == null || serverId.isEmpty) return null;
    try {
      final SaleDetail? detail = (await _salesRepo.getSaleDetail(
        saleId: serverId,
        companyId: widget.companyId,
      ))
          .data;
      final String? number = detail?.invoiceNumber;
      if (number != null && number.isNotEmpty) {
        await store.setInvoiceNumber(clientUuid, number);
      }
      return detail;
    } on Object {
      return null;
    }
  }

  Future<void> _printSale(String saleId,
      {SaleDetail? localDetail,
      ReceiptSettlement? settlement,
      bool isPending = false}) async {
    try {
      final ({SaleDetail? sale, bool temporary}) found =
          await _detailToPrint(
        saleId,
        localDetail: localDetail,
        isPending: isPending,
      );
      final SaleDetail? saleDetail = found.sale;
      if (!mounted) return;
      if (saleDetail == null) {
        _snack('تعذر تحميل الفاتورة للطباعة');
        return;
      }

      // الورق يعرض اللي اتقبض فعلًا: الفاتورة + أي سداد لرصيد قديم.
      final ReceiptSettlement receipt = settlement ??
          ReceiptSettlement.simple(collected: saleDetail.paidAmount);

      // صفوف الدفع الحقيقية للفاتورة، عشان سطر «طريقة الدفع» يطلع زي حسابي.
      // بنحاول دايمًا: البيعة اللي كانت في الطابور واتزامنت بقى ليها صفوف،
      // ولو لسه مالهاش (أو السيرفر رفض) بنكمل من غير صفوف.
      List<PaymentEntry>? payments;
      try {
        payments = await _salesRepo.listSalePayments(saleId);
      } catch (_) {
        payments = null;
      }
      if (!mounted) return;

      await InvoicePrinter.print(
        context: context,
        sale: saleDetail,
        temporaryNote: found.temporary ? _temporaryRefNote : null,
        companyName: _companyName,
        branchName: widget.branchName ?? 'الفرع الرئيسي',
        companyPhone: _companyPhone,
        settings: _invoiceSettings,
        repName: _repName,
        settlement: receipt,
        customerAddress: null, // يمكن إضافته لاحقاً
        payments: payments,
      );
    } catch (e) {
      if (!mounted) return;
      _snack('فشلت الطباعة: ${userMessage(e)}');
    }
  }

  Future<void> _shareSale(String saleId,
      {SaleDetail? localDetail,
      ReceiptSettlement? settlement,
      bool isPending = false}) async {
    try {
      final ({SaleDetail? sale, bool temporary}) found =
          await _detailToPrint(
        saleId,
        localDetail: localDetail,
        isPending: isPending,
      );
      final SaleDetail? saleDetail = found.sale;
      if (!mounted) return;
      if (saleDetail == null) {
        _snack('تعذر تحميل الفاتورة للمشاركة');
        return;
      }

      final ReceiptSettlement receipt = settlement ??
          ReceiptSettlement.simple(collected: saleDetail.paidAmount);

      // نفس صفوف الدفع اللي بتطبع، عشان الـPDF اللي بيتشارك يوري طريقة الدفع
      // الحقيقية بدل «نقدي» الثابت.
      List<PaymentEntry>? payments;
      try {
        payments = await _salesRepo.listSalePayments(saleId);
      } catch (_) {
        payments = null;
      }
      if (!mounted) return;

      await InvoicePrinter.share(
        context: context,
        sale: saleDetail,
        temporaryNote: found.temporary ? _temporaryRefNote : null,
        companyName: _companyName,
        branchName: widget.branchName ?? 'الفرع الرئيسي',
        companyPhone: _companyPhone,
        settings: _invoiceSettings,
        repName: _repName,
        settlement: receipt,
        payments: payments,
      );
    } catch (e) {
      if (!mounted) return;
      _snack('فشلت المشاركة: ${userMessage(e)}');
    }
  }

  Future<void> _openCustomerPicker() async {
    _modalOpen = true;
    final PosCustomer? picked = await showModalBottomSheet<PosCustomer>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CustomerPickerSheet(customers: _customers),
    ).whenComplete(() => _modalOpen = false);
    if (picked != null) _cart.setCustomer(picked);
  }

  /// السلة المعلّقة بتتحفظ على الجهاز، فمش بتضيع لما الشاشة تتقفل أو المندوب
  /// يتنقّل لتاب تانية ويرجع.
  Future<void> _loadHeldCart() async {
    try {
      final PosCartState? held = await (await HeldCartStore.instance()).load();
      if (!mounted || held == null) return;
      // لو المستخدم علّق سلة قبل ما القراءة تخلص، اللي في إيده هو الأحدث.
      if (_heldCart != null) return;
      setState(() => _heldCart = held);
    } on Object {
      // مفيش نسخة محفوظة أو اتلفت: الشاشة تفتح عادي من غير سلة معلقة.
    }
  }

  /// بيتنادى مع كل تعديل في السلة: إضافة، كمية، سعر، عميل، خصم.
  void _onCartChanged() {
    _draftSaveTimer?.cancel();
    _draftSaveTimer = Timer(const Duration(milliseconds: 400), () {
      unawaited(_persistDraft(_cart.state));
    });
  }

  Future<DraftCartStore> _draftStore() async => DraftCartStore(
        await LocalSnapshots.instance(),
        companyId: widget.companyId,
        branchId: widget.branchId,
      );

  /// السلة بتتحفظ على الجهاز، فالمندوب اللي خرج من نقطة البيع (تاب تانية،
  /// رجوع، قفل التطبيق) يلاقيها زي ما هي لما يرجع. السلة الفاضية بتتمسح
  /// بدل ما تتخزن: مفيش فايدة من سلة فاضية محفوظة.
  Future<void> _persistDraft(PosCartState cart) async {
    try {
      final DraftCartStore store = await _draftStore();
      if (cart.isEmpty) {
        await store.clear();
      } else {
        await store.save(cart);
      }
    } on Object {
      // الحفظ على الجهاز فشل: السلة لسه في الشاشة، وده مش سبب يوقف البيع.
    }
  }

  /// استعادة السلة اللي كانت مفتوحة آخر مرة على نفس الفرع.
  Future<void> _restoreDraftCart() async {
    if (_draftRestored) return;
    _draftRestored = true;
    try {
      final PosCartState? draft = await (await _draftStore()).load();
      if (!mounted || draft == null || draft.isEmpty) return;
      // المستخدم بدا سلة بإيده قبل ما القراءة تخلص: اللي في إيده هو الأحدث.
      if (_cart.state.isNotEmpty) return;
      _cart.restore(draft);
      _snack('رجّعنا السلة اللي كانت مفتوحة');
    } on Object {
      // مفيش نسخة محفوظة أو اتلفت: الشاشة تفتح فاضية.
    }
  }

  /// حركة مخزون أو رصيد عميل حصلت من برّه الشاشة: نقرا الكتالوج تاني بهدوء،
  /// من غير سبينر ومن غير ما نلمس السلة أو العميل المختار.
  void _onExternalDataChanged() {
    if (!mounted) return;
    unawaited(_reloadCatalogue());
  }

  Future<void> _reloadCatalogue() async {
    if (_refreshingCatalogue || !mounted) return;
    _refreshingCatalogue = true;
    try {
      final List<Object?> loaded = await Future.wait<Object?>(<Future<Object?>>[
        _repo.loadProducts(widget.companyId, widget.branchId),
        _repo.loadCustomers(widget.companyId),
      ]);
      final CachedResult<List<PosProduct>> products =
          loaded[0] as CachedResult<List<PosProduct>>;
      final CachedResult<List<PosCustomer>> customers =
          loaded[1] as CachedResult<List<PosCustomer>>;
      if (!mounted) return;
      _cachedProducts = products.data;
      _cachedCustomers = customers.data;
      _cachedFromDevice = products.fromCache;
      _lastLoad = DateTime.now();
      setState(() {
        _allProducts = products.data;
        _customers = customers.data;
        _catalogueFromDevice = products.fromCache;
        _dataSavedAt = products.fromCache ? products.savedAt : null;
      });
      // «المتاح» على سطور السلة بيتحرك مع الكتالوج، وإلا المندوب يفضل شايف
      // رقم قديم ويقدر يبيع أكتر من اللي في عهدته فعلاً. نسخة الجهاز ما
      // تنفعش هنا: وقت الشبكة بتقطع الأرقام اللي فيها هي أرقام آخر مرة شوفنا
      // فيها السيرفر، فتصفير المتاح بيها يمنع بيع حقيقي.
      if (!products.fromCache) {
        _cart.refreshAvailability(<String, double>{
          for (final PosProduct p in products.data) p.id: p.stockQty,
        });
      }
      _syncAttachedCustomer(customers.data);
    } on Object {
      // القناة قالت إن في تغيير والقراءة فشلت (شبكة): اللي على الشاشة أحسن
      // من شاشة خطأ، والحدث الجاي أو السحب للتحديث بيعيد المحاولة.
    } finally {
      _refreshingCatalogue = false;
    }
  }

  /// الرصيد اللي على الشاشة بيتحرك مع السيرفر من غير ما العميل يتغيّر.
  void _syncAttachedCustomer(List<PosCustomer> customers) {
    final PosCustomer? attached = _cart.state.customer;
    if (attached == null) return;
    for (final PosCustomer c in customers) {
      if (c.id == attached.id && c.balance != attached.balance) {
        _cart.setCustomer(c);
        return;
      }
    }
  }

  Future<void> _holdCart() async {
    if (_cart.state.isEmpty) return;
    final PosCartState snapshot = _cart.state;
    setState(() => _heldCart = snapshot);
    _cart.clear();
    _snack('تم تعليق الفاتورة');
    try {
      await (await HeldCartStore.instance()).save(snapshot);
    } on Object {
      // الحفظ على الجهاز فشل: السلة لسه معلقة في الشاشة الحالية.
    }
  }

  Future<void> _restoreCart() async {
    final held = _heldCart;
    if (held == null) return;
    _cart.restore(held);
    setState(() => _heldCart = null);
    _snack('تم استعادة الفاتورة');
    try {
      await (await HeldCartStore.instance()).clear();
    } on Object {
      // لو المسح فشل، السلة القديمة ترجع تظهر بعد إعادة فتح الشاشة.
    }
  }

  void _openActions(WidgetRef ref) {
    PosActionsSheet.show(
      context,
      hasCart: _cart.state.isNotEmpty,
      heldCart: _heldCart,
      onHold: _holdCart,
      onRestore: _restoreCart,
      onReturns: _openReturns,
      onShift: () => _openShift(ref),
    );
  }

  Future<void> _openReturns() async {
    final returnsRepo = ReturnsRepository(Supabase.instance.client);
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => NewReturnSheet(
        companyId: widget.companyId,
        repo: returnsRepo,
      ),
    );
    if (result == true && mounted) {
      _snack('تم تسجيل المرتجع بنجاح');
      // المرتجع يعدّل customers.balance + كميات المخزون → كسِر الـ cache
      _loadData(force: true);
    }
  }

  Future<void> _openScanner() async {
    _modalOpen = true;
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const PosBarcodeScannerPage()),
    ).whenComplete(() => _modalOpen = false);
    if (result != null && result.isNotEmpty) {
      await _submitSearch(result);
    }
  }

  /// باركود كامل = إضافة فورية من غير Enter.
  ///
  /// الشرط إن النص **يساوي باركود صنف واحد بالظبط**. نص جزئي أو نص بيطابق
  /// أكتر من صنف بيسيب نتايج البحث زي ما هي — التخمين هنا بيضيف صنف غلط
  /// لفاتورة عميل.
  void _scheduleBarcodeAdd(String raw) {
    _barcodeDebounce?.cancel();
    final String value = raw.trim();
    if (value.isEmpty) return;

    _barcodeDebounce = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      // الخانة اتغيّرت أو اتفضّت بعد ما المؤقت اتظبط؟ يعني Enter من القارئ
      // (أو أي مسار تاني) ضاف الصنف قبل كده — الإضافة التانية دي بتخلي
      // الكمية 2 من مسحة واحدة.
      if (_searchCtrl.text.trim() != value) return;
      final List<PosProduct> exact = _allProducts
          .where((PosProduct p) =>
              (p.barcode ?? '').trim() == value ||
              (p.sku ?? '').trim() == value)
          .toList(growable: false);
      if (exact.length != 1) {
        // مسحة باركود مش موجودة: الخانة بتتفضّى عشان المسحة اللي بعدها تبدأ
        // نضيفة، وإلا النص بيتجمّع عليه المسح الجديد وكل المسحات تضيع.
        if (exact.isEmpty && looksLikeBarcode(value)) {
          setState(() => _searchQuery = '');
          _notFoundFeedback(value);
          resetSearchField(
            controller: _searchCtrl,
            focusNode: _searchFocus,
            alive: () => mounted,
          );
        }
        return;
      }

      _searchCtrl.clear();
      setState(() => _searchQuery = '');
      unawaited(_addProduct(exact.first,
          afterAdd: SearchAfterAdd.clearKeepSearchFocus));
    });
  }

  /// Enter من قارئ باركود أو من الكيبورد: الصنف بيتضاف على طول.
  ///
  /// المطابقة بتبقى بالباركود/الكود/الاسم زي البحث نفسه. صفر نتيجة رسالة
  /// واضحة، وأكتر من واحدة المستخدم يختار من القائمة بدل ما نخمّن.
  Future<void> _submitSearch(String value) async {
    final String query = value.trim();
    if (query.isEmpty) return;

    final List<PosProduct> matches =
        catalogueSearchResults(query: query, all: _allProducts);

    if (matches.isEmpty) {
      _notFoundFeedback(query);
      if (shouldClearAfterFailedSubmit(query)) {
        // مسحة باركود مش موجودة: الخانة بتتفضّى وتستعد للمسحة الجاية — وإلا
        // المسح بيتجمّع على النص القديم («سكر6221000100001») وكل مسحة بعدها
        // تضيع من غير رسالة.
        setState(() => _searchQuery = '');
        resetSearchField(
          controller: _searchCtrl,
          focusNode: _searchFocus,
          alive: () => mounted,
        );
      } else {
        // بحث بالاسم: بنسيب النص في الخانة، الكاشير يشوف اللي كتبه
        // ومااتلقاش، والتركيز يفضل عليه عشان يصححه.
        setState(() => _searchQuery = query);
        _searchFocus.requestFocus();
      }
      return;
    }

    if (matches.length > 1) {
      setState(() => _searchQuery = query);
      _snack('أكتر من صنف مطابق — اختار من القائمة');
      _searchFocus.requestFocus();
      return;
    }

    _searchCtrl.clear();
    setState(() => _searchQuery = '');
    await _addProduct(matches.first, afterAdd: searchAfterAddFor(query));
  }

  /// رد فعل المسحة/البحث اللي مالقاش صنف: رسالة + صوت + هزة.
  ///
  /// من غيرهم الكاشير مش عارف إذا المسح اتقرأ ولا لأ — الخانة بتتفضّى والسلة
  /// ما بتتغيرش، فالفرق بين «مسحة غلط» و«جهاز واقف» صفر.
  ///
  /// الصوت صوت النظام (أندرويد). Flutter على الويب مش بينفّذه، فالرسالة هي
  /// اللي بتوصل هناك.
  void _notFoundFeedback(String query) {
    _snack('الصنف مش موجود: $query');
    unawaited(SystemSound.play(SystemSoundType.alert));
    unawaited(HapticFeedback.heavyImpact());
  }

  /// أرقام مسحة وصلت من خانة (كمية، سعر، أو مبلغ) بدل ما تروح لخانة البحث.
  ///
  /// الخانة بترفضها وترجّع قيمتها، والجزء الجديد بيوصل هنا. بنلمّ الأجزاء
  /// ونستنى سكون قصير، لأن الإدخال ممكن يوصل حرف حرف (قارئ) أو مرة واحدة
  /// (لصق/أداة اختبار).
  void _onFieldBarcode(String chunk) {
    if (chunk.isEmpty) return;
    _fieldScanBuf.write(chunk);
    _scannerMode.value = true;
    _fieldScanSettle?.cancel();
    _fieldScanSettle = Timer(const Duration(milliseconds: 400), () {
      final String code = _fieldScanBuf.toString();
      _fieldScanBuf.clear();
      _scannerMode.value = false;
      if (code.trim().length >= kMinBarcodeDigits) _deliverScan(code);
    });
  }

  /// المسحة كاملة: بتتنقل لخانة البحث، والتركيز بيروح لها، والكاشير بيعرف
  /// إن الأرقام راحت هناك.
  void _deliverScan(String code) {
    final String scanned = code.trim();
    if (scanned.isEmpty) return;

    // نفس المسحة ممكن توصل من الالتقاط ومن الخانة: بنسلّمها مرة واحدة.
    final DateTime now = DateTime.now();
    final DateTime? last = _lastDeliveredAt;
    if (_lastDelivered == scanned &&
        last != null &&
        now.difference(last) < const Duration(milliseconds: 600)) {
      return;
    }
    _lastDelivered = scanned;
    _lastDeliveredAt = now;

    _fieldScanSettle?.cancel();
    _fieldScanBuf.clear();
    _scannerMode.value = false;

    if (!mounted) return;
    _searchFocus.requestFocus();
    _searchCtrl.text = scanned;
    _searchCtrl.selection =
        TextSelection.collapsed(offset: scanned.length);
    setState(() => _searchQuery = scanned);
    _snack('دي مسحة باركود — راحت لخانة البحث');
    unawaited(_submitSearch(scanned));
  }

  /// أول دوسة على خانة البحث بعد اختيار صنف: النص بيتحدد كله، فأول حرف
  /// بيمسح القديم ويكتب مكانه.
  void _onSearchTap() {
    if (!_pendingSearchSelectAll) return;
    _pendingSearchSelectAll = false;
    selectAllSearchText(_searchCtrl);
  }

  void _snack(String msg) {
    _bannerTimer?.cancel();
    setState(() => _banner = msg);
    _bannerTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _banner = null);
    });
  }

  /// بانر الرسالة: صف واحد، أيقونة + نص، من غير أزرار.
  Widget _bannerView(String text) => Container(
        width: double.infinity,
        color: AppColors.warningSurface,
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Row(
          children: <Widget>[
            const Icon(Icons.info_outline,
                size: 18, color: AppColors.warningStrong),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                    fontSize: AppFontSize.s13, color: AppColors.warningStrong),
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              CircularProgressIndicator(color: AppColors.primary),
              SizedBox(height: 12),
              // الشاشة كانت بتفضل فاضية من غير كلمة، والمندوب ما بيفرقش
              // بين «لسه بيحمّل» و«عهدتي فاضية».
              Text('جاري تحميل الأصناف…'),
            ],
          ),
        ),
      );
    }
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('نقطة البيع')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline,
                    color: AppColors.danger, size: 48),
                const SizedBox(height: 12),
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                ElevatedButton(
                    onPressed: () => _loadData(force: true),
                    child: const Text('إعادة المحاولة')),
              ],
            ),
          ),
        ),
      );
    }

    final isSearching = _searchQuery.trim().isNotEmpty;

    // بنقيس ارتفاع البلوك السفلي بعد الرسم: المحتوى بيقف فوقه لما الكيبورد
    // مقفول، والكيبورد بيغطيه لما يفتح.
    WidgetsBinding.instance.addPostFrameCallback((_) => _measurePanel());

    return Scaffold(
      backgroundColor: AppColors.bg,
      // زي حسابي: الكيبورد بيغطي البلوك السفلي (قسم الإجمالي وزر الدفع)
      // بدل ما يزنقهم فوقه، والمحتوى (السلة) بيقف فوق الكيبورد.
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        iconTheme: const IconThemeData(color: AppColors.text),
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'نقطة البيع',
              style: TextStyle(
                  fontSize: AppFontSize.s17,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text),
            ),
            if (widget.branchName != null && widget.branchName!.isNotEmpty)
              Text(
                widget.branchName!,
                style: const TextStyle(
                    fontSize: AppFontSize.s11, color: AppColors.textSecondary),
              ),
          ],
        ),
        actions: [
          Consumer(
            builder: (BuildContext ctx, WidgetRef ref, _) => IconButton(
              icon: const Icon(Icons.more_vert),
              onPressed: () => _openActions(ref),
              tooltip: 'خيارات',
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: AppColors.border),
        ),
      ),
      body: PosKeyboardDismissArea(
        child: LayoutBuilder(
          builder: (BuildContext ctx, BoxConstraints screen) {
            // نفس بنية نقطة البيع في حسابي (pos_mobile_layout): المحتوى
            // بيقف فوق الكيبورد، والبلوك السفلي ثابت في آخر الشاشة الحقيقية
            // فالكيبورد بيغطيه. قبل كده كان الجسم بيصغّر والبلوك بيتزنق
            // فوق الكيبورد فياكل مساحة السلة.
            final double keyboard = MediaQuery.viewInsetsOf(ctx).bottom;
            final double contentBottom =
                keyboard > 0 ? keyboard : _panelHeight;
            return Stack(
              children: <Widget>[
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  bottom: contentBottom,
                  child: Column(
                    children: <Widget>[
                      if (_banner != null) _bannerView(_banner!),
                      OfflineBanner(
                        dataSavedAt: _dataSavedAt,
                        onTap: () => context.push('/pending-operations'),
                      ),
                      if (_priceAgeNotice() case final Widget notice) notice,
                      if (!isSearching)
                        ValueListenableBuilder<PosCartState>(
                          valueListenable: _cart,
                          builder: (_, cart, __) => PosCustomerBar(
                            customer: cart.customer,
                            onTap: _openCustomerPicker,
                            onClear: () => _cart.setCustomer(null),
                          ),
                        ),
                      PosSearchField(
                        controller: _searchCtrl,
                        focusNode: _searchFocus,
                        onTap: _onSearchTap,
                        onChanged: (v) {
                          setState(() => _searchQuery = v);
                          _scheduleBarcodeAdd(v);
                        },
                        onSubmitted: _submitSearch,
                        onScannerTap: _openScanner,
                        onClear: () {
                          _searchCtrl.clear();
                          setState(() => _searchQuery = '');
                        },
                      ),
                      Expanded(
                        child: ValueListenableBuilder<PosCartState>(
                          valueListenable: _cart,
                          builder: (_, cart, __) {
                            final String? notice = _catalogueNoticeText;
                            return Stack(
                              children: <Widget>[
                                Column(
                                  children: <Widget>[
                                    if (notice != null)
                                      _catalogueNotice(notice),
                                    // زي حسابي: عنوان «السلة» وقت البحث بس،
                                    // ومعاه عدد الأصناف عشان الخصم بيتشال.
                                    if (isSearching)
                                      _sectionLabel(
                                          text: 'السلة · ${cart.lines.length}',
                                          icon: Icons.shopping_cart_outlined)
                                    else if (_hasSearchableCatalogue)
                                      _searchHint(),
                                    Expanded(
                                      child: PosCartList(
                                        lines: cart.lines,
                                        compact: isSearching,
                                        onBarcodeScanned: _onFieldBarcode,
                                        scannerMode: _scannerMode,
                                        focusLineKey: _focusLineKey,
                                        onFocusConsumed: () {
                                          if (_focusLineKey != null) {
                                            setState(() => _focusLineKey = null);
                                          }
                                        },
                                        onQuantityChanged: _onQuantityChanged,
                                        onPriceChanged: _onPriceChanged,
                                        onRemove: _onRemoveLine,
                                        onMessage: _snack,
                                      ),
                                    ),
                                  ],
                                ),
                                // نتايج البحث طبقة عائمة فوق السلة (بحد
                                // أقصى ٤٠٪ من الشاشة) مش بتزقّها لتحت.
                                if (isSearching)
                                  Positioned(
                                    top: 0,
                                    left: 0,
                                    right: 0,
                                    child: ConstrainedBox(
                                      constraints: BoxConstraints(
                                        maxHeight: screen.maxHeight * 0.4,
                                      ),
                                      child: _searchResultsPanel(),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: KeyedSubtree(
                    key: _panelKey,
                    child: ValueListenableBuilder<PosCartState>(
                      valueListenable: _cart,
                      builder: (_, cart, __) => Consumer(
                        builder: (BuildContext ctx, WidgetRef ref, _) {
                          // الوردية بتتقري هنا عشان زرار الدفع يبان مقفول
                          // من الأول لو مفيش وردية مفتوحة.
                          final bool shiftOpen = ref
                              .watch(currentShiftProvider(widget.companyId))
                              .maybeWhen(
                                data: (dynamic r) => r?.data != null,
                                orElse: () => true,
                              );
                          return PosBottomPanel(
                            cart: cart,
                            compact: isSearching,
                            onDiscountChanged: _onDiscountChanged,
                            onClearTap: _onClearCart,
                            onPayTap: _openPayment,
                            shiftOpen: shiftOpen,
                            onOpenShift: () => _openShift(ref),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
  /// رسالة فوق قسم الأصناف، أو null لو مفيش حاجة تتقال.
  ///
  /// حالات مختلفة وكل واحدة ليها تصرّف:
  /// - العهدة موجودة وفاضية: المندوب محتاج يكلّم الإدارة.
  /// - مخزن الفرع فاضي (مندوب بلا عهدة): نفس الكلام، بتسمية المخزن.
  /// - مفيش كتالوج ولا مصدر معروف: مشكلة تحميل، إعادة المحاولة بتحلها.
  /// نتايج البحث: لوحة فوق السلة بحد أقصى ٣ نتايج (الباقي سكرول)، وارتفاعها
  /// بيتقاس مع السلة بدل ما تغطيها.
  Widget _searchResultsPanel() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
      child: Material(
        elevation: 6,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 190),
          child: PosResultsList(
            products: _filteredProducts,
            // سلوك حسابي: اختيار صنف بيقفل النتايج ويفضّي البحث، فالسلة هي
            // اللي بتبان (طلب محمد 21/12).
            onProductTap: (PosProduct p) => _addProduct(
              p,
              afterAdd: SearchAfterAdd.clearFocusQuantity,
            ),
            isCustody: _isCustodyCatalogue,
          ),
        ),
      ),
    );
  }

  /// تنبيه الأسعار: مش بيمنع البيع، بيقول للمندوب الأسعار من إمتى وبيديه زر
  /// تحديث. البيع بيفضل شغال بالسعر المحفوظ (قاعدة hesaby-offline-sync:
  /// البيع الأوفلاين بيتقبل دايمًا عند المزامنة).
  Widget? _priceAgeNotice() {
    if (!isCatalogueStale(
      fromDevice: _catalogueFromDevice,
      savedAt: _dataSavedAt,
      now: DateTime.now(),
    )) {
      return null;
    }
    final DateTime? savedAt = _dataSavedAt;
    final String age = savedAt == null
        ? 'الأسعار على الجهاز من غير وقت تحديث معروف.'
        : 'الأسعار آخر تحديث ${_hoursAgo(savedAt)}';
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.warningTint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.warning),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.price_change_outlined,
              size: 16, color: AppColors.warningDeep),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              age,
              style: const TextStyle(
                  fontSize: AppFontSize.s12, color: AppColors.warningDeep),
            ),
          ),
          TextButton(
            onPressed: _reloadCatalogue,
            child: const Text('حدّث الأصناف'),
          ),
        ],
      ),
    );
  }

  String _hoursAgo(DateTime at) {
    final Duration diff = DateTime.now().difference(at.toLocal());
    if (diff.inHours < 1) return 'من ${diff.inMinutes} دقيقة';
    if (diff.inHours == 1) return 'من ساعة';
    if (diff.inHours < 24) return 'من ${diff.inHours} ساعة';
    return 'من ${diff.inDays} يوم';
  }

  String? get _catalogueNoticeText {
    if (_allProducts.isNotEmpty) return null;
    if (_searchQuery.trim().isNotEmpty) return null;
    // مفيش صفوف والنسخة اللي على الشاشة من الجهاز بعد فشل شبكة: الحالة مش
    // «عهدتك فاضية»، دي «لسه ما عرفناش». ما نكدبش على المندوب.
    if (_catalogueFromDevice) {
      return 'مش قادرين نحمّل الأصناف دلوقتي — اتأكد من النت وجرّب تاني.';
    }
    if (_isCustodyCatalogue) return 'عهدتك فاضية — كلّم الإدارة.';
    if (_effectiveSource == 'branch') {
      return 'مفيش أصناف متاحة في مخزن الفرع. كلّم الإدارة.';
    }
    return 'مفيش أصناف متاحة دلوقتي. حدّث الأصناف وجرّب تاني.';
  }

  /// الرسالة دي بتحمل تحذير لما المشكلة في الكتالوج نفسه (عهدة فاضية أو مخزن
  /// فاضي)، ومجرد معلومة لما تكون مشكلة تحميل.
  bool get _catalogueNoticeIsWarning =>
      !_catalogueFromDevice &&
      (_isCustodyCatalogue || _effectiveSource == 'branch');

  Widget _catalogueNotice(String text) =>
      CatalogueNoticeCard(text: text, isWarning: _catalogueNoticeIsWarning);

  /// سطر مكان قائمة الأصناف قبل ما المندوب يكتب حرف أو يمسح باركود.
  ///
  /// مش نفس تلميح خانة البحث («ابحث بالاسم أو الكود أو امسح الباركود») عشان
  /// ما يبقاش فيه سطرين متكررين فوق بعض.
  Widget _searchHint() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            const Icon(Icons.search, size: 16, color: AppColors.textSecondary),
            const SizedBox(width: 8),
            Text(
              '$_catalogueTitle هتظهر هنا لما تبحث',
              style: const TextStyle(fontSize: AppFontSize.s125, color: AppColors.textSecondary),
            ),
          ],
        ),
      );

  Widget _sectionLabel({
    required String text,
    required IconData icon,
    bool accent = false,
  }) =>
      PosSectionLabel(text: text, icon: icon, accent: accent);

}

class CustomerPickerSheet extends StatefulWidget {
  final List<PosCustomer> customers;
  const CustomerPickerSheet({required this.customers, super.key});

  @override
  State<CustomerPickerSheet> createState() => CustomerPickerSheetState();
}

class CustomerPickerSheetState extends State<CustomerPickerSheet> {
  final _ctrl = TextEditingController();
  late List<PosCustomer> _filtered;

  @override
  void initState() {
    super.initState();
    _filtered = widget.customers;
    _ctrl.addListener(_filter);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _filter() {
    final q = _ctrl.text.trim().toLowerCase();
    setState(() {
      _filtered = q.isEmpty
          ? widget.customers
          : widget.customers.where((c) {
              return c.name.toLowerCase().contains(q) ||
                  (c.phone ?? '').toLowerCase().contains(q);
            }).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.7,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Container(
              margin: const EdgeInsets.only(top: 10, bottom: 4),
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2)),
            ),
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('اختيار عميل',
                  style: TextStyle(
                      fontSize: AppFontSize.s17, fontWeight: FontWeight.w800)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _ctrl,
                decoration: const InputDecoration(
                  hintText: 'ابحث بالاسم أو الهاتف',
                  prefixIcon: Icon(Icons.search),
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _filtered.isEmpty
                  ? const Center(
                      child: Text('لا يوجد عملاء',
                          style: TextStyle(color: AppColors.textSecondary)))
                  : ListView.separated(
                      itemCount: _filtered.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final c = _filtered[i];
                        return ListTile(
                          title: Text(c.name,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700)),
                          subtitle:
                              c.phone != null ? Text(c.phone!) : null,
                          trailing: CustomerBalanceLabel(
                            balance: c.balance,
                            fontSize: AppFontSize.s14,
                          ),
                          onTap: () => Navigator.pop(context, c),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

