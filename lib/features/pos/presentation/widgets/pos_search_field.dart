import 'package:flutter/material.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';

class PosSearchField extends StatefulWidget {
  final TextEditingController controller;

  /// كيبورد الشاشة. الشاشة بتمسكه عشان ترجّع التركيز على الخانة بعد اختيار
  /// صنف، فأول حرف جديد يمسح النص القديم.
  final FocusNode? focusNode;

  final ValueChanged<String> onChanged;
  final VoidCallback? onScannerTap;
  final VoidCallback? onClear;

  /// Enter من قارئ باركود (USB/بلوتوث) أو من الكيبورد. بيوصل بنفس النص
  /// المكتوب، واللي بينادي هو اللي يقرر يضيف الصنف على طول ولا لأ.
  final ValueChanged<String>? onSubmitted;

  /// دوسة على الخانة. الشاشة بتستخدمها عشان تحدد النص كله بعد ما تختار صنف،
  /// فأول حرف جديد بيمسح القديم.
  final VoidCallback? onTap;

  const PosSearchField({
    super.key,
    required this.controller,
    this.focusNode,
    required this.onChanged,
    this.onScannerTap,
    this.onClear,
    this.onSubmitted,
    this.onTap,
  });

  @override
  State<PosSearchField> createState() => _PosSearchFieldState();
}

class _PosSearchFieldState extends State<PosSearchField> {
  /// الخانة بتاخد التركيز تاني (فتح البحث، رجوع للشاشة، F2 على الديسكتوب):
  /// النص القديم بيتحدد كله، فأول حرف جديد بيمسحه ويكتب مكانه بدل ما
  /// الكاشير يمسحه حرف حرف.
  ///
  /// التحديد بيحصل **متزامن** مع التركيز مش بعد الفريم: دوسة الإصبع اللي
  /// بتحط المؤشر جوه النص بتيجي بعد طلب التركيز، فبتلغي التحديد — يعني
  /// تعديل جزء من البحث لسه شغال عادي.
  FocusNode? _node;

  /// لما الشاشة مابتبعتش focusNode بنعمل واحد بنملكه ونمسحه مع الويدجت.
  bool _ownsNode = false;

  @override
  void initState() {
    super.initState();
    _attach();
  }

  @override
  void didUpdateWidget(covariant PosSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      _detach();
      _attach();
    }
  }

  @override
  void dispose() {
    _detach();
    super.dispose();
  }

  void _attach() {
    final FocusNode? given = widget.focusNode;
    if (given != null) {
      _node = given;
      _ownsNode = false;
    } else {
      _node = FocusNode(debugLabel: 'pos-search-field');
      _ownsNode = true;
    }
    _node!.addListener(_handleFocusChange);
    if (_node!.hasFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _selectAllIfAny();
      });
    }
  }

  void _detach() {
    _node?.removeListener(_handleFocusChange);
    if (_ownsNode) _node?.dispose();
    _node = null;
    _ownsNode = false;
  }

  void _handleFocusChange() {
    if (_node?.hasFocus != true) return;
    _selectAllIfAny();
  }

  void _selectAllIfAny() {
    final String text = widget.controller.text;
    if (text.isEmpty) return;
    final TextSelection selection = widget.controller.selection;
    if (selection.baseOffset == 0 && selection.extentOffset == text.length) {
      return;
    }
    widget.controller.selection =
        TextSelection(baseOffset: 0, extentOffset: text.length);
  }

  /// بدل السلوك الافتراضي اللي بيشيل التركيز بعد Enter: بنسيب التركيز على
  /// الخانة، وبنشيل أي نص IME معلّق.
  void _keepFocusOnSubmit() {
    widget.controller.clearComposing();
  }

  @override
  Widget build(BuildContext context) {
    final TextEditingController controller = widget.controller;
    final hasText = controller.text.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: TextField(
        controller: controller,
        focusNode: _node,
        onChanged: widget.onChanged,
        onSubmitted: widget.onSubmitted,
        onTap: widget.onTap,
        // Enter على الخانة (قارئ باركود أو كيبورد) بيخلي Flutter نفسه يشيل
        // التركيز من الخانة **قبل** ما onSubmitted تشتغل، فالمسح اللي بعده
        // بيروح للفراغ وبيضيع من غير رسالة. وجود onEditingComplete بيلغي
        // السلوك الافتراضي ده، والتركيز بيفضل على الخانة — والشاشة هي اللي
        // بتنقل التركيز لحقل الكمية لما تحتاجه.
        onEditingComplete: _keepFocusOnSubmit,
        // مش `search` عن قصد. مع `TextInputAction.search` بينادي Flutter
        // `_finalizeEditing(shouldUnfocus: true)`، وده على الويب بيقفل اتصال
        // الإدخال ويعيد فتحه — والنتيجة إن التركيز بيروح للـview، وخانة
        // البحث بتبقى ميتة (الكتابة بتروح لـinput مخفي وFlutter مش شايفها)،
        // وأي مسح بعد كده بيضيع. `none` بيخلّي `shouldUnfocus: false`،
        // فالاتصال بيفضل مفتوح والمسح اللي بعده بيشتغل. Enter لسه بينادي
        // onSubmitted زي ما هو.
        textInputAction: TextInputAction.none,
        style: const TextStyle(fontSize: AppFontSize.s14, color: AppColors.text),
        decoration: InputDecoration(
          hintText: 'ابحث بالاسم أو الكود أو امسح الباركود',
          hintStyle: const TextStyle(
              fontSize: AppFontSize.s13, color: AppColors.textSecondary),
          filled: true,
          fillColor: Colors.white,
          prefixIcon: const Icon(Icons.search,
              color: AppColors.primary, size: 22),
          suffixIcon: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasText)
                IconButton(
                  icon: const Icon(Icons.clear, size: 20),
                  onPressed: widget.onClear,
                  color: AppColors.textSecondary,
                  tooltip: 'مسح',
                ),
              if (widget.onScannerTap != null)
                IconButton(
                  icon: const Icon(Icons.qr_code_scanner, size: 22),
                  onPressed: widget.onScannerTap,
                  color: AppColors.primary,
                  tooltip: 'مسح باركود',
                ),
            ],
          ),
          contentPadding: const EdgeInsets.symmetric(
              horizontal: 12, vertical: 14),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.primary, width: 1.2),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.primary, width: 1.2),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.primary, width: 2),
          ),
        ),
      ),
    );
  }
}

