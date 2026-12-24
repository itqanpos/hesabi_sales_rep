import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';

import '../../domain/barcode_input.dart';
import '../../domain/pos_models.dart';

class PosCartLineTile extends StatefulWidget {
  final PosCartLine line;
  /// بيرجّع الكمية اللي اتطبّقت فعلاً (مقصوصة على المتاح لو الرقم أكبر).
  final double Function(double newQty) onQuantityChanged;
  final ValueChanged<double> onPriceChanged;
  final VoidCallback onRemove;

  /// نسخة مضغوطة بسطر واحد لكل صنف. بتستعمل وانت بتكتب في البحث (الكيبورد
  /// مفتوح والمساحة ضيقة)، وترجع للسطرين أول ما البحث يتفضّى.
  final bool compact;

  /// مسحة باركود وقعت في خانة الكمية أو السعر. الكمية والسعر مش مكانها —
  /// الشاشة بتوجّهها لخانة البحث بدل ما تخرّب السطر (كمية 44 وإجمالي 1408
  /// من مسحة واحدة). الباراميتر بيوصّل الجزء الجديد من النص بس، عشان الشاشة
  /// تلمّ أرقام المسحة كلها.
  final ValueChanged<String>? onBarcodeScanned;

  /// مسحة شغالة على الشاشة دلوقتي (من فوق كل الخانات). الخانة بترفض أي إدخال
  /// لحد ما تخلص — الأرقام اللي بتتسرّب أثناء المسحة مش بتتراكم في الكمية.
  final ValueListenable<bool>? scannerMode;

  /// عند `true`، يُركَّز تلقائياً على حقل الكمية ثم يستدعي [onFocusConsumed]
  final bool shouldFocus;
  final VoidCallback? onFocusConsumed;

  const PosCartLineTile({
    super.key,
    required this.line,
    required this.onQuantityChanged,
    required this.onPriceChanged,
    required this.onRemove,
    this.compact = false,
    this.onBarcodeScanned,
    this.scannerMode,
    this.shouldFocus = false,
    this.onFocusConsumed,
  });

  @override
  State<PosCartLineTile> createState() => _PosCartLineTileState();
}

class _PosCartLineTileState extends State<PosCartLineTile> {
  late final FocusNode _qtyFocusNode;
  late final TextEditingController _qtyCtrl;
  late final TextEditingController _priceCtrl;
  String? _priceError;

  @override
  void initState() {
    super.initState();

    _qtyFocusNode = FocusNode();
    final qtyText = _fmtQty(widget.line.quantity);
    _qtyCtrl = TextEditingController(text: qtyText);
    _qtyCtrl.selection = TextSelection.collapsed(offset: qtyText.length);

    final priceText = widget.line.unitPrice.toStringAsFixed(2);
    _priceCtrl = TextEditingController(text: priceText);
    _priceCtrl.selection = TextSelection.collapsed(offset: priceText.length);

    // الخانة بترجع لكمية السلة لما تسيب التركيز ونصّها مش رقم. اتشافت مرة
    // خانة كمية فاضية في أول سطر بعد ما السطر يتضاف من البحث، والإجمالي
    // مظبوط (٣٢٫٠٠) — يعني كمية السلة ١ والنص هو اللي كان ضايع.
    _qtyFocusNode.addListener(_repairQtyTextOnBlur);

    // ⬇️ إذا ظهر السطر لأول مرة وshouldFocus=true → ركّز
    if (widget.shouldFocus) {
      _requestFocus();
    }
  }

  @override
  void didUpdateWidget(covariant PosCartLineTile oldWidget) {
    super.didUpdateWidget(oldWidget);

    // مزامنة الكمية مع السلة طول ما الخانة مش في التركيز — مش بس لما الكمية
    // تتغيّر. النص هو اللي بيتزامن مع كمية السلة، فمستحيل يفضل فاضي والسطر
    // كميته ١.
    if (!_qtyFocusNode.hasFocus) {
      final String text = _fmtQty(widget.line.quantity);
      if (_qtyCtrl.text != text) {
        _qtyCtrl.text = text;
        _qtyCtrl.selection = TextSelection.collapsed(offset: text.length);
      }
    }

    // مزامنة السعر
    if (widget.line.unitPrice != oldWidget.line.unitPrice) {
      final text = widget.line.unitPrice.toStringAsFixed(2);
      _priceCtrl.text = text;
    }

    // ⬇️ عند تغيّر shouldFocus من false → true → ركّز
    if (widget.shouldFocus && !oldWidget.shouldFocus) {
      _requestFocus();
    }
  }

