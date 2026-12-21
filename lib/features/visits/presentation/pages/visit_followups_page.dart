import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';

import '../../../../core/errors/user_message.dart';
import '../../../../core/local/presentation/offline_note.dart';
import '../../../../core/local/snapshot_cache.dart';
import '../../data/visits_repository.dart';
import '../../domain/visit_models.dart';
import '../widgets/visit_customer_picker.dart';

/// المتابعة: عملاء محتاجين زيارة (عليه رصيد أو ما اتزارش من مدة)، وزيارات
/// مخططة ما تمتش. القاعدة نفسها اللي بتولّد خطة النهاردة، فالصفحة دي بتوريك
/// المخزون اللي الخطة بتسحب منه.
class VisitFollowupsPage extends StatefulWidget {
  final String companyId;
  final String salesRepId;

  /// للاختبارات: بنمرر مستودع جاهز بدل ما نبني واحد من Supabase.
  final VisitsRepository? repo;

  const VisitFollowupsPage({
    super.key,
    required this.companyId,
    required this.salesRepId,
    this.repo,
  });

  @override
  State<VisitFollowupsPage> createState() => _VisitFollowupsPageState();
}

class _VisitFollowupsPageState extends State<VisitFollowupsPage> {
  late final VisitsRepository _repo;

  bool _loading = true;
  String? _error;
  List<VisitFollowup> _items = const <VisitFollowup>[];
  DateTime? _savedAt;
  bool _fromCache = false;

  @override
  void initState() {
    super.initState();
    _repo = widget.repo ?? VisitsRepository(Supabase.instance.client);
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final CachedResult<List<VisitFollowup>> result = await _repo.listFollowups(
        companyId: widget.companyId,
        salesRepId: widget.salesRepId,
      );
      if (!mounted) return;
      setState(() {
        _items = result.data;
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

  Future<void> _addToPlan(VisitFollowup item) async {
    try {
      await _repo.addToPlan(
        companyId: widget.companyId,
        salesRepId: widget.salesRepId,
        customerId: item.customerId,
      );
      if (!mounted) return;
      _snack('${item.customerName} اتضاف لخطة النهاردة');
      setState(() {
        _items = _items
            .where((VisitFollowup f) => f.customerId != item.customerId)
            .toList();
      });
    } catch (e) {
      if (!mounted) return;
      _snack('تعذر الإضافة: ${userMessage(e)}', isError: true);
    }
  }

  Future<void> _cancelPlan(VisitFollowup item) async {
    final String? planId = item.planId;
    if (planId == null) return;
    try {
      await _repo.removeFromPlan(planId: planId);
      if (!mounted) return;
      setState(() {
        _items = _items
            .where((VisitFollowup f) => f.planId != planId)
            .toList();
      });
      _snack('الزيارة اتلغت');
    } catch (e) {
      if (!mounted) return;
      _snack('تعذر الإلغاء: ${userMessage(e)}', isError: true);
    }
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
    final List<VisitFollowup> due = _items
        .where((VisitFollowup f) => !f.isMissed)
        .toList();
    final List<VisitFollowup> missed =
        _items.where((VisitFollowup f) => f.isMissed).toList();
    final double dueMoney =
        due.fold<double>(0, (double s, VisitFollowup f) => s + f.balance);

    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: Column(
          children: <Widget>[
            Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(
                  16, MediaQuery.of(context).padding.top + 12, 16, 18),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: <Color>[AppColors.purple, AppColors.purpleDark],
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      IconButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back, color: Colors.white),
                      ),
                      const Text('المتابعة',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: AppFontSize.s19,
                              fontWeight: FontWeight.w700)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      _Stat(label: 'محتاجين زيارة', value: '${due.length}'),
                      const SizedBox(width: 7),
                      _Stat(label: 'ما تمتش', value: '${missed.length}'),
                      const SizedBox(width: 7),
                      _Stat(
                        label: 'فلوس متأخرة',
                        value: '${formatVisitMoney(dueMoney)} ج',
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Icon(Icons.info_outline,
                          size: 13, color: Colors.white70),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          'عملاء «خطة النهاردة» مش محسوبين هنا — تابعهم من تاب '
                          'الخطة. الصفحة دي للحاجات اللي برة الخطة أو اللي فايتة.',
                          style: TextStyle(
                              fontSize: AppFontSize.s105,
                              color: Colors.white.withOpacity(0.85),
                              height: 1.6),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(child: _buildBody(due: due, missed: missed)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody({
    required List<VisitFollowup> due,
    required List<VisitFollowup> missed,
  }) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: AppColors.primary));
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.error_outline, size: 48, color: AppColors.danger),
              const SizedBox(height: 12),
              Text(_error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: AppColors.textSecondary, fontSize: AppFontSize.s13)),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: _load, child: const Text('إعادة المحاولة')),
            ],
          ),
        ),
      );
    }
    if (due.isEmpty && missed.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.check_circle_outline, size: 56, color: AppColors.success),
              SizedBox(height: 12),
              Text('مفيش حاجة محتاجة متابعة',
                  style: TextStyle(
                      color: AppColors.text, fontSize: AppFontSize.s14, fontWeight: FontWeight.w800)),
              SizedBox(height: 6),
              Text(
                  'مفيش حاجة برة خطة النهاردة محتاجة متابعة. لو فيه عملاء على '
                  'خطة النهاردة لسه ما اتزاروش، هتلاقيهم في تاب «خطة النهاردة».',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSecondary, fontSize: AppFontSize.s11)),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 20),
        children: <Widget>[
          if (_fromCache) OfflineSnapshotNote(savedAt: _savedAt),
          if (due.isNotEmpty) ...<Widget>[
            const _SectionTitle('عميل ما اتزارش من 7 أيام أو عليه رصيد'),
            for (final VisitFollowup f in due)
              _DueTile(item: f, onAdd: () => _addToPlan(f)),
          ],
          if (missed.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            _SectionTitle('زيارات مخططة ما تمتش', trailing: '${missed.length}'),
            for (final VisitFollowup f in missed)
              _MissedTile(
                item: f,
                onMove: () => _addToPlan(f),
                onCancel: () => _cancelPlan(f),
              ),
          ],
          const SizedBox(height: 10),
          const Text(
            'القاعدة: أي عميل عليه رصيد وما اتزارش من 7 أيام، أو زيارة خطتها '
            'وعدّت، بيظهر هنا لوحده.',
            style: TextStyle(fontSize: AppFontSize.s10, color: AppColors.textSecondary, height: 1.6),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  final String? trailing;
  const _SectionTitle(this.text, {this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 4, 2, 8),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(text,
                style: const TextStyle(
                    fontSize: AppFontSize.s115,
                    fontWeight: FontWeight.w800,
                    color: AppColors.grey)),
          ),
          if (trailing != null)
            Text(trailing!,
                style: const TextStyle(
                    fontSize: AppFontSize.s105,
                    fontWeight: FontWeight.w800,
                    color: AppColors.purple)),
        ],
      ),
    );
  }
}

