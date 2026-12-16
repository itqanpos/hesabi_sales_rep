import 'package:flutter/material.dart';

/// بيحدد نص البحث كله من غير ما يلمس التركيز.
///
/// الاختيار الكامل مش تزيين: أول حرف بيكتبه المستخدم بيمسح النص القديم ويكتب
/// مكانه، بدل ما يكمّل عليه ويطلع بحث عن حاجة تانية. ده اللي طلبه محمد
/// (16/12/2026): «بعد اختيار المنتج متحذفش البحث، يحدد، ولو كتب كلمة أخرى
/// يحذف أوتوماتيك ويكتب الحروف الجديدة».
void selectAllSearchText(TextEditingController controller) {
  final int length = controller.text.length;
  controller.selection = TextSelection(baseOffset: 0, extentOffset: length);
}

/// تفريغ خانة البحث وإرجاع التركيز عليها من غير ما تسيب أثر على الويب.
///
/// Enter على الويب بيرجّع التركيز للـview، وinput المخفي بيفضل شايل النص
/// القديم — فأول حرف من المسحة الجاية بيتضاف عليه («999…6221…») والمسحة
/// تضيع. فصل التركيز وطلبه تاني في الإطار اللي بعده بيفتح اتصال إدخال جديد،
/// واللي بياخد قيمته من الـcontroller (الفاضي).
void resetSearchField({
  required TextEditingController controller,
  required FocusNode focusNode,
  bool Function()? alive,
}) {
  controller.value = TextEditingValue.empty;
  focusNode.unfocus();
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (alive != null && !alive()) return;
    if (focusNode.context == null) return;
    focusNode.requestFocus();
  });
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
