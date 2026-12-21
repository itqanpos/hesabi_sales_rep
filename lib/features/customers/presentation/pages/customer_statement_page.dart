import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';          // ⬅️ السطر المضاف
import 'package:printing/printing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';
import '../../../../core/time/company_time.dart';

import '../../../sales/data/invoice_settings_repository.dart';
import '../../data/customers_repository.dart';
import '../../domain/customer_models.dart';
import '../widgets/statement_pdf_builder.dart';
import '../../../../core/errors/user_message.dart';

class CustomerStatementPage extends StatefulWidget {
  final String companyId;
  final String customerId;
  final String customerName;
  final String? customerPhone;
  final double customerBalance;

  const CustomerStatementPage({
    super.key,
    required this.companyId,
    required this.customerId,
    required this.customerName,
    this.customerPhone,
    required this.customerBalance,
  });

  @override
  State<CustomerStatementPage> createState() => _CustomerStatementPageState();
}

enum _Filter { today, week, month, all }

class _CustomerStatementPageState extends State<CustomerStatementPage> {
  late final CustomersRepository _repo;
  _Filter _filter = _Filter.month;
  bool _loading = true;
  String? _error;
  List<StatementEntry> _entries = const [];

  // Printing context
  String _companyName = 'شركة';
  String _branchName = 'الفرع الرئيسي';
  String _companyPhone = '';
  InvoiceSettings _settings = InvoiceSettings.defaults();

  @override
  void initState() {
    super.initState();
    _repo = CustomersRepository(Supabase.instance.client);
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

          final settingsRepo = InvoiceSettingsRepository(client);
          _settings = await settingsRepo.loadEffective(companyId);
        }
      }
      if (mounted) setState(() {});
    } catch (_) {}
  }

  (DateTime?, DateTime?) _range() {
    final now = DateTime.now();
    switch (_filter) {
      case _Filter.today:
        return (DateTime(now.year, now.month, now.day), null);
      case _Filter.week:
        return (now.subtract(const Duration(days: 6)), null);
      case _Filter.month:
        return (DateTime(now.year, now.month, 1), null);
      case _Filter.all:
        return (null, null);
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final (from, to) = _range();
      final entries = await _repo.getStatement(
        companyId: widget.companyId,
        customerId: widget.customerId,
        from: from,
        to: to,
      );
      if (!mounted) return;
      setState(() {
        _entries = entries.reversed.toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = userMessage(e);
        _loading = false;
      });
    }
  }

  Future<void> _printStatement() async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          const Center(child: CircularProgressIndicator(color: AppColors.primary)),
    );

    try {
      final bytes = await StatementPdfBuilder.build(
        customerName: widget.customerName,
        customerPhone: widget.customerPhone,
        currentBalance: widget.customerBalance,
        entries: _entries,
        companyName: _companyName,
        branchName: _branchName,
        companyPhone: _companyPhone,
        settings: _settings,
      );
      if (!mounted) return;
      Navigator.of(context).pop();

      await Printing.layoutPdf(
        onLayout: (_) => bytes,
        name: 'Statement_${widget.customerName}',
      );
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('فشل الطباعة: ${userMessage(e)}'), backgroundColor: AppColors.danger),
      );
    }
  }

  double get _debitTotal => _entries
      .where((e) => e.isSale && !e.isCancelled)
      .fold(0.0, (s, e) => s + e.balanceEffect);

  double get _creditTotal =>
      _entries.where((e) => e.isPayment).fold(0.0, (s, e) => s + e.amount);

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          title: const Text('كشف حساب',
              style: TextStyle(fontWeight: FontWeight.bold)),
          actions: [
            IconButton(
              icon: const Icon(Icons.print),
              onPressed: _loading || _entries.isEmpty ? null : _printStatement,
              tooltip: 'طباعة كشف الحساب',
            ),
          ],
        ),
        body: Column(
          children: [
            _Header(
              name: widget.customerName,
              phone: widget.customerPhone,
              balance: widget.customerBalance,
            ),
            _FilterStrip(
              current: _filter,
              onChanged: (f) {
                setState(() => _filter = f);
                _load();
              },
            ),
            _SummaryStrip(
              debit: _debitTotal,
              credit: _creditTotal,
              count: _entries.length,
            ),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
          child: CircularProgressIndicator(color: AppColors.primary));
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: AppColors.danger),
              const SizedBox(height: 12),
              Text(_error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: AppColors.textSecondary, fontSize: AppFontSize.s13)),
              const SizedBox(height: 12),
              ElevatedButton(
                  onPressed: _load, child: const Text('إعادة المحاولة')),
            ],
          ),
        ),
      );
    }
    if (_entries.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.receipt_long_outlined,
                  size: 56, color: AppColors.textSecondary),
              SizedBox(height: 12),
              Text('لا توجد حركات في هذه الفترة',
                  style:
                      TextStyle(color: AppColors.textSecondary, fontSize: AppFontSize.s15)),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: _entries.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, i) => _EntryTile(entry: _entries[i]),
      ),
    );
  }
}

