// test/features/pos/pos_search_focus_test.dart
//
// التركيز بعد Enter على خانة البحث. ده اللي بيخلي مسح الباركود المتكرر
// يشتغل: قارئ الباركود بيبعت الأرقام + Enter، ولو التركيز خرج من الخانة
// المسحة الجاية بتروح للفراغ وتضيع من غير رسالة.
//
// الاختبار الأول بيتأكد من السلوك المطلوب على `PosSearchField` نفسه (اللي
// الشاشة بتستخدمه)، والتاني بيثبت إن السلوك الافتراضي في Flutter بيفقد
// التركيز — يعني الأول مش بيمرّ لوحده.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/features/pos/presentation/widgets/pos_search_field.dart';

Future<FocusNode> _pumpField(
  WidgetTester tester, {
  required TextEditingController controller,
  required FocusNode focusNode,
  required ValueChanged<String> onSubmitted,
  bool withEditingComplete = true,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: withEditingComplete
            ? PosSearchField(
                controller: controller,
                focusNode: focusNode,
                onChanged: (_) {},
                onSubmitted: onSubmitted,
              )
            : TextField(
                controller: controller,
                focusNode: focusNode,
                onSubmitted: onSubmitted,
                textInputAction: TextInputAction.search,
              ),
      ),
    ),
  );
  await tester.tap(find.byType(TextField));
  await tester.pump();
  return focusNode;
}

void main() {
  testWidgets('Enter من قارئ الباركود بيسيب التركيز على خانة البحث',
      (WidgetTester tester) async {
    final TextEditingController controller = TextEditingController();
    final FocusNode focusNode = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focusNode.dispose);

    await _pumpField(
      tester,
      controller: controller,
      focusNode: focusNode,
      // نفس اللي الشاشة بتعمله لما الباركود يتضاف: الخانة بتتفضّى.
      onSubmitted: (_) => controller.clear(),
    );
    // الخانة بتستخدم TextInputAction.none، وده اللي بيتبعت من المتصفح على Enter.
    final TextField field = tester.widget<TextField>(find.byType(TextField));
    expect(field.textInputAction, TextInputAction.none,
        reason: 'search بيقفل اتصال الإدخال على الويب ويسيب الخانة ميتة');

    await tester.enterText(find.byType(TextField), '6221000100001');
    await tester.testTextInput.receiveAction(TextInputAction.none);
    await tester.pump();

    expect(controller.text, isEmpty);
    expect(focusNode.hasFocus, isTrue,
        reason: 'المسحة الجاية بتروح للمكان اللي عليه التركيز');
  });

  testWidgets('بدون onEditingComplete التركيز بيضيع — ده الباج اللي بنصلحه',
      (WidgetTester tester) async {
    final TextEditingController controller = TextEditingController();
    final FocusNode focusNode = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focusNode.dispose);

    await _pumpField(
      tester,
      controller: controller,
      focusNode: focusNode,
      onSubmitted: (_) => controller.clear(),
      withEditingComplete: false,
    );
    await tester.enterText(find.byType(TextField), '6221000100001');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();

    expect(focusNode.hasFocus, isFalse);
  });
}
