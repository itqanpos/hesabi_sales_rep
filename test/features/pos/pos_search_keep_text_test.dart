// test/features/pos/pos_search_keep_text_test.dart
//
// قرار محمد (16/12/2026): بعد اختيار صنف، نص البحث بيفضل زي ما هو ومحدّد
// كله، فأول حرف جديد بيمسحه ويكتب مكانه. والدوسة على فراغ الشاشة بتقفل
// الكيبورد من غير ما تأثر على خانة البحث ولا على نتايج الأصناف.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart';
import 'package:hesabi_sales_rep/features/pos/presentation/widgets/pos_keyboard_dismiss.dart';
import 'package:hesabi_sales_rep/features/pos/presentation/widgets/pos_search_field.dart';
import 'package:hesabi_sales_rep/features/pos/presentation/widgets/pos_unit_selector_sheet.dart';

PosProduct _product({bool multiUnit = false}) => PosProduct(
      id: 'p1',
      name: 'أرز',
      defaultUnitId: 'u1',
      defaultUnitName: 'كيس',
      defaultPrice: 850,
      minPrice: 800,
      maxPrice: 900,
      stockQty: 10,
      extraUnits: multiUnit
          ? const <PosProductUnit>[
              PosProductUnit(
                  unitId: 'u2', unitName: 'كرتونة', conversionFactor: 12),
            ]
          : const <PosProductUnit>[],
    );

/// شاشة مصغّرة بنفس ترتيب شاشة البيع: خانة بحث فوق، ونتايج أصناف تحتها.
/// اختيار الصنف بينادي نفس الدالة اللي الشاشة بتناديها.
class _Harness extends StatefulWidget {
  const _Harness({this.multiUnit = false});

  /// الصنف ليه أكتر من وحدة: الشاشة بتفتح شيت اختيار الوحدة قبل الإضافة.
  final bool multiUnit;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  final TextEditingController controller = TextEditingController();
  final FocusNode focusNode = FocusNode();
  final List<String> added = <String>[];
  String query = '';

  @override
  void dispose() {
    controller.dispose();
    focusNode.dispose();
    super.dispose();
  }

  Future<void> _pickProduct() async {
    final PosProduct product = _product(multiUnit: widget.multiUnit);
    // نفس اللي بتعمله شاشة البيع: منتج بوحدة واحدة بيتضاف على طول، ومنتج
    // بأكتر من وحدة بيسأل الأول.
    final PosProductUnit? unit =
        product.singleUnit ?? await PosUnitSelectorSheet.show(context, product);
    if (unit == null) return;

    added.add(product.name);
    keepSearchTextSelected(controller: controller, focusNode: focusNode);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: PosKeyboardDismissArea(
        child: Column(
          children: <Widget>[
            PosSearchField(
              controller: controller,
              focusNode: focusNode,
              onChanged: (String v) => setState(() => query = v),
            ),
            Expanded(
              child: ListView(
                children: <Widget>[
                  if (query.isNotEmpty)
                    ListTile(
                      key: const Key('result'),
                      title: const Text('أرز'),
                      onTap: _pickProduct,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

_HarnessState _state(WidgetTester tester) =>
    tester.state<_HarnessState>(find.byType(_Harness));

Future<void> _pump(WidgetTester tester, {bool multiUnit = false}) =>
    tester.pumpWidget(MaterialApp(home: _Harness(multiUnit: multiUnit)));

Future<void> _searchAndPick(WidgetTester tester) async {
  await tester.enterText(find.byType(TextField), 'أرز');
  await tester.pump();
  await tester.tap(find.byKey(const Key('result')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('اختيار صنف بيسيب نص البحث زي ما هو ومحدّد كله',
      (WidgetTester tester) async {
    await _pump(tester);
    await _searchAndPick(tester);

    final _HarnessState state = _state(tester);
    expect(state.added, <String>['أرز']);
    expect(state.controller.text, 'أرز');
    expect(
      state.controller.selection,
      const TextSelection(baseOffset: 0, extentOffset: 3),
    );
    expect(state.focusNode.hasFocus, isTrue);
  });

  testWidgets('أول حرف بعد الاختيار بيمسح النص القديم ويكتب مكانه',
      (WidgetTester tester) async {
    await _pump(tester);
    await _searchAndPick(tester);

    final _HarnessState state = _state(tester);
    // الكيبورد بيمسح النص المحدّد ويكتب الحرف الجديد — ده اللي بيوصل للخانة
    // فعلاً لما المستخدم يكتب على نص محدّد.
    tester.testTextInput.updateEditingValue(
      state.controller.value.replaced(state.controller.selection, 'س'),
    );
    await tester.pump();

    expect(state.controller.text, 'س');
    expect(state.query, 'س');
  });

  testWidgets('الاختيار بعد شيت الوحدة بيسيب النص محدّد والكيبورد على الخانة',
      (WidgetTester tester) async {
    await _pump(tester, multiUnit: true);
    await tester.enterText(find.byType(TextField), 'أرز');
    await tester.pump();
    await tester.tap(find.byKey(const Key('result')));
    await tester.pumpAndSettle();

    expect(find.text('اختر وحدة البيع'), findsOneWidget);
    await tester.tap(find.text('كرتونة'));
    await tester.pumpAndSettle();

    final _HarnessState state = _state(tester);
    expect(state.added, <String>['أرز']);
    expect(state.controller.text, 'أرز');
    expect(
      state.controller.selection,
      const TextSelection(baseOffset: 0, extentOffset: 3),
    );
    expect(state.focusNode.hasFocus, isTrue,
        reason: 'الكيبورد المفروض يرجع على خانة البحث بعد الشيت');
  });

  testWidgets('الدوسة على فراغ الشاشة بتقفل الكيبورد',
      (WidgetTester tester) async {
    await _pump(tester);
    await _searchAndPick(tester);
    expect(_state(tester).focusNode.hasFocus, isTrue);

    // دوسة على مكان فاضي جوه القايمة نفسها، مش على صنف ولا على الخانة.
    final Rect list = tester.getRect(find.byType(ListView));
    await tester.tapAt(Offset(list.center.dx, list.bottom - 40));
    await tester.pumpAndSettle();

    expect(_state(tester).focusNode.hasFocus, isFalse);
    // النص محدّد زي ما هو — الدوسة على الفراغ بتقفل الكيبورد بس.
    expect(_state(tester).controller.text, 'أرز');
  });

  testWidgets('الدوسة على خانة البحث مش بتقفل الكيبورد',
      (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(_state(tester).focusNode.hasFocus, isTrue);

    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();

    expect(_state(tester).focusNode.hasFocus, isTrue);
  });
}
