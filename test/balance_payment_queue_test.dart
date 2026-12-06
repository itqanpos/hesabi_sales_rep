// test/balance_payment_queue_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/features/pos/data/balance_payment_queue.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('دفعة زيادة الخادم رفضها بتتحفظ وبعدين بتتبعت', () async {
    bool offline = true;
    final List<String> sent = <String>[];
    final BalancePaymentQueue queue = BalancePaymentQueue(
      sender: (PendingBalancePayment payment) async {
        if (offline) throw Exception('offline');
        sent.add(payment.clientUuid);
      },
    );

    final bool recorded = await queue.record(
      companyId: 'c1',
      clientUuid: 'uuid-1',
      customerId: 'cust-1',
      amount: 25.5,
      method: 'cash',
      notes: 'زيادة',
    );

    expect(recorded, isFalse);
    final List<PendingBalancePayment> pending = await queue.load();
    expect(pending.length, 1);
    expect(pending.single.amount, 25.5);
    expect(pending.single.customerId, 'cust-1');

    offline = false;
    expect(await queue.flush(), 1);
    expect(await queue.load(), isEmpty);
    expect(sent, <String>['uuid-1']);
  });

  test('نفس الـclient_uuid مش بيتحفظ مرتين', () async {
    final BalancePaymentQueue queue = BalancePaymentQueue(
      sender: (PendingBalancePayment payment) async =>
          throw Exception('offline'),
    );

    for (int i = 0; i < 2; i++) {
      await queue.record(
        companyId: 'c1',
        clientUuid: 'uuid-1',
        customerId: 'cust-1',
        amount: 10,
        method: 'cash',
        notes: '',
      );
    }

    expect((await queue.load()).length, 1);
  });

  test('دفعة الخادم قبلها مش بتتحفظ خالص', () async {
    final BalancePaymentQueue queue = BalancePaymentQueue(
      sender: (PendingBalancePayment payment) async {},
    );

    final bool recorded = await queue.record(
      companyId: 'c1',
      clientUuid: 'uuid-2',
      customerId: 'cust-1',
      amount: 5,
      method: 'card',
      notes: '',
    );

    expect(recorded, isTrue);
    expect(await queue.load(), isEmpty);
  });

  test('محاولة فاشلة بتزود العداد وبتحافظ على الدفعة', () async {
    final BalancePaymentQueue queue = BalancePaymentQueue(
      sender: (PendingBalancePayment payment) async =>
          throw Exception('offline'),
    );

    await queue.record(
      companyId: 'c1',
      clientUuid: 'uuid-3',
      customerId: 'cust-1',
      amount: 7,
      method: 'cash',
      notes: '',
    );

    expect(await queue.flush(), 0);
    final List<PendingBalancePayment> pending = await queue.load();
    expect(pending.length, 1);
    expect(pending.single.attempts, 1);
  });

  test('مبلغ صفر مش بيتحفظ ومش بيتبعت', () async {
    int calls = 0;
    final BalancePaymentQueue queue = BalancePaymentQueue(
      sender: (PendingBalancePayment payment) async => calls++,
    );

    expect(
      await queue.record(
        companyId: 'c1',
        clientUuid: 'uuid-4',
        customerId: 'cust-1',
        amount: 0,
        method: 'cash',
        notes: '',
      ),
      isTrue,
    );
    expect(calls, 0);
    expect(await queue.load(), isEmpty);
  });
}
