// lib/features/shifts/presentation/shift_sheets.dart
//
// بوابة الوردية في تطبيق المندوب: نفس قاعدة الويب — وردية لكل شخص في اليوم،
// يفتحها ويقفلها بإيده بمعدود وفرق، ومفيش حركة كاش من غيرها.
//
// القرار النهائي في الداتابيز (trg_cash_transactions_require_open_shift)؛
// اللي هنا بيمنع المستخدم قبل ما يشوف رسالة خطأ، وبيوديه على طول لفتح الوردية.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';

import '../../../core/network/offline_queue.dart';
import '../data/shifts_repository.dart';
import '../domain/shift_models.dart';
import '../../../core/errors/user_message.dart';

/// يتأكد إن للمستخدم وردية مفتوحة النهاردة.
/// بيرجع `true` لما الحركة تسمح تكمل، و`false` لما المستخدم يقف أو يقفل.
Future<bool> ensureShiftOpen(
  BuildContext context, {
  required String companyId,
}) async {
  final User? user = Supabase.instance.client.auth.currentUser;
  if (user == null) return false;

  final ShiftsRepository repo = ShiftsRepository(Supabase.instance.client);

  Shift? shift;
  try {
    shift = (await repo.currentOpenShift(companyId: companyId, userId: user.id))
        .data;
  } on Object catch (error) {
    if (context.mounted) {
      _snack(context, 'تعذّر قراءة الوردية: ${userMessage(error)}', isError: true);
    }
    return false;
  }
  if (!context.mounted) return false;

  if (shift == null) {
    return _promptOpenShift(context, companyId: companyId);
  }

  if (shift.isFromPreviousDay) {
    final String day = _dateLabel(shift.businessDate ?? shift.openedAt);
    final Shift? closed = await showCloseShiftSheet(
      context,
      shift: shift,
      reason: 'ورديتك من يوم $day لسه مفتوحة. اقفلها بمعدود وفرق الأول، '
          'وبعدها افتح وردية النهاردة.',
    );
    if (closed == null || !context.mounted) return false;

    await showShiftResultDialog(context, closed);
    unawaited(_flushQueue());
    if (!context.mounted) return false;

    return _promptOpenShift(
      context,
      companyId: companyId,
      subtitle: 'قفلت وردية $day. افتح وردية النهاردة عشان الحركة تكمل.',
    );
  }

  return true;
}

Future<bool> _promptOpenShift(
  BuildContext context, {
  required String companyId,
  String? subtitle,
}) async {
  final bool? go = await showDialog<bool>(
    context: context,
    builder: (BuildContext ctx) => AlertDialog(
      title: const Text('وردية مفتوحة مطلوبة'),
      content: Text(
        subtitle ??
            'قبل أي حركة كاش لازم تفتح ورديتك وتحدد الرصيد الافتتاحي، '
                'عشان الخزنة تعرف المتوقع والمعدود والفرق.',
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('افتح وردية'),
        ),
      ],
    ),
  );

  if (go != true || !context.mounted) return false;

  final Shift? opened =
      await showOpenShiftSheet(context, companyId: companyId);
  if (opened == null) return false;

  unawaited(_flushQueue());
  return true;
}

Future<Shift?> showOpenShiftSheet(
  BuildContext context, {
  required String companyId,
}) {
  return showModalBottomSheet<Shift>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _OpenShiftSheet(companyId: companyId),
  );
}

Future<Shift?> showCloseShiftSheet(
  BuildContext context, {
  required Shift shift,
  String? reason,
}) {
  return showModalBottomSheet<Shift>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _CloseShiftSheet(shift: shift, reason: reason),
  );
}

/// المتوقع مقابل المعدود والفرق — نفس اللي بيتسجل على الوردية.
Future<void> showShiftResultDialog(BuildContext context, Shift shift) {
  final double expected = shift.expectedClosingBalance ?? 0;
  final double counted = shift.countedCash ?? 0;
  final double variance = shift.variance ?? (counted - expected);
  final String verdict = variance.abs() < 0.005
      ? 'مطابق'
      : (variance > 0 ? 'زيادة' : 'عجز');

  return showDialog<void>(
    context: context,
    builder: (BuildContext ctx) => AlertDialog(
      title: const Text('اتقفلت الوردية'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _amountRow('المتوقع', expected),
          const SizedBox(height: 6),
          _amountRow('المعدود', counted),
          const SizedBox(height: 6),
          _amountRow('الفرق ($verdict)', variance, bold: true),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('تمام'),
        ),
      ],
    ),
  );
}