// ─── Header ─────────────────────────────────────────────────────────────────
class _Header extends StatelessWidget {
  final String name;
  final String? phone;
  final double balance;
  const _Header({required this.name, this.phone, required this.balance});

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final hasDebt = balance > 0.001;
    final hasCredit = balance < -0.001;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(20, top + 16, 20, 20),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.primary, AppColors.primaryDark],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back, color: Colors.white),
              ),
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: AppFontSize.s20,
                      fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          if (phone != null && phone!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Text(phone!,
                  style: const TextStyle(
                      color: Colors.white70, fontSize: AppFontSize.s13)),
            ),
          ],
          const SizedBox(height: 14),
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.18),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  hasDebt
                      ? 'الرصيد المدين'
                      : hasCredit
                          ? 'رصيد دائن'
                          : 'مسدَّد',
                  style: const TextStyle(
                      color: Colors.white70, fontSize: AppFontSize.s12),
                ),
                const SizedBox(width: 10),
                Text(
                  fmtMoney(balance.abs()),
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: AppFontSize.s18,
                      fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Filter ─────────────────────────────────────────────────────────────────
class _FilterStrip extends StatelessWidget {
  final _Filter current;
  final ValueChanged<_Filter> onChanged;
  const _FilterStrip({required this.current, required this.onChanged});

  static const _labels = {
    _Filter.today: 'اليوم',
    _Filter.week: 'الأسبوع',
    _Filter.month: 'الشهر',
    _Filter.all: 'الكل',
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: _Filter.values.map((f) {
            final selected = f == current;
            return Padding(
              padding: const EdgeInsets.only(left: 8),
              child: ChoiceChip(
                label: Text(_labels[f]!),
                selected: selected,
                onSelected: (_) => onChanged(f),
                selectedColor: AppColors.primaryLight,
                labelStyle: TextStyle(
                  color: selected ? AppColors.primaryDark : AppColors.text,
                  fontWeight:
                      selected ? FontWeight.w700 : FontWeight.w500,
                ),
                side: BorderSide(
                    color: selected ? AppColors.primary : AppColors.border),
                backgroundColor: Colors.white,
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}

// ─── Summary ────────────────────────────────────────────────────────────────
class _SummaryStrip extends StatelessWidget {
  final double debit;
  final double credit;
  final int count;
  const _SummaryStrip({
    required this.debit,
    required this.credit,
    required this.count,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: _SumItem(
              label: 'مدين (فواتير)',
              value: fmtMoney(debit),
              color: AppColors.danger,
            ),
          ),
          Container(width: 1, height: 32, color: AppColors.border),
          Expanded(
            child: _SumItem(
              label: 'دائن (دفعات)',
              value: fmtMoney(credit),
              color: AppColors.success,
            ),
          ),
          Container(width: 1, height: 32, color: AppColors.border),
          Expanded(
            child: _SumItem(
              label: 'حركات',
              value: '$count',
              color: AppColors.text,
            ),
          ),
        ],
      ),
    );
  }
}

class _SumItem extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _SumItem({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(label,
            style:
                const TextStyle(fontSize: AppFontSize.s11, color: AppColors.textSecondary)),
        const SizedBox(height: 4),
        Text(value,
            style: TextStyle(
                fontSize: AppFontSize.s14,
                fontWeight: FontWeight.w800,
                color: color)),
      ],
    );
  }
}

// ─── Entry tile ─────────────────────────────────────────────────────────────
class _EntryTile extends StatelessWidget {
  final StatementEntry entry;
  const _EntryTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: entry.isSale ? AppColors.dangerLight : AppColors.successLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  entry.isSale ? Icons.receipt_long : Icons.payments,
                  color: entry.isSale ? AppColors.danger : AppColors.success,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.isSale
                          ? 'فاتورة #${entry.refNumber ?? '—'}'
                          : 'دفعة ${entry.methodLabel}',
                      style: const TextStyle(
                          fontSize: AppFontSize.s14, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      fmtDateTime(entry.date),
                      style: const TextStyle(
                          fontSize: AppFontSize.s11, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                entry.isSale
                    ? fmtMoney(entry.amount)
                    : '- ${fmtMoney(entry.amount)}',
                style: TextStyle(
                    fontSize: AppFontSize.s15,
                    fontWeight: FontWeight.w800,
                    color: entry.isSale ? AppColors.danger : AppColors.success),
              ),
            ],
          ),
          if (entry.isSale && entry.paidAmount != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _MiniStat(
                    label: 'مدفوع',
                    value: fmtMoney(entry.paidAmount!),
                    color: AppColors.success,
                  ),
                ),
                Expanded(
                  child: _MiniStat(
                    label: 'متبقي',
                    value: fmtMoney(entry.remaining ?? 0),
                    color: AppColors.warning,
                  ),
                ),
              ],
            ),
          ],
          if (entry.notes != null && entry.notes!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.surfaceGray,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                entry.notes!,
                style: const TextStyle(
                    fontSize: AppFontSize.s12, color: AppColors.textSecondary),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _MiniStat({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: AppFontSize.s11,
                  color: color,
                  fontWeight: FontWeight.w600)),
          Text(value,
              style: TextStyle(
                  fontSize: AppFontSize.s12,
                  color: color,
                  fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

// ─── Helpers ────────────────────────────────────────────────────────────────
String fmtMoney(double v) {
  final f = NumberFormat('#,##0.00', 'en');
  return '${f.format(v)} ج.م';
}

String fmtDate(DateTime d) => DateFormat('yyyy/MM/dd', 'en').format(CompanyTime.of(d));
String fmtDateTime(DateTime d) =>
    DateFormat('yyyy/MM/dd HH:mm', 'en').format(CompanyTime.of(d));
