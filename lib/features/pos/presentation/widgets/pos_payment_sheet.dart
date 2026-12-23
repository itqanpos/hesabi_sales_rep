import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';

import '../../../sales/domain/sales_models.dart';
import '../../../shifts/presentation/shift_sheets.dart';
import '../../data/pos_repository.dart';
import '../../domain/amount_input.dart';
import '../../domain/barcode_input.dart';
import 'scanner_burst_capture.dart';
import '../../domain/pos_models.dart';
import '../state/pos_cart_state.dart';
import '../../../../core/errors/user_message.dart';

class PosPaymentSheet extends StatefulWidget {
  final String companyId;
  final PosCartState cart;
  final PosRepository repo;

  const PosPaymentSheet({
    super.key,
    required this.companyId,
    required this.cart,
    required this.repo,
  });

  static Future<SaleCreationResult?> show(
    BuildContext context, {
    required String companyId,
    required PosCartState cart,
    required PosRepository repo,
  }) {
    return showModalBottomSheet<SaleCreationResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => PosPaymentSheet(
        companyId: companyId,
        cart: cart,
        repo: repo,
      ),
    );
  }

  @override
  State<PosPaymentSheet> createState() => _PosPaymentSheetState();
}

class _PaymentInput {
  String method;
  double amount;

  /// رسالة تحت الخانة: مسحة باركود أو تعدّي الحد. null لما الرقم سليم.
  String? error;

  /// القيمة اللي كانت في الخانة قبل ما الكاشير يبدأ يكتب فيها. الرفض بيرجّع
  /// لها، مش للتعديل الأخير — وإلا البادئة اللي اتكتبت بتفضل مبلغًا مقبولًا.
  String? editSnapshot;
  final TextEditingController controller;
  final FocusNode focusNode = FocusNode();
  _PaymentInput({required this.method, required this.amount})
      : controller = TextEditingController(
            text: amount == 0 ? '' : amount.toStringAsFixed(2)) {
    focusNode.addListener(() {
      if (focusNode.hasFocus) editSnapshot = controller.text;
    });
  }
  void dispose() {
    focusNode.dispose();
    controller.dispose();
  }
}

class _PosPaymentSheetState extends State<PosPaymentSheet> {
  late List<_PaymentInput> _payments;
  bool _isCredit = false;
  bool _saving = false;

  /// بانر خطأ جوّه الشيت — بيفضل ظاهر لحد المحاولة الجاية.
  String? _errorBanner;

  /// آخر مرة اتحذّر إن مسحة وقعت في خانة المبلغ — المسحة الواحدة بتضرب
  /// onChanged كذا مرة، ومش عايزين رسالة لكل حرف.
  DateTime? _barcodeWarnedAt;

  /// مسحة شغالة دلوقتي: خانة المبلغ بترفض أي إدخال لحد ما تخلص، فالأرقام
  /// اللي بتتسرّب مش بتتراكم في المبلغ.
  final ValueNotifier<bool> _scannerMode = ValueNotifier<bool>(false);

  /// الشاشة دي شيت فوق شاشة البيع، فبتاخد المسحة لوحدها: الشاشة اللي تحتها
  /// بتوقف التقاطها طول ما الشيت مفتوح.
  late final ScannerBurstCapture _scannerCapture = ScannerBurstCapture(
    onBarcode: _onScannedBarcode,
    onBurstChanged: (bool active) => _scannerMode.value = active,
  );

  /// المسحة كاملة وصلت: بنرجّع كل خانات المبلغ لقيمها وبنقول للكاشير.
  void _onScannedBarcode(String code) {
    for (final _PaymentInput p in _payments) {
      final String back = p.amount == 0 ? '' : p.amount.toStringAsFixed(2);
      p.controller.text = back;
      p.controller.selection = TextSelection.collapsed(offset: back.length);
      p.error = kBarcodeAsAmountMessage;
    }
    if (mounted) setState(() {});
    _warnBarcodeOnce();
  }

