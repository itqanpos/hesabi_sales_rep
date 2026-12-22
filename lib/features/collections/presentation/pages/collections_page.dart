import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_theme.dart';
import 'package:hesabi_sales_rep/core/ui/app_empty_view.dart';
import 'package:hesabi_sales_rep/core/ui/app_filter_chip.dart';
import 'package:hesabi_sales_rep/core/ui/screen_header.dart';

import '../../../../core/local/snapshot_cache.dart';
import '../../data/collections_repository.dart';
import '../../domain/collection_models.dart';
import '../../../visits/data/visits_repository.dart';
import '../widgets/new_payment_sheet.dart';
import '../../../../core/errors/user_message.dart';

class CollectionsPage extends StatefulWidget {
  final String companyId;
  final String salesRepId;

  /// اختبارات بس: مستودع بيرد بدل العميل الحي.
  final CollectionsRepository? repository;

  /// لو الشاشة اتفتحت من زيارة: الدفعة اللي هتتعمل هتتربط بالزيارة دي.
  final String? visitId;

  /// العميل اللي الزيارة بتاعته، بيتحدد في شيت الدفعة على طول.
  final String? initialCustomerId;

  const CollectionsPage({
    super.key,
    required this.companyId,
    required this.salesRepId,
    this.repository,
    this.visitId,
    this.initialCustomerId,
  });

  @override
  State<CollectionsPage> createState() => _CollectionsPageState();
}

enum _Filter { today, week, month, all }

class _CollectionsPageState extends State<CollectionsPage> {
  late final CollectionsRepository _repo;
  _Filter _filter = _Filter.today;
  bool _loading = true;
  String? _error;
  List<CollectionEntry> _entries = const [];

  /// آخر تحديث، ولو البيانات من نسخة الجهاز الشاشة بتقول.
  DateTime? _savedAt;
  bool _fromCache = false;

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? CollectionsRepository(Supabase.instance.client);
    _load();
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
      final CachedResult<List<CollectionEntry>> result =
          await _repo.listCollections(
        companyId: widget.companyId,
        salesRepId: widget.salesRepId,
        from: from,
        to: to,
      );
      if (!mounted) return;
      setState(() {
        _entries = result.data;
        _savedAt = result.savedAt;
        _fromCache = result.fromCache;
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

  double get _total => _entries.fold(0.0, (s, e) => s + (e.amount));

  Future<void> _openNewPayment() async {
    final PaymentCreationResult? result =
        await showModalBottomSheet<PaymentCreationResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => NewPaymentSheet(
        companyId: widget.companyId,
        repo: _repo,
        initialCustomerId: widget.initialCustomerId,
      ),
    );
    if (result == null) return;

    final String? visitId = widget.visitId;
    if (visitId != null && result.paymentId != null) {
      await _attachVisitPayment(visitId, result.paymentId!);
    }
    await _load();
  }

  /// ربط الإيصال بالزيارة اللي الشاشة اتفتحت منها. best-effort.
  Future<void> _attachVisitPayment(String visitId, String paymentId) async {
    try {
      await VisitsRepository(Supabase.instance.client)
          .attachResult(visitId: visitId, paymentId: paymentId);
    } catch (_) {
      // الربط مش حرج: الإيصال محفوظ، والزيارة مسجلة بنتيجتها.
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
            ScreenHeader(
              title: 'التحصيلات',
              flat: true,
              onBell: () => context.push('/notifications',
                  extra: <String, dynamic>{'companyId': widget.companyId}),
              actions: <ScreenAction>[
                ScreenAction('تحديث', _load),
              ],
            ),
            _TotalsStrip(
              total: _fmtMoney(_total),
              count: '${_entries.length}',
            ),
            _FilterStrip(
              current: _filter,
              onChanged: (f) {
                setState(() => _filter = f);
                _load();
              },
            ),
            ActionRow(
              child: AddActionButton(
                label: 'تسجيل دفعة',
                onPressed: _openNewPayment,
              ),
            ),
            if (_fromCache) _SnapshotNote(savedAt: _savedAt),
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
      return _ErrorView(message: _error!, onRetry: _load);
    }
    if (_entries.isEmpty) {
      return const AppEmptyView(
        icon: Icons.payments_outlined,
        title: 'لا توجد تحصيلات في هذه الفترة',
      );
    }
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(
            AppSpace.xl, AppSpace.m, AppSpace.xl, 24),
        itemCount: _entries.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) => _CollectionTile(entry: _entries[i]),
      ),
    );
  }
}

