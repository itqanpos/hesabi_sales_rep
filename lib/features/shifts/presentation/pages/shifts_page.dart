// lib/features/shifts/presentation/pages/shifts_page.dart

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_theme.dart';
import 'package:hesabi_sales_rep/core/ui/screen_header.dart';

import '../../../../core/local/snapshot_cache.dart';
import '../../../../core/network/offline_queue.dart';
import '../../data/shifts_repository.dart';
import '../../domain/shift_models.dart';
import '../shift_sheets.dart';
import '../../../../core/errors/user_message.dart';

/// شاشة الوردية: ورديتك دلوقتي، افتحها أو اقفلها بمعدود وفرق، وآخر الورديات
/// بالمتوقع والمعدود والفرق.
class ShiftsPage extends StatefulWidget {
  const ShiftsPage({
    super.key,
    required this.companyId,
    this.repository,
    this.userId,
  });

  final String companyId;

  /// اختبارات بس: مستودع بيرد بدل العميل الحي.
  final ShiftsRepository? repository;

  /// اختبارات بس: المستخدم الحالي. في التشغيل بيتقري من الجلسة.
  final String? userId;

  @override
  State<ShiftsPage> createState() => _ShiftsPageState();
}

class _ShiftsPageState extends State<ShiftsPage> {
  late final ShiftsRepository _repo =
      widget.repository ?? ShiftsRepository(Supabase.instance.client);

  bool _loading = true;

  /// فشل قراءة الوردية المفتوحة، متخزّن لوحده بعيد عن `_current == null`:
  /// «مش عارفين» مش معناها «مفيش وردية».
  String? _currentError;

  /// فشل قراءة آخر الورديات، لنفس السبب.
  String? _historyError;

  Shift? _current;
  List<Shift> _history = const <Shift>[];

