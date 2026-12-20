import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/ui/screen_header.dart';
import 'package:hesabi_sales_rep/core/theme/app_text.dart';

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
              stats: <ScreenStat>[
                ScreenStat('إجمالي', _fmtMoney(_total)),
                ScreenStat('عدد الدفعات', '${_entries.length}'),
              ],
            ),
            _FilterStrip(
              current: _filter,
              onChanged: (f) {
                setState(() => _filter = f);
                _load();
              },
              trailing: AddActionButton(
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
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.payments_outlined,
                  size: 56, color: AppColors.textSecondary),
              SizedBox(height: 12),
              Text(
                'لا توجد تحصيلات في هذه الفترة',
                style:
                    TextStyle(color: AppColors.textSecondary, fontSize: AppText.s15),
              ),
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
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) => _CollectionTile(entry: _entries[i]),
      ),
    );
  }
}

// ─── Header ─────────────────────────────────────────────────────────────────

// ─── Filter strip ───────────────────────────────────────────────────────────

class _FilterStrip extends StatelessWidget {
  final _Filter current;
  final ValueChanged<_Filter> onChanged;
  final Widget? trailing;
  const _FilterStrip({
    required this.current,
    required this.onChanged,
    this.trailing,
  });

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
      child: Row(
        children: <Widget>[
          Expanded(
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
          ),
          if (trailing != null) ...<Widget>[
            const SizedBox(width: 8),
            trailing!,
          ],
        ],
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
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.successLight,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.payments, color: AppColors.success),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.customerName ?? 'عميل محذوف',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: AppText.s15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  '${entry.methodLabel} · ${_fmtDateTime(entry.createdAt)}',
                  style: const TextStyle(
                      fontSize: AppText.s12, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            _fmtMoney(entry.amount),
            style: const TextStyle(
                fontSize: AppText.s16,
                fontWeight: FontWeight.w800,
                color: AppColors.success),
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
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline,
                size: 48, color: AppColors.danger),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: AppColors.textSecondary, fontSize: AppText.s13),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: onRetry,
              child: const Text('إعادة المحاولة'),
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
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.warningSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.warningBorder),
      ),
      child: Row(children: <Widget>[
        const Icon(Icons.cloud_off, size: 16, color: AppColors.warningStrong),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'مفيش اتصال — دي نسخة الجهاز ($when).',
            style: const TextStyle(
              fontSize: AppText.s12,
              fontWeight: FontWeight.w600,
              color: AppColors.warningStrong,
            ),
          ),
        ),
      ]),
    );
  }
}
