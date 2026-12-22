import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';

import '../../../../core/local/snapshot_cache.dart';
import '../../data/collections_repository.dart';
import '../../domain/collection_models.dart';
import '../../../shifts/presentation/shift_sheets.dart';
import '../../../../core/errors/user_message.dart';

class NewPaymentSheet extends StatefulWidget {
  final String companyId;
  final CollectionsRepository repo;

  /// العميل اللي الشيت اتفتح من أجله (زيارة أو عميل محدد).
  final String? initialCustomerId;

  const NewPaymentSheet({
    super.key,
    required this.companyId,
    required this.repo,
    this.initialCustomerId,
  });

  @override
  State<NewPaymentSheet> createState() => _NewPaymentSheetState();
}

class _NewPaymentSheetState extends State<NewPaymentSheet> {
  final _searchCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _referenceCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  bool _loadingCustomers = true;
  String? _customersError;
  List<CollectionCustomer> _customers = const [];

  CollectionCustomer? _selectedCustomer;

  bool _loadingInvoices = false;
  List<CustomerInvoice> _invoices = const [];

  String _method = 'cash';
  bool _saving = false;

  /// رسالة الخطأ بتتعرض **جوه الشيت**. الـSnackBar بيتحط تحت الشيت
  /// (المودال بيغطيه)، فالمستخدم كان بيضغط «حفظ الدفعة» ومايشوفش حاجة.
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadCustomers();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _amountCtrl.dispose();
    _referenceCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCustomers() async {
    setState(() {
      _loadingCustomers = true;
      _customersError = null;
    });
    try {
      final list = await widget.repo.searchCustomers(
        companyId: widget.companyId,
        query: _searchCtrl.text,
      );
      if (!mounted) return;
      setState(() {
        _customers = list;
        _loadingCustomers = false;
      });
      final String? initialId = widget.initialCustomerId;
      if (initialId != null && _selectedCustomer == null) {
        for (final CollectionCustomer c in _customers) {
          if (c.id == initialId) {
            await _selectCustomer(c);
            break;
          }
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _customersError = userMessage(e);
        _loadingCustomers = false;
      });
    }
  }

  Future<void> _selectCustomer(CollectionCustomer c) async {
    setState(() {
      _selectedCustomer = c;
      _loadingInvoices = true;
      _invoices = const [];
    });
    try {
      final CachedResult<List<CustomerInvoice>> loaded =
          await widget.repo.getCustomerInvoices(
        companyId: widget.companyId,
        customerId: c.id,
        limit: 10,
      );
      if (!mounted) return;
      setState(() {
        _invoices = loaded.data;
        _loadingInvoices = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _invoices = const [];
        _loadingInvoices = false;
      });
      _snack('تعذر تحميل الفواتير: ${userMessage(e)}', isError: true);
    }
  }

  Future<void> _save() async {
    final cust = _selectedCustomer;
    if (cust == null) {
      _fail('اختر العميل أولاً');
      return;
    }
    final amount = double.tryParse(_amountCtrl.text.replaceAll(',', '').trim());
    if (amount == null || amount <= 0) {
      _fail('أدخل مبلغاً صحيحاً أكبر من صفر');
      return;
    }
    // رصيد بالسالب = العميل له فلوس، مش عليه. تحصيل «مبلغ أكبر من الرصيد»
    // هنا كان بيرفض كل مبلغ من غير ما يقول السبب الحقيقي.
    if (cust.balance <= 0.001) {
      _fail('مفيش مديونية على ${cust.name} (${balanceLabel(cust.balance)}). '
          'مفيش مبلغ يتحصّل.');
      return;
    }
    if (amount > cust.balance + 0.001) {
      _fail('المبلغ أكبر من المستحق على العميل (${_fmt(cust.balance)})');
      return;
    }

    // بوابة الوردية: التحصيل النقدي كاش في الإيد، فلازم وردية مفتوحة.
    if (_method == 'cash') {
      final bool allowed =
          await ensureShiftOpen(context, companyId: widget.companyId);
      if (!allowed) return;
      if (!mounted) return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final PaymentCreationResult result = await widget.repo.createPayment(
        companyId: widget.companyId,
        customerId: cust.id,
        amount: amount,
        method: _method,
        reference: _referenceCtrl.text,
        notes: _notesCtrl.text,
      );
      if (!mounted) return;
      if (result.isPending) {
        _snack('الدفعة اتحفظت على الجهاز وهتتبعت أول ما النت يرجع.');
      }
      Navigator.of(context).pop(result);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _snack('فشل الحفظ: ${userMessage(e)}', isError: true);
    }
  }

