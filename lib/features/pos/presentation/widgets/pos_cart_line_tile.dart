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

  /// رسالة قصيرة للمستخدم (سعر مرفوض، صنف مقفول). الشاشة هي اللي بتعرضها.
  final ValueChanged<String>? onMessage;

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
    this.onMessage,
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
  late final FocusNode _priceFocusNode;
  String? _priceError;

  /// آخر سعر اتطبّق من الخانة. «تم» بيسيب التركيز، فالـcommit بيتنادى مرتين
  /// لنفس الرقم — الحاجز ده بيمنع تطبيقه مرتين.
  late double _lastCommittedPrice;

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

    // التركيز على خانة السعر = تحديد الرقم كله، والقرار بيتاخد عند الخروج
    // منها (أو زر «تم») مش مع كل حرف. الفحص حرف بحرف كان بيرجّع الخانة لأول
    // رقم تحت الحد الأدنى، فالمندوب ما كانش يقدر يكتب سعر جديد خالص.
    _priceFocusNode = FocusNode()..addListener(_onPriceFocusChanged);
    _lastCommittedPrice = widget.line.unitPrice;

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

    // مزامنة السعر — ما نلمسش الخانة وهي في إيد المندوب بيكتب فيها.
    if (widget.line.unitPrice != oldWidget.line.unitPrice &&
        !_priceFocusNode.hasFocus) {
      final text = widget.line.unitPrice.toStringAsFixed(2);
      _priceCtrl.text = text;
      _priceCtrl.selection = TextSelection.collapsed(offset: text.length);
      _lastCommittedPrice = widget.line.unitPrice;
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
    _priceFocusNode.removeListener(_onPriceFocusChanged);
    _priceFocusNode.dispose();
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
    if (price <= 0) return 'السعر لازم يكون أكبر من صفر';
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

  /// حقل سعر صغير للنسخة المضغوطة.
  ///
  /// القرار بيتاخد لما المندوب يخلص الكتابة (زر «تم» أو ما يسيب الخانة)،
  /// زي حسابي بالحرف. الفحص مع كل حرف كان بيرجّع الخانة لأول رقم تحت الحد
  /// الأدنى، فالسعر ما كانش بيتعدل أصلاً في حدود الأدنى والأعلى.
  ///
  /// الصنف اللي مله حدود سعر: الخانة مقفولة (`readOnly`) زي حسابي — السعر
  /// بيتعدل من شاشة الصنف، واللمسة بتقول له كده.
  Widget _compactPriceField() {
    final PosCartLine line = widget.line;
    final bool locked = !line.hasPriceRange;
    final Widget field = SizedBox(
      width: 56,
      height: 26,
      child: TextField(
        controller: _priceCtrl,
        focusNode: _priceFocusNode,
        readOnly: locked,
        textAlign: TextAlign.center,
        textInputAction: TextInputAction.done,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
        ],
        style: const TextStyle(
            fontSize: AppFontSize.s125, fontWeight: FontWeight.w700),
        onSubmitted: (_) => _commitPrice(),
        onChanged: (v) {
          if (_guardBarcode(
            v,
            _priceCtrl,
            line.unitPrice.toStringAsFixed(2),
          )) {
            return;
          }
          // بنشيل رسالة الخطأ القديمة بس، من غير ما نطبّق أو نرفض: القيمة
          // اللي على الشاشة لسه تحت التعديل.
          if (_priceError != null) setState(() => _priceError = null);
        },
        decoration: _inputDec(),
      ),
    );
    if (!locked) return field;
    // خانة مقفولة: مفيش كيبورد، واللمسة بتقول السعر بيتعدل منين.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        FocusManager.instance.primaryFocus?.unfocus();
        _say('السعر مقفول — بيتعدل من شاشة الصنف');
      },
      child: AbsorbPointer(child: field),
    );
  }

  /// رسالة للمستخدم: سطر أحمر تحت اسم الصنف + نفس الكلام على الشاشة
  /// (SnackBar) — الاتنين عشان الرسالة ما تتوهش في زحمة السلة.
  void _say(String message) {
    setState(() => _priceError = message);
    widget.onMessage?.call(message);
  }

  void _onPriceFocusChanged() {
    if (!mounted) return;
    if (_priceFocusNode.hasFocus) {
      // تحديد الرقم كله: أول رقم جديد بيمسح القديم، بدل ما يتضاف عليه.
      _priceCtrl.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _priceCtrl.text.length,
      );
      setState(() {});
      return;
    }
    setState(() {});
    _commitPrice();
  }

  /// بيطبّق السعر اللي في الخانة لو داخل حدود الصنف، أو بيرفضه برسالة
  /// فيها الحدود وبيرجّع السعر القديم.
  void _commitPrice() {
    final PosCartLine line = widget.line;
    final String raw = _priceCtrl.text.trim();

    if (raw.isEmpty) {
      _resetPrice();
      return;
    }
    // الصنف اللي مله حدود سعر مقفول: بنرجّع القيمة زي ما هي.
    if (!line.hasPriceRange) {
      _resetPrice();
      return;
    }
    final double? n = double.tryParse(raw);
    if (n == null) {
      _refusePrice('اكتب سعر صحيح');
      return;
    }
    final String? issue = _priceIssue(n);
    if (issue != null) {
      _refusePrice(issue);
      return;
    }
    if (n != _lastCommittedPrice) {
      _lastCommittedPrice = n;
      // سعر سليم اتطبق: رسالة الرفض القديمة مبقى لها معنى.
      if (_priceError != null) setState(() => _priceError = null);
      widget.onPriceChanged(n);
    }
    final String text = n.toStringAsFixed(2);
    _priceCtrl.text = text;
    _priceCtrl.selection = TextSelection.collapsed(offset: text.length);
  }

  void _refusePrice(String message) {
    _resetPrice();
    _say(message);
  }

  void _resetPrice() {
    final String keep = widget.line.unitPrice.toStringAsFixed(2);
    _priceCtrl.text = keep;
    _priceCtrl.selection = TextSelection.collapsed(offset: keep.length);
    if (_priceError != null && mounted) setState(() => _priceError = null);
  }

  /// سطر حدود السعر بيتعرض وقت التعديل أو لما السعر يترفض.
  bool get _showPriceHint =>
      widget.line.hasPriceRange &&
      (_priceFocusNode.hasFocus || _priceError != null);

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
                // حدود السعر بتظهر وانت بتعدّل السعر (أو لما السعر يترفض):
                // «أقل سعر 28 وأعلى سعر 36» — نفس سطر حسابي.
                if (_showPriceHint)
                  Text(
                    _priceError ?? widget.line.priceRangeMessage,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppFontSize.s10,
                      fontWeight: _priceError != null
                          ? FontWeight.w700
                          : FontWeight.w400,
                      color: _priceError != null
                          ? AppColors.danger
                          : AppColors.textSecondary,
                    ),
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