  /// true معناها إن القيمة دي مسحة (أو مسحة شغالة دلوقتي) واترفضت: الخانة
  /// بترجع لقيمتها الحقيقية، والجزء الجديد بيتنقل للشاشة اللي توجّهه لخانة
  /// البحث.
  bool _guardBarcode(
    String value,
    TextEditingController ctrl,
    String keep,
  ) {
    final bool scanning = widget.scannerMode?.value ?? false;
    if (!scanning && !hasBarcodeDigitsAtEnd(value)) return false;

    // أثناء المسحة الخانة بترجع لقيمتها مع كل حرف، فالجزء اللي بيدخل دلوقتي
    // هو اللي بعد القيمة الأصلية.
    final String chunk = scanning &&
            value.length > keep.length &&
            value.startsWith(keep)
        ? value.substring(keep.length)
        : value;

    ctrl.text = keep;
    ctrl.selection = TextSelection.collapsed(offset: keep.length);
    if (widget.onBarcodeScanned != null) widget.onBarcodeScanned!(chunk);
    return true;
  }

  void _requestFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _qtyFocusNode.requestFocus();
      // حدد كل النص — كتابة الرقم الجديد تستبدل القديم
      _qtyCtrl.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _qtyCtrl.text.length,
      );
      widget.onFocusConsumed?.call();
    });
  }

  /// الخانة سابت التركيز: لو النص مش رقم (فاضي مثلاً)، بيرجع لكمية السلة.
  void _repairQtyTextOnBlur() {
    if (_qtyFocusNode.hasFocus) return;
    final String text = _fmtQty(widget.line.quantity);
    if (_qtyCtrl.text == text) return;
    if (double.tryParse(_qtyCtrl.text) != null) return;
    _qtyCtrl.text = text;
    _qtyCtrl.selection = TextSelection.collapsed(offset: text.length);
  }

  @override
  void dispose() {
    _qtyFocusNode.removeListener(_repairQtyTextOnBlur);
    _qtyFocusNode.dispose();
    _qtyCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  /// سعر برة نطاق الصنف؟ بيرجّع رسالة فيها الحدود، أو null لو مقبول.
  ///
  /// القاعدة (2026-12-21): السعر يتعدّل، بس في حدود الصنف — ممنوع تحت أقل
  /// سعر أو فوق أعلى سعر. نفس قاعدة الكاشير في حسابي.
  String? _priceIssue(double price) {
    final PosCartLine line = widget.line;
    if (price <= 0) {
      return line.priceRangeMessage.isNotEmpty
          ? line.priceRangeMessage
          : 'السعر لازم يكون أكبر من صفر';
    }
    // نفس قاعدة حسابي: الأرضية = max(حد الصنف الأدنى, min(الكتالوج, التكلفة)).
    if (line.priceFloor > 0 && price < line.priceFloor) {
      return line.priceRangeMessage.isNotEmpty
          ? line.priceRangeMessage
          : 'السعر أقل من الحد المسموح';
    }
    if (line.maxPrice != null && price > line.maxPrice!) {
      return line.priceRangeMessage.isNotEmpty
          ? line.priceRangeMessage
          : 'السعر أعلى من الحد المسموح';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    // سطر واحد زي حسابي بالحرف: الاسم · الكمية · السعر · الإجمالي · الحذف.
    return _buildOneLine();
  }

  /// حقل كمية صغير للنسخة المضغوطة (نفس الكنترولر ونفس السلوك).
  Widget _compactQtyField() {
    return SizedBox(
      width: 40,
      height: 26,
      child: TextField(
        controller: _qtyCtrl,
        focusNode: _qtyFocusNode,
        textAlign: TextAlign.center,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          _LeadingMinusFormatter(),
          FilteringTextInputFormatter.allow(RegExp(r'^-?\d*\.?\d{0,2}')),
        ],
        style: const TextStyle(
            fontSize: AppFontSize.s13, fontWeight: FontWeight.w800),
        onChanged: _onQtyChanged,
        decoration: _inputDec(),
      ),
    );
  }

  /// حقل سعر صغير للنسخة المضغوطة (نفس الكنترولر ونفس الفحص).
  Widget _compactPriceField() {
    return SizedBox(
      width: 56,
      height: 26,
      child: TextField(
        controller: _priceCtrl,
        // الصنف اللي مله حدود سعر: الخانة بتستقبل التركيز (عشان مسحة
        // الباركود اللي بتقع عليها تتنقل للبحث) لكن **السعر مستحيل يتغير** —
        // كل إدخال بيرجع للقيمة الحالية في `onChanged`.
        textAlign: TextAlign.center,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
        ],
        style: const TextStyle(
            fontSize: AppFontSize.s125, fontWeight: FontWeight.w700),
        onChanged: (v) {
          if (_guardBarcode(
            v,
            _priceCtrl,
            widget.line.unitPrice.toStringAsFixed(2),
          )) {
            return;
          }
          // مفيش حدود سعر للصنف = السعر مقفول: بنرجّع القيمة زي ما كانت
          // ومناديش onPriceChanged، فالسعر ما بيتغيرش أبدًا.
          if (!widget.line.hasPriceRange) {
            final String keep = widget.line.unitPrice.toStringAsFixed(2);
            _priceCtrl.text = keep;
            _priceCtrl.selection = TextSelection.collapsed(offset: keep.length);
            return;
          }
          final n = double.tryParse(v) ?? 0;
          final String? issue = _priceIssue(n);
          if (issue != null) {
            setState(() => _priceError = issue);
            _priceCtrl.text = widget.line.unitPrice.toStringAsFixed(2);
            _priceCtrl.selection =
                TextSelection.collapsed(offset: _priceCtrl.text.length);
            return;
          }
          if (_priceError != null) setState(() => _priceError = null);
          if (n > 0) widget.onPriceChanged(n);
        },
        decoration: _inputDec(),
      ),
    );
  }

  /// سطر واحد زي حسابي: الاسم (باقي العرض + ellipsis) · الكمية · السعر ·
  /// الإجمالي · الحذف. مفيش labels جنب الخانات على 390.
  Widget _buildOneLine() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: AppColors.border, width: 0.5),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  widget.line.productName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: AppFontSize.s125, fontWeight: FontWeight.w700),
                ),
                if (widget.line.unitName.isNotEmpty)
                  Text(
                    widget.line.unitName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: AppFontSize.s10,
                        color: AppColors.textSecondary),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          _compactQtyField(),
          const SizedBox(width: 4),
          _compactPriceField(),
          const SizedBox(width: 6),
          SizedBox(
            width: 74,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerEnd,
              child: Text(
                '${widget.line.lineTotal.toStringAsFixed(2)} ج.م',
                textAlign: TextAlign.end,
                maxLines: 1,
                style: const TextStyle(
                    fontSize: AppFontSize.s125,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary),
              ),
            ),
          ),
          InkWell(
            onTap: widget.onRemove,
            borderRadius: BorderRadius.circular(4),
            child: const Padding(
              padding: EdgeInsets.all(2),
              child: Icon(Icons.close,
                  size: 14, color: AppColors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  void _onQtyChanged(String v) {
    // مسحة باركود وقعت هنا (أو مسحة شغالة على الشاشة): بنرجّع
    // الكمية زي ما كانت، والأرقام بتتنقل لخانة البحث.
    if (_guardBarcode(v, _qtyCtrl, _fmtQty(widget.line.quantity))) {
      return;
    }

    // فاضي أو مش رقم: بنسيب الخانة زي ما هي لحد ما يكتب،
    // وبنسيب كمية السلة زي ما هي (مش صفر).
    final double? n = double.tryParse(v);
    if (n == null) return;

    // صفر أو سالب مش مسحة صامتة: بنرجّع الرقم زي ما كان وبنطلب
    // نفس تأكيد الحذف بتاع زر X. (قبل كده «-5» كانت بتمسح السطر
    // وتسيب الرقم على 1 من غير ما حد يسأل.)
    if (n <= 0) {
      final String current = _fmtQty(widget.line.quantity);
      _qtyCtrl.text = current;
      _qtyCtrl.selection =
          TextSelection.collapsed(offset: current.length);
      widget.onRemove();
      return;
    }

    // اللي بيرجع هو الكمية الفعلية بعد القص على المتاح.
    final double applied = widget.onQuantityChanged(n);
    final String text = _fmtQty(applied);
    if (text != v) {
      _qtyCtrl.text = text;
      _qtyCtrl.selection =
          TextSelection.collapsed(offset: text.length);
    }
  }

  static String _fmtQty(double v) {
    if (v == v.roundToDouble()) return v.toStringAsFixed(0);
    return v.toStringAsFixed(2);
  }

  InputDecoration _inputDec() => InputDecoration(
        isDense: true,
        filled: true,
        fillColor: AppColors.surfaceGray,
        contentPadding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: AppColors.border),
        ),
      );
}

/// «−» وسط/آخر رقم = بداية جديدة: «1-» بتتحول لـ«-» بدل ما الحرف يتشال
/// والنص يبقى «15».
class _LeadingMinusFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final String text = newValue.text;
    if (text.length > oldValue.text.length && text.endsWith('-')) {
      return TextEditingValue(
        text: '-',
        selection: const TextSelection.collapsed(offset: 1),
      );
    }
    return newValue;
  }
}