  /// خطأ بيتعرض جوه الشيت — مش SnackBar تحت المودال.
  void _fail(String msg) {
    setState(() => _error = msg);
  }

  void _snack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? AppColors.danger : AppColors.primary,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      // Material مش Container ملوّن: ListTile بيرسم خلفيته وripple على أقرب
      // Material، ولما يكون فيه DecoratedBox ملوّن بينهم الـripple بيختفي
      // (وفلاتر بترمي assertion في الديبج).
      child: Material(
        color: AppColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _handle(),
              _title(),
              const Divider(height: 1, color: AppColors.border),
              Flexible(child: _body()),
              const Divider(height: 1, color: AppColors.border),
              _footer(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _handle() => Container(
        margin: const EdgeInsets.only(top: 10, bottom: 4),
        width: 42,
        height: 4,
        decoration: BoxDecoration(
          color: AppColors.border,
          borderRadius: BorderRadius.circular(4),
        ),
      );

  Widget _title() {
    final canPop = _selectedCustomer == null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
      child: Row(
        children: [
          if (!canPop)
            IconButton(
              onPressed: () => setState(() {
                _selectedCustomer = null;
                _invoices = const [];
                _amountCtrl.clear();
              }),
              icon: const Icon(Icons.arrow_back, color: AppColors.text),
            )
          else
            const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'تسجيل دفعة',
              style: TextStyle(
                  fontSize: AppFontSize.s18, fontWeight: FontWeight.w800),
            ),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.close, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _body() {
    if (_selectedCustomer == null) return _customerPicker();
    return _paymentForm();
  }

  // ── Step 1: pick customer ─────────────────────────────────────────────
  Widget _customerPicker() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            controller: _searchCtrl,
            decoration: InputDecoration(
              hintText: 'ابحث باسم العميل أو الهاتف',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: AppColors.surfaceGray,
              contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12, vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
            onChanged: (_) => _loadCustomers(),
          ),
        ),
        if (_loadingCustomers)
          const Padding(
            padding: EdgeInsets.all(24),
            child: CircularProgressIndicator(color: AppColors.primary),
          )
        else if (_customersError != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              _customersError!,
              style: const TextStyle(color: AppColors.danger),
            ),
          )
        else if (_customers.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'لا يوجد عملاء',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          )
        else
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              itemCount: _customers.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final c = _customers[i];
                return ListTile(
                  onTap: () => _selectCustomer(c),
                  title: Text(
                    c.name,
                    style:
                        const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle:
                      c.phone != null ? Text(c.phone!) : null,
                  trailing: Text(
                    balanceLabel(c.balance),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: c.balance > 0 ? AppColors.danger : AppColors.success,
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  // ── Step 2: enter payment ─────────────────────────────────────────────
  Widget _paymentForm() {
    final cust = _selectedCustomer!;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _customerCard(cust),
          const SizedBox(height: 14),
          _label('فواتير العميل السابقة'),
          const SizedBox(height: 6),
          _invoicesBlock(),
          const SizedBox(height: 14),
          _label('المبلغ المحصَّل'),
          const SizedBox(height: 6),
          TextField(
            controller: _amountCtrl,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(
                  RegExp(r'^\d*\.?\d{0,2}')),
            ],
            decoration: InputDecoration(
              hintText: '0.00',
              suffixText: 'ج.م',
              filled: true,
              fillColor: AppColors.surfaceGray,
              contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14, vertical: 14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 14),
          _label('طريقة الدفع'),
          const SizedBox(height: 6),
          _methodChips(),
          const SizedBox(height: 14),
          _label('مرجع (اختياري)'),
          const SizedBox(height: 6),
          TextField(
            controller: _referenceCtrl,
            decoration: _inputDec('رقم التحويل أو الإيصال'),
          ),
          const SizedBox(height: 10),
          _label('ملاحظات (اختياري)'),
          const SizedBox(height: 6),
          TextField(
            controller: _notesCtrl,
            maxLines: 2,
            decoration: _inputDec('ملاحظات إضافية'),
          ),
        ],
      ),
    );
  }

  Widget _customerCard(CollectionCustomer c) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(14),
        border:
            Border.all(color: AppColors.primary.withOpacity(0.35)),
      ),
      child: Row(
        children: [
          const Icon(Icons.person, color: AppColors.primaryDark),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c.name,
                  style: const TextStyle(
                      fontSize: AppFontSize.s15, fontWeight: FontWeight.w800),
                ),
                if (c.phone != null)
                  Text(
                    c.phone!,
                    style: const TextStyle(
                        fontSize: AppFontSize.s12, color: AppColors.textSecondary),
                  ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                c.balance > 0 ? 'الرصيد المستحق' : 'رصيد العميل',
                style: const TextStyle(
                    fontSize: AppFontSize.s11, color: AppColors.textSecondary),
              ),
              Text(
                balanceLabel(c.balance),
                style: TextStyle(
                    fontSize: AppFontSize.s15,
                    fontWeight: FontWeight.w800,
                    color: c.balance > 0
                        ? AppColors.danger
                        : AppColors.success),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _invoicesBlock() {
    if (_loadingInvoices) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
                strokeWidth: 2, color: AppColors.primary),
          ),
        ),
      );
    }
    if (_invoices.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surfaceGray,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Text(
          'لا توجد فواتير سابقة',
          style: TextStyle(fontSize: AppFontSize.s13, color: AppColors.textSecondary),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final inv in _invoices.take(5))
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '#${inv.invoiceNumber}',
                        style: const TextStyle(
                            fontSize: AppFontSize.s13,
                            fontWeight: FontWeight.w700),
                      ),
                      Text(
                        _fmtDate(inv.saleDate),
                        style: const TextStyle(
                            fontSize: AppFontSize.s11,
                            color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      _fmt(inv.total),
                      style: const TextStyle(
                          fontSize: AppFontSize.s14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text),
                    ),
                    if (!inv.fullyPaidAtSale)
                      Text(
                        'مدفوع مقدم: ${_fmt(inv.paidAtSale)}',
                        style: const TextStyle(
                            fontSize: AppFontSize.s10,
                            color: AppColors.textSecondary),
                      ),
                  ],
                ),
              ],
            ),
          ),
        if (_invoices.length > 5)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '+ ${_invoices.length - 5} فاتورة أخرى',
              style: const TextStyle(
                  fontSize: AppFontSize.s12, color: AppColors.textSecondary),
            ),
          ),
      ],
    );
  }

  Widget _methodChips() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: kPaymentMethods.map((m) {
        final selected = _method == m;
        return ChoiceChip(
          label: Text(methodLabelOf(m)),
          selected: selected,
          onSelected: (_) => setState(() => _method = m),
          selectedColor: AppColors.primaryLight,
          labelStyle: TextStyle(
            color: selected ? AppColors.primaryDark : AppColors.text,
            fontWeight:
                selected ? FontWeight.w700 : FontWeight.w500,
          ),
          side: BorderSide(
              color: selected ? AppColors.primary : AppColors.border),
          backgroundColor: Colors.white,
        );
      }).toList(),
    );
  }

  Widget _footer() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (_error != null) ...<Widget>[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.dangerSurface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.danger.withOpacity(0.35)),
              ),
              child: Row(
                children: <Widget>[
                  const Icon(Icons.error_outline,
                      size: 16, color: AppColors.danger),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        fontSize: AppFontSize.s12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.danger,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          SizedBox(
        width: double.infinity,
        height: 52,
        child: ElevatedButton(
          onPressed:
              (_selectedCustomer == null || _saving) ? null : _save,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
            ),
            elevation: 0,
          ),
          child: _saving
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                      strokeWidth: 2.4, color: Colors.white),
                )
              : Text(
                  _selectedCustomer == null
                      ? 'اختر عميلاً'
                      : 'حفظ الدفعة',
                  style: const TextStyle(
                      fontSize: AppFontSize.s15, fontWeight: FontWeight.w800),
                ),
        ),
          ),
        ],
      ),
    );
  }

  Widget _label(String text) => Text(
        text,
        style: const TextStyle(
            fontSize: AppFontSize.s13, fontWeight: FontWeight.w700),
      );

  InputDecoration _inputDec(String hint) => InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: AppColors.surfaceGray,
        contentPadding: const EdgeInsets.symmetric(
            horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      );
}

// ─── Helpers ────────────────────────────────────────────────────────────────

String _fmt(double v) {
  final f = NumberFormat('#,##0.00', 'en');
  return '${f.format(v)} ج.م';
}

String _fmtDate(DateTime d) =>
    DateFormat('yyyy/MM/dd', 'en').format(d);

/// رصيد العميل بالكلام بدل الإشارة: الموجب «عليه»، والسالب «له».
/// «-270.00» جنب رقم أحمر مش بتقول إن العميل له فلوس.
String balanceLabel(double balance) {
  if (balance > 0.005) return _fmt(balance);
  if (balance < -0.005) return 'له ${_fmt(balance.abs())}';
  return 'مسدد';
}
