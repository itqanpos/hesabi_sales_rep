// test/features/pos/payment_amount_barcode_guard_test.dart
//
// نفس مشكلة build 542 في مكان أخطر: خانة «المبلغ» في شاشة الدفع هي مكان
// التركيز أول ما الشاشة تفتح، فمسحة باركود هناك بتتحول لمبلغ 6221031040115
// ج.م. الخانة دي بترفض المسحة وترجّع المبلغ زي ما كان.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:hesabi_sales_rep/features/pos/data/pos_repository.dart';
import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart';
import 'package:hesabi_sales_rep/features/pos/presentation/state/pos_cart_state.dart';
import 'package:hesabi_sales_rep/features/pos/presentation/widgets/pos_payment_sheet.dart';

const String _barcode = '6221031040115';

PosRepository _repo() => PosRepository(SupabaseClient(
      'http://localhost',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((_) async => throw StateError('no network in test')),
    ));

const PosCartState _cart = PosCartState(
  lines: <PosCartLine>[
    PosCartLine(
      productId: 'p1',
      productName: 'أرز',
      unitId: 'u1',
      unitName: 'كيس',
      quantity: 2,
      unitPrice: 32,
    ),
  ],
);

void main() {
  testWidgets('مسحة في خانة المبلغ ما بتبقاش مبلغ', (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PosPaymentSheet(
          companyId: 'c1',
          cart: _cart,
          repo: _repo(),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final Finder amountField = find.byType(TextField).first;
    final TextField before = tester.widget<TextField>(amountField);
    final String original = before.controller!.text;
    expect(original, '64.00', reason: 'المبلغ الافتراضي = إجمالي السلة');

    // القارئ بيبعت الأرقام على آخر المبلغ اللي مكتوب.
    await tester.enterText(amountField, original + _barcode);
    await tester.pumpAndSettle();

    final TextField after = tester.widget<TextField>(amountField);
    expect(after.controller!.text, original,
        reason: 'المبلغ بيرجع زي ما كان، مش 64.006221031040115');
    expect(find.textContaining('مسحة باركود'), findsOneWidget,
        reason: 'الكاشير لازم يعرف إن المسحة ما اتحسبتش');
  });

  testWidgets('رقم أطول من الحد بيرجّع المبلغ الأصلي مش بادئة مقصوصة',
      (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PosPaymentSheet(
          companyId: 'c1',
          cart: _cart,
          repo: _repo(),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final Finder amountField = find.byType(TextField).first;
    final String original =
        tester.widget<TextField>(amountField).controller!.text;

    await tester.enterText(amountField, '1234567890123');
    await tester.pumpAndSettle();

    final TextField after = tester.widget<TextField>(amountField);
    expect(after.controller!.text, original,
        reason: 'الرفض بيرجّع المبلغ اللي كان قبل التعديل، مش 1234567');
    // ١٣ رقم في تعديل واحد = شكل مسحة قارئ، فالرسالة رسالة المسحة.
    expect(find.textContaining('مسحة باركود'), findsOneWidget);
  });

  testWidgets('١٣ رقم مكتوبين حرف ورا حرف بيسيبوا المبلغ الأصلي',
      (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PosPaymentSheet(
          companyId: 'c1',
          cart: _cart,
          repo: _repo(),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final Finder amountField = find.byType(TextField).first;
    String text = tester.widget<TextField>(amountField).controller!.text;
    final String original = text;

    for (final String digit in '1234567890123'.split('')) {
      text = tester.widget<TextField>(amountField).controller!.text;
      await tester.enterText(amountField, '$text$digit');
      await tester.pump();
    }
    await tester.pumpAndSettle();

    final TextField after = tester.widget<TextField>(amountField);
    expect(after.controller!.text, original,
        reason: 'مفيش بادئة مقصوصة تفضل في الخانة: القيمة ترجع للأصل');
  });

  testWidgets('كتابة مبلغ عادي شغالة زي ما هي', (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PosPaymentSheet(
          companyId: 'c1',
          cart: _cart,
          repo: _repo(),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final Finder amountField = find.byType(TextField).first;
    await tester.enterText(amountField, '150000');
    await tester.pumpAndSettle();

    final TextField after = tester.widget<TextField>(amountField);
    expect(after.controller!.text, '150000',
        reason: 'مبلغ كبير مش باركود: 6 أرقام أقل من حد المسحة');
    expect(find.textContaining('مسحة باركود'), findsNothing);
  });
}
