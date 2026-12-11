// test/device_invoices_page_test.dart
//
// الشاشة اللي المندوب بيلاقي فيها فواتيره وهو مش على النت: لازم تفتح من
// غير سيرفر، وتفرّق بين اللي لسه في الطابور واللي اتزامن، وتعرض المرجع
// المحلي قبل المزامنة والرقم الرسمي بعدها.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/features/sales/data/local_invoices_repository.dart';
import 'package:hesabi_sales_rep/features/sales/domain/local_invoice.dart';
import 'package:hesabi_sales_rep/features/sales/domain/sales_models.dart';
import 'package:hesabi_sales_rep/features/sales/presentation/pages/device_invoices_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

LocalInvoice _invoice({
  required String clientUuid,
  required String localRef,
  required bool isPending,
  String? saleId,
  String? invoiceNumber,
  double total = 250,
}) =>
    LocalInvoice(
      clientUuid: clientUuid,
      companyId: 'c1',
      localRef: localRef,
      createdAt: DateTime(2026, 12, 11, 14, 30),
      customerName: 'أحمد فتحي',
      subtotal: total,
      discount: 0,
      total: total,
      paidAmount: total,
      paymentStatus: 'paid',
      items: <SaleItemLine>[
        SaleItemLine(
          id: 'l1',
          productId: 'p1',
          productName: 'شاي العروسة 250 جم',
          unitId: 'u1',
          unitName: 'علبة',
          quantity: 2,
          unitPrice: total / 2,
          lineTotal: total,
        ),
      ],
      isPending: isPending,
      saleId: saleId,
      invoiceNumber: invoiceNumber,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LocalInvoices.reset();
  });

  testWidgets('بتعرض فاتورة في الطابور بمرجعها المحلي وفاتورة متزامنة برقمها',
      (WidgetTester tester) async {
    final LocalInvoices store = await LocalInvoices.instance();
    await store.save(_invoice(
        clientUuid: 'a', localRef: 'م-1', isPending: true));
    await store.save(_invoice(
      clientUuid: 'b',
      localRef: 'م-2',
      isPending: false,
      saleId: 'sale-b',
      invoiceNumber: 'INV-2026-0042',
    ));

    await tester.pumpWidget(const MaterialApp(
      home: DeviceInvoicesPage(companyId: 'c1'),
    ));
    await tester.pumpAndSettle();

    expect(find.text('م-1'), findsOneWidget);
    expect(find.text('INV-2026-0042'), findsOneWidget);
    expect(find.text('على الجهاز'), findsOneWidget);
    expect(find.text('متزامنة'), findsOneWidget);
    expect(find.textContaining('فيه 1 فاتورة لسه في الطابور'), findsOneWidget);

    // تفاصيل الفاتورة فيها زرار إعادة طباعة.
    await tester.tap(find.text('م-1'));
    await tester.pumpAndSettle();
    expect(find.text('إعادة طباعة'), findsOneWidget);
    expect(find.textContaining('المرجع المحلي: م-1'), findsOneWidget);
  });

  testWidgets('لما مفيش فواتير بتقول كده', (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: DeviceInvoicesPage(companyId: 'c1'),
    ));
    await tester.pumpAndSettle();

    expect(find.text('مفيش فواتير على الجهاز'), findsOneWidget);
  });
}