  /// آخر مرة الشاشة عرفت فيها حاجة من السيرفر. لو البيانات من نسخة الجهاز،
  /// الشاشة بتقول من إمتى.
  DateTime? _asOf;
  bool _fromCache = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final String? userId =
        widget.userId ?? Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _currentError = 'لازم تسجل دخول من جديد.';
        _historyError = 'لازم تسجل دخول من جديد.';
      });
      return;
    }

    if (mounted) {
      setState(() {
        _currentError = null;
        _historyError = null;
      });
    }

    // الوردية المفتوحة وآخر الورديات سؤالين مستقلين: بنجيبهم مع بعض بدل ما
    // نستنى واحد ورا التاني (كل نداء ~250ms على الشبكة). كل واحد بياخد فشله
    // لوحده، ففشل واحد ما يخبّيش نتيجة التاني.
    Future<(CachedResult<Shift?>?, String?)> loadCurrent() async {
      try {
        return (
          await _repo.currentOpenShift(
            companyId: widget.companyId,
            userId: userId,
          ),
          null,
        );
      } on Object catch (error) {
        return (null, userMessage(error));
      }
    }

    Future<(CachedResult<List<Shift>>?, String?)> loadHistory() async {
      try {
        return (
          await _repo.recentShifts(
            companyId: widget.companyId,
            userId: userId,
          ),
          null,
        );
      } on Object catch (error) {
        return (null, userMessage(error));
      }
    }

    final List<Object?> loaded = await Future.wait<Object?>(
      <Future<Object?>>[loadCurrent(), loadHistory()],
    );
    final (CachedResult<Shift?>? currentResult, String? currentError) =
        loaded[0] as (CachedResult<Shift?>?, String?);
    final (CachedResult<List<Shift>>? historyResult, String? historyError) =
        loaded[1] as (CachedResult<List<Shift>>?, String?);

    final Shift? current = currentResult?.data;
    DateTime? asOf = currentResult?.savedAt;
    bool fromCache = currentResult?.fromCache ?? false;
    final List<Shift> history = historyResult?.data ?? const <Shift>[];
    asOf ??= historyResult?.savedAt;
    fromCache = fromCache || (historyResult?.fromCache ?? false);

    if (!mounted) return;
    setState(() {
      _loading = false;
      _currentError = currentError;
      _historyError = historyError;
      _asOf = asOf;
      _fromCache = fromCache;
      if (currentError == null) _current = current;
      if (historyError == null) _history = history;
    });
  }

  Future<void> _openShift() async {
    final Shift? opened =
        await showOpenShiftSheet(context, companyId: widget.companyId);
    if (opened == null || !mounted) return;
    unawaited(OfflineQueue.flush());
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'اتفتحت الوردية برصيد افتتاحي '
          '${opened.openingFloat.toStringAsFixed(2)} ج.م.',
        ),
      ),
    );
  }

  Future<void> _closeShift() async {
    final Shift? current = _current;
    if (current == null) return;
    final Shift? closed = await showCloseShiftSheet(context, shift: current);
    if (closed == null || !mounted) return;
    unawaited(OfflineQueue.flush());
    await showShiftResultDialog(context, closed);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Column(
        children: <Widget>[
          ScreenHeader(
            title: 'الوردية والخزنة',
            flat: true,
            onBell: () => context.push('/notifications',
                extra: <String, dynamic>{'companyId': widget.companyId}),
            actions: <ScreenAction>[
              ScreenAction('تحديث', _load),
            ],
          ),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.primary,
              onRefresh: _load,
              child: _loading
            ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
            : ListView(
                padding: const EdgeInsets.all(AppSpace.l),
                children: <Widget>[
                  if (_fromCache) ...<Widget>[
                    _SnapshotNote(savedAt: _asOf),
                    const SizedBox(height: 12),
                  ],
                  if (_currentError != null)
                    _StatusErrorCard(
                      title: 'تعذّر تحميل حالة الوردية',
                      message: 'مش عارفين إذا كانت فيه وردية مفتوحة ولا لأ. '
                          'اتأكد من الشبكة وجرّب تاني، وما تفتحش وردية جديدة '
                          'قبل ما تتأكد.',
                      onRetry: _load,
                    )
                  else
                    // «مفيش وردية» من نسخة الجهاز مش يقين: الوردية ممكن تكون
                    // اتفتحت على جهاز تاني، فالبطاقة بتقول إنها غير مؤكدة.
                    _currentShiftCard(stale: _fromCache && _current == null),
                  if (_currentError != null && _current != null) ...<Widget>[
                    const SizedBox(height: 12),
                    _currentShiftCard(stale: true),
                  ],
                  const SizedBox(height: 24),
                  const Text('آخر الورديات', style: AppType.card),
                  const SizedBox(height: AppSpace.m),
                  if (_historyError != null) ...<Widget>[
                    _StatusErrorCard(
                      title: 'تعذّر تحميل آخر الورديات',
                      message: 'اللي تحت آخر حاجة معروفة قبل الخطأ، وممكن '
                          'تكون قديمة.',
                      onRetry: _load,
                    ),
                    if (_history.isNotEmpty) const SizedBox(height: 8),
                  ] else if (_history.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Text(
                        'مفيش ورديات مسجلة لسه.',
                        style: AppType.body
                            .copyWith(color: AppColors.textSecondary),
                      ),
                    ),
                  for (final Shift shift in _history) _historyTile(shift),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _currentShiftCard({bool stale = false}) {
    final Shift? current = _current;
    final bool open = current != null;

    return Container(
      padding: const EdgeInsets.all(AppSpace.xl),
      decoration: BoxDecoration(
        color: open ? AppColors.brandTint : AppColors.dangerSurface,
        borderRadius: BorderRadius.circular(AppRadius.sheet),
        border: Border.all(
          color: open ? AppColors.primary : AppColors.danger,
          width: 0.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                open ? Icons.lock_open : Icons.lock_outline,
                color: open ? AppColors.primary : AppColors.danger,
              ),
              const SizedBox(width: AppSpace.m),
              Text(
                open ? 'ورديتك مفتوحة' : 'مفيش وردية مفتوحة',
                style: AppType.card.copyWith(
                  color: open ? AppColors.primary : AppColors.danger,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (stale) ...<Widget>[
            Text(
              'دي آخر حالة معروفة قبل الخطأ، ومش مؤكدة.',
              style: AppType.metaS.copyWith(color: AppColors.warningStrong),
            ),
            const SizedBox(height: 6),
          ],
          if (current != null) ...<Widget>[
            Text(
              'اتفتحت ${_dateLabel(current.businessDate ?? current.openedAt)} '
              'الساعة ${_timeLabel(current.openedAt)}',
              style: AppType.body,
            ),
            const SizedBox(height: AppSpace.s),
            Text(
              'الرصيد الافتتاحي: ${current.openingFloat.toStringAsFixed(2)} ج.م',
              style: AppType.body,
            ),
            if (current.isFromPreviousDay) ...<Widget>[
              const SizedBox(height: AppSpace.m),
              Text(
                'الوردية دي من يوم سابق. لازم تتقفل بمعدود وفرق قبل أي حركة كاش النهاردة.',
                style: AppType.label.copyWith(color: AppColors.warningStrong),
              ),
            ],
          ] else
            const Text(
              'قبل أي بيع نقدي أو تحصيل كاش، افتح ورديتك وحدد الرصيد الافتتاحي.',
              style: AppType.body,
            ),
          const SizedBox(height: AppSpace.xl),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton.icon(
              onPressed: open ? _closeShift : _openShift,
              icon: Icon(open ? Icons.lock : Icons.lock_open),
              label: Text(open ? 'اقفل الوردية' : 'افتح وردية'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _historyTile(Shift shift) {
    final bool open = shift.isOpen;
    final double? expected = shift.expectedClosingBalance;
    final double? counted = shift.countedCash;
    final double? variance = shift.variance;

    final String subtitle = <String>[
      'افتتاحي ${shift.openingFloat.toStringAsFixed(2)}',
      if (expected != null) 'متوقع ${expected.toStringAsFixed(2)}',
      if (counted != null) 'معدود ${counted.toStringAsFixed(2)}',
    ].join(' • ');

    final Color varianceColor = variance == null || variance.abs() < 0.005
        ? AppColors.primary
        : (variance > 0 ? AppColors.infoStrong : AppColors.danger);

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
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  // عزل LTR للتاريخ والوقت: من غيره بيطلعوا معكوسين في RTL.
                  '\u202A${_dateLabel(shift.businessDate ?? shift.openedAt)} — '
                  '${_timeLabel(shift.openedAt)}\u202C',
                  style: AppType.card,
                ),
                const SizedBox(height: 2),
                Text(subtitle, style: AppType.metaS),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.m),
          if (open)
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.m, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.brandSurface,
                borderRadius: BorderRadius.circular(AppSpace.m),
              ),
              child: Text('مفتوحة',
                  style: AppType.metaS.copyWith(color: AppColors.primary)),
            )
          else if (variance != null)
            Text(
              // عزل LTR: من غيره إشارة الفرق بتطلع في آخر الرقم.
              '\u202A${variance >= 0 ? '+' : ''}${variance.toStringAsFixed(2)}\u202C',
              style: AppType.card.copyWith(color: varianceColor),
            ),
        ],
      ),
    );
  }
}

class _StatusErrorCard extends StatelessWidget {
  const _StatusErrorCard({
    required this.title,
    required this.message,
    required this.onRetry,
  });

  final String title;
  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpace.l),
      decoration: BoxDecoration(
        color: AppColors.dangerSurface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.danger, width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.cloud_off, color: AppColors.danger, size: 20),
              const SizedBox(width: AppSpace.m),
              Expanded(
                child: Text(
                  title,
                  style: AppType.card.copyWith(color: AppColors.danger),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.m),
          Text(message, style: AppType.body),
          const SizedBox(height: AppSpace.m),
          TextButton(
            onPressed: onRetry,
            child: const Text('إعادة المحاولة', style: AppType.label),
          ),
        ],
      ),
    );
  }
}

String _dateLabel(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

String _timeLabel(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// الشاشة شغالة من نسخة الجهاز: بتقول من إمتى عشان المندوب يقرر يثق فيها ولا
/// يستنى النت.
class _SnapshotNote extends StatelessWidget {
  const _SnapshotNote({required this.savedAt});

  final DateTime? savedAt;

  @override
  Widget build(BuildContext context) {
    final DateTime? at = savedAt;
    final String when = at == null
        ? 'آخر تحديث غير معروف'
        : 'آخر تحديث ${_two(at.day)}/${_two(at.month)} الساعة '
            '${_two(at.hour)}:${_two(at.minute)}';

    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.l, vertical: AppSpace.m),
      decoration: BoxDecoration(
        color: AppColors.warningSurface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.warningBorder, width: 0.5),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.cloud_off, size: 16, color: AppColors.warningStrong),
          const SizedBox(width: AppSpace.m),
          Expanded(
            child: Text(
              'مفيش اتصال — دي نسخة الجهاز ($when).',
              style: AppType.metaS.copyWith(color: AppColors.warningStrong),
            ),
          ),
        ],
      ),
    );
  }

  static String _two(int value) => value.toString().padLeft(2, '0');
}
