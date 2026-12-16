import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/errors/user_message.dart';
import '../../../../core/local/presentation/offline_note.dart';
import '../../../../core/local/snapshot_cache.dart';
import '../../data/visits_repository.dart';
import '../../domain/visit_models.dart';
import '../widgets/check_in_sheet.dart';
import '../widgets/visit_customer_picker.dart';
import 'visit_followups_page.dart';

/// شاشة الزيارات.
///
/// تابين: «خطة النهاردة» (بتتولد لوحدها بالقاعدة والمندوب بيعدل فيها) و«سجل
/// الزيارات». كل زيارة بقت بنتيجة (بيع/تحصيل/مش عايز/مغلق) ومربوطة بالفاتورة
/// أو الإيصال اللي اتعمل جواها.
class VisitsPage extends StatefulWidget {
  final String companyId;
  final String salesRepId;
  const VisitsPage({
    super.key,
    required this.companyId,
    required this.salesRepId,
  });

  @override
  State<VisitsPage> createState() => _VisitsPageState();
}

enum _Filter { today, week, month, all }

class _VisitsPageState extends State<VisitsPage> {
  late final VisitsRepository _repo;

  bool _showHistory = false;

  // خطة النهاردة
  bool _planLoading = true;
  String? _planError;
  List<VisitPlanEntry> _plan = const <VisitPlanEntry>[];
  DateTime? _planSavedAt;
  bool _planFromCache = false;

  // زيارات النهاردة (أرقام الهيدر)
  List<VisitEntry> _todayVisits = const <VisitEntry>[];

  // السجل
  _Filter _filter = _Filter.today;
  bool _historyLoading = true;
  String? _historyError;
  List<VisitEntry> _history = const <VisitEntry>[];
  DateTime? _historySavedAt;
  bool _historyFromCache = false;

  @override
  void initState() {
    super.initState();
    _repo = VisitsRepository(Supabase.instance.client);
    _loadPlan();
  }

