import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';

import '../state/pos_cart_state.dart';

class PosBottomPanel extends StatefulWidget {
  /// وانت بتكتب في البحث: صف الخصم بيتشال عشان يفضّي مساحة للسلة، والصافي
  /// وزرار الدفع بيفضلوا زي ما هم.
  final bool compact;

  final PosCartState cart;
  final ValueChanged<double> onDiscountChanged;
  final VoidCallback onClearTap;
  final VoidCallback onPayTap;

  /// الوردية مفتوحة؟ لو لأ، زرار الدفع بيتحوّل لـ«افتح وردية» بدل ما يرفض
  /// الكاشير بعد ما يخلّص الفاتورة.
  final bool shiftOpen;
  final VoidCallback? onOpenShift;

  const PosBottomPanel({
    super.key,
    this.compact = false,
    required this.cart,
    required this.onDiscountChanged,
    required this.onClearTap,
    required this.onPayTap,
    this.shiftOpen = true,
    this.onOpenShift,
  });

  @override
  State<PosBottomPanel> createState() => _PosBottomPanelState();
}

class _PosBottomPanelState extends State<PosBottomPanel> {
  late final TextEditingController _discountCtrl;
  final _discountFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _discountCtrl = TextEditingController(
      text: widget.cart.discount > 0
          ? widget.cart.discount.toStringAsFixed(0)
          : '',
    );
    _discountCtrl.addListener(_onDiscountTextChanged);
  }

  @override
  void didUpdateWidget(PosBottomPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.cart.discount != oldWidget.cart.discount &&
        !_discountFocus.hasFocus) {
      _discountCtrl.text = widget.cart.discount > 0
          ? widget.cart.discount.toStringAsFixed(0)
          : '';
    }
  }

  @override
  void dispose() {
    _discountCtrl.removeListener(_onDiscountTextChanged);
    _discountCtrl.dispose();
    _discountFocus.dispose();
    super.dispose();
  }

  void _onDiscountTextChanged() {
    final value = double.tryParse(_discountCtrl.text.trim()) ?? 0;
    widget.onDiscountChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    final isEmpty = widget.cart.isEmpty;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(
          top: BorderSide(color: AppColors.border, width: 1),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      // ⬇️ SafeArea(bottom: true) مطلوب — لإضافة مساحة شريط الـ home indicator على iPhone
      // ولا يتعارض مع لوحة المفاتيح لأن PosPage يمرر MediaQuery.removeViewInsets
      child: SafeArea(
        top: false,
        bottom: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ─── صف 1: الأصناف (يمين) + الخصم (يسار) ───
              if (!widget.compact)
                Row(
                children: [
                  const Icon(Icons.shopping_bag_outlined,
                      size: 16, color: AppColors.textSecondary),
                  const SizedBox(width: 4),
                  Text(
                    'الأصناف: ${widget.cart.lineCount}',
                    style: const TextStyle(
                      fontSize: AppFontSize.s12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const Spacer(),
                  const Text('الخصم',
                      style: TextStyle(
                          fontSize: AppFontSize.s12, color: AppColors.textSecondary)),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 70,
                    height: 30,
                    child: TextField(
                      controller: _discountCtrl,
                      focusNode: _discountFocus,
                      textAlign: TextAlign.center,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      ],
                      style: const TextStyle(
                          fontSize: AppFontSize.s13, fontWeight: FontWeight.w700),
                      decoration: InputDecoration(
                        hintText: '0',
                        isDense: true,
                        contentPadding:
                            const EdgeInsets.symmetric(vertical: 6),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Text('ج.م',
                      style: TextStyle(
                          fontSize: AppFontSize.s12, color: AppColors.textSecondary)),
                ],
              ),
              const SizedBox(height: 8),

              // ─── صف 2: الصافي (يمين) + المبلغ (يسار كبير أخضر) ───
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text(
                    'الصافي',
                    style: TextStyle(
                      fontSize: AppFontSize.s15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${widget.cart.total.toStringAsFixed(2)} ج.م',
                    style: const TextStyle(
                      fontSize: AppFontSize.s26,
                      fontWeight: FontWeight.w900,
                      color: AppColors.primary,
                      height: 1,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // ─── صف 3: إلغاء (يمين) + دفع (يسار عريض) ───
              Row(
                children: [
                  Expanded(
                    flex: 1,
                    child: SizedBox(
                      height: 46,
                      child: OutlinedButton.icon(
                        onPressed: isEmpty ? null : widget.onClearTap,
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: const Text('إلغاء',
                            style: TextStyle(
                                fontSize: AppFontSize.s14,
                                fontWeight: FontWeight.w700)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.textSecondary,
                          side: BorderSide(
                            color: isEmpty ? AppColors.border : AppColors.textSecondary,
                            width: 1.2,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(23),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      height: 46,
                      child: ElevatedButton.icon(
                        onPressed: widget.shiftOpen
                            ? (isEmpty ? null : widget.onPayTap)
                            : widget.onOpenShift,
                        icon: Icon(
                          widget.shiftOpen
                              ? Icons.check_circle_outline
                              : Icons.lock_open,
                          size: 20,
                        ),
                        label: Text(
                            widget.shiftOpen ? 'دفع' : 'افتح وردية',
                            style: const TextStyle(
                                fontSize: AppFontSize.s15,
                                fontWeight: FontWeight.w800)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: AppColors.border,
                          disabledForegroundColor: AppColors.textSecondary,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(23),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

