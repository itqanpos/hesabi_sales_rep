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

  test('كل محاولة فاشلة بتزود العداد وبتحافظ على الدفعة', () async {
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
    // محاولة الـrecord + محاولة الـflush = 2
    expect(pending.single.attempts, 2);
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
  test('الدفعة بتتكتب على القرص قبل أول إرسال (write-ahead)', () async {
    List<PendingBalancePayment> onDiskAtSend = <PendingBalancePayment>[];
    late BalancePaymentQueue queue;
    queue = BalancePaymentQueue(
      sender: (PendingBalancePayment payment) async {
        // أول ما السيرفر بيتنادى، الدفعة لازم تكون محفوظة بالفعل — مش
        // بعد كده. لو التطبيق مات هنا، الدفعة تفضل موجودة.
        onDiskAtSend = await queue.load();
        throw Exception('app killed mid-send');
      },
    );

    final bool recorded = await queue.record(
      companyId: 'c1',
      clientUuid: 'uuid-wa',
      customerId: 'cust-1',
      amount: 40,
      method: 'cash',
      notes: '',
    );

    expect(recorded, isFalse);
    expect(onDiskAtSend.map((PendingBalancePayment p) => p.clientUuid),
        <String>['uuid-wa']);
    expect((await queue.load()).single.clientUuid, 'uuid-wa');
  });

  test('دفعة اتسجلت أثناء flush مش بتتمسح', () async {
    late BalancePaymentQueue queue;
    bool oldFailedOnce = false;
    queue = BalancePaymentQueue(
      sender: (PendingBalancePayment payment) async {
        if (payment.clientUuid == 'uuid-old') {
          if (!oldFailedOnce) {
            oldFailedOnce = true;
            throw Exception('offline');
          }
          // المحاولة التانية (جوه flush): الكاشير بيسجّل دفعة تانية في نفس
          // اللحظة اللي فيها الإرسال شغال.
          await queue.record(
            companyId: 'c1',
            clientUuid: 'uuid-new',
            customerId: 'cust-2',
            amount: 15,
            method: 'cash',
            notes: '',
          );
          return;
        }
        throw Exception('offline');
      },
    );

    await queue.record(
      companyId: 'c1',
      clientUuid: 'uuid-old',
      customerId: 'cust-1',
      amount: 10,
      method: 'cash',
      notes: '',
    );
    final int delivered = await queue.flush();

    final List<String> remaining = (await queue.load())
        .map((PendingBalancePayment p) => p.clientUuid)
        .toList();
    expect(delivered, 1);
    expect(remaining, contains('uuid-new'));
    expect(remaining, isNot(contains('uuid-old')));
  });

}