  void _warnBarcodeOnce() {
    final DateTime now = DateTime.now();
    final DateTime? last = _barcodeWarnedAt;
    if (last != null && now.difference(last).inMilliseconds < 1500) return;
    _barcodeWarnedAt = now;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content:
          Text('دي مسحة باركود، مش مبلغ. اقفل الدفع وامسح في شاشة البيع.'),
      duration: Duration(seconds: 3),
    ));
  }

  /// مسحة في خانة المبلغ: القارئ بيبعت لمكان التركيز، والتركيز هنا أول ما
  /// تتفتح شاشة الدفع. «6221031040115» كـمبلغ مش بيعة، فبنرجّع المبلغ زي ما
  /// كان وبنقول للكاشير يمسح في شاشة البيع.
  void _rejectBarcodeAmount(_PaymentInput p) {
    final String back = p.amount == 0 ? '' : p.amount.toStringAsFixed(2);
    p.controller.text = back;
    p.controller.selection = TextSelection.collapsed(offset: back.length);
    if (mounted) setState(() => p.error = kBarcodeAsAmountMessage);
    _warnBarcodeOnce();
  }

  @override
  void initState() {
    super.initState();
    // القيمة الافتراضية = الإجمالي المطلوب (إن كان موجبًا)، وإلا 0
    _payments = [
      _PaymentInput(
        method: 'cash',
        amount: _settlementTotal > 0 ? _settlementTotal : 0,
      ),
    ];
    _scannerCapture.attach();
  }

  @override
  void dispose() {
    _scannerCapture.detach();
    _scannerMode.dispose();
    for (final p in _payments) {
      p.dispose();
    }
    super.dispose();
  }

  double get _cartTotal => widget.cart.total;
  double get _customerBalance => widget.cart.customerBalance;
  double get _settlementTotal => _customerBalance + _cartTotal;
  double get _totalPaid =>
      _payments.fold(0.0, (s, p) => s + p.amount);

  double get _remaining {
    final r = _settlementTotal - _totalPaid;
    return r > 0 ? r : 0;
  }

  /// الزيادة تُحسب على "المطلوب الفعلي" (لا يمكن أن يكون سالبًا).
  /// إن كان _settlementTotal <= 0، فالمطلوب = 0، والزيادة = كل المدفوع.
  double get _overpay {
    final required = _settlementTotal > 0 ? _settlementTotal : 0;
    final o = _totalPaid - required;
    return o > 0 ? o : 0;
  }

  void _addPayment() {
    setState(() {
      _payments.add(_PaymentInput(
        method: 'cash',
        amount: _remaining > 0 ? _remaining : 0,
      ));
    });
  }

  void _removePayment(int i) {
    setState(() {
      _payments[i].dispose();
      _payments.removeAt(i);
      if (_payments.isEmpty) {
        _payments.add(_PaymentInput(method: 'cash', amount: 0));
      }
    });
  }

  /// «إتمام البيع» بيتقفل لحد ما الدفعة تبقى مكتملة: مبلغ مكتوب في «دفع»،
  /// أو عميل مختار في «آجل». الزر المفتوح على طول كان بيخلّي الكاشير يدوس
  /// قبل ما يكتب المبلغ وياخد رسالة خطأ.
  bool get _canSubmit {
    if (_saving || widget.cart.isEmpty) return false;
    if (_isCredit) return widget.cart.hasCustomer;
    if (_settlementTotal <= 0) return true;
    return _totalPaid > 0;
  }

  Future<void> _submit() async {
    if (widget.cart.isEmpty) return;
    if (!_isCredit && _payments.isEmpty) return;

    if (_isCredit && !widget.cart.hasCustomer) {
      _snack('البيع الآجل يتطلب اختيار عميل', isError: true);
      return;
    }

    // التحقق من "الدفع" فقط إذا كان هناك مبلغ فعلي مطلوب (> 0)
    if (!_isCredit && _settlementTotal > 0 && _totalPaid <= 0) {
      _snack('أدخل مبلغاً أكبر من صفر', isError: true);
      return;
    }

    if (!_isCredit &&
        _totalPaid < _cartTotal &&
        !widget.cart.hasCustomer) {
      _snack('الدفع الجزئي يتطلب اختيار عميل', isError: true);
      return;
    }

    final List<PaymentEntry> payments = _isCredit
        ? <PaymentEntry>[]
        : _payments
            .where((p) => p.amount > 0)
            .map((p) => PaymentEntry(method: p.method, amount: p.amount))
            .toList();

    // بوابة الوردية: أي جزء نقدي في الفاتورة لازم يكون جوّه وردية مفتوحة.
    // الآجل مش بيمسّ كاش، فمش محتاج وردية.
    final bool hasCash =
        payments.any((PaymentEntry p) => p.method == 'cash');
    if (hasCash) {
      final bool allowed =
          await ensureShiftOpen(context, companyId: widget.companyId);
      if (!allowed) return;
      if (!mounted) return;
    }

    setState(() {
      _saving = true;
      // بانر الخطأ بيتشال مع كل محاولة، فالرسالة بتطلع تاني لو الفشل اتكرر.
      _errorBanner = null;
    });
    try {
      // المبلغ اللي بيتحسب على الفاتورة نفسها (مش أكتر من الإجمالي) — نفس
      // اللي الـrepository بيحسبه، ومحتاجينه هنا عشان نبني إيصال محلي لو
      // البيعة اتحفظت على الجهاز بس.
      final double appliedToSale = _totalPaid > widget.cart.total
          ? widget.cart.total
          : _totalPaid;

      final SaleCreationResult result = await widget.repo.createSale(
        companyId: widget.companyId,
        customerId: widget.cart.customer?.id,
        lines: widget.cart.lines,
        payments: payments,
        discount: widget.cart.discount,
        buildLocalDetail: (String clientUuid, String localRef) => _localDetail(
          clientUuid: clientUuid,
          localRef: localRef,
          appliedToSale: _isCredit ? 0 : appliedToSale,
        ),
      );

      if (!mounted) return;
      Navigator.pop(context, result);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      // رسالة رفض العهدة بتيجي من القاعدة بمعرّف الصنف؛ بنمرّر الأسماء من
      // السلة عشان تقول اسم الصنف اللي المندوب شايفه.
      _snack('فشل: ${userMessage(e, productNamesById: _cartProductNames())}',
          isError: true);
    }
  }

  /// معرّف الصنف → اسمه، من سلة البيعة الحالية.
  Map<String, String> _cartProductNames() => <String, String>{
        for (final PosCartLine line in widget.cart.lines)
          line.productId: line.productName,
      };

  /// نسخة الفاتورة اللي بتتحفظ على الجهاز. بتحمل المرجع المحلي (م-12) كرقم
  /// فاتورة لحد ما السيرفر يدّيها رقمها الرسمي بعد المزامنة.
  SaleDetail _localDetail({
    required String clientUuid,
    required String localRef,
    required double appliedToSale,
  }) {
    final double total = widget.cart.total;
    return SaleDetail(
      id: clientUuid,
      invoiceNumber: localRef,
      customerId: widget.cart.customer?.id,
      customerName: widget.cart.customer?.name ?? 'عميل نقدي',
      customerPhone: widget.cart.customer?.phone,
      saleDate: DateTime.now(),
      status: 'pending_sync',
      paymentStatus: appliedToSale >= total && total > 0
          ? 'paid'
          : (appliedToSale > 0 ? 'partial' : 'unpaid'),
      subtotal: widget.cart.subtotal,
      discount: widget.cart.discount,
      taxAmount: 0,
      total: total,
      paidAmount: appliedToSale,
      items: <SaleItemLine>[
        for (final PosCartLine line in widget.cart.lines)
          SaleItemLine(
            id: line.key,
            productId: line.productId,
            productName: line.productName,
            unitId: line.unitId,
            unitName: line.unitName,
            quantity: line.quantity,
            unitPrice: line.unitPrice,
            lineTotal: line.lineTotal,
          ),
      ],
    );
  }

  /// رسالة الخطأ بقت بانر جوّه الشيت فوق، مش SnackBar تحت.
  ///
  /// السنيك بار كان بيطلع تحت يمين، طرفه بيتقطع، وبيختفي في ثواني — والمندوب
  /// بيقعد يدوس «إتمام» من غير ما يعرف السبب (تقرير طارق على 576). البانر
  /// بيفضل ظاهر لحد المحاولة الجاية أو قفل الشيت.
  void _snack(String msg, {bool isError = false}) {
    if (isError) {
      setState(() => _errorBanner = msg);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: AppColors.success),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Handle
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 10, bottom: 8),
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                        color: AppColors.border,
                        borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                if (_errorBanner != null) ...<Widget>[
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    decoration: BoxDecoration(
                      color: AppColors.dangerLight,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: AppColors.danger.withOpacity(0.35)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Icon(Icons.error_outline,
                            size: 18, color: AppColors.danger),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _errorBanner!,
                            style: const TextStyle(
                                color: AppColors.danger,
                                fontSize: AppFontSize.s12,
                                fontWeight: FontWeight.w700,
                                height: 1.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                // Title
                Row(
                  children: [
                    const Text('الدفع',
                        style: TextStyle(
                            fontSize: AppFontSize.s20,
                            fontWeight: FontWeight.w800)),
                    const Spacer(),
                    IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close)),
                  ],
                ),
                // Customer
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                      color: AppColors.payFieldFill,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.payFieldBorder)),
                  child: Row(
                    children: [
                      const Icon(Icons.person,
                          color: AppColors.textSecondary, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          widget.cart.customer?.name ?? 'عميل نقدي',
                          style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: AppFontSize.s15),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // Settlement Totals (Previous Balance + Invoice + Total Required)
                // مربع الإجماليات — التركواز الوحيد في الشيت كله.
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                  decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: <Color>[
                          AppColors.payTotalsStart,
                          AppColors.payTotalsEnd,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(16)),
                  child: Column(
                    children: [
                      _row('الإجمالي', '${_cartTotal.toStringAsFixed(2)} ج.م',
                          onGradient: true),
                      if (widget.cart.hasCustomer &&
                          _customerBalance != 0) ...[
                        const SizedBox(height: 8),
                        _row('الرصيد السابق',
                            '${_customerBalance.toStringAsFixed(2)} ج.م',
                            onGradient: true),
                      ],
                      const SizedBox(height: 10),
                      // «المطلوب» على شريط أفتح — الرقم اللي بيتدفع.
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                            color: AppColors.payTotalsBar,
                            borderRadius: BorderRadius.circular(10)),
                        child: _row(
                            'المطلوب',
                            '${_settlementTotal.toStringAsFixed(2)} ج.م',
                            emphasized: true,
                            onGradient: true),
                      ),
                      const SizedBox(height: 10),
                      _row('المدفوع',
                          '${_totalPaid.toStringAsFixed(2)} ج.م',
                          onGradient: true),
                      const SizedBox(height: 8),
                      _row('المتبقي',
                          '${_remaining.toStringAsFixed(2)} ج.م',
                          onGradient: true,
                          valueColor: AppColors.payRemaining),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                // Pay / Credit toggle
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                        value: false,
                        label: Text('دفع'),
                        icon: Icon(Icons.payments, size: 16)),
                    ButtonSegment(
                        value: true,
                        label: Text('آجل'),
                        icon: Icon(Icons.schedule, size: 16)),
                  ],
                  selected: {_isCredit},
                  onSelectionChanged: (s) =>
                      setState(() => _isCredit = s.first),
                  style: SegmentedButton.styleFrom(
                    backgroundColor: AppColors.payFieldFill,
                    foregroundColor: AppColors.textSecondary,
                    selectedBackgroundColor: AppColors.surface,
                    selectedForegroundColor: AppColors.text,
                    side: const BorderSide(color: AppColors.payFieldBorder),
                  ),
                ),
                const SizedBox(height: 16),

                if (!_isCredit) ...[
                  // Payment methods section title
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Text('طرق الدفع',
                        style: TextStyle(
                            fontSize: AppFontSize.s14,
                            fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(height: 8),
                  // Payment methods rows
                  for (int i = 0; i < _payments.length; i++) ...[
                    _paymentRow(i),
                    const SizedBox(height: 8),
                  ],
                  // Add payment method
                  CustomPaint(
                    painter: _DashedBorderPainter(
                      color: AppColors.payFieldBorder,
                      radius: 12,
                    ),
                    child: TextButton.icon(
                      onPressed: _addPayment,
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.textSecondary,
                        minimumSize: const Size.fromHeight(48),
                      ),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('إضافة طريقة دفع'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Status banner (green if settled, red if remaining)
                  _remainingBanner(),
                ] else ...[
                  // Credit info banner
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                        color: AppColors.warningLight,
                        borderRadius: BorderRadius.circular(12)),
                    child: const Row(
                      children: [
                        Icon(Icons.info_outline,
                            size: 20, color: AppColors.warning),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'سيتم إضافة كامل قيمة الفاتورة إلى رصيد العميل.',
                            style: TextStyle(
                                fontSize: AppFontSize.s13,
                                color: AppColors.warning,
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 20),
                // Big green submit button
                SizedBox(
                  height: 56,
                  child: ElevatedButton.icon(
                    onPressed: _canSubmit ? _submit : null,
                    icon: _saving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: Colors.white))
                        : const Icon(Icons.check_circle_outline),
                    label: Text(
                      _saving ? 'جاري الحفظ...' : 'إتمام البيع',
                      style: const TextStyle(
                          fontSize: AppFontSize.s16, fontWeight: FontWeight.w800),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.payAction,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: AppColors.border,
                      disabledForegroundColor: AppColors.textSecondary,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(28)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(String label, String value,
      {bool emphasized = false,
      Color? color,
      bool onGradient = false,
      Color? valueColor}) {
    final fontSize = emphasized ? 20.0 : 14.0;
    final Color labelColor =
        color ?? (onGradient ? AppColors.payOnGradientLabel : AppColors.text);
    final Color numberColor =
        valueColor ?? color ?? (onGradient ? Colors.white : AppColors.text);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label,
            style: TextStyle(
                fontSize: fontSize - 2,
                fontWeight:
                    emphasized ? FontWeight.w800 : FontWeight.w600,
                color: labelColor)),
        Text(value,
            style: TextStyle(
                fontSize: fontSize,
                fontWeight: emphasized ? FontWeight.w900 : FontWeight.w700,
                color: numberColor)),
      ],
    );
  }

  Widget _paymentRow(int i) {
    final p = _payments[i];
    return Row(
      children: [
        // Method dropdown
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          decoration: BoxDecoration(
            color: AppColors.payFieldFill,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.payFieldBorder),
          ),
          child: DropdownButton<String>(
            value: p.method,
            underline: const SizedBox.shrink(),
            icon: const Icon(Icons.arrow_drop_down,
                color: AppColors.textSecondary),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontSize: AppFontSize.s13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
            items: PaymentEntry.methods.map((m) {
              return DropdownMenuItem(
                value: m,
                child: Text(PaymentEntry.label(m)),
              );
            }).toList(),
            onChanged: (v) {
              if (v != null) setState(() => p.method = v);
            },
          ),
        ),
        const SizedBox(width: 8),
        // Amount input
        Expanded(
          child: TextField(
            controller: p.controller,
            focusNode: p.focusNode,
            keyboardType: const TextInputType.numberWithOptions(
                decimal: true),
            inputFormatters: [
              AmountInputFormatter(snapshot: () => p.editSnapshot ?? '', (String? message) {
                // الرسالة بتتعرض تحت الخانة نفسها: الـSnackBar كان بيروح
                // تحت الشيت ومحدش بيشوفه.
                if (p.error == message) return;
                if (!mounted) return;
                setState(() => p.error = message);
              }),
            ],
            style: const TextStyle(
                fontSize: AppFontSize.s16, fontWeight: FontWeight.w800),
            decoration: InputDecoration(
              errorText: p.error,
              isDense: true,
              suffixText: 'ج.م',
              filled: true,
              fillColor: AppColors.surface,
              border: const OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(10)),
                borderSide: BorderSide(color: AppColors.payFieldBorder),
              ),
              enabledBorder: const OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(10)),
                borderSide: BorderSide(color: AppColors.payFieldBorder),
              ),
              focusedBorder: const OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(10)),
                borderSide: BorderSide(color: AppColors.payFieldBorder),
              ),
              contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12, vertical: 14),
            ),
            onChanged: (v) {
              // مسحة شغالة دلوقتي أو القيمة نفسها مسحة: المبلغ ما يتغيرش.
              if (_scannerMode.value || hasBarcodeDigitsAtEnd(v)) {
                _rejectBarcodeAmount(p);
                return;
              }
              setState(
                  () => p.amount = double.tryParse(v) ?? 0);
            },
          ),
        ),
        if (_payments.length > 1) ...[
          const SizedBox(width: 4),
          IconButton(
            icon: const Icon(Icons.close, color: AppColors.danger, size: 20),
            onPressed: () => _removePayment(i),
          ),
        ],
      ],
    );
  }

  Widget _remainingBanner() {
    // «المتبقي» بقى مكتوب في المربع (الصف الذهبي)، فالبانر الأحمر تكرار
    // بيلخبط. الباقي (زيادة/باقي للعميل/مطابق) بيفضل زي ما هو.
    if (_remaining > 0.001 && _settlementTotal > 0) {
      return const SizedBox.shrink();
    }

    final Color color;
    final IconData icon;
    final String label;

    if (_settlementTotal <= 0 && _totalPaid <= 0) {
      // المطلوب سالب أو صفر، ولم يُدفع شيء → مغطى بالرصيد
      color = AppColors.success;
      icon = Icons.check_circle;
      label = 'الرصيد السابق يغطي الفاتورة — لا مبلغ مطلوب';
    } else if (_remaining > 0.001) {
      color = AppColors.danger;
      icon = Icons.pending_outlined;
      label = 'المتبقي: ${_remaining.toStringAsFixed(2)} ج.م';
    } else if (_overpay > 0.001) {
      color = AppColors.success;
      // مع عميل مسجّل: الزيادة بتتحول لرصيد له. من غير عميل: مفيش رصيد
      // تتحول له، فالمبلغ ده باقي بيت رجع للعميل كاش — لازم الكاشير يعرف
      // كده صريح، وإلا هيفضل في الدرج من غير حساب.
      icon = widget.cart.customer != null
          ? Icons.trending_up
          : Icons.assignment_return_outlined;
      label = widget.cart.customer != null
          ? 'زيادة: ${_overpay.toStringAsFixed(2)} ج.م (تُضاف لرصيد العميل)'
          : 'الباقي للعميل: ${_overpay.toStringAsFixed(2)} ج.م — يُرجّع كاش';
    } else {
      color = AppColors.success;
      icon = Icons.check_circle;
      label = 'المدفوع مطابق للمطلوب';
    }

    return Container(
      padding:
          const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(label,
                style: TextStyle(
                    fontSize: AppFontSize.s13,
                    fontWeight: FontWeight.w700,
                    color: color)),
          ),
          Text('${_totalPaid.toStringAsFixed(2)} ج.م',
              style: TextStyle(
                  fontSize: AppFontSize.s15,
                  fontWeight: FontWeight.w900,
                  color: color)),
        ],
      ),
    );
  }
}

/// إطار منقّط حوالين «إضافة طريقة دفع» — الشكل المعتمد في شيت الدفع.
class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final Path path = Path()
      ..addRRect(RRect.fromRectAndRadius(
        Offset.zero & size,
        Radius.circular(radius),
      ));
    const double dash = 6;
    const double gap = 4;
    for (final PathMetric metric in path.computeMetrics()) {
      double distance = 0;
      while (distance < metric.length) {
        final double next = distance + dash;
        canvas.drawPath(
          metric.extractPath(distance, next.clamp(0, metric.length)),
          paint,
        );
        distance = next + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
