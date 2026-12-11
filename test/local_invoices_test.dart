// test/local_invoices_test.dart
//
// فواتير الجهاز هي اللي بتخلي المندوب يعيد طباعة بيعة والنت قاطع، وبعد
// المزامنة يعرف رقمها الرسمي. الاختبارات دي بتثبت الحاجات اللي الشاشة
// والطابعة بيعتمدوا عليها: المرجع المحلي ما يتكررش، الفاتورة بتتحفظ قبل
// المزامنة، والرقم الرسمي بيحل مكانه بعدها.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/features/sales/data/local_invoices_repository.dart';
import 'package:hesabi_sales_rep/features/sales/domain/local_invoice.dart';
import 'package:hesabi_sales_rep/features/sales/domain/sales_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

LocalInvoice _invoice({
  String clientUuid = 'uuid-1',
  String companyId = 'c1',
  String localRef = 'م-1',
  double total = 100,
  double paid = 100,
  bool isPending = true,
  String? saleId,
  String? invoiceNumber,
}) =>
    LocalInvoice(
      clientUuid: clientUuid,
      companyId: companyId,
      localRef: localRef,
      createdAt: DateTime(2026, 12, 11, 14, 30),
      customerName: 'عميل نقدي',
      subtotal: total,
      discount: 0,
      total: total,
      paidAmount: paid,
      paymentStatus: paid >= total ? 'paid' : 'partial',
      items: <SaleItemLine>[
        SaleItemLine(
          id: 'line-1',
          productId: 'p1',
          productName: 'شاي',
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

Future<LocalInvoices> _fresh() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  LocalInvoices.reset();
  return LocalInvoices.instance();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('المرجع المحلي بيزيد وما بيتكررش، ولكل شركة عدّادها', () async {
    final LocalInvoices store = await _fresh();

    expect(await store.nextRef('c1'), 'م-1');
    expect(await store.nextRef('c1'), 'م-2');
    expect(await store.nextRef('c1'), 'م-3');
    expect(await store.nextRef('c2'), 'م-1');

    // بعد ما التطبيق يقفل ويفتح، العدّاد بيكمل من مكانه.
    LocalInvoices.reset();
    final LocalInvoices reopened = await LocalInvoices.instance();
    expect(await reopened.nextRef('c1'), 'م-4');
  });

  test('الفاتورة بتتحفظ على الجهاز وبتتقري بالترتيب من الأحدث', () async {
    final LocalInvoices store = await _fresh();

    await store.save(_invoice(clientUuid: 'a', localRef: 'م-1'));
    await store.save(_invoice(clientUuid: 'b', localRef: 'م-2'));
    await store.save(_invoice(
        clientUuid: 'x', companyId: 'c2', localRef: 'م-1'));

    final List<LocalInvoice> c1 = store.list('c1');
    expect(c1.map((LocalInvoice i) => i.clientUuid).toList(), <String>['b', 'a']);
    expect(store.list('c2'), hasLength(1));
    expect(store.pending('c1'), hasLength(2));
    expect(store.byClientUuid('a')?.localRef, 'م-1');
  });

  test('نفس البيعة ما بتتكررش في السجل — بتتحدث', () async {
    final LocalInvoices store = await _fresh();

    await store.save(_invoice(clientUuid: 'a', total: 100));
    await store.save(_invoice(clientUuid: 'a', total: 120));

    expect(store.list('c1'), hasLength(1));
    expect(store.byClientUuid('a')?.total, 120);
  });

  test('المزامنة بتحوّل الفاتورة ومابتغيّرش المرجع قبل ما الرقم الرسمي يوصل',
      () async {
    final LocalInvoices store = await _fresh();
    await store.save(_invoice(clientUuid: 'a', localRef: 'م-7'));

    final LocalInvoice? synced =
        await store.markSynced('a', saleId: 'sale-1');
    expect(synced, isNotNull);
    expect(synced!.isPending, isFalse);
    expect(synced.isSynced, isTrue);
    expect(synced.saleId, 'sale-1');
    expect(synced.syncedAt, isNotNull);
    // لسه مفيش رقم رسمي → الورق بيفضل بمرجع محلي.
    expect(synced.printedNumber, 'م-7');
    expect(store.pending('c1'), isEmpty);

    final LocalInvoice? numbered =
        await store.setInvoiceNumber('a', 'INV-2026-0042');
    expect(numbered?.printedNumber, 'INV-2026-0042');
    expect(numbered?.localRef, 'م-7');
    // الرقم الرسمي اتحفظ على الجهاز فعلًا.
    expect(store.byClientUuid('a')?.invoiceNumber, 'INV-2026-0042');
  });

  test('الطابعة بتاخد المرجع المحلي قبل المزامنة والرقم الرسمي بعدها', () async {
    final LocalInvoices store = await _fresh();
    await store.save(_invoice(clientUuid: 'a', localRef: 'م-3'));

    final SaleDetail pending = store.byClientUuid('a')!.toDetail();
    expect(pending.invoiceNumber, 'م-3');
    expect(pending.status, 'pending_sync');
    expect(pending.items, hasLength(1));
    expect(pending.total, 100);

    await store.markSynced('a', saleId: 'sale-9');
    await store.setInvoiceNumber('a', 'INV-9');
    final SaleDetail after = store.byClientUuid('a')!.toDetail();
    expect(after.invoiceNumber, 'INV-9');
    expect(after.status, 'confirmed');
    expect(after.id, 'sale-9');
  });

  test('السجل بيمسح الأقدم لما يكبر ومابيضيّعش آخر فاتورة', () async {
    final LocalInvoices store = await _fresh();
    for (int i = 0; i < LocalInvoices.maxPerCompany + 5; i++) {
      await store.save(_invoice(clientUuid: 'u$i', localRef: 'م-$i'));
    }

    final List<LocalInvoice> list = store.list('c1');
    expect(list, hasLength(LocalInvoices.maxPerCompany));
    expect(list.first.clientUuid, 'u${LocalInvoices.maxPerCompany + 4}');
  });

  test('بيعة رفضها السيرفر بتتشال من الجهاز', () async {
    final LocalInvoices store = await _fresh();
    await store.save(_invoice(clientUuid: 'a'));
    await store.save(_invoice(clientUuid: 'b'));

    await store.remove('a');

    expect(store.list('c1').map((LocalInvoice i) => i.clientUuid), <String>['b']);
    expect(store.byClientUuid('a'), isNull);
  });

  test('سجل تالف ما بيوقفش البيع', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'hesabi.rep.local_invoices.v1': 'not json',
    });
    LocalInvoices.reset();
    final LocalInvoices store = await LocalInvoices.instance();

    expect(store.list('c1'), isEmpty);
    await store.save(_invoice(clientUuid: 'a'));
    expect(store.list('c1'), hasLength(1));
  });
}
