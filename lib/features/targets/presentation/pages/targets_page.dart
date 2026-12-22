import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_theme.dart';
import 'package:hesabi_sales_rep/core/ui/app_empty_view.dart';
import 'package:hesabi_sales_rep/core/ui/screen_header.dart';

import '../../../../core/local/presentation/offline_note.dart';
import '../../../../core/local/snapshot_cache.dart';
import '../../data/targets_repository.dart';
import '../../domain/targets_models.dart';
import '../../../../core/errors/user_message.dart';

class TargetsPage extends StatefulWidget {
  final String companyId;
  final String salesRepId;

  /// اختبارات/معاينات بس: مستودع بيرد بدل العميل الحي.
  final TargetsRepository? repository;

  const TargetsPage({
    super.key,
    required this.companyId,
    required this.salesRepId,
    this.repository,
  });

  @override
  State<TargetsPage> createState() => _TargetsPageState();
}

class _TargetsPageState extends State<TargetsPage>
    with SingleTickerProviderStateMixin {
  late final TargetsRepository _repo;
  late final TabController _tab;
  bool _loading = true;
  String? _error;
  RepTargetInfo? _data;

  /// آخر تحديث، ولو البيانات من نسخة الجهاز الشاشة بتقول.
  DateTime? _savedAt;
  bool _fromCache = false;

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? TargetsRepository(Supabase.instance.client);
    _tab = TabController(length: 3, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final CachedResult<RepTargetInfo?> loaded = await _repo.load(
        companyId: widget.companyId,
        salesRepId: widget.salesRepId,
      );
      if (!mounted) return;
      setState(() {
        _data = loaded.data;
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
            _buildHeader(),
            if (_fromCache) OfflineSnapshotNote(savedAt: _savedAt),
            if (!_loading && _error == null && _data != null)
              _buildTabBar(),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return ScreenHeader(
      title: 'الأهداف والعمولات',
      flat: true,
      onBell: () => context.push('/notifications',
          extra: <String, dynamic>{'companyId': widget.companyId}),
      actions: <ScreenAction>[
        ScreenAction('تحديث', _load),
      ],
    );
  }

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
          Tab(text: 'الهدف'),
          Tab(text: 'العمولة'),
          Tab(text: 'الأداء'),
        ],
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
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.error_outline,
                  size: 56, color: AppColors.danger),
              const SizedBox(height: AppSpace.l),
              Text(_error!,
                  textAlign: TextAlign.center,
                  style: AppType.body.copyWith(color: AppColors.textSecondary)),
              const SizedBox(height: AppSpace.l),
              TextButton(
                onPressed: _load,
                child: const Text('إعادة المحاولة', style: AppType.label),
              ),
            ],
          ),
        ),
      );
    }
    final d = _data!;
    return TabBarView(
      controller: _tab,
      children: [
        _TargetTab(data: d),
        _CommissionTab(data: d),
        _PerformanceTab(data: d),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Tab 1: Target
// ═══════════════════════════════════════════════════════════════════════════

class _TargetTab extends StatelessWidget {
  final RepTargetInfo data;
  const _TargetTab({required this.data});

  @override
  Widget build(BuildContext context) {
    if (!data.hasTarget) {
      return const AppEmptyView(
        icon: Icons.flag_outlined,
        title: 'لا يوجد هدف محدد',
        message: 'تواصل مع المدير لتعيين هدف شهري',
      );
    }

    return ListView(
      padding: const EdgeInsets.all(AppSpace.l),
      children: <Widget>[
        _circularProgress(),
        const SizedBox(height: AppSpace.xl),
        _targetSummary(),
        const SizedBox(height: AppSpace.l),
        _dailyPace(),
      ],
    );
  }

  Widget _circularProgress() {
    final double pct = data.progressPercent;
    final Color color = data.achieved
        ? AppColors.success
        : pct >= 75
            ? AppColors.primary
            : pct >= 50
                ? AppColors.warning
                : AppColors.danger;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 24),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.sheet),
        border: Border.all(color: AppColors.border, width: 0.5),
      ),
      child: Center(
        child: SizedBox(
          width: 200,
          height: 200,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              CustomPaint(
                size: const Size(200, 200),
                painter: _CircleProgressPainter(
                  progress: data.progress,
                  color: color,
                  bgColor: AppColors.surfaceGray,
                  strokeWidth: 14,
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text('${pct.toStringAsFixed(0)}%',
                      style: AppType.kpiBig.copyWith(color: color)),
                  const SizedBox(height: AppSpace.s),
                  Text(
                    data.achieved ? 'تم تحقيق الهدف 🎉' : 'من الهدف',
                    style: AppType.metaS,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _targetSummary() {
    return Container(
      padding: const EdgeInsets.all(AppSpace.xl),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.border, width: 0.5),
      ),
      child: Column(
        children: <Widget>[
          _row(
            icon: Icons.flag,
            label: 'الهدف الشهري',
            value: _fmt(data.target),
            color: AppColors.primary,
          ),
          const Divider(height: 20, color: AppColors.border),
          _row(
            icon: Icons.trending_up,
            label: 'المحقق',
            value: _fmt(data.currentNetSales),
            color: AppColors.success,
          ),
          const Divider(height: 20, color: AppColors.border),
          _row(
            icon: Icons.hourglass_bottom,
            label: 'المتبقي',
            value: _fmt(data.remaining),
            color: data.remaining > 0 ? AppColors.warning : AppColors.success,
          ),
        ],
      ),
    );
  }

  Widget _dailyPace() {
    return Container(
      padding: const EdgeInsets.all(AppSpace.xl),
      decoration: BoxDecoration(
        color: AppColors.brandSurface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.primary, width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.speed, color: AppColors.primary, size: 20),
              const SizedBox(width: AppSpace.m),
              Text('الوتيرة المطلوبة',
                  style: AppType.label.copyWith(color: AppColors.primaryDark)),
            ],
          ),
          const SizedBox(height: AppSpace.m),
          _row(
            icon: Icons.calendar_today,
            label: 'أيام متبقية',
            value: '${data.daysRemaining} يوم',
            color: AppColors.text,
          ),
          const SizedBox(height: AppSpace.m),
          _row(
            icon: Icons.trending_flat,
            label: 'معدل يومي مطلوب',
            value: _fmt(data.dailyTarget),
            color: AppColors.warning,
          ),
        ],
      ),
    );
  }

  Widget _row({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Row(
      children: <Widget>[
        Icon(icon, size: 16, color: AppColors.textSecondary),
        const SizedBox(width: AppSpace.m),
        Expanded(
          child: Text(label, style: AppType.metaS),
        ),
        Text(value, style: AppType.card.copyWith(color: color)),
      ],
    );
  }
}