// ════════════════════════════ فتح الوردية ════════════════════════════

class _OpenShiftSheet extends StatefulWidget {
  const _OpenShiftSheet({required this.companyId});

  final String companyId;

  @override
  State<_OpenShiftSheet> createState() => _OpenShiftSheetState();
}

class _OpenShiftSheetState extends State<_OpenShiftSheet> {
  final TextEditingController _floatCtrl =
      TextEditingController(text: '0');
  final ShiftsRepository _repo = ShiftsRepository(Supabase.instance.client);

  bool _saving = false;
  bool _loadingDefault = true;

  /// رصيد عهدة الكاش وقت الفتح. قرار محمد: ده هو الرصيد الافتتاحي، والفرق
  /// بيتقاس على العهدة — مش رقم حر بيكتبه المندوب كل يوم.
  double? _custodyCash;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadCustodyCash();
  }

  @override
  void dispose() {
    _floatCtrl.dispose();
    super.dispose();
  }

  /// بنقرا رصيد العهدة النقدي من نفس اللي شاشة العهدة بتقراه. لو الحساب مش
  /// مندوب عهدة (أو القراءة فشلت) بنسيب الحقل بإيده برصيد صفر.
  Future<void> _loadCustodyCash() async {
    double? cash;
    try {
      cash = await _repo.custodyCashBalance(companyId: widget.companyId);
    } on Object {
      cash = null;
    }
    if (!mounted) return;
    setState(() {
      _loadingDefault = false;
      _custodyCash = (cash != null && cash > 0) ? cash : null;
      if (_custodyCash != null) {
        _floatCtrl.text = _custodyCash!.toStringAsFixed(2);
      }
    });
  }

  Future<void> _submit() async {
    final double? value = _custodyCash ??
        double.tryParse(_floatCtrl.text.trim().replaceAll(',', '.'));
    if (value == null || value < 0) {
      setState(() => _error = 'اكتب رصيد افتتاحي صحيح (صفر أو أكتر).');
      return;
    }
    final String? userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) {
      setState(() => _error = 'لازم تسجل دخول من جديد.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final Shift shift = await _repo.openShift(
        companyId: widget.companyId,
        userId: userId,
        openingFloat: value,
      );
      if (!mounted) return;
      Navigator.pop(context, shift);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = _translate(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return _SheetShell(
      title: 'افتح وردية',
      children: <Widget>[
        const Text(
          'الرصيد الافتتاحي هو الكاش اللي في إيدك أول اليوم. '
          'كل حركة كاش بعد كده بتتحسب على الوردية دي لحد ما تقفلها.',
          style: TextStyle(fontSize: AppFontSize.s13, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 16),
        if (_loadingDefault)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 10),
                Text('بنجيب رصيد عهدتك...', style: TextStyle(fontSize: AppFontSize.s13)),
              ],
            ),
          )
        else if (_custodyCash != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.brandTint,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.primary),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'الرصيد الافتتاحي = رصيد عهدتك النقدي دلوقتي',
                  style: TextStyle(fontSize: AppFontSize.s125, color: AppColors.primary),
                ),
                const SizedBox(height: 6),
                Text(
                  '${_custodyCash!.toStringAsFixed(2)} ج.م',
                  style: const TextStyle(
                      fontSize: AppFontSize.s22, fontWeight: FontWeight.w900),
                ),
              ],
            ),
          )
        else
          TextField(
            controller: _floatCtrl,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
            ],
            decoration: const InputDecoration(
              labelText: 'الرصيد الافتتاحي (كاش في إيدك)',
              border: OutlineInputBorder(),
              suffixText: 'ج.م',
              helperText: 'مقدرناش نقرا رصيد عهدتك — اكتب الكاش اللي في إيدك',
            ),
          ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: 12),
          Text(
            _error!,
            style: const TextStyle(color: AppColors.danger, fontSize: AppFontSize.s13),
          ),
        ],
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: FilledButton(
            onPressed: _saving ? null : _submit,
            child: Text(_saving ? 'جارٍ الفتح...' : 'افتح الوردية'),
          ),
        ),
      ],
    );
  }
}

