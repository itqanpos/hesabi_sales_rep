import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_text.dart';
import '../../../../core/time/company_time.dart';

import '../../../../core/local/presentation/offline_note.dart';
import '../../../../core/local/snapshot_cache.dart';
import '../../../returns/data/returns_repository.dart';
import '../../../returns/domain/return_models.dart';
import '../../../returns/presentation/widgets/new_return_sheet.dart';
import '../../../pos/domain/pos_models.dart' show PaymentEntry;
import '../../domain/receipt_settlement.dart';
import '../../domain/sales_models.dart';
import '../../data/local_invoices_repository.dart';
import '../../data/sales_history_repository.dart';
import '../../domain/local_invoice.dart';
import '../../data/invoice_settings_repository.dart';
import '../widgets/invoice_printer.dart';
import 'device_invoices_page.dart';
import '../widgets/invoice_totals_card.dart';
import '../../../../core/errors/user_message.dart';

enum _DateFilter { today, week, month, all }

class SalesHistoryPage extends StatefulWidget {
  final String companyId;
  final String salesRepId;
  const SalesHistoryPage({
    super.key, required this.companyId, required this.salesRepId,
  });

  @override
  State<SalesHistoryPage> createState() => _SalesHistoryPageState();
}

class _SalesHistoryPageState extends State<SalesHistoryPage> {
  late final SalesHistoryRepository _repo;
  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode();

  List<SaleSummary> _sales = [];

  /// آخر تحديث، ولو البيانات من نسخة الجهاز الشاشة بتقول.
  DateTime? _savedAt;
  bool _fromCache = false;
  bool _loading = true;
  String? _error;
  String _searchQuery = '';
  _DateFilter _filter = _DateFilter.today;

  /// فواتير الجهاز — اللي اتعملت من التطبيق ده، متزامنة أو لسه في الطابور.
  int _deviceCount = 0;
  int _devicePending = 0;

