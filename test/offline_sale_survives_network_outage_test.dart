// test/offline_sale_survives_network_outage_test.dart
//
// بلاغ: بيعة أوفلاين، النت قاطع دقيقة، التطبيق اتعاد تشغيله، والنت رجع — لازم
// تطلع فاتورة واحدة وحركة خزنة واحدة، والعملية ما تتحولش failed بسبب الشبكة.
//
// قبل الإصلاح: فشل الشبكة كان بيزوّد transientFailures بسرعة (لأن backoff كان
// صفر لما attemptCount = 0)، وعند 20 كان الطابور بيركنها failed — فما كانتش
// بتتحاول تلقائي لما النت يرجع.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/core/network/offline_queue.dart';
import 'package:hesabi_sales_rep/core/network/operation_processor.dart';
import 'package:hesabi_sales_rep/core/network/operation_queue.dart';
import 'package:hesabi_sales_rep/core/network/pending_operation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// بيقلّد الشبكة: أول [failures] محاولة بترمي SocketException، وبعدها بتنجح.
class _FlakySender implements PendingOperationSender {
  _FlakySender({required this.failures});

  int failures;
  int attempts = 0;
  int delivered = 0;

  @override
  Future<Object?> send(PendingOperation operation) async {
    attempts++;
    if (attempts <= failures) {
      // نفس نوع الخطأ اللي بييجي من الطبقة تحت لما النت يقطع.
      throw const SocketExceptionLike('no network');
    }
    delivered++;
    return <String, Object?>{'sale_id': 's1'};
  }
}

/// استثناء بنفس اسم SocketException، لأن التطبيق بيتبني للويب كمان.
class SocketExceptionLike implements Exception {
  const SocketExceptionLike(this.message);
  final String message;
  @override
  String toString() => 'SocketException: $message';
}

class _RejectingSender implements PendingOperationSender {
  @override
  Future<Object?> send(PendingOperation operation) async =>
      throw StateError('payload rejected by server');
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

  PendingOperation sale(String uuid) => PendingOperation(
        clientUuid: uuid,
        type: PendingOperationType.sale,
        companyId: 'c1',
        payload: const <String, Object?>{'total': 100},
        createdAt: DateTime.now(),
      );

  test('فشل الشبكة ما بيستهلكش المحاولة وما بيركنش العملية failed', () async {
    final OperationQueue queue = await newQueue();
    await queue.enqueue(sale('u1'));

    final OperationProcessor processor = OperationProcessor(
      queue: queue,
      sender: _FlakySender(failures: 1),
    );
    await processor.retryOne('u1');

    final PendingOperation after = queue.byUuid('u1')!;
    expect(after.status, PendingOperationStatus.pending,
        reason: 'الشبكة قاطعة مش غلطة في العملية');
    expect(after.attemptCount, 0, reason: 'محاولة الشبكة ما تتحسبش');
    expect(after.transientFailures, 1);
    expect(after.lastErrorWasTransient, isTrue);
    expect(after.hasRetriesLeft, isTrue);
  });

  test('دقيقة نت قاطع ما بتركنش البيعة: تفضل pending بعد محاولات كتير',
      () async {
    final OperationQueue queue = await newQueue();
    await queue.enqueue(sale('u1'));

    // 25 محاولة فاشلة بسبب الشبكة (أكتر من السقف القديم 20).
    final _FlakySender sender = _FlakySender(failures: 25);
    final OperationProcessor processor = OperationProcessor(
      queue: queue,
      sender: sender,
    );
    for (int i = 0; i < 25; i++) {
      await processor.retryOne('u1');
    }

    final PendingOperation after = queue.byUuid('u1')!;
    expect(after.status, PendingOperationStatus.pending,
        reason: 'البيعة ما تتحولش failed بسبب الشبكة');
    expect(after.attemptCount, 0);
  });

  test('لما النت يرجع: فاتورة واحدة وحركة واحدة', () async {
    final OperationQueue queue = await newQueue();
    await queue.enqueue(sale('u1'));

    final _FlakySender sender = _FlakySender(failures: 3);
    final OperationProcessor processor = OperationProcessor(
      queue: queue,
      sender: sender,
    );

    // النت قاطع: 3 محاولات فاشلة، والبيعة لسه في الطابور.
    for (int i = 0; i < 3; i++) {
      await processor.retryOne('u1');
    }
    expect(queue.byUuid('u1')!.status, PendingOperationStatus.pending);

    // النت رجع: flush واحد بيطلّعها مرة واحدة بالظبط.
    final int delivered = await processor.processAll(companyId: 'c1');
    expect(delivered, 1);
    expect(sender.delivered, 1, reason: 'فاتورة واحدة بس');
    expect(queue.byUuid('u1'), isNull, reason: 'اتشالت من الطابور بعد التسليم');
  });

  test('فشل حقيقي من السيرفر بيفضل للمراجعة وما بيتمسحش', () async {
    final OperationQueue queue = await newQueue();
    // محاولتين خلصوا قبل كده، فالمحاولة الجاية هي التالتة والأخيرة.
    await queue.enqueue(sale('u1').copyWith(attemptCount: 2));

    final OperationProcessor processor = OperationProcessor(
      queue: queue,
      sender: _RejectingSender(),
    );
    await processor.processAll(companyId: 'c1');

    final PendingOperation after = queue.byUuid('u1')!;
    expect(after.status, PendingOperationStatus.failed);
    expect(after.attemptCount, 3);
    expect(after.lastErrorWasTransient, isFalse);
    expect(queue.byUuid('u1'), isNotNull,
        reason: 'الفاشلة الحقيقية بتفضل في الطابور للمراجعة');
  });

