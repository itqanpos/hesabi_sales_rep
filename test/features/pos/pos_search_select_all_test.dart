// خانة بحث الكاشير في تطبيق المندوب: أول ما تاخد التركيز، النص القديم بيتحدد
// كله — فأول حرف جديد بيمسحه ويكتب مكانه. البحث القديم ونتايجه بيفضلوا زي ما
// هم (قرار محمد)، والتحديد هو اللي بيخلي الكتابة الجديدة تستبدلهم.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/features/pos/presentation/widgets/pos_search_field.dart';

Future<void> _pump(
  WidgetTester tester, {
  required TextEditingController controller,
  FocusNode? focusNode,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: PosSearchField(
          controller: controller,
          focusNode: focusNode,
          onChanged: (_) {},
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('التركيز على بحث قديم بيحدد النص كله', (WidgetTester tester) async {
    final TextEditingController controller =
        TextEditingController(text: 'شاي');
    final FocusNode node = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(node.dispose);

    await _pump(tester, controller: controller, focusNode: node);

    node.requestFocus();
    await tester.pump();

    expect(controller.text, 'شاي', reason: 'البحث القديم بيفضل زي ما هو');
    expect(controller.selection,
        const TextSelection(baseOffset: 0, extentOffset: 3),
        reason: 'أول حرف جديد لازم يستبدل البحث القديم كله');
  });

  testWidgets('الرجوع لنفس البحث بيحدد تاني', (WidgetTester tester) async {
    final TextEditingController controller =
        TextEditingController(text: 'سكر');
    final FocusNode node = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(node.dispose);

    await _pump(tester, controller: controller, focusNode: node);

    node.requestFocus();
    await tester.pump();
    expect(controller.selection,
        const TextSelection(baseOffset: 0, extentOffset: 3));

    node.unfocus();
    await tester.pump();
    node.requestFocus();
    await tester.pump();

    expect(controller.selection,
        const TextSelection(baseOffset: 0, extentOffset: 3),
        reason: 'الرجوع من بحث قديم لازم يحدد تاني');
  });

  testWidgets('دوسة جوه النص بتحط المؤشر مكانها', (WidgetTester tester) async {
    final TextEditingController controller =
        TextEditingController(text: 'شاي أخضر');
    final FocusNode node = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(node.dispose);

    await _pump(tester, controller: controller, focusNode: node);

    node.requestFocus();
    await tester.pump();
    expect(controller.selection.isCollapsed, isFalse);

    await tester.tapAt(tester.getCenter(find.byType(TextField)));
    await tester.pump();

    expect(controller.selection.isCollapsed, isTrue,
        reason: 'الدوسة لازم تلغي التحديد عشان تعديل جزء من البحث يشتغل');
  });

  testWidgets('من غير focusNode خارجي الخانة بتفضل شغالة',
      (WidgetTester tester) async {
    final TextEditingController controller = TextEditingController(text: 'لبن');
    addTearDown(controller.dispose);

    await _pump(tester, controller: controller);

    await tester.enterText(find.byType(TextField), 'لبن رايب');
    await tester.pump();

    expect(controller.text, 'لبن رايب',
        reason: 'الويدجت بيعمل FocusNode بنفسه لما محدش يبعته');
  });
}
