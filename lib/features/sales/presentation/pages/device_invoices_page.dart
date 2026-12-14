import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/time/company_time.dart';

import '../../data/invoice_settings_repository.dart';
import '../../data/local_invoices_repository.dart';
import '../../data/sales_history_repository.dart';
import '../../domain/local_invoice.dart';
import '../../domain/sales_models.dart';
import '../widgets/invoice_printer.dart';
import '../../../pos/data/pos_repository.dart' show CompanyHeader, PosRepository;
import '../../../../core/errors/user_message.dart';

class _C {
  static const primary = Color(0xFF00897B);
  static const primaryDark = Color(0xFF00695C);
  static const primaryLight = Color(0xFFE0F2F1);
  static const success = Color(0xFF2E7D32);
  static const successLight = Color(0xFFE8F5E9);
  static const warning = Color(0xFFE65100);
  static const warningLight = Color(0xFFFFF3E0);
  static const surface = Colors.white;
  static const border = Color(0xFFE0E0E0);
  static const text = Color(0xFF1A1A1A);
  static const textSecondary = Color(0xFF757575);
  static const bg = Color(0xFFFAFAFA);
}

/// فواتير الجهاز: كل فاتورة اتعملت من التطبيق ده، متزامنة أو لسه.
///
/// الغرض منها إن المندوب يلاقي الفاتورة ويعيد طبعها وهو مش على النت. البيعة
/// اللي لسه في الطابور بتتطبع بمرجعها المحلي (م-12)، واللي اتزامنت بيتطبع
/// عليها رقمها الرسمي.
class DeviceInvoicesPage extends StatefulWidget {
  final String companyId;
  final String? branchName;

  const DeviceInvoicesPage({
    super.key,
    required this.companyId,
    this.branchName,
  });

  @override
  State<DeviceInvoicesPage> createState() => _DeviceInvoicesPageState();
}

class _DeviceInvoicesPageState extends State<DeviceInvoicesPage> {
  final DateFormat _dateFormat = DateFormat('yyyy/MM/dd – HH:mm');

  List<LocalInvoice> _invoices = const <LocalInvoice>[];
  bool _loading = true;