// ─── Header ─────────────────────────────────────────────────────────────────

/// شريط الإجمالي — نفس كارت الإحصاء الموحّد (زي شاشة الزيارات).
class _TotalsStrip extends StatelessWidget {
  const _TotalsStrip({required this.total, required this.count});

  final String total;
  final String count;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(
          AppSpace.l, AppSpace.m, AppSpace.l, 0),
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.l, vertical: AppSpace.m),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.border, width: 0.5),
      ),
      child: Row(
        children: <Widget>[
          _cell('إجمالي التحصيل', total),
          Container(width: 0.5, height: 28, color: AppColors.border),
          _cell('عدد الدفعات', count),
        ],
      ),
    );
  }

  Widget _cell(String label, String value) => Expanded(
        child: Column(
          children: <Widget>[
            Text(label, style: AppType.metaS, textAlign: TextAlign.center),
            const SizedBox(height: 2),
            Text(value, style: AppType.kpi, textAlign: TextAlign.center),
          ],
        ),
      );
}

// ─── Filter strip ───────────────────────────────────────────────────────────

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
      color: AppColors.surface,
      padding: const EdgeInsets.fromLTRB(
          AppSpace.l, AppSpace.s, AppSpace.l, AppSpace.m),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: <Widget>[
            for (final _Filter f in _Filter.values)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: AppFilterChip(
                  label: _labels[f]!,
                  selected: f == current,
                  onTap: () => onChanged(f),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ─── List tile ──────────────────────────────────────────────────────────────

class _CollectionTile extends StatelessWidget {
  final CollectionEntry entry;
  const _CollectionTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpace.l),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.border, width: 0.5),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.successLight,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.payments,
                color: AppColors.success, size: 20),
          ),
          const SizedBox(width: AppSpace.l),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  entry.customerName ?? 'عميل محذوف',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.card,
                ),
                const SizedBox(height: 2),
                Text(
                  '${entry.methodLabel} · ${_fmtDateTime(entry.createdAt)}',
                  style: AppType.metaS,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.m),
          Text(
            _fmtMoney(entry.amount),
            style: AppType.card.copyWith(color: AppColors.success),
          ),
        ],
      ),
    );
  }
}

// ─── Error view ─────────────────────────────────────────────────────────────

class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorView({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.error_outline, size: 56, color: AppColors.danger),
            const SizedBox(height: AppSpace.l),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppType.body.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: AppSpace.l),
            TextButton(
              onPressed: onRetry,
              child: const Text('إعادة المحاولة', style: AppType.label),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Helpers + colors ───────────────────────────────────────────────────────

String _fmtMoney(double v) {
  final f = NumberFormat('#,##0.00', 'en');
  return '${f.format(v)} ج.م';
}

String _fmtDateTime(DateTime d) {
  final df = DateFormat('yyyy/MM/dd HH:mm', 'en');
  return df.format(d);
}

/// «دي نسخة الجهاز» — التحصيل بيتقرا من آخر تحديث ناجح، مش لحظة الفتح.
class _SnapshotNote extends StatelessWidget {
  const _SnapshotNote({required this.savedAt});

  final DateTime? savedAt;

  @override
  Widget build(BuildContext context) {
    final DateTime? at = savedAt;
    final String when = at == null
        ? 'آخر تحديث غير معروف'
        : 'آخر تحديث ${at.day.toString().padLeft(2, '0')}/'
            '${at.month.toString().padLeft(2, '0')} الساعة '
            '${at.hour.toString().padLeft(2, '0')}:'
            '${at.minute.toString().padLeft(2, '0')}';

    return Container(
      margin: const EdgeInsets.fromLTRB(
          AppSpace.l, AppSpace.m, AppSpace.l, 0),
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.l, vertical: AppSpace.m),
      decoration: BoxDecoration(
        color: AppColors.warningSurface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.warningBorder, width: 0.5),
      ),
      child: Row(children: <Widget>[
        const Icon(Icons.cloud_off, size: 16, color: AppColors.warningStrong),
        const SizedBox(width: AppSpace.m),
        Expanded(
          child: Text(
            'مفيش اتصال — دي نسخة الجهاز ($when).',
            style: AppType.metaS.copyWith(color: AppColors.warningStrong),
          ),
        ),
      ]),
    );
  }
}