  /// الموقع للترتيب بالأقرب. best-effort: من غير إذن أو من غير خدمة موقع
  /// بنكمل من غير مسافة، والسيرفر بيرجع الترتيب بالرصيد وآخر زيارة.
  Future<(double?, double?)> _position() async {
    try {
      final bool enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) return (null, null);
      final LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return (null, null);
      }
      final Position? last = await Geolocator.getLastKnownPosition();
      if (last != null) return (last.latitude, last.longitude);
      final Position pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.low,
        timeLimit: const Duration(seconds: 8),
      );
      return (pos.latitude, pos.longitude);
    } catch (_) {
      return (null, null);
    }
  }

  Future<void> _loadPlan() async {
    setState(() {
      _planLoading = true;
      _planError = null;
    });
    try {
      final (double?, double?) here = await _position();
      final CachedResult<List<VisitPlanEntry>> plan = await _repo.listPlan(
        companyId: widget.companyId,
        salesRepId: widget.salesRepId,
        latitude: here.$1,
        longitude: here.$2,
      );
      final DateTime now = DateTime.now();
      final CachedResult<List<VisitEntry>> today = await _repo.listVisits(
        companyId: widget.companyId,
        salesRepId: widget.salesRepId,
        from: DateTime(now.year, now.month, now.day),
      );
      if (!mounted) return;
      setState(() {
        _plan = plan.data;
        _planSavedAt = plan.savedAt;
        _planFromCache = plan.fromCache;
        _todayVisits = today.data;
        _planLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _planError = userMessage(e);
        _planLoading = false;
      });
    }
  }

  (DateTime?, DateTime?) _range() {
    final DateTime now = DateTime.now();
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

  Future<void> _loadHistory() async {
    setState(() {
      _historyLoading = true;
      _historyError = null;
    });
    try {
      final (DateTime?, DateTime?) range = _range();
      final CachedResult<List<VisitEntry>> loaded = await _repo.listVisits(
        companyId: widget.companyId,
        salesRepId: widget.salesRepId,
        from: range.$1,
        to: range.$2,
      );
      if (!mounted) return;
      setState(() {
        _history = loaded.data;
        _historySavedAt = loaded.savedAt;
        _historyFromCache = loaded.fromCache;
        _historyLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _historyError = userMessage(e);
        _historyLoading = false;
      });
    }
  }

  /// تسجيل زيارة. لو النتيجة بيع أو تحصيل بنكمّل على الشاشة اللي بتعمل
  /// الفاتورة/الإيصال بنفس العميل، والزيارة بتتربط بالنتيجة هناك.
  Future<void> _openCheckIn([VisitPlanEntry? entry]) async {
    final VisitCheckInResult? result =
        await showModalBottomSheet<VisitCheckInResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CheckInSheet(
        companyId: widget.companyId,
        salesRepId: widget.salesRepId,
        repo: _repo,
        planEntry: entry,
      ),
    );
    if (!mounted || result == null) return;

    if (result.isPending) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('الزيارة اتحفظت على الجهاز وهتترفع لوحدها أول ما النت يرجع.'),
        ),
      );
    }

    if (result.needsSale) {
      await context.push<Object?>('/pos', extra: <String, dynamic>{
        'visitId': result.visitId,
        'customerId': result.customerId,
      });
    } else if (result.needsCollection) {
      await context.push<Object?>('/collections', extra: <String, dynamic>{
        'visitId': result.visitId,
        'customerId': result.customerId,
      });
    }

    if (!mounted) return;
    await _loadPlan();
    if (_showHistory) await _loadHistory();
  }

  Future<void> _addToPlan() async {
    final VisitCustomer? customer = await showVisitCustomerPicker(
      context,
      companyId: widget.companyId,
      repo: _repo,
      title: 'أضف عميل لخطة النهاردة',
      plannedCustomerIds: _plan
          .map((VisitPlanEntry e) => e.customerId)
          .toSet(),
    );
    if (customer == null || !mounted) return;
    try {
      await _repo.addToPlan(
        companyId: widget.companyId,
        salesRepId: widget.salesRepId,
        customerId: customer.id,
      );
      if (!mounted) return;
      await _loadPlan();
    } catch (e) {
      if (!mounted) return;
      _snack('تعذر إضافة العميل للخطة: ${userMessage(e)}', isError: true);
    }
  }

  Future<void> _removeFromPlan(VisitPlanEntry entry) async {
    setState(() {
      _plan = _plan.where((VisitPlanEntry e) => e.planId != entry.planId).toList();
    });
    try {
      await _repo.removeFromPlan(planId: entry.planId);
    } catch (e) {
      if (!mounted) return;
      _snack('تعذر شيل العميل من الخطة: ${userMessage(e)}', isError: true);
      await _loadPlan();
    }
  }

  Future<void> _openFollowups() async {
    await Navigator.of(context).push<Object?>(
      MaterialPageRoute<Object?>(
        builder: (_) => VisitFollowupsPage(
          companyId: widget.companyId,
          salesRepId: widget.salesRepId,
        ),
      ),
    );
    if (!mounted) return;
    await _loadPlan();
  }

  void _snack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? _C.danger : _C.primary,
      ),
    );
  }

  double get _todayCollections => _todayVisits
      .where((VisitEntry v) => v.outcome == kOutcomeCollection)
      .fold<double>(0, (double sum, VisitEntry v) => sum + (v.paymentAmount ?? 0));

  int get _todayDone => _todayVisits.length;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _C.bg,
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _openCheckIn(),
          backgroundColor: _C.purple,
          icon: const Icon(Icons.location_on, color: Colors.white),
          label: const Text('زيارة بدون خطة',
              style: TextStyle(
                  color: Colors.white, fontWeight: FontWeight.w700)),
        ),
        body: Column(
          children: <Widget>[
            _Header(
              planCount: _plan.length,
              doneCount: _todayDone,
              collections: _todayCollections,
              onFollowups: _openFollowups,
            ),
            _TabStrip(
              showHistory: _showHistory,
              onChanged: (bool history) {
                setState(() => _showHistory = history);
                if (history && _history.isEmpty) {
                  _loadHistory();
                } else if (!history) {
                  _loadPlan();
                }
              },
            ),
            if (_showHistory)
              _FilterStrip(
                current: _filter,
                onChanged: (_Filter f) {
                  setState(() => _filter = f);
                  _loadHistory();
                },
              ),
            Expanded(
              child: _showHistory ? _buildHistory() : _buildPlan(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlan() {
    if (_planLoading) {
      return const Center(child: CircularProgressIndicator(color: _C.primary));
    }
    if (_planError != null) {
      return _ErrorState(message: _planError!, onRetry: _loadPlan);
    }

    return RefreshIndicator(
      color: _C.primary,
      onRefresh: _loadPlan,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 96),
        children: <Widget>[
          if (_planFromCache) OfflineSnapshotNote(savedAt: _planSavedAt),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: _C.primaryLight,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Text(
              'الخطة بتتولد لوحدها: أي عميل عليه رصيد وما اتزارش من 7 أيام. '
              'تقدر تشيل أي عميل أو تضيف واحد.',
              style: TextStyle(fontSize: 10.5, color: _C.primaryDark, height: 1.6),
            ),
          ),
          const SizedBox(height: 10),
          if (_plan.isEmpty)
            _EmptyPlan(onAdd: _addToPlan)
          else ...<Widget>[
            for (final VisitPlanEntry entry in _plan)
              _PlanTile(
                entry: entry,
                onVisit: () => _openCheckIn(entry),
                onRemove: () => _removeFromPlan(entry),
              ),
            const SizedBox(height: 4),
            InkWell(
              onTap: _addToPlan,
              borderRadius: BorderRadius.circular(13),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFBF7FD),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: const Color(0xFFC9B3D8), width: 1.4),
                ),
                child: const Center(
                  child: Text('+ أضف عميل للخطة',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: _C.purple)),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHistory() {
    if (_historyLoading) {
      return const Center(child: CircularProgressIndicator(color: _C.primary));
    }
    if (_historyError != null) {
      return _ErrorState(message: _historyError!, onRetry: _loadHistory);
    }
    if (_history.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.location_off_outlined,
                  size: 56, color: _C.textSecondary),
              SizedBox(height: 12),
              Text('لا توجد زيارات في هذه الفترة',
                  style: TextStyle(color: _C.textSecondary, fontSize: 15)),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      color: _C.primary,
      onRefresh: _loadHistory,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 96),
        itemCount: _history.length + (_historyFromCache ? 1 : 0),
        separatorBuilder: (_, __) => const SizedBox(height: 9),
        itemBuilder: (_, int i) {
          if (_historyFromCache && i == 0) {
            return OfflineSnapshotNote(savedAt: _historySavedAt);
          }
          final int index = _historyFromCache ? i - 1 : i;
          return _VisitTile(entry: _history[index]);
        },
      ),
    );
  }
}