  String _companyName = 'شركة';
  String _companyPhone = '';
  String _branchName = 'الفرع الرئيسي';
  String _repName = '';
  InvoiceSettings _settings = InvoiceSettings.defaults();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final LocalInvoices store = await LocalInvoices.instance();
    if (!mounted) return;
    setState(() {
      _invoices = store.list(widget.companyId);
      _loading = false;
    });
    await _loadCompanyInfo();
    await _fillOfficialNumbers();
  }

  /// بيانات الشركة من الكاش بتاع المرحلة الأولى، عشان الصفحة تفتح والجهاز
  /// مش على النت.
  Future<void> _loadCompanyInfo() async {
    try {
      final SupabaseClient client = Supabase.instance.client;
      final String? userId = client.auth.currentUser?.id;
      _repName = client.auth.currentUser?.userMetadata?['full_name'] as String? ??
          client.auth.currentUser?.email ??
          '';

      if (userId != null) {
        final CompanyHeader header = (await PosRepository(client)
                .loadCompanyHeader(companyId: widget.companyId, userId: userId))
            .data;
        if (header.name.isNotEmpty) _companyName = header.name;
        _companyPhone = header.phone;
      }

      try {
        _settings =
            await InvoiceSettingsRepository(client).load(widget.companyId);
      } on Object catch (_) {
        // إعدادات الفاتورة من الكاش؛ لو مش موجودة بنطبع الافتراضي.
      }

      // اسم الفرع مش متخزن في الكاش؛ لو النت موجود بنجيبه، وإلا بنطبع
      // الافتراضي بدل ما نوقف الطباعة.
      try {
        final Map<String, dynamic>? branch = await client
            .from('branches')
            .select('name')
            .eq('company_id', widget.companyId)
            .eq('is_active', true)
            .limit(1)
            .maybeSingle();
        final String? name = branch?['name'] as String?;
        if (name != null && name.isNotEmpty) _branchName = name;
      } on Object catch (_) {}

      if (mounted) setState(() {});
    } on Object catch (_) {
      // الكاش مش موجود أول مرة والنت قاطع: بنطبع بالأسماء الافتراضية.
    }
  }

  /// الفاتورة اللي اتزامنت ورقمها الرسمي لسه مش معروف (مثلاً الإرسال اتكرر
  /// والسيرفر رد إنها موجودة) بنقراه من السيرفر مرة واحدة وبنخزنه.
  Future<void> _fillOfficialNumbers() async {
    final LocalInvoices store = await LocalInvoices.instance();
    final SalesHistoryRepository repo;
    try {
      repo = SalesHistoryRepository(Supabase.instance.client);
    } on Object catch (_) {
      return;
    }

    for (final LocalInvoice invoice in _invoices) {
      if (invoice.isPending) continue;
      if (invoice.invoiceNumber != null) continue;
      final String? saleId = invoice.saleId;
      if (saleId == null) continue;
      try {
        final SaleDetail? detail = (await repo.getSaleDetail(
          saleId: saleId,
          companyId: widget.companyId,
        ))
            .data;
        final String? number = detail?.invoiceNumber;
        if (number == null || number.isEmpty) continue;
        await store.setInvoiceNumber(invoice.clientUuid, number);
      } on Object catch (_) {
        // قاطع نت أو الفاتورة مش متاحة: تفضل بالمرجع المحلي لحد المرة الجاية.
      }
    }

    if (!mounted) return;
    setState(() => _invoices = store.list(widget.companyId));
  }

  Future<void> _print(LocalInvoice invoice) async {
    try {
      await InvoicePrinter.print(
        context: context,
        sale: invoice.toDetail(),
        companyName: _companyName,
        branchName: widget.branchName ?? _branchName,
        companyPhone: _companyPhone,
        settings: _settings,
        repName: _repName,
      );
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('فشلت الطباعة: ${userMessage(error)}'),
          backgroundColor: const Color(0xFFC62828),
        ),
      );
    }
  }

  void _openSheet(LocalInvoice invoice) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _InvoiceSheet(
        invoice: invoice,
        dateFormat: _dateFormat,
        onPrint: () => _print(invoice),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _C.bg,
      appBar: AppBar(
        backgroundColor: _C.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: _C.text),
        title: const Text('فواتير الجهاز',
            style: TextStyle(
                fontWeight: FontWeight.bold, fontSize: 17, color: _C.text)),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _C.border),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _C.primary))
          : _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_invoices.isEmpty) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.receipt_long_outlined,
              size: 64, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          Text('مفيش فواتير على الجهاز',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey.shade600)),
          const SizedBox(height: 4),
          Text('أي بيعة بتتعمل من التطبيق بتتسجل هنا',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade500)),
        ]),
      );
    }

    return RefreshIndicator(
      color: _C.primary,
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        itemCount: _invoices.length + 1,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, int index) {
          if (index == 0) return _buildHint();
          final LocalInvoice invoice = _invoices[index - 1];
          return _InvoiceCard(
            invoice: invoice,
            dateFormat: _dateFormat,
            onTap: () => _openSheet(invoice),
            onPrint: () => _print(invoice),
          );
        },
      ),
    );
  }

  Widget _buildHint() {
    final int pending =
        _invoices.where((LocalInvoice inv) => inv.isPending).length;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: pending > 0 ? _C.warningLight : _C.primaryLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: (pending > 0 ? _C.warning : _C.primary).withOpacity(0.25),
        ),
      ),
      child: Row(children: [
        Icon(pending > 0 ? Icons.cloud_off : Icons.verified_outlined,
            size: 18, color: pending > 0 ? _C.warning : _C.primaryDark),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            pending > 0
                ? 'فيه $pending فاتورة لسه في الطابور. بتتطبع بمرجعها المحلي، '
                    'ولما تتزامن بيتطبع عليها رقمها الرسمي.'
                : 'كل فواتير الجهاز متزامنة. إعادة الطباعة بتطلع بالرقم الرسمي.',
            style: TextStyle(
              fontSize: 12,
              height: 1.5,
              fontWeight: FontWeight.w600,
              color: pending > 0 ? _C.warning : _C.primaryDark,
            ),
          ),
        ),
      ]),
    );
  }
}