class _DueTile extends StatelessWidget {
  final VisitFollowup item;
  final VoidCallback onAdd;
  const _DueTile({required this.item, required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 33,
            height: 33,
            decoration: BoxDecoration(
              color: AppColors.danger.withOpacity(0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: Text(
                item.customerName.trim().isEmpty
                    ? '؟'
                    : item.customerName.trim().substring(0, 1),
                style: const TextStyle(
                    fontSize: AppFontSize.s13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.danger),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(item.customerName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: AppFontSize.s125, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(
                  item.balance > 0
                      ? '${item.lastVisitLabel} · عليه ${formatVisitMoney(item.balance)} ج'
                      : item.lastVisitLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AppFontSize.s10,
                    color: item.balance > 0 ? AppColors.danger : AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: onAdd,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.purple,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text('ضيف للخطة',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: AppFontSize.s105,
                      fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
    );
  }
}

class _MissedTile extends StatelessWidget {
  final VisitFollowup item;
  final VoidCallback onMove;
  final VoidCallback onCancel;
  const _MissedTile({
    required this.item,
    required this.onMove,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final String date = item.planDate == null
        ? 'خطة سابقة'
        : 'كانت خطة ${DateFormat('d/M', 'en').format(item.planDate!)}';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 33,
                height: 33,
                decoration: BoxDecoration(
                  color: AppColors.warning.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: Text(
                    item.customerName.trim().isEmpty
                        ? '؟'
                        : item.customerName.trim().substring(0, 1),
                    style: const TextStyle(
                        fontSize: AppFontSize.s13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.warning),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(item.customerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: AppFontSize.s125, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(date,
                        style: const TextStyle(
                            fontSize: AppFontSize.s10, color: AppColors.textSecondary)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.warningLight,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: const Text('فاتت',
                    style: TextStyle(
                        fontSize: AppFontSize.s10,
                        fontWeight: FontWeight.w800,
                        color: AppColors.warningTextStrong)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: GestureDetector(
                  onTap: onMove,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.primary),
                    ),
                    child: const Center(
                      child: Text('انقلها للنهاردة',
                          style: TextStyle(
                              fontSize: AppFontSize.s11,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primaryDark)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: GestureDetector(
                  onTap: onCancel,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceGray,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: const Center(
                      child: Text('إلغاء',
                          style: TextStyle(
                              fontSize: AppFontSize.s11,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textSecondary)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  const _Stat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.17),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(label,
                style: TextStyle(
                    fontSize: AppFontSize.s95, color: Colors.white.withOpacity(0.78))),
            const SizedBox(height: 1),
            Text(value,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: AppFontSize.s15,
                    fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }
}