// ════════════════════════════ قفل الوردية ════════════════════════════

class _CloseShiftSheet extends StatefulWidget {
  const _CloseShiftSheet({required this.shift, this.reason});

  final Shift shift;
  final String? reason;

  @override
  State<_CloseShiftSheet> createState() => _CloseShiftSheetState();
}

class _CloseShiftSheetState extends State<_CloseShiftSheet> {
  final TextEditingController _countedCtrl = TextEditingController();
  final TextEditingController _notesCtrl = TextEditingController();
  final ShiftsRepository _repo = ShiftsRepository(Supabase.instance.client);

  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _countedCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final double? counted =
        double.tryParse(_countedCtrl.text.trim().replaceAll(',', '.'));
    if (counted == null || counted < 0) {
      setState(() => _error = 'اكتب المبلغ اللي عدّيته فعلاً (صفر أو أكتر).');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final Shift closed = await _repo.closeShift(
        shiftId: widget.shift.id,
        countedCash: counted,
        companyId: widget.shift.companyId,
        userId: widget.shift.userId,
        notes: _notesCtrl.text.trim().isEmpty
            ? null
            : _notesCtrl.text.trim(),
      );
      if (!mounted) return;
      Navigator.pop(context, closed);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = _translate(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final String opened = _timeLabel(widget.shift.openedAt);
    final String day =
        _dateLabel(widget.shift.businessDate ?? widget.shift.openedAt);

    return _SheetShell(
      title: 'اقفل الوردية',
      children: <Widget>[
        if (widget.reason != null) ...<Widget>[
          Text(
            widget.reason!,
            style: const TextStyle(
              fontSize: AppFontSize.s13,
              color: AppColors.warningStrong,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 14),
        ],
        Text(
          'وردية $day — اتفتحت $opened، افتتاحي '
          '${widget.shift.openingFloat.toStringAsFixed(2)} ج.م',
          style: const TextStyle(fontSize: AppFontSize.s13, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _countedCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          ],
          decoration: const InputDecoration(
            labelText: 'المعدود (الكاش اللي عدّيته)',
            border: OutlineInputBorder(),
            suffixText: 'ج.م',
            helperText: 'المتوقع بيتحسب من حركات الوردية، والفرق بيتسجل زي ما هو',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _notesCtrl,
          decoration: const InputDecoration(
            labelText: 'ملاحظات (اختياري)',
            border: OutlineInputBorder(),
          ),
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: 12),
          Text(
            _error!,
            style: const TextStyle(color: AppColors.danger, fontSize: AppFontSize.s13),
          ),
        ],
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: FilledButton(
            onPressed: _saving ? null : _submit,
            child: Text(_saving ? 'جارٍ القفل...' : 'اقفل الوردية'),
          ),
        ),
      ],
    );
  }
}

// ══════════════════════════════ أدوات ══════════════════════════════

class _SheetShell extends StatelessWidget {
  const _SheetShell({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Text(
                    title,
                    style: const TextStyle(
                        fontSize: AppFontSize.s18, fontWeight: FontWeight.bold),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

Widget _amountRow(String label, double amount, {bool bold = false}) {
  return Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: <Widget>[
      Text(label, style: TextStyle(fontSize: AppFontSize.s14, color: Colors.grey.shade700)),
      Text(
        '${amount.toStringAsFixed(2)} ج.م',
        style: TextStyle(
          fontSize: AppFontSize.s15,
          fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
        ),
      ),
    ],
  );
}

Future<void> _flushQueue() async {
  try {
    await OfflineQueue.flush();
  } on Object {
    // الطابور هيحاول تاني لوحده في أول فتح أو رجوع للتطبيق.
  }
}

void _snack(BuildContext context, String message, {bool isError = false}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: isError ? AppColors.danger : null,
    ),
  );
}

String _translate(Object error) {
  if (error is PostgrestException) {
    if (error.code == '23505') {
      return 'فيه وردية مفتوحة بالفعل. اقفلها الأول وبعدها افتح واحدة جديدة.';
    }
    if (error.message.contains('shift_already_closed')) {
      return 'الوردية دي اتقفلت خلاص.';
    }
    if (error.message.contains('counted_cash_required')) {
      return 'المعدود مطلوب.';
    }
  }
  if (error is ShiftsException) return error.message;
  return error.toString();
}

String _dateLabel(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

String _timeLabel(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