class _CircleProgressPainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color bgColor;
  final double strokeWidth;

  _CircleProgressPainter({
    required this.progress,
    required this.color,
    required this.bgColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2;

    final bgPaint = Paint()
      ..color = bgColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final fgPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, bgPaint);

    final sweep = 2 * math.pi * progress.clamp(0.0, 1.0);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      sweep,
      false,
      fgPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _CircleProgressPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

// ═══════════════════════════════════════════════════════════════════════════
// Tab 2: Commission
// ═══════════════════════════════════════════════════════════════════════════

class _CommissionTab extends StatelessWidget {
  final RepTargetInfo data;
  const _CommissionTab({required this.data});

  @override
  Widget build(BuildContext context) {
    final bool hasCommission = data.commissionRate > 0;
    final double commission = data.commissionAmount;

    return ListView(
      padding: const EdgeInsets.all(AppSpace.l),
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(AppSpace.xl),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: <Color>[AppColors.success, AppColors.successDark],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(AppRadius.sheet),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Icon(Icons.payments, color: Colors.white, size: 22),
                  const SizedBox(width: AppSpace.m),
                  Text('عمولتي هذا الشهر',
                      style: AppType.label.copyWith(color: Colors.white)),
                ],
              ),
              const SizedBox(height: AppSpace.l),
              Text(_fmt(commission),
                  style: AppType.kpiBig.copyWith(color: Colors.white)),
              const SizedBox(height: AppSpace.s),
              Text(
                hasCommission
                    ? 'صافي ${_fmt(data.currentNetSales)} × '
                        '\u202A${data.commissionRate.toStringAsFixed(2)}%\u202C'
                    : 'لم يتم تحديد نسبة عمولة',
                style: AppType.metaS.copyWith(
                    color: Colors.white.withOpacity(0.85)),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.xl),
        const Text('تفصيل الحساب', style: AppType.card),
        const SizedBox(height: AppSpace.m),
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: AppColors.border, width: 0.5),
          ),
          child: Column(
            children: <Widget>[
              _row(Icons.receipt_long, 'إجمالي المبيعات',
                  _fmt(data.currentGrossSales), AppColors.success),
              const Divider(height: 1, color: AppColors.border),
              // عزل LTR للسالب: من غيره الإشارة بتطلع في آخر الرقم.
              _row(Icons.assignment_return, 'المرتجعات',
                  '\u202A- ${_fmt(data.currentReturns)}\u202C', AppColors.danger),
              const Divider(height: 1, color: AppColors.border),
              _row(Icons.trending_flat, 'صافي المبيعات',
                  _fmt(data.currentNetSales), AppColors.primary,
                  highlight: true),
              const Divider(height: 1, color: AppColors.border),
              _row(Icons.percent, 'نسبة العمولة',
                  hasCommission
                      ? '${data.commissionRate.toStringAsFixed(2)}%'
                      : '—',
                  AppColors.textSecondary),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.xl),
        Container(
          padding: const EdgeInsets.all(AppSpace.l),
          decoration: BoxDecoration(
            color: AppColors.warningLight,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: AppColors.warningBorder, width: 0.5),
          ),
          child: Row(
            children: <Widget>[
              const Icon(Icons.info_outline,
                  color: AppColors.warning, size: 20),
              const SizedBox(width: AppSpace.m),
              Expanded(
                child: Text(
                  'العمولة تقديرية بناءً على صافي المبيعات. الأرقام النهائية تُعتمد من الإدارة.',
                  style: AppType.metaS.copyWith(color: AppColors.warningDeep),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _row(IconData icon, String label, String value, Color color,
      {bool highlight = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.l, vertical: AppSpace.l),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 18, color: color),
          const SizedBox(width: AppSpace.m),
          Expanded(
            child: Text(
              label,
              style: highlight
                  ? AppType.body.copyWith(fontWeight: FontWeight.w800)
                  : AppType.body,
            ),
          ),
          Text(value, style: AppType.card.copyWith(color: color)),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Tab 3: Performance
// ═══════════════════════════════════════════════════════════════════════════

class _PerformanceTab extends StatelessWidget {
  final RepTargetInfo data;
  const _PerformanceTab({required this.data});

  @override
  Widget build(BuildContext context) {
    if (data.monthlyHistory.isEmpty) {
      return const AppEmptyView(
        icon: Icons.bar_chart_outlined,
        title: 'لا توجد بيانات',
        message: 'لم تُسجَّل أي مبيعات بعد',
      );
    }
    return ListView(
      padding: const EdgeInsets.all(AppSpace.l),
      children: <Widget>[
        const Text('آخر 6 شهور', style: AppType.card),
        const SizedBox(height: AppSpace.m),
        ...data.monthlyHistory.map(_monthlyCard),
      ],
    );
  }

  Widget _monthlyCard(MonthlyPerformance m) {
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpace.m),
      padding: const EdgeInsets.all(AppSpace.l),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.border, width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.m, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.brandSurface,
                  borderRadius: BorderRadius.circular(AppSpace.m),
                ),
                child: Text(m.monthLabel,
                    style: AppType.metaS.copyWith(
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryDark)),
              ),
              const Spacer(),
              Text('${m.invoices} فاتورة', style: AppType.metaS),
            ],
          ),
          const SizedBox(height: AppSpace.m),
          Row(
            children: <Widget>[
              Expanded(
                child: _miniStat('صافي', _fmt(m.netSales), AppColors.primary),
              ),
              const SizedBox(width: AppSpace.m),
              Expanded(
                child: _miniStat('مرتجعات', _fmt(m.returns), AppColors.danger),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniStat(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.m, vertical: AppSpace.m),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(AppSpace.m),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(label, style: AppType.metaS.copyWith(color: color)),
          Text(value, style: AppType.label.copyWith(color: color)),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Shared
// ═══════════════════════════════════════════════════════════════════════════

String _fmt(double v) {
  final f = NumberFormat('#,##0.00', 'en');
  return '${f.format(v)} ج.م';
}
