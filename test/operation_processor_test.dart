// test/operation_processor_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/core/network/operation_processor.dart';
import 'package:hesabi_sales_rep/core/network/operation_queue.dart';
import 'package:hesabi_sales_rep/core/network/pending_operation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Sender that always throws the same error.
class _ThrowingSender implements PendingOperationSender {
  _ThrowingSender(this.error);

  final Object error;

  @override
  Future<Object?> send(PendingOperation operation) async => throw error;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<OperationQueue> newQueue() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final OperationQueue queue = OperationQueue(prefs);
    await queue.load();
    return queue;
  }

  PendingOperation operation(String uuid) => PendingOperation(
        clientUuid: uuid,
        type: PendingOperationType.sale,
        companyId: 'c1',
        payload: const <String, Object?>{},
        createdAt: DateTime.now(),
      );

  Future<PendingOperation> sendOnceWith(
    OperationQueue queue,
    String uuid,
    Object error,
  ) async {
    final OperationProcessor processor = OperationProcessor(
      queue: queue,
      sender: _ThrowingSender(error),
    );
    await processor.retryOne(uuid);
    return queue.byUuid(uuid)!;
  }

  test('خطأ دائم بيستهلك المحاولة', () async {
    final OperationQueue queue = await newQueue();
    await queue.enqueue(operation('u1'));

    final PendingOperation after = await sendOnceWith(
      queue,
      'u1',
      PostgrestException(
        message: 'violates foreign key constraint',
        code: '23503',
      ),
    );

    expect(after.attemptCount, 1);
    expect(after.transientFailures, 0);
    expect(after.isPending, isTrue);
    expect(after.lastError, contains('23503'));
  });

  test('خطأ شبكة مش بيستهلك المحاولة', () async {
    final OperationQueue queue = await newQueue();
    await queue.enqueue(operation('u2'));

    final PendingOperation after = await sendOnceWith(
      queue,
      'u2',
      PostgrestException(message: 'timeout', code: null),
    );

    // المحاولة الدائمة ماستهلكتش، والخطأ اتحسب على عداد البيئة.
    expect(after.attemptCount, 0);
    expect(after.transientFailures, 1);
    expect(after.isPending, isTrue);
  });

  test('5xx من الخادم بيتعامل كمؤقت', () async {
    final OperationQueue queue = await newQueue();
    await queue.enqueue(operation('u3'));

    final PendingOperation after = await sendOnceWith(
      queue,
      'u3',
      PostgrestException(message: 'internal', code: '53300'),
    );

    expect(after.transientFailures, 1);
    expect(after.attemptCount, 0);
  });

  test('صلاحيات مرفوضة بتتعامل كخطأ دائم', () async {
    final OperationQueue queue = await newQueue();
    await queue.enqueue(operation('u4'));

    final PendingOperation after = await sendOnceWith(
      queue,
      'u4',
      PostgrestException(message: 'denied', code: '42501'),
    );

    expect(after.attemptCount, 1);
    expect(after.transientFailures, 0);
  });

  test('فشل بيئي كتير ما بيستهلكش ميزانية المحاولات', () {
    // السلوك القديم: العملية كانت بتتركن failed بعد 20 فشل بيئي. ده كان
    // بيمنع أي إعادة محاولة لما النت يرجع، فبقى الفشل البيئي ما بيلمسش
    // ميزانية المحاولات خالص؛ الحد ليه بقى عدد الجولات في التشغيلة الواحدة
    // (OperationProcessor.maxTransientRoundsPerRun).
    final PendingOperation parked = operation('u5').copyWith(
      transientFailures: PendingOperation.maxTransientAttempts,
      lastErrorTransient: true,
    );
    expect(parked.hasRetriesLeft, isTrue,
        reason: 'الشبكة مش غلطة في العملية');
    expect(parked.attemptCount, 0);
    expect(OperationProcessor.maxTransientRoundsPerRun, greaterThan(0));
  });

  test('العدادات بتتحفظ وتترجع من القرص', () async {
    final OperationQueue queue = await newQueue();
    await queue.enqueue(operation('u6').copyWith(
      attemptCount: 2,
      transientFailures: 4,
    ));

    // نفس المخزن، كائن جديد — زي ما بيحصل بعد قفل التطبيق وفتحه.
    final OperationQueue reopened = OperationQueue(
      await SharedPreferences.getInstance(),
    );
    await reopened.load();

    final PendingOperation back = reopened.byUuid('u6')!;
    expect(back.attemptCount, 2);
    expect(back.transientFailures, 4);
  });
}