  test('retryOne بيصفّر transientFailures كمان', () async {
    final OperationQueue queue = await newQueue();
    await queue.enqueue(sale('u1'));

    await OperationProcessor(
      queue: queue,
      sender: _FlakySender(failures: 1),
    ).retryOne('u1');
    expect(queue.byUuid('u1')!.transientFailures, 1);

    // محاولة يدوية تانية بتعيد العدّاد من الأول، فبعد فشل واحد تاني
    // الرقم بيرجع 1 مش 2.
    await OperationProcessor(
      queue: queue,
      sender: _FlakySender(failures: 1),
    ).retryOne('u1');
    expect(queue.byUuid('u1')!.transientFailures, 1,
        reason: 'retryOne بيصفّر العدّاد قبل المحاولة');
    expect(queue.byUuid('u1')!.status, PendingOperationStatus.pending);
  });

  testWidgets('الإعادة التلقائية بتحاول لوحدها من غير لمس المستخدم', (
    WidgetTester tester,
  ) async {
    final OperationQueue queue = await newQueue();
    await queue.enqueue(sale('u1'));
    OfflineQueue.reset(queue);

    final _SwitchableSender sender = _SwitchableSender();
    OfflineQueue.senderOverride = () => sender;

    // زي فتح التطبيق أو الرجوع ليه والنت قاطع. flush مش بنستناها هنا لأن
    // جواها backoff بمؤقتات، والاختبار هو اللي بيقدّم الوقت.
    unawaited(OfflineQueue.flush());
    await tester.pump(const Duration(seconds: 10));

    expect(sender.attempts, greaterThanOrEqualTo(2),
        reason: 'الدورة نفسها جربت أكتر من مرة');
    expect(queue.byUuid('u1')!.status, PendingOperationStatus.pending,
        reason: 'الشبكة قاطعة مش غلطة في البيعة');
    expect(queue.byUuid('u1')!.attemptCount, 0);
    final int afterFirstRun = sender.attempts;

    // مفيش لمسة من المستخدم: المؤقت الداخلي بيعيد المحاولة لوحده.
    await tester.pump(const Duration(seconds: 40));
    expect(sender.attempts, greaterThan(afterFirstRun),
        reason: 'إعادة محاولة تلقائية بعد رجوع المؤقت');
    expect(queue.byUuid('u1')!.status, PendingOperationStatus.pending);

    // الإيقاف (تسجيل خروج أو اختبار) بيمنع أي محاولة جديدة.
    OfflineQueue.stopAutoRetry();
    await tester.pump(const Duration(seconds: 300));
    final int settled = sender.attempts;
    await tester.pump(const Duration(seconds: 600));
    expect(sender.attempts, settled, reason: 'بعد الإيقاف مفيش محاولات جديدة');

    OfflineQueue.reset(queue);
  });

  test('التطبيق اتقفل وهو بيرسل: العملية بترجع pending وتتبعت مرة واحدة',
      () async {
    final OperationQueue queue = await newQueue();
    // العملية كانت processing لحظة قفل التطبيق (قتل من النظام مثلًا).
    await queue.enqueue(sale('u1').copyWith(
      status: PendingOperationStatus.processing,
      lastAttemptAt: DateTime.now(),
    ));

    final _FlakySender sender = _FlakySender(failures: 0);
    final int delivered = await OperationProcessor(
      queue: queue,
      sender: sender,
    ).processAll(companyId: 'c1');

    expect(delivered, 1);
    expect(sender.delivered, 1, reason: 'فاتورة واحدة بعد إعادة التشغيل');
    expect(queue.byUuid('u1'), isNull);
  });

  test('lastErrorTransient بيتحفظ على الجهاز ويرجع بعد إعادة التشغيل',
      () async {
    final OperationQueue queue = await newQueue();
    await queue.enqueue(sale('u1'));
    await OperationProcessor(
      queue: queue,
      sender: _FlakySender(failures: 1),
    ).retryOne('u1');

    // إعادة تشغيل: طابور جديد بيقرا من نفس التخزين.
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final OperationQueue reloaded = OperationQueue(prefs);
    await reloaded.load();

    final PendingOperation after = reloaded.byUuid('u1')!;
    expect(after.status, PendingOperationStatus.pending);
    expect(after.lastErrorWasTransient, isTrue,
        reason: 'من غير العلامة دي الإعادة التلقائية مش هتعرف تحاول');
  });
}

// ---------------------------------------------------------------------------
// الإعادة التلقائية: من غير لمس الشاشة، ولما النت يرجع لوحده.
// ---------------------------------------------------------------------------

class _SwitchableSender implements PendingOperationSender {
  bool online = false;
  int delivered = 0;
  int attempts = 0;

  @override
  Future<Object?> send(PendingOperation operation) async {
    attempts++;
    if (!online) throw const SocketExceptionLike('offline');
    delivered++;
    return <String, Object?>{'sale_id': 's1'};
  }
}