  @override
  void initState() {
    super.initState();
    _repo = SalesHistoryRepository(Supabase.instance.client);
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  (DateTime?, DateTime?) get _dateRange {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (_filter) {
      case _DateFilter.today:
        return (today, today.add(const Duration(days: 1)));
      case _DateFilter.week:
        return (today.subtract(const Duration(days: 7)), now);
      case _DateFilter.month:
        return (DateTime(now.year, now.month, 1), now);
      case _DateFilter.all:
        return (null, null);
    }
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    // فواتير الجهاز من الجهاز نفسه — لازم تظهر حتى لو سجل السيرفر مش راضي
    // يفتح (قاطع نت).
    _loadDeviceCount();
    try {
      final (from, to) = _dateRange;
      final CachedResult<List<SaleSummary>> loaded = await _repo.listSales(
        companyId: widget.companyId,
        salesRepId: widget.salesRepId,
        fromDate: from, toDate: to,
        search: _searchQuery.isEmpty ? null : _searchQuery,
      );
      if (!mounted) return;
      setState(() {
        _sales = loaded.data;
        _savedAt = loaded.savedAt;
        _fromCache = loaded.fromCache;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = userMessage(e); _loading = false; });
    }
  }

  /// قراءة من الجهاز، بتشتغل والجهاز مش على النت.
  Future<void> _loadDeviceCount() async {
    final LocalInvoices store = await LocalInvoices.instance();
    final List<LocalInvoice> list = store.list(widget.companyId);
    if (!mounted) return;
    setState(() {
      _deviceCount = list.length;
      _devicePending =
          list.where((LocalInvoice inv) => inv.isPending).length;
    });
  }

  Future<void> _openDeviceInvoices() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => DeviceInvoicesPage(companyId: widget.companyId),
    ));
    if (mounted) _loadDeviceCount();
  }

  double get _totalAmount =>
      _sales.where((s) => !s.isCancelled).fold(0, (a, b) => a + b.total);
  int get _validCount => _sales.where((s) => !s.isCancelled).length;

  Future<void> _openDetail(SaleSummary summary) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => _SaleDetailPage(
        saleId: summary.id,
        companyId: widget.companyId,
        repository: _repo,
      ),
    ));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.text),
        title: const Text('سجل الفواتير',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: AppText.s17, color: AppColors.text)),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: AppColors.border),
        ),
      ),
      body: Column(children: [
        _buildSearch(),
        _buildFilter(),
        _buildKpiStrip(),
        if (_fromCache) OfflineSnapshotNote(savedAt: _savedAt),
        _buildDeviceBar(),
        Expanded(child: _buildList()),
      ]),
    );
  }

  Widget _buildSearch() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
      child: TextField(
        controller: _searchCtrl,
        focusNode: _searchFocus,
        style: const TextStyle(fontSize: AppText.s14, color: AppColors.text),
        decoration: InputDecoration(
          hintText: 'ابحث برقم الفاتورة أو اسم العميل',
          hintStyle: TextStyle(fontSize: AppText.s13, color: Colors.grey.shade500),
          filled: true, fillColor: AppColors.surface,
          prefixIcon: const Icon(Icons.search, color: AppColors.textSecondary),
          suffixIcon: _searchQuery.isEmpty ? null : IconButton(
            icon: const Icon(Icons.close, color: AppColors.textSecondary),
            onPressed: () {
              _searchCtrl.clear();
              setState(() => _searchQuery = '');
              _load();
            },
          ),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.border)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.border)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.primary, width: 1.5)),
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
        ),
        onChanged: (v) => setState(() => _searchQuery = v),
        onSubmitted: (_) => _load(),
        textInputAction: TextInputAction.search,
      ),
    );
  }

  Widget _buildFilter() {
    const labels = {
      _DateFilter.today: 'اليوم',
      _DateFilter.week: 'الأسبوع',
      _DateFilter.month: 'الشهر',
      _DateFilter.all: 'الكل',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        children: _DateFilter.values.map((f) {
          final selected = _filter == f;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  if (_filter == f) return;
                  setState(() => _filter = f);
                  _load();
                },
                child: Container(
                  height: 38,
                  decoration: BoxDecoration(
                    color: selected ? AppColors.primary : AppColors.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: selected ? AppColors.primary : AppColors.border),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    labels[f]!,
                    style: TextStyle(
                      fontSize: AppText.s13,
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildKpiStrip() {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primary.withOpacity(0.2)),
      ),
      child: Row(children: [
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('الإجمالي',
                style: TextStyle(fontSize: AppText.s11, color: AppColors.primaryDark, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text('${_totalAmount.toStringAsFixed(2)} ج.م',
                style: const TextStyle(fontSize: AppText.s18, fontWeight: FontWeight.bold, color: AppColors.primaryDark)),
          ],
        )),
        Container(width: 1, height: 30, color: AppColors.primary.withOpacity(0.2)),
        const SizedBox(width: 16),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            const Text('عدد الفواتير',
                style: TextStyle(fontSize: AppText.s11, color: AppColors.primaryDark, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text('$_validCount',
                style: const TextStyle(fontSize: AppText.s18, fontWeight: FontWeight.bold, color: AppColors.primaryDark)),
          ],
        ),
      ]),
    );
  }

  /// باب الفواتير اللي على الجهاز — دي اللي بتتعاد طباعتها والنت قاطع.
  Widget _buildDeviceBar() {
    if (_deviceCount == 0) return const SizedBox.shrink();
    final bool hasPending = _devicePending > 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: _openDeviceInvoices,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: hasPending ? AppColors.warning : AppColors.border),
            ),
            child: Row(children: [
              Icon(hasPending ? Icons.cloud_off : Icons.smartphone,
                  size: 18,
                  color: hasPending ? AppColors.warning : AppColors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('فواتير الجهاز ($_deviceCount)',
                        style: const TextStyle(
                            fontSize: AppText.s13, fontWeight: FontWeight.w800)),
                    if (hasPending)
                      Text('$_devicePending فاتورة لسه في الطابور',
                          style: const TextStyle(
                              fontSize: AppText.s11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.warning)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_left, color: AppColors.textSecondary),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _buildList() {
    if (_loading) return const Center(child: CircularProgressIndicator(color: AppColors.primary));
    if (_error != null) {
      return Center(child: Padding(padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.error_outline, color: AppColors.danger, size: 48),
          const SizedBox(height: 12),
          Text(_error!, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: _load,
            icon: const Icon(Icons.refresh),
            label: const Text('إعادة المحاولة'),
          ),
        ]),
      ));
    }
    if (_sales.isEmpty) {
      return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.receipt_long_outlined, size: 64, color: Colors.grey.shade400),
        const SizedBox(height: 12),
        Text('لا توجد فواتير',
            style: TextStyle(fontSize: AppText.s16, fontWeight: FontWeight.bold, color: Colors.grey.shade600)),
        const SizedBox(height: 4),
        Text(_searchQuery.isEmpty ? 'ابدأ ببيع جديد من نقطة البيع' : 'جرّب تعديل البحث أو الفلتر',
            style: TextStyle(fontSize: AppText.s12, color: Colors.grey.shade500)),
      ]));
    }
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
        itemCount: _sales.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, i) => _SaleCard(
          sale: _sales[i],
          onTap: () => _openDetail(_sales[i]),
        ),
      ),
    );
  }
}

