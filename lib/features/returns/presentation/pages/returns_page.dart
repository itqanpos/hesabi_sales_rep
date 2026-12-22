import 'dart:async';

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

import '../../../../core/local/presentation/offline_note.dart';
import '../../../../core/local/snapshot_cache.dart';
import '../../data/returns_repository.dart';
import '../../domain/return_models.dart';
import '../widgets/new_return_sheet.dart';
import '../../../../core/errors/user_message.dart';

class ReturnsPage extends StatefulWidget {
  final String companyId;
  final String salesRepId;

  /// اختبارات/معاينات بس: مستودع بيرد بدل العميل الحي.
  final ReturnsRepository? repository;

  const ReturnsPage({
    super.key,
    required this.companyId,
    required this.salesRepId,
    this.repository,
  });

  @override
  State<ReturnsPage> createState() => _ReturnsPageState();
}

enum _Filter { today, week, month, all }

class _ReturnsPageState extends State<ReturnsPage> {
  late final ReturnsRepository _repo;
  _Filter _filter = _Filter.today;

  /// رسالة نجاح فوق الشاشة بعد حفظ مرتجع (بتختفي لوحدها).
  String? _savedBanner;
  Timer? _savedBannerTimer;
  bool _loading = true;
  String? _error;
  List<ReturnEntry> _entries = const [];

  /// آخر تحديث، ولو البيانات من نسخة الجهاز الشاشة بتقول.
  DateTime? _savedAt;
  bool _fromCache = false;

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? ReturnsRepository(Supabase.instance.client);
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
      final CachedResult<List<ReturnEntry>> loaded = await _repo.listReturns(
        companyId: widget.companyId,
        salesRepId: widget.salesRepId,
        from: from,
        to: to,
      );
      if (!mounted) return;
      setState(() {
        _entries = loaded.data;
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

  double get _total => _entries.fold(0.0, (s, e) => s + e.total);

  Future<void> _openNewReturn() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => NewReturnSheet(
        companyId: widget.companyId,
        repo: _repo,
      ),
    );
    if (saved == true) {
      await _load();
      // رقم المرتجع بيبان في البانر: «اتحفظ» لوحدها مش بتطمّن إن اللي اتسجل
      // هو اللي الكاشير قصده.
      final String? number = _entries.isNotEmpty ? _entries.first.returnNumber : null;
      if (mounted) {
        _savedBannerTimer?.cancel();
        setState(() => _savedBanner =
            number != null && number != '—' ? 'تم حفظ المرتجع $number' : 'تم حفظ المرتجع');
        _savedBannerTimer = Timer(const Duration(seconds: 4), () {
          if (mounted) setState(() => _savedBanner = null);
        });
      }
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
            if (_savedBanner != null) _savedBannerView(_savedBanner!),
            ScreenHeader(
              title: 'المرتجعات',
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
                label: 'تسجيل مرتجع',
                color: AppColors.danger,
                onPressed: _openNewReturn,
              ),
            ),
            if (_fromCache) OfflineSnapshotNote(savedAt: _savedAt),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  /// بانر النجاح: أعلى الشاشة، بيزق المحتوى، من غير أزرار.
  Widget _savedBannerView(String text) => Container(
        width: double.infinity,
        color: AppColors.successLight,
        padding: const EdgeInsets.fromLTRB(
            AppSpace.l, AppSpace.m, AppSpace.l, AppSpace.m),
        child: Row(
          children: <Widget>[
            const Icon(Icons.check_circle_outline,
                size: 18, color: AppColors.success),
            const SizedBox(width: AppSpace.m),
            Expanded(
              child: Text(
                text,
                style: AppType.label.copyWith(color: AppColors.success),
              ),
            ),
          ],
        ),
      );

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: AppColors.primary));
    }
    if (_error != null) {
      return _ErrorView(message: _error!, onRetry: _load);
    }
    if (_entries.isEmpty) {
      return const AppEmptyView(
        icon: Icons.assignment_return_outlined,
        title: 'لا توجد مرتجعات في هذه الفترة',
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
        itemBuilder: (_, i) => _ReturnTile(entry: _entries[i]),
      ),
    );
  }
}

// ─── Header ─────────────────────────────────────────────────────────────────

/// شريط الإجمالي — نفس كارت الإحصاء الموحّد.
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
          _cell('إجمالي المرتجعات', total),
          Container(width: 0.5, height: 28, color: AppColors.border),
          _cell('عدد المرتجعات', count),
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

// ─── Tile ───────────────────────────────────────────────────────────────────

class _ReturnTile extends StatelessWidget {
  final ReturnEntry entry;
  const _ReturnTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    return Container(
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
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.dangerLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.assignment_return,
                    color: AppColors.danger, size: 20),
              ),
              const SizedBox(width: AppSpace.l),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      // عزل LTR لرقم المرتجع: من غيره الـ# بيطلع في آخر الرقم.
                      '\u202A#${entry.returnNumber}\u202C',
                      style: AppType.card,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      entry.customerName ?? 'بدون عميل',
                      style: AppType.metaS,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.m),
              Text(
                _fmtMoney(entry.total),
                style: AppType.card.copyWith(color: AppColors.danger),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.m),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              _chip(
                entry.isLinked
                    ? 'من فاتورة \u202A#${entry.invoiceNumber ?? ''}\u202C'
                    : 'مرتجع حر',
                entry.isLinked ? AppColors.primary : AppColors.info,
              ),
              _chip(entry.refundLabel, AppColors.warning),
              _chip(entry.statusLabel,
                  entry.status == 'confirmed' ? AppColors.success : AppColors.textSecondary),
              _chip(_fmtDate(entry.returnDate), AppColors.textSecondary),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.m, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(AppSpace.m),
      ),
      child: Text(label, style: AppType.metaS.copyWith(color: color)),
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
            Text(message,
                textAlign: TextAlign.center,
                style: AppType.body.copyWith(color: AppColors.textSecondary)),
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

String _fmtDate(DateTime d) => DateFormat('yyyy/MM/dd', 'en').format(d);

