import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/ui/app_empty_view.dart';
import 'package:hesabi_sales_rep/core/ui/app_filter_chip.dart';
import 'package:hesabi_sales_rep/core/ui/screen_header.dart';
import 'package:hesabi_sales_rep/core/theme/app_theme.dart';

import '../../../../core/local/presentation/offline_note.dart';
import '../../../../core/local/snapshot_cache.dart';
import '../../data/reports_repository.dart';
import '../../domain/report_models.dart';
import '../../../../core/errors/user_message.dart';

class ReportsPage extends StatefulWidget {
  final String companyId;
  final String salesRepId;
  const ReportsPage({
    super.key,
    required this.companyId,
    required this.salesRepId,
  });

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

enum _Period { today, week, month, year }

class _ReportsPageState extends State<ReportsPage>
    with SingleTickerProviderStateMixin {
  late final ReportsRepository _repo;
  late final TabController _tab;
  _Period _period = _Period.month;
  bool _loading = true;
  String? _error;
  RepReport? _report;

  /// آخر تحديث، ولو البيانات من نسخة الجهاز الشاشة بتقول.
  DateTime? _savedAt;
  bool _fromCache = false;

  @override
  void initState() {
    super.initState();
    _repo = ReportsRepository(Supabase.instance.client);
    _tab = TabController(length: 4, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  (DateTime, DateTime) _range() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (_period) {
      case _Period.today:
        return (today, today);
      case _Period.week:
        return (today.subtract(const Duration(days: 6)), today);
      case _Period.month:
        return (DateTime(now.year, now.month, 1), today);
      case _Period.year:
        return (DateTime(now.year, 1, 1), today);
    }
  }

  String _periodLabel(_Period p) => switch (p) {
        _Period.today => 'اليوم',
        _Period.week => 'آخر 7 أيام',
        _Period.month => 'هذا الشهر',
        _Period.year => 'هذا العام',
      };

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final (from, to) = _range();
      final CachedResult<RepReport?> loaded = await _repo.loadReport(
        companyId: widget.companyId,
        salesRepId: widget.salesRepId,
        from: from,
        to: to,
      );
      if (!mounted) return;
      setState(() {
        _report = loaded.data;
        _savedAt = loaded.savedAt;
        _fromCache = loaded.fromCache;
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

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: Column(
          children: [
            if (_fromCache) OfflineSnapshotNote(savedAt: _savedAt),
            _buildHeader(),
            _buildPeriodChips(),
            _buildActionRow(),
            _buildTabBar(),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  // ── Header ─────────────────────────────────────────────────────────────

  Widget _buildHeader() {
    return ScreenHeader(
      title: 'التقارير',
      flat: true,
      onBell: () => context.push('/notifications',
          extra: <String, dynamic>{'companyId': widget.companyId}),
      actions: <ScreenAction>[
        ScreenAction('تحديث', _load),
      ],
    );
  }

  /// صف الإجراء الأساسي — عرض كامل فوق التابات مباشرة.
  Widget _buildActionRow() {
    return Container(
      color: AppColors.surface,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: SizedBox(
        width: double.infinity,
        height: 44,
        child: FilledButton.icon(
          onPressed: _loading ? null : _load,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.card)),
          ),
          icon: const Icon(Icons.refresh, size: 18),
          label: Text('تحديث', style: AppType.body.copyWith(fontWeight: FontWeight.w700)),
        ),
      ),
    );
  }

  // ── Period chips ───────────────────────────────────────────────────────

  Widget _buildPeriodChips() {
    return Container(
      color: AppColors.surface,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: <Widget>[
            for (final _Period p in _Period.values)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: AppFilterChip(
                  label: _periodLabel(p),
                  selected: p == _period,
                  onTap: () {
                    setState(() => _period = p);
                    _load();
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// اختيار الفترة من شيت — إجراء الحالة الفاضية.
  Future<void> _pickPeriod() async {
    final _Period? picked = await showModalBottomSheet<_Period>(
      context: context,
      builder: (BuildContext ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SizedBox(height: AppSpace.m),
            for (final _Period p in _Period.values)
              ListTile(
                title: Text(_periodLabel(p), style: AppType.body),
                trailing: p == _period
                    ? const Icon(Icons.check, color: AppColors.primary)
                    : null,
                onTap: () => Navigator.of(ctx).pop(p),
              ),
            const SizedBox(height: AppSpace.m),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _period = picked);
    _load();
  }

  // ── Tab bar ────────────────────────────────────────────────────────────

  Widget _buildTabBar() {
    return Container(
      color: AppColors.surface,
      child: TabBar(
        controller: _tab,
        labelColor: AppColors.primary,
        unselectedLabelColor: AppColors.textSecondary,
        indicatorColor: AppColors.primary,
        indicatorWeight: 2.5,
        indicatorSize: TabBarIndicatorSize.tab,
        labelStyle: AppType.label,
        unselectedLabelStyle:
            AppType.label.copyWith(color: AppColors.textSecondary),
        tabs: const <Widget>[
          Tab(text: 'عام'),
          Tab(text: 'المبيعات'),
          Tab(text: 'التحصيلات'),
          Tab(text: 'المديونيات'),
        ],
      ),
    );
  }

  // ── Body ───────────────────────────────────────────────────────────────

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: AppColors.primary));
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline,
                  size: 48, color: AppColors.danger),
              const SizedBox(height: 12),
              Text(_error!,
                  textAlign: TextAlign.center,
                  style: AppType.label.copyWith(color: AppColors.textSecondary)),
              const SizedBox(height: 12),
              ElevatedButton(
                  onPressed: _load, child: const Text('إعادة المحاولة')),
            ],
          ),
        ),
      );
    }
    final r = _report!;
    // مفيش أي حركة في الفترة دي: حالة فاضية واحدة بدل أربع تابات فاضية.
    if (r.salesCount == 0 && r.collectionsCount == 0 && r.returnsCount == 0) {
      return AppEmptyView(
        icon: Icons.bar_chart_outlined,
        title: 'مفيش تقارير للفترة دي',
        message: 'جرّب فترة أوسع.',
        action: TextButton(
          onPressed: _pickPeriod,
          child: const Text('تغيير الفترة', style: AppType.label),
        ),
      );
    }
    return TabBarView(
      controller: _tab,
      children: [
        _OverviewTab(report: r),
        _SalesTab(report: r),
        _CollectionsTab(report: r),
        _DebtsTab(report: r),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Tab 1: Overview
// ═══════════════════════════════════════════════════════════════════════════

class _OverviewTab extends StatelessWidget {
  final RepReport report;
  const _OverviewTab({required this.report});

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: () async {},
      child: ListView(
        padding: const EdgeInsets.all(AppSpace.l),
        children: [
          _SummaryCard(
            icon: Icons.trending_up,
            label: 'إجمالي المبيعات',
            value: _fmt(report.salesTotal),
            sub: '${report.salesCount} فاتورة',
            color: AppColors.success,
          ),
          const SizedBox(height: 10),
          _SummaryCard(
            icon: Icons.payments,
            label: 'إجمالي التحصيلات',
            value: _fmt(report.collectionsTotal),
            sub: '${report.collectionsCount} دفعة',
            color: AppColors.warning,
          ),
          const SizedBox(height: 10),
          _SummaryCard(
            icon: Icons.assignment_return,
            label: 'إجمالي المرتجعات',
            value: _fmt(report.returnsTotal),
            sub: '${report.returnsCount} مرتجع',
            color: AppColors.danger,
          ),
          const SizedBox(height: 10),
          _SummaryCard(
            icon: Icons.trending_flat,
            label: 'صافي الأداء',
            value: _fmt(report.netTotal),
            sub: 'المبيعات − المرتجعات',
            color: AppColors.primary,
            highlighted: true,
          ),
          if (report.isEmpty) ...[
            const SizedBox(height: 24),
            _emptyNote('لا توجد بيانات لهذه الفترة'),
          ],
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String sub;
  final Color color;
  final bool highlighted;
  const _SummaryCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.sub,
    required this.color,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
            color: highlighted ? color : AppColors.border, width: 0.5),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              // لون الحالة رجع: بيفرّق بين مبيعات/تحصيلات/مرتجعات — تمييز
              // وظيفي مش زينة. الرقم نفسه بيفضل ink.
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(label,
                    style: AppType.label
                        .copyWith(color: AppColors.textSecondary)),
                const SizedBox(height: 2),
                Text(value, style: AppType.kpi),
                const SizedBox(height: 2),
                Text(sub, style: AppType.metaS),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Tab 2: Sales
// ═══════════════════════════════════════════════════════════════════════════

class _SalesTab extends StatelessWidget {
  final RepReport report;
  const _SalesTab({required this.report});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(AppSpace.l),
      children: [
        const _SectionTitle('المبيعات اليومية'),
        const SizedBox(height: 8),
        if (report.dailySales.isEmpty)
          _emptyNote('لا توجد مبيعات')
        else
          _DailySalesChart(data: report.dailySales),
        const SizedBox(height: 20),
        const _SectionTitle('أفضل المنتجات'),
        const SizedBox(height: 8),
        if (report.topProducts.isEmpty)
          _emptyNote('لا توجد بيانات')
        else
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                for (int i = 0; i < report.topProducts.length; i++) ...[
                  _TopProductRow(
                    index: i + 1,
                    product: report.topProducts[i],
                  ),
                  if (i < report.topProducts.length - 1)
                    const Divider(height: 1, color: AppColors.border),
                ],
              ],
            ),
          ),
        const SizedBox(height: 20),
        const _SectionTitle('أفضل العملاء'),
        const SizedBox(height: 8),
        if (report.topCustomers.isEmpty)
          _emptyNote('لا توجد بيانات')
        else
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                for (int i = 0; i < report.topCustomers.length; i++) ...[
                  _TopCustomerRow(
                    index: i + 1,
                    customer: report.topCustomers[i],
                  ),
                  if (i < report.topCustomers.length - 1)
                    const Divider(height: 1, color: AppColors.border),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _DailySalesChart extends StatelessWidget {
  final List<DailySale> data;
  const _DailySalesChart({required this.data});

  @override
  Widget build(BuildContext context) {
    final maxTotal =
        data.fold<double>(0, (s, d) => d.total > s ? d.total : s);
    final safeMax = maxTotal == 0 ? 1.0 : maxTotal;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: SizedBox(
        height: 160,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: data.map((d) {
            final heightFactor = d.total / safeMax;
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      _fmtShort(d.total),
                      style: AppType.metaS.copyWith(color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 2),
                    Flexible(
                      child: FractionallySizedBox(
                        heightFactor: heightFactor.clamp(0.02, 1.0),
                        child: Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(4)),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      DateFormat('d/M', 'en').format(d.day),
                      style: AppType.metaS.copyWith(color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}

class _TopProductRow extends StatelessWidget {
  final int index;
  final TopProduct product;
  const _TopProductRow({required this.index, required this.product});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: index <= 3
                  ? AppColors.primary.withOpacity(0.15)
                  : AppColors.surfaceGray,
              borderRadius: BorderRadius.circular(6),
            ),
            alignment: Alignment.center,
            child: Text('$index',
                style: AppType.metaS.copyWith(fontWeight: FontWeight.w800, color: index <= 3 ? AppColors.primary : AppColors.textSecondary)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(product.productName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.label.copyWith(fontWeight: FontWeight.w600)),
                Text('${_fmtNum(product.qty)} وحدة',
                    style: AppType.metaS.copyWith(color: AppColors.textSecondary)),
              ],
            ),
          ),
          Text(_fmt(product.total),
              style: AppType.label.copyWith(fontWeight: FontWeight.w800, color: AppColors.success)),
        ],
      ),
    );
  }
}

class _TopCustomerRow extends StatelessWidget {
  final int index;
  final TopCustomer customer;
  const _TopCustomerRow({required this.index, required this.customer});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: index <= 3
                  ? AppColors.primary.withOpacity(0.15)
                  : AppColors.surfaceGray,
              borderRadius: BorderRadius.circular(6),
            ),
            alignment: Alignment.center,
            child: Text('$index',
                style: AppType.metaS.copyWith(fontWeight: FontWeight.w800, color: index <= 3 ? AppColors.primary : AppColors.textSecondary)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(customer.customerName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.label.copyWith(fontWeight: FontWeight.w600)),
                Text('${customer.invoices} فاتورة',
                    style: AppType.metaS.copyWith(color: AppColors.textSecondary)),
              ],
            ),
          ),
          Text(_fmt(customer.total),
              style: AppType.label.copyWith(fontWeight: FontWeight.w800, color: AppColors.primary)),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Tab 3: Collections
// ═══════════════════════════════════════════════════════════════════════════

class _CollectionsTab extends StatelessWidget {
  final RepReport report;
  const _CollectionsTab({required this.report});

  @override
  Widget build(BuildContext context) {
    final total = report.collectionsTotal;
    return ListView(
      padding: const EdgeInsets.all(AppSpace.l),
      children: [
        Container(
          padding: const EdgeInsets.all(AppSpace.l),
          decoration: BoxDecoration(
            color: AppColors.successLight,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.success.withOpacity(0.3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('إجمالي التحصيلات',
                  style: AppType.metaS.copyWith(color: AppColors.textSecondary)),
              const SizedBox(height: 4),
              Text(_fmt(total),
                  style: AppType.kpi.copyWith(fontWeight: FontWeight.w800, color: AppColors.success)),
              Text('${report.collectionsCount} دفعة',
                  style: AppType.metaS.copyWith(color: AppColors.textSecondary)),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const _SectionTitle('التوزيع حسب طريقة الدفع'),
        const SizedBox(height: 8),
        if (report.byMethod.isEmpty)
          _emptyNote('لا توجد دفعات')
        else
          ...report.byMethod.map((m) {
            final pct = total > 0 ? m.total / total : 0.0;
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(m.label,
                            style: AppType.body.copyWith(fontWeight: FontWeight.w700)),
                      ),
                      Text('${(pct * 100).toStringAsFixed(0)}%',
                          style: AppType.metaS.copyWith(fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
                      const SizedBox(width: 8),
                      Text(_fmt(m.total),
                          style: AppType.body.copyWith(fontWeight: FontWeight.w800, color: AppColors.warning)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: pct,
                      minHeight: 6,
                      backgroundColor: AppColors.surfaceGray,
                      valueColor:
                          const AlwaysStoppedAnimation(AppColors.warning),
                    ),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Tab 4: Debts
// ═══════════════════════════════════════════════════════════════════════════

class _DebtsTab extends StatelessWidget {
  final RepReport report;
  const _DebtsTab({required this.report});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(AppSpace.l),
      children: [
        Container(
          padding: const EdgeInsets.all(AppSpace.l),
          decoration: BoxDecoration(
            color: AppColors.dangerLight,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.danger.withOpacity(0.3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('إجمالي المديونيات',
                  style: AppType.metaS.copyWith(color: AppColors.textSecondary)),
              const SizedBox(height: 4),
              Text(_fmt(report.debtsTotal),
                  style: AppType.kpi.copyWith(fontWeight: FontWeight.w800, color: AppColors.danger)),
              Text('${report.debts.length} عميل مدين',
                  style: AppType.metaS.copyWith(color: AppColors.textSecondary)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (report.debts.isEmpty)
          _emptyNote('لا توجد مديونيات 🎉')
        else
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                for (int i = 0; i < report.debts.length; i++) ...[
                  _DebtRow(debt: report.debts[i]),
                  if (i < report.debts.length - 1)
                    const Divider(height: 1, color: AppColors.border),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _DebtRow extends StatelessWidget {
  final DebtCustomer debt;
  const _DebtRow({required this.debt});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.dangerLight,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Text(
              debt.customerName.isNotEmpty
                  ? debt.customerName.substring(0, 1)
                  : '؟',
              style: AppType.card.copyWith(color: AppColors.danger, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(debt.customerName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.label.copyWith(fontWeight: FontWeight.w700)),
                if (debt.phone != null && debt.phone!.isNotEmpty)
                  Text(debt.phone!,
                      style: AppType.metaS.copyWith(color: AppColors.textSecondary)),
              ],
            ),
          ),
          Text(_fmt(debt.balance),
              style: AppType.body.copyWith(fontWeight: FontWeight.w800, color: AppColors.danger)),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Shared widgets
// ═══════════════════════════════════════════════════════════════════════════

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(text,
        style: AppType.body.copyWith(fontWeight: FontWeight.w800, color: AppColors.text));
  }
}

Widget _emptyNote(String text) {
  return Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: AppColors.surfaceGray,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Center(
      child: Text(text,
          style: AppType.label.copyWith(color: AppColors.textSecondary)),
    ),
  );
}

String _fmt(double v) {
  final f = NumberFormat('#,##0.00', 'en');
  return '${f.format(v)} ج.م';
}

String _fmtShort(double v) {
  if (v >= 1000) return '${(v / 1000).toStringAsFixed(1)}k';
  return v.toStringAsFixed(0);
}

String _fmtNum(double v) {
  if (v == v.roundToDouble()) return v.toStringAsFixed(0);
  return v.toStringAsFixed(2);
}