// ============================================================
// Sale Card
// ============================================================
class _SaleCard extends StatelessWidget {
  final SaleSummary sale;
  final VoidCallback onTap;
  const _SaleCard({required this.sale, required this.onTap});

  @override
  Widget build(BuildContext context) {
    // بتوقيت الشركة (CompanyTime)، مش UTC.
    // التاريخ بأرقام لاتينية واتجاه محمي: «2026/12/14» كانت بتطلع
    // «٢٦/١٢/١٤» لأن الأرقام محايدة في سياق RTL.
    String dateFmt(DateTime at) => CompanyTime.dateTimeLatin(at);
    final (Color statusBg, Color statusFg, String statusLabel) = sale.isCancelled
        ? (AppColors.dangerLight, AppColors.danger, 'ملغاة')
        : sale.isPaid
            ? (AppColors.successLight, AppColors.success, 'مدفوعة')
            : sale.isPartial
                ? (AppColors.warningLight, AppColors.warning, 'مدفوعة جزئياً')
                : (AppColors.dangerLight, AppColors.danger, 'آجلة');

    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(children: [
            Row(children: [
              Container(
                width: 42, height: 42,
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.receipt_long, color: AppColors.primary, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(child: Text(
                      sale.invoiceNumber ?? 'بدون رقم',
                      style: const TextStyle(fontWeight: FontWeight.bold,
                          fontSize: AppText.s14, color: AppColors.text),
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                    )),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: statusBg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(statusLabel,
                          style: TextStyle(fontSize: AppText.s105,
                              fontWeight: FontWeight.bold, color: statusFg)),
                    ),
                  ]),
                  const SizedBox(height: 3),
                  Text(sale.customerName,
                      style: const TextStyle(fontSize: AppText.s125, color: AppColors.textSecondary),
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text(dateFmt(sale.saleDate),
                      style: const TextStyle(fontSize: AppText.s11, color: AppColors.textSecondary)),
                ],
              )),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('${sale.total.toStringAsFixed(2)} ج.م',
                      style: const TextStyle(fontWeight: FontWeight.bold,
                          fontSize: AppText.s15, color: AppColors.primary)),
                  const SizedBox(height: 3),
                  Text('${sale.itemCount} صنف',
                      style: const TextStyle(fontSize: AppText.s105, color: AppColors.textSecondary)),
                ],
              ),
            ]),
            if (sale.isPartial || (sale.isUnpaid && !sale.isCancelled)) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: sale.isPartial ? AppColors.warningLight : AppColors.dangerLight,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(children: [
                  Icon(Icons.info_outline, size: 14,
                      color: sale.isPartial ? AppColors.warning : AppColors.danger),
                  const SizedBox(width: 6),
                  Expanded(child: Text(
                    'متبقي: ${sale.remaining.toStringAsFixed(2)} ج.م',
                    style: TextStyle(fontSize: AppText.s11,
                        fontWeight: FontWeight.bold,
                        color: sale.isPartial ? AppColors.warning : AppColors.danger),
                  )),
                ]),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

// ============================================================
// Sale Detail Page
// ============================================================
class _SaleDetailPage extends StatefulWidget {
  final String saleId;
  final String companyId;
  final SalesHistoryRepository repository;
  const _SaleDetailPage({
    required this.saleId, required this.companyId, required this.repository,
  });

  @override
  State<_SaleDetailPage> createState() => _SaleDetailPageState();
}

