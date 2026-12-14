import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
        backgroundColor: isError ? _C.danger : _C.primary,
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
        backgroundColor: _C.bg,
        body: Column(
          children: <Widget>[
            Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(
                  16, MediaQuery.of(context).padding.top + 12, 16, 18),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: <Color>[_C.purple, Color(0xFF4A148C)],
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
                              fontSize: 19,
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
                              fontSize: 10.5,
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
      return const Center(child: CircularProgressIndicator(color: _C.primary));
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.error_outline, size: 48, color: _C.danger),
              const SizedBox(height: 12),
              Text(_error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: _C.textSecondary, fontSize: 13)),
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
              Icon(Icons.check_circle_outline, size: 56, color: _C.success),
              SizedBox(height: 12),
              Text('مفيش حاجة محتاجة متابعة',
                  style: TextStyle(
                      color: _C.text, fontSize: 14, fontWeight: FontWeight.w800)),
              SizedBox(height: 6),
              Text(
                  'مفيش حاجة برة خطة النهاردة محتاجة متابعة. لو فيه عملاء على '
                  'خطة النهاردة لسه ما اتزاروش، هتلاقيهم في تاب «خطة النهاردة».',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _C.textSecondary, fontSize: 11)),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: _C.primary,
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
            style: TextStyle(fontSize: 10, color: _C.textSecondary, height: 1.6),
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
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF444444))),
          ),
          if (trailing != null)
            Text(trailing!,
                style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF6A1B9A))),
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
        border: Border.all(color: _C.border),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 33,
            height: 33,
            decoration: BoxDecoration(
              color: _C.danger.withOpacity(0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: Text(
                item.customerName.trim().isEmpty
                    ? '؟'
                    : item.customerName.trim().substring(0, 1),
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: _C.danger),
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
                        fontSize: 12.5, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(
                  item.balance > 0
                      ? '${item.lastVisitLabel} · عليه ${formatVisitMoney(item.balance)} ج'
                      : item.lastVisitLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    color: item.balance > 0 ? _C.danger : _C.textSecondary,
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
                color: _C.purple,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text('ضيف للخطة',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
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
        border: Border.all(color: _C.border),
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
                  color: _C.warning.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: Text(
                    item.customerName.trim().isEmpty
                        ? '؟'
                        : item.customerName.trim().substring(0, 1),
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: _C.warning),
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
                            fontSize: 12.5, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(date,
                        style: const TextStyle(
                            fontSize: 10, color: _C.textSecondary)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF3E0),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: const Text('فاتت',
                    style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFB23C00))),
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
                      color: _C.primaryLight,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: _C.primary),
                    ),
                    child: const Center(
                      child: Text('انقلها للنهاردة',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: _C.primaryDark)),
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
                      color: _C.surfaceGray,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: _C.border),
                    ),
                    child: const Center(
                      child: Text('إلغاء',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: _C.textSecondary)),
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
                    fontSize: 9.5, color: Colors.white.withOpacity(0.78))),
            const SizedBox(height: 1),
            Text(value,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }
}

class _C {
  static const primary = Color(0xFF00897B);
  static const primaryDark = Color(0xFF00695C);
  static const primaryLight = Color(0xFFE0F2F1);
  static const success = Color(0xFF2E7D32);
  static const warning = Color(0xFFE65100);
  static const danger = Color(0xFFC62828);
  static const purple = Color(0xFF6A1B9A);
  static const surfaceGray = Color(0xFFF5F5F5);
  static const border = Color(0xFFE0E0E0);
  static const text = Color(0xFF1A1A1A);
  static const textSecondary = Color(0xFF757575);
  static const bg = Color(0xFFFAFAFA);
}
