import 'package:flutter/material.dart';

/// بعد ما المندوب يختار صنف من نتايج البحث: نص البحث بيفضل زي ما هو، محدّد
/// كله، والكيبورد بيرجع على الخانة.
///
/// الاختيار الكامل مش تزيين: أول حرف بيكتبه بيمسح النص القديم ويكتب مكانه،
/// بدل ما يكمّل عليه ويطلع بحث عن حاجة تانية. ده اللي طلبه محمد (16/12/2026)
/// بعد ما جرّب الشاشة: «بعد اختيار المنتج متحذفش البحث، يحدد، ولو كتب كلمة
/// أخرى يحذف أوتوماتيك ويكتب الحروف الجديدة».
void keepSearchTextSelected({
  required TextEditingController controller,
  required FocusNode focusNode,
}) {
  final int length = controller.text.length;
  controller.selection = TextSelection(baseOffset: 0, extentOffset: length);
  focusNode.requestFocus();
}

/// الدوسة على أي مكان فاضي في الشاشة بتقفل الكيبورد.
///
/// اللي جوه بيفضل زي ما هو: خانة البحث، ونتايج الأصناف، والأزرار — كل واحد
/// فيهم عنده مستقبِل دوسة أعمق، فبيكسب الدوسة قبل الغلاف ده، والغلاف بيمسك
/// الفراغ بس. الدوسة على الفراغ جوه القوايم كمان بتوصل هنا، عشان كده
/// `opaque`.
class PosKeyboardDismissArea extends StatelessWidget {
  final Widget child;

  const PosKeyboardDismissArea({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => FocusScope.of(context).unfocus(),
      child: child,
    );
  }
}