class _SaleDetailPageState extends State<_SaleDetailPage> {
  SaleDetail? _sale;
  bool _loading = true;
  String? _error;
  List<PaymentEntry>? _payments;

  /// آخر تحديث، ولو الفاتورة من نسخة الجهاز الشاشة بتقول.
  DateTime? _savedAt;
  bool _fromCache = false;

  // بيانات الشركة (للطباعة)
  String _companyName = 'شركة';
  String _branchName = 'الفرع الرئيسي';
  String _companyPhone = '';
  String _repName = '';
  InvoiceSettings _settings = InvoiceSettings.defaults();

  @override
  void initState() {
    super.initState();
    _load();
    _loadCompanyInfo();
  }

  Future<void> _loadCompanyInfo() async {
    try {
      final client = Supabase.instance.client;
      final userId = client.auth.currentUser?.id;
      if (userId == null) return;

      final member = await client
          .from('company_members')
          .select('company_id, companies(name, phone)')
          .eq('user_id', userId)
          .eq('is_active', true)
          .limit(1)
          .maybeSingle();

      if (member != null) {
        final company = member['companies'] as Map?;
        _companyName = (company?['name'] as String?) ?? 'شركة';
        _companyPhone = (company?['phone'] as String?) ?? '';

        final companyId = member['company_id'] as String?;
        if (companyId != null) {
          final b = await client
              .from('branches')
              .select('name')
              .eq('company_id', companyId)
              .eq('is_active', true)
              .limit(1)
              .maybeSingle();
          if (b != null) {
            _branchName = (b['name'] as String?) ?? 'الفرع الرئيسي';
          }

          // ⬇️ تحميل الإعدادات الفعالة (Hesabi + تخصيص محلي)
          final settingsRepo = InvoiceSettingsRepository(client);
          _settings = await settingsRepo.loadEffective(companyId);
        }
      }

      _repName = client.auth.currentUser?.userMetadata?['full_name'] as String?
          ?? client.auth.currentUser?.email
          ?? '';

      if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; _payments = null; });
    try {
      final CachedResult<SaleDetail?> loaded =
          await widget.repository.getSaleDetail(
        saleId: widget.saleId, companyId: widget.companyId,
      );
      final SaleDetail? sale = loaded.data;
      if (!mounted) return;
      setState(() {
        _sale = sale;
        _savedAt = loaded.savedAt;
        _fromCache = loaded.fromCache;
        _loading = false;
      });
      if (sale != null) {
        _loadTotals(sale);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = userMessage(e); _loading = false; });
    }
  }

  /// The invoice's own payment rows, the method the paper lists.
  Future<void> _loadTotals(SaleDetail sale) async {
    final List<PaymentEntry>? payments =
        await widget.repository.listSalePayments(sale.id);
    if (!mounted) return;
    setState(() => _payments = payments);
  }

  /// Hands the print the numbers frozen on the invoice, so the paper and the
  /// screen cannot disagree and a reprint months later shows the same figures.
  /// Null when the invoice has no snapshot; the print then falls back to the
  /// invoice alone.
  ReceiptSettlement? _settlementFor(SaleDetail sale) {
    if (!sale.hasBalanceSnapshot) return null;
    return ReceiptSettlement(
      previousBalance: sale.previousBalance ?? 0,
      collected: sale.paidAtSale ?? sale.paidAmount,
      balancePaid: 0,
    );
  }

  Future<void> _print(SaleDetail sale) async {
    await InvoicePrinter.print(
      context: context,
      sale: sale,
      companyName: _companyName,
      branchName: _branchName,
      companyPhone: _companyPhone,
      settings: _settings,
      repName: _repName,
      previousBalance: sale.previousBalance,
      settlement: _settlementFor(sale),
      payments: _payments,
    );
  }

  Future<void> _share(SaleDetail sale) async {
    await InvoicePrinter.share(
      context: context,
      sale: sale,
      companyName: _companyName,
      branchName: _branchName,
      companyPhone: _companyPhone,
      settings: _settings,
      repName: _repName,
      previousBalance: sale.previousBalance,
      settlement: _settlementFor(sale),
      payments: _payments,
    );
  }

  Future<void> _openReturn(SaleDetail sale) async {
    if (sale.customerId == null) {
      _snack('الفاتورة لعميل نقدي — استخدم "مرتجع حر" من شاشة المرتجعات');
      return;
    }
    final returnsRepo = ReturnsRepository(Supabase.instance.client);
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => NewReturnSheet(
        companyId: widget.companyId,
        repo: returnsRepo,
        initialSale: ReturnableSale(
          id: sale.id,
          invoiceNumber: sale.invoiceNumber ?? '—',
          saleDate: sale.saleDate,
          total: sale.total,
        ),
        initialCustomer: ReturnCustomer(
          id: sale.customerId!,
          name: sale.customerName,
          phone: sale.customerPhone,
          balance: 0, // غير مستخدم في وضع preselect
        ),
      ),
    );
    if (result == true && mounted) {
      _snack('تم تسجيل المرتجع');
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.text),
        title: Text(_sale?.invoiceNumber ?? 'تفاصيل الفاتورة',
            style: const TextStyle(fontWeight: FontWeight.bold,
                fontSize: AppText.s16, color: AppColors.text)),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: AppColors.border),
        ),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator(color: AppColors.primary));
    if (_error != null || _sale == null) {
      return Center(child: Padding(padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.error_outline, color: AppColors.danger, size: 48),
          const SizedBox(height: 12),
          Text(_error ?? 'الفاتورة غير موجودة', textAlign: TextAlign.center),
          const SizedBox(height: 12),
          ElevatedButton(onPressed: _load, child: const Text('إعادة المحاولة')),
        ]),
      ));
    }

    final sale = _sale!;
    String dateFmt(DateTime at) => CompanyTime.dateTimeLatin(at);

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (_fromCache) OfflineSnapshotNote(savedAt: _savedAt),
        _Card(child: Column(children: [
          Row(children: [
            Container(
              width: 44, height: 44,
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(10)),
              child: const Icon(Icons.receipt_long, color: AppColors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(sale.invoiceNumber ?? 'بدون رقم',
                    style: const TextStyle(fontWeight: FontWeight.bold,
                        fontSize: AppText.s16, color: AppColors.text)),
                const SizedBox(height: 3),
                Text(dateFmt(sale.saleDate),
                    style: const TextStyle(fontSize: AppText.s115, color: AppColors.textSecondary)),
              ],
            )),
            OutlinedButton.icon(
              onPressed: () => _openReturn(sale),
              icon: const Icon(Icons.assignment_return_outlined, size: 16),
              label: const Text('مرتجع', style: TextStyle(fontSize: AppText.s11, fontWeight: FontWeight.bold)),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.danger,
                side: const BorderSide(color: AppColors.danger),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          const Divider(height: 1, color: AppColors.border),
          const SizedBox(height: 12),
          _InfoRow(icon: Icons.person_outline, label: 'العميل', value: sale.customerName),
          if (sale.customerPhone != null) ...[
            const SizedBox(height: 8),
            _InfoRow(icon: Icons.phone_outlined, label: 'الهاتف', value: sale.customerPhone!),
          ],
        ])),

        const SizedBox(height: 12),

        _Card(child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              const Icon(Icons.inventory_2_outlined,
                  size: 18, color: AppColors.primary),
              const SizedBox(width: 6),
              const Text('المنتجات',
                  style: TextStyle(fontWeight: FontWeight.bold,
                      fontSize: AppText.s14, color: AppColors.text)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text('${sale.items.length} صنف',
                    style: const TextStyle(fontSize: AppText.s105,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryDark)),
              ),
            ]),
            const SizedBox(height: 10),
            _buildProductsTable(sale),
          ],
        )),

        const SizedBox(height: 12),

        InvoiceTotalsCard(
          sale: sale,
          payments: _payments,
        ),

        if (sale.notes != null && sale.notes!.trim().isNotEmpty) ...[
          const SizedBox(height: 12),
          _Card(child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('ملاحظات',
                  style: TextStyle(fontWeight: FontWeight.bold,
                      fontSize: AppText.s13, color: AppColors.text)),
              const SizedBox(height: 6),
              Text(sale.notes!,
                  style: const TextStyle(fontSize: AppText.s125, color: AppColors.textSecondary)),
            ],
          )),
        ],

        const SizedBox(height: 20),

        Row(children: [
          Expanded(child: OutlinedButton.icon(
            onPressed: () => _share(sale),
            icon: const Icon(Icons.share_outlined, size: 20),
            label: const Text('مشاركة', style: TextStyle(fontWeight: FontWeight.w800)),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 48),
              side: const BorderSide(color: AppColors.primary),
              foregroundColor: AppColors.primary,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            ),
          )),
          const SizedBox(width: 10),
          Expanded(child: FilledButton.icon(
            onPressed: () => _print(sale),
            icon: const Icon(Icons.print, size: 20),
            label: const Text('طباعة', style: TextStyle(fontWeight: FontWeight.w800)),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 48),
              backgroundColor: AppColors.primary,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            ),
          )),
        ]),

        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildProductsTable(SaleDetail sale) {
    final totalQty = sale.items.fold<double>(0, (s, i) => s + i.quantity);
    final itemsSum = sale.items.fold<double>(0, (s, i) => s + i.lineTotal);

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.border, width: 0.8),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: Table(
        border: TableBorder.symmetric(
          inside: const BorderSide(color: AppColors.border, width: 0.5),
        ),
        columnWidths: const {
          0: FixedColumnWidth(26),
          1: FlexColumnWidth(),
          2: FixedColumnWidth(64),
          3: FixedColumnWidth(58),
          4: FixedColumnWidth(72),
        },
        children: [
          TableRow(
            decoration: BoxDecoration(color: AppColors.surfaceGray),
            children: [
              _tableCell('م', bold: true, center: true, small: true),
              _tableCell('الصنف', bold: true, right: true, small: true),
              _tableCell('الكمية', bold: true, center: true, small: true),
              _tableCell('السعر', bold: true, center: true, small: true),
              _tableCell('الإجمالي', bold: true, center: true, small: true),
            ],
          ),
          for (int i = 0; i < sale.items.length; i++)
            TableRow(
              children: [
                _tableCell('${i + 1}', center: true, small: true),
                _tableCell(
                  sale.items[i].productName,
                  right: true,
                  maxLines: 2,
                ),
                _tableCell(
                  '${_fmtQty(sale.items[i].quantity)}\n${sale.items[i].unitName}',
                  center: true,
                  small: true,
                  maxLines: 2,
                ),
                _tableCell(
                  sale.items[i].unitPrice.toStringAsFixed(2),
                  center: true,
                  small: true,
                ),
                _tableCell(
                  sale.items[i].lineTotal.toStringAsFixed(2),
                  center: true,
                  bold: true,
                  small: true,
                ),
              ],
            ),
          TableRow(
            decoration: BoxDecoration(color: AppColors.surfaceGray),
            children: [
              _tableCell('', small: true),
              _tableCell('المجموع الفرعي',
                  bold: true, right: true, small: true),
              _tableCell(_fmtQty(totalQty),
                  bold: true, center: true, small: true),
              _tableCell('', small: true),
              _tableCell(itemsSum.toStringAsFixed(2),
                  bold: true, center: true, small: true),
            ],
          ),
        ],
      ),
    );
  }

  Widget _tableCell(
    String text, {
    bool bold = false,
    bool center = false,
    bool right = false,
    bool small = false,
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: small ? 10.5 : 11.5,
          fontWeight: bold ? FontWeight.bold : FontWeight.w500,
          color: AppColors.text,
          height: 1.25,
        ),
        textAlign: center
            ? TextAlign.center
            : (right ? TextAlign.right : TextAlign.left),
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  String _fmtQty(double v) {
    if (v == v.roundToDouble()) return v.toStringAsFixed(0);
    return v.toStringAsFixed(2);
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}

// ============================================================
// Shared widgets
// ============================================================

class _Card extends StatelessWidget {
  final Widget child;
  const _Card({required this.child});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: child,
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label, value;
  const _InfoRow({required this.icon, required this.label, required this.value});
  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Icon(icon, size: 18, color: AppColors.textSecondary),
      const SizedBox(width: 8),
      Text('$label: ', style: const TextStyle(fontSize: AppText.s125, color: AppColors.textSecondary)),
      Expanded(child: Text(value, style: const TextStyle(
          fontSize: AppText.s125, fontWeight: FontWeight.w600, color: AppColors.text),
          maxLines: 1, overflow: TextOverflow.ellipsis)),
    ]);
  }
}
