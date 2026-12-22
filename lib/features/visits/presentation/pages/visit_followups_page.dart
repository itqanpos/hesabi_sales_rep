import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_theme.dart';
import 'package:hesabi_sales_rep/core/ui/app_empty_view.dart';
import 'package:hesabi_sales_rep/core/ui/screen_header.dart';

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
    final List<VisitFollowup> due =
        _items.where((VisitFollowup f) => !f.isMissed).toList();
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
            ScreenHeader(
              title: 'المتابعة',
              flat: true,
              onBell: () => context.push('/notifications',
                  extra: <String, dynamic>{'companyId': widget.companyId}),
              actions: <ScreenAction>[
                ScreenAction('تحديث', _load),
              ],
            ),
            _FollowupStats(
              due: '${due.length}',
              missed: '${missed.length}',
              money: '${formatVisitMoney(dueMoney)} ج',
            ),
            Container(
              margin: const EdgeInsets.fromLTRB(
                  AppSpace.l, AppSpace.m, AppSpace.l, 0),
              padding: const EdgeInsets.all(AppSpace.l),
              decoration: BoxDecoration(
                color: AppColors.brandSurface,
                borderRadius: BorderRadius.circular(AppRadius.card),
                border: Border.all(color: AppColors.primary, width: 0.5),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Icon(Icons.info_outline,
                      size: 16, color: AppColors.primary),
                  const SizedBox(width: AppSpace.m),
                  Expanded(
                    child: Text(
                      'عملاء «خطة النهاردة» مش محسوبين هنا — تابعهم من تاب '
                      'الخطة. الصفحة دي للحاجات اللي برة الخطة أو اللي فايتة.',
                      style: AppType.metaS.copyWith(
                          color: AppColors.primaryDark, height: 1.6),
                    ),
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
    if (due.isEmpty && missed.isEmpty) {
      return const AppEmptyView(
        icon: Icons.check_circle_outline,
        title: 'مفيش حاجة محتاجة متابعة',
        message: 'مفيش حاجة برة خطة النهاردة محتاجة متابعة. لو فيه عملاء على '
            'خطة النهاردة لسه ما اتزاروش، هتلاقيهم في تاب «خطة النهاردة».',
      );
    }

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
            AppSpace.l, AppSpace.m, AppSpace.l, 20),
        children: <Widget>[
          if (_fromCache) OfflineSnapshotNote(savedAt: _savedAt),
          if (due.isNotEmpty) ...<Widget>[
            const _SectionTitle('عميل ما اتزارش من 7 أيام أو عليه رصيد'),
            for (final VisitFollowup f in due)
              _DueTile(item: f, onAdd: () => _addToPlan(f)),
          ],
          if (missed.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpace.m),
            _SectionTitle('زيارات مخططة ما تمتش', trailing: '${missed.length}'),
            for (final VisitFollowup f in missed)
              _MissedTile(
                item: f,
                onMove: () => _addToPlan(f),
                onCancel: () => _cancelPlan(f),
              ),
          ],
          const SizedBox(height: AppSpace.m),
          Text(
            'القاعدة: أي عميل عليه رصيد وما اتزارش من 7 أيام، أو زيارة خطتها '
            'وعدّت، بيظهر هنا لوحده.',
            style: AppType.metaS.copyWith(height: 1.6),
          ),
        ],
      ),
    );
  }
}

/// شريط أرقام المتابعة — نفس كارت الإحصاء الموحّد.
class _FollowupStats extends StatelessWidget {
  const _FollowupStats({
    required this.due,
    required this.missed,
    required this.money,
  });

  final String due;
  final String missed;
  final String money;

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
          _cell('محتاجين زيارة', due),
          Container(width: 0.5, height: 28, color: AppColors.border),
          _cell('ما تمتش', missed),
          Container(width: 0.5, height: 28, color: AppColors.border),
          _cell('فلوس متأخرة', money),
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

class _SectionTitle extends StatelessWidget {
  final String text;
  final String? trailing;
  const _SectionTitle(this.text, {this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, AppSpace.s, 2, AppSpace.m),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(text, style: AppType.label),
          ),
          if (trailing != null)
            Text(trailing!,
                style: AppType.metaS.copyWith(
                    fontWeight: FontWeight.w800, color: AppColors.primary)),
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
      margin: const EdgeInsets.only(bottom: AppSpace.m),
      padding: const EdgeInsets.all(AppSpace.l),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.border, width: 0.5),
      ),
      child: Row(
        children: <Widget>[
          _Avatar(
            name: item.customerName,
            color: AppColors.danger,
            background: AppColors.dangerLight,
          ),
          const SizedBox(width: AppSpace.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(item.customerName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.card),
                const SizedBox(height: 2),
                Text(
                  item.balance > 0
                      ? '${item.lastVisitLabel} · عليه ${formatVisitMoney(item.balance)} ج'
                      : item.lastVisitLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: item.balance > 0
                      ? AppType.metaS.copyWith(color: AppColors.danger)
                      : AppType.metaS,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.m),
          GestureDetector(
            onTap: onAdd,
            child: Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.m, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(AppSpace.m),
              ),
              child: Text('ضيف للخطة',
                  style: AppType.metaS.copyWith(
                      color: Colors.white, fontWeight: FontWeight.w800)),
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
              _Avatar(
                name: item.customerName,
                color: AppColors.warning,
                background: AppColors.warningLight,
              ),
              const SizedBox(width: AppSpace.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(item.customerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.card),
                    const SizedBox(height: 2),
                    Text(date, style: AppType.metaS),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.m, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.warningLight,
                  borderRadius: BorderRadius.circular(AppSpace.m),
                ),
                child: Text('فاتت',
                    style: AppType.metaS.copyWith(
                        fontWeight: FontWeight.w800,
                        color: AppColors.warningTextStrong)),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.m),
          Row(
            children: <Widget>[
              Expanded(
                child: _MiniAction(
                  label: 'انقلها للنهاردة',
                  color: AppColors.primary,
                  background: AppColors.brandSurface,
                  labelColor: AppColors.primaryDark,
                  onTap: onMove,
                ),
              ),
              const SizedBox(width: AppSpace.m),
              Expanded(
                child: _MiniAction(
                  label: 'إلغاء',
                  color: AppColors.border,
                  background: AppColors.surfaceGray,
                  labelColor: AppColors.textSecondary,
                  onTap: onCancel,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// أول حرف من اسم العميل في مربع ملوّن.
class _Avatar extends StatelessWidget {
  const _Avatar({
    required this.name,
    required this.color,
    required this.background,
  });

  final String name;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Center(
        child: Text(
          name.trim().isEmpty ? '؟' : name.trim().substring(0, 1),
          style: AppType.card.copyWith(color: color),
        ),
      ),
    );
  }
}

/// زر صغير في آخر الكارت (نقل/إلغاء).
class _MiniAction extends StatelessWidget {
  const _MiniAction({
    required this.label,
    required this.color,
    required this.background,
    required this.labelColor,
    required this.onTap,
  });

  final String label;
  final Color color;
  final Color background;
  final Color labelColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.m),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(AppSpace.m),
          border: Border.all(color: color, width: 0.5),
        ),
        child: Center(
          child: Text(label,
              style: AppType.metaS.copyWith(
                  fontWeight: FontWeight.w800, color: labelColor)),
        ),
      ),
    );
  }
}