// ─── Header ─────────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  final int planCount;
  final int doneCount;
  final double collections;
  final VoidCallback onFollowups;

  const _Header({
    required this.planCount,
    required this.doneCount,
    required this.collections,
    required this.onFollowups,
  });

  @override
  Widget build(BuildContext context) {
    final double top = MediaQuery.of(context).padding.top;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(16, top + 12, 16, 14),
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
              const Text('الزيارات',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w700)),
              const Spacer(),
              TextButton(
                onPressed: onFollowups,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 32),
                ),
                child: const Text('المتابعة',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              _Stat(label: 'خطة النهاردة', value: '$planCount'),
              const SizedBox(width: 7),
              _Stat(label: 'اتعمل', value: '$doneCount'),
              const SizedBox(width: 7),
              _Stat(label: 'تحصيل النهاردة', value: '${formatVisitMoney(collections)} ج'),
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

// ─── Tabs + filters ─────────────────────────────────────────────────────────

class _TabStrip extends StatelessWidget {
  final bool showHistory;
  final ValueChanged<bool> onChanged;
  const _TabStrip({required this.showHistory, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 7, 12, 7),
      child: Row(
        children: <Widget>[
          _tab('خطة النهاردة', !showHistory, () => onChanged(false)),
          const SizedBox(width: 8),
          _tab('سجل الزيارات', showHistory, () => onChanged(true)),
        ],
      ),
    );
  }

  Widget _tab(String label, bool selected, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? _C.purple.withOpacity(0.12) : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: selected ? _C.purple : _C.border),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? _C.purple : _C.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterStrip extends StatelessWidget {
  final _Filter current;
  final ValueChanged<_Filter> onChanged;
  const _FilterStrip({required this.current, required this.onChanged});

  static const Map<_Filter, String> _labels = <_Filter, String>{
    _Filter.today: 'اليوم',
    _Filter.week: 'الأسبوع',
    _Filter.month: 'الشهر',
    _Filter.all: 'الكل',
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: _Filter.values.map((_Filter f) {
            final bool selected = f == current;
            return Padding(
              padding: const EdgeInsets.only(left: 8),
              child: ChoiceChip(
                label: Text(_labels[f]!),
                selected: selected,
                onSelected: (_) => onChanged(f),
                selectedColor: _C.purple.withOpacity(0.15),
                labelStyle: TextStyle(
                  color: selected ? _C.purple : _C.text,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
                side: BorderSide(color: selected ? _C.purple : _C.border),
                backgroundColor: Colors.white,
                visualDensity: VisualDensity.compact,
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}

// ─── Plan tile ──────────────────────────────────────────────────────────────

class _PlanTile extends StatelessWidget {
  final VisitPlanEntry entry;
  final VoidCallback onVisit;
  final VoidCallback onRemove;

  const _PlanTile({
    required this.entry,
    required this.onVisit,
    required this.onRemove,
  });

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
              color: _C.purple.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: Text(
                entry.customerName.trim().isEmpty
                    ? '؟'
                    : entry.customerName.trim().substring(0, 1),
                style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: _C.purple),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        entry.customerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (entry.fromManager) ...<Widget>[
                      const SizedBox(width: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: _C.primaryLight,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: const Text('الإدارة',
                            style: TextStyle(
                                fontSize: 8.5,
                                fontWeight: FontWeight.w800,
                                color: _C.primaryDark)),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  entry.balance > 0
                      ? 'عليه ${formatVisitMoney(entry.balance)} ج · ${entry.lastVisitLabel}'
                      : entry.lastVisitLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    color: entry.balance > 0 ? _C.danger : _C.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              if (entry.distanceKm != null) ...<Widget>[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: _C.primaryLight,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    '${entry.distanceKm!.toStringAsFixed(1)} كم',
                    style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: _C.primaryDark),
                  ),
                ),
                const SizedBox(height: 4),
              ],
              GestureDetector(
                onTap: onVisit,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                  decoration: BoxDecoration(
                    color: _C.purple,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text('زيارة',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: onRemove,
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: _C.border),
              ),
              child: const Center(
                child: Icon(Icons.close, size: 12, color: _C.textSecondary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── History tile ───────────────────────────────────────────────────────────

class _VisitTile extends StatelessWidget {
  final VisitEntry entry;
  const _VisitTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _C.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: _outcomeColor(entry.outcome).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  entry.outcomeLabel,
                  style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: _outcomeColor(entry.outcome)),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  entry.customerName ?? 'بدون عميل',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                _fmtDateTime(entry.visitDate),
                style: const TextStyle(fontSize: 10, color: _C.textSecondary),
              ),
            ],
          ),
          if (entry.invoiceNumber != null || entry.paymentAmount != null) ...<Widget>[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: _C.surfaceGray,
                borderRadius: BorderRadius.circular(7),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      entry.invoiceNumber != null
                          ? 'فاتورة ${entry.invoiceNumber}'
                          : 'إيصال تحصيل',
                      style: const TextStyle(
                          fontSize: 10.5, color: _C.textSecondary),
                    ),
                  ),
                  if (entry.paymentAmount != null)
                    Text(
                      '${formatVisitMoney(entry.paymentAmount!)} ج',
                      style: const TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w800),
                    ),
                ],
              ),
            ),
          ],
          if (entry.notes != null && entry.notes!.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Text(entry.notes!,
                style:
                    const TextStyle(fontSize: 11, color: _C.textSecondary)),
          ],
          if (entry.hasLocation) ...<Widget>[
            const SizedBox(height: 6),
            Row(
              children: <Widget>[
                const Icon(Icons.my_location, size: 11, color: _C.success),
                const SizedBox(width: 4),
                Text(
                  'الموقع متسجل',
                  style: const TextStyle(fontSize: 10, color: _C.success),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ─── Empty / error states ───────────────────────────────────────────────────

class _EmptyPlan extends StatelessWidget {
  final VoidCallback onAdd;
  const _EmptyPlan({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
      child: Column(
        children: <Widget>[
          const Icon(Icons.check_circle_outline, size: 52, color: _C.success),
          const SizedBox(height: 10),
          const Text('خلصت خطة النهاردة',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          const Text(
            'مفيش عملاء فاضلين في خطة النهاردة. تقدر تضيف عميل أو تسجل زيارة بدون خطة.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: _C.textSecondary, height: 1.6),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: onAdd,
            child: const Text('+ أضف عميل للخطة'),
          ),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final Future<void> Function() onRetry;
  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.error_outline, size: 48, color: _C.danger),
            const SizedBox(height: 12),
            Text(message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _C.textSecondary, fontSize: 13)),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () => onRetry(),
              child: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      ),
    );
  }
}

Color _outcomeColor(String? outcome) => switch (outcome) {
      kOutcomeSale => _C.primary,
      kOutcomeCollection => _C.success,
      kOutcomeRefused => _C.warning,
      kOutcomeClosed => _C.textSecondary,
      _ => _C.purple,
    };

String _fmtDateTime(DateTime d) =>
    DateFormat('yyyy/MM/dd HH:mm', 'en').format(d);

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