class _InvoiceCard extends StatelessWidget {
  final LocalInvoice invoice;
  final DateFormat dateFormat;
  final VoidCallback onTap;
  final VoidCallback onPrint;

  const _InvoiceCard({
    required this.invoice,
    required this.dateFormat,
    required this.onTap,
    required this.onPrint,
  });

  @override
  Widget build(BuildContext context) {
    final bool pending = invoice.isPending;
    return Material(
      color: _C.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _C.border),
          ),
          child: Row(children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Text(
                      invoice.printedNumber,
                      style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: _C.text),
                    ),
                    const SizedBox(width: 8),
                    _badge(pending),
                  ]),
                  const SizedBox(height: 4),
                  Text(
                    '${invoice.customerName} · ${dateFormat.format(CompanyTime.of(invoice.createdAt))}',
                    style: const TextStyle(
                        fontSize: 11.5, color: _C.textSecondary),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${invoice.total.toStringAsFixed(2)} ج.م · '
                    '${invoice.items.length} صنف',
                    style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: _C.primaryDark),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onPrint,
              icon: const Icon(Icons.print_outlined),
              color: _C.primary,
              tooltip: 'طباعة',
            ),
          ]),
        ),
      ),
    );
  }

  Widget _badge(bool pending) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: pending ? _C.warningLight : _C.successLight,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        pending ? 'على الجهاز' : 'متزامنة',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: pending ? _C.warning : _C.success,
        ),
      ),
    );
  }
}

class _InvoiceSheet extends StatelessWidget {
  final LocalInvoice invoice;
  final DateFormat dateFormat;
  final VoidCallback onPrint;

  const _InvoiceSheet({
    required this.invoice,
    required this.dateFormat,
    required this.onPrint,
  });

  @override
  Widget build(BuildContext context) {
    final bool pending = invoice.isPending;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('فاتورة ${invoice.printedNumber}',
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(
                      pending
                          ? 'لسه في الطابور — المرجع المحلي: ${invoice.localRef}'
                          : 'متزامنة — الرقم الرسمي: ${invoice.invoiceNumber ?? 'لسه مش معروف'}',
                      style: const TextStyle(
                          fontSize: 11.5, color: _C.textSecondary),
                    ),
                  ],
                ),
              ),
            ]),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _C.bg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _C.border),
              ),
              child: Column(children: [
                for (final SaleItemLine line in invoice.items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(children: [
                      Expanded(
                        child: Text(
                          line.productName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                      Text(
                        '${line.quantity.toStringAsFixed(line.quantity == line.quantity.roundToDouble() ? 0 : 2)} × '
                        '${line.unitPrice.toStringAsFixed(2)}',
                        style: const TextStyle(
                            fontSize: 11.5, color: _C.textSecondary),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 74,
                        child: Text(
                          line.lineTotal.toStringAsFixed(2),
                          textAlign: TextAlign.left,
                          style: const TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ]),
                  ),
                const Divider(height: 16),
                _row('الإجمالي قبل الخصم', invoice.subtotal),
                if (invoice.discount > 0) _row('الخصم', invoice.discount),
                _row('الصافي', invoice.total, bold: true),
                _row('المدفوع', invoice.paidAmount),
                if (invoice.total - invoice.paidAmount > 0.001)
                  _row('المتبقي', invoice.total - invoice.paidAmount),
              ]),
            ),
            const SizedBox(height: 6),
            Text(
              dateFormat.format(CompanyTime.of(invoice.createdAt)),
              style: const TextStyle(fontSize: 11, color: _C.textSecondary),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    onPrint();
                  },
                  icon: const Icon(Icons.print, size: 20),
                  label: const Text('إعادة طباعة',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    backgroundColor: _C.primary,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24)),
                  ),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, double value, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(
            child: Text(label,
                style: TextStyle(
                    fontSize: 12,
                    color: _C.textSecondary,
                    fontWeight: bold ? FontWeight.w700 : FontWeight.w500)),
          ),
          Text('${value.toStringAsFixed(2)} ج.م',
              style: TextStyle(
                  fontSize: bold ? 14 : 12.5,
                  fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                  color: bold ? _C.primaryDark : _C.text)),
        ]),
      );
}
