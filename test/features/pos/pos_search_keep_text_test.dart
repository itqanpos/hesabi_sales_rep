// test/features/pos/pos_search_keep_text_test.dart
//
// قرار محمد (16/12/2026): بعد اختيار صنف، نص البحث بيفضل زي ما هو (مش بيتفضّى)
// ومحدّد كله، فأول حرف جديد بيمسحه ويكتب مكانه.
// وطلب الكاشير: التركيز بعد الاختيار بيروح لحقل الكمية عشان يكتب الرقم على طول.
// فالاتنين مع بعض: النص بيفضل محدّد، والكيبورد على الكمية، وأول دوسة على
// خانة البحث بتحدد النص تاني.
// والدوسة على فراغ الشاشة بتقفل الكيبورد.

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

/// شاشة مصغّرة بنفس ترتيب شاشة البيع: خانة بحث فوق، ونتايج أصناف، وحقل كمية
/// للسطر اللي بيتضاف. اختيار الصنف بينادي نفس الدوال اللي الشاشة بتناديها.
class _Harness extends StatefulWidget {
  const _Harness({this.multiUnit = false});

  final bool multiUnit;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  final TextEditingController controller = TextEditingController();
  final FocusNode focusNode = FocusNode();
  final FocusNode qtyFocus = FocusNode();
  final List<String> added = <String>[];
  String query = '';
  bool pendingSearchSelectAll = false;

  @override
  void dispose() {
    controller.dispose();
    focusNode.dispose();
    qtyFocus.dispose();
    super.dispose();
  }

  Future<void> _pickProduct() async {
    final PosProduct product = _product(multiUnit: widget.multiUnit);
    final PosUnitSelection? selection = product.singleUnit != null
        ? PosUnitSelection(
            unit: product.singleUnit!,
            quantity: 1,
            price: product.singleUnit!.effectivePrice(product.defaultPrice),
          )
        : await PosUnitSelectorSheet.show(context, product);
    if (selection == null) return;

    added.add(product.name);
    selectAllSearchText(controller);
    setState(() => pendingSearchSelectAll = true);
    // نفس اللي بيعمله سطر السلة: بيطلب التركيز على الكمية في الإطار اللي بعده.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) qtyFocus.requestFocus();
    });
  }

  void _onSearchTap() {
    if (!pendingSearchSelectAll) return;
    pendingSearchSelectAll = false;
    selectAllSearchText(controller);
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
              onTap: _onSearchTap,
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
            SizedBox(
              width: 60,
              child: TextField(
                key: const Key('qty'),
                focusNode: qtyFocus,
                keyboardType: TextInputType.number,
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
  await tester.enterText(find.byType(TextField).first, 'أرز');
  await tester.pump();
  await tester.tap(find.byKey(const Key('result')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('اختيار صنف: النص بيفضل محدّد والتركيز بيروح للكمية',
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
    expect(state.focusNode.hasFocus, isFalse);
    expect(state.qtyFocus.hasFocus, isTrue,
        reason: 'الكاشير بيكتب الكمية بعد ما يختار الصنف');
  });

  testWidgets('الدوسة على خانة البحث بتحدد النص، وأول حرف بيمسح القديم',
      (WidgetTester tester) async {
    await _pump(tester);
    await _searchAndPick(tester);

    await tester.tap(find.byType(TextField).first);
    await tester.pumpAndSettle();

    final _HarnessState state = _state(tester);
    expect(state.focusNode.hasFocus, isTrue);
    expect(
      state.controller.selection,
      const TextSelection(baseOffset: 0, extentOffset: 3),
    );

    // الكيبورد بيمسح النص المحدّد ويكتب الحرف الجديد.
    tester.testTextInput.updateEditingValue(
      state.controller.value.replaced(state.controller.selection, 'س'),
    );
    await tester.pump();

    expect(state.controller.text, 'س');
    expect(state.query, 'س');
  });

  testWidgets('الاختيار بعد شيت الوحدة بنفس السلوك',
      (WidgetTester tester) async {
    await _pump(tester, multiUnit: true);
    await tester.enterText(find.byType(TextField).first, 'أرز');
    await tester.pump();
    await tester.tap(find.byKey(const Key('result')));
    await tester.pumpAndSettle();

    expect(find.text('الوحدة والكمية'), findsOneWidget);
    // «كرتونة» = 12 كيس والمتاح 10، فالحد بيرفضها — بنختار الوحدة الأساسية.
    await tester.tap(find.text('كيس'));
    await tester.pumpAndSettle();
    // الشيت بقى فيه كمية وسعر، فالإضافة بتتأكد بزرار «أضف للسلة».
    await tester.tap(find.text('أضف للسلة'));
    await tester.pumpAndSettle();

    final _HarnessState state = _state(tester);
    expect(state.added, <String>['أرز']);
    expect(state.controller.text, 'أرز');
    expect(
      state.controller.selection,
      const TextSelection(baseOffset: 0, extentOffset: 3),
    );
    expect(state.qtyFocus.hasFocus, isTrue);
  });

  testWidgets('الدوسة على فراغ الشاشة بتقفل الكيبورد والنص بيفضل',
      (WidgetTester tester) async {
    await _pump(tester);
    await _searchAndPick(tester);
    expect(_state(tester).qtyFocus.hasFocus, isTrue);

    final Rect list = tester.getRect(find.byType(ListView));
    await tester.tapAt(Offset(list.center.dx, list.bottom - 40));
    await tester.pumpAndSettle();

    expect(_state(tester).qtyFocus.hasFocus, isFalse);
    expect(_state(tester).controller.text, 'أرز');
  });

  testWidgets('الدوسة على خانة البحث مش بتقفل الكيبورد',
      (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.byType(TextField).first);
    await tester.pumpAndSettle();
    expect(_state(tester).focusNode.hasFocus, isTrue);

    await tester.tap(find.byType(TextField).first);
    await tester.pumpAndSettle();

    expect(_state(tester).focusNode.hasFocus, isTrue);
  });
}
