// test/queued_writes_test.dart
//
// The customer, visit and stock-request screens used to call their RPC
// directly, so a rep with no signal lost the work. They now go through the same
// durable queue as sales, returns and payments. These tests pin down the three
// things that make that safe:
//
//   * each type still maps to the RPC it used to call,
//   * a write that never left the device waits in the queue and is delivered
//     once the connection comes back,
//   * a write whose answer was lost is parked for review instead of resent,
//     because those three RPCs take no `client_uuid` to deduplicate with.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/core/network/operation_processor.dart';
import 'package:hesabi_sales_rep/core/network/operation_queue.dart';
import 'package:hesabi_sales_rep/core/network/operation_senders.dart';
import 'package:hesabi_sales_rep/core/network/pending_operation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Sender that records what it was asked to send, or throws [error].
class _RecordingSender implements PendingOperationSender {
  _RecordingSender({this.error});

  final List<PendingOperation> sent = <PendingOperation>[];
  Object? error;

  @override
  Future<void> send(PendingOperation operation) async {
    final Object? failure = error;
    if (failure != null) throw failure;
    sent.add(operation);
  }
}

/// Stands in for a socket that could not be opened, which is how a device with
/// no signal fails before anything is written. Matched by type name, exactly
/// like the production classifier, so no `dart:io` import is needed here.
class _SocketException implements Exception {
  const _SocketException();

  @override
  String toString() => 'Failed host lookup: emvqitmpdkkuyjzegyxf.supabase.co';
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

  PendingOperation operation(PendingOperationType type, String uuid) =>
      PendingOperation(
        clientUuid: uuid,
        type: type,
        companyId: 'c1',
        payload: const <String, Object?>{'p_company_id': 'c1'},
        createdAt: DateTime.now(),
      );

  group('كل نوع ليه الـRPC بتاعه', () {
    test('عميل جديد', () {
      expect(
        SupabaseOperationSender.rpcFor(PendingOperationType.customer),
        'create_rep_customer',
      );
    });

    test('زيارة', () {
      expect(
        SupabaseOperationSender.rpcFor(PendingOperationType.visit),
        'create_rep_visit',
      );
    });

    test('طلب تحميل بضاعة', () {
      expect(
        SupabaseOperationSender.rpcFor(PendingOperationType.stockRequest),
        'create_stock_request',
      );
    });

    test('الثلاثة معندهمش client_uuid على السيرفر', () {
      expect(PendingOperationType.customer.isServerIdempotent, isFalse);
      expect(PendingOperationType.visit.isServerIdempotent, isFalse);
      expect(PendingOperationType.stockRequest.isServerIdempotent, isFalse);
    });

    test('البيع والتحصيل والمرتجع عندهم client_uuid', () {
      expect(PendingOperationType.sale.isServerIdempotent, isTrue);
      expect(PendingOperationType.customerPayment.isServerIdempotent, isTrue);
      expect(PendingOperationType.saleReturn.isServerIdempotent, isTrue);
      expect(
        PendingOperationType.offlineCustomerPayment.isServerIdempotent,
        isTrue,
      );
    });
  });

  group('بيتحفظ على الجهاز ويتبعت لما النت يرجع', () {
    for (final PendingOperationType type in <PendingOperationType>[
      PendingOperationType.customer,
      PendingOperationType.visit,
      PendingOperationType.stockRequest,
    ]) {
      test(type.name, () async {
        final OperationQueue queue = await newQueue();
        final _RecordingSender sender = _RecordingSender(
          error: const _SocketException(),
        );
        await queue.enqueue(operation(type, 'u-${type.name}'));

        final OperationProcessor processor = OperationProcessor(
          queue: queue,
          sender: sender,
        );
        await processor.processAll(companyId: 'c1');

        // فشل قبل ما الطلب يخرج: العملية لسه موجودة على الجهاز ومش بتضيع،
        // وفشل الشبكة مش بيستهلك محاولات الرفض.
        final PendingOperation waiting = queue.byUuid('u-${type.name}')!;
        expect(waiting.attemptCount, 0);
        expect(waiting.transientFailures, greaterThan(0));
        expect(sender.sent, isEmpty);

        // النت رجع، والمندوب داس «إعادة المحاولة» (أو التطبيق فتح تاني).
        sender.error = null;
        final bool delivered = await processor.retryOne('u-${type.name}');

        expect(delivered, isTrue);
        expect(sender.sent.single.type, type);
        expect(queue.byUuid('u-${type.name}'), isNull);
      });
    }
  });

  group('الرد اللي ضاع مش بيتبعت تاني لوحده', () {
    for (final PendingOperationType type in <PendingOperationType>[
      PendingOperationType.customer,
      PendingOperationType.visit,
      PendingOperationType.stockRequest,
    ]) {
      test(type.name, () async {
        final OperationQueue queue = await newQueue();
        final _RecordingSender sender = _RecordingSender(
          error: DeliveryUncertain(type: type, cause: 'timeout'),
        );
        await queue.enqueue(operation(type, 'r-${type.name}'));

        final OperationProcessor processor = OperationProcessor(
          queue: queue,
          sender: sender,
        );
        await processor.processAll(companyId: 'c1');

        final PendingOperation parked = queue.byUuid('r-${type.name}')!;
        expect(parked.isFailed, isTrue);
        expect(parked.lastError, uncertainDeliveryMessage);
        expect(sender.sent, isEmpty);

        // ومش بيتبعت في الدورة اللي بعدها كمان.
        await processor.processAll(companyId: 'c1');
        expect(sender.sent, isEmpty);
        expect(queue.byUuid('r-${type.name}'), isNotNull);
      });
    }
  });

  group('retryCouldDuplicate', () {
    test('عميل + مهلة من غير رد: ممكن يتكرر', () {
      expect(
        SupabaseOperationSender.retryCouldDuplicate(
          PendingOperationType.customer,
          PostgrestException(message: 'timeout', code: null),
        ),
        isTrue,
      );
    });

    test('عميل + مقدرش يفتح اتصال: مش ممكن يتكرر', () {
      expect(
        SupabaseOperationSender.retryCouldDuplicate(
          PendingOperationType.customer,
          const _SocketException(),
        ),
        isFalse,
      );
    });

    test('بيع + مهلة: السيرفر بيرفض التكرار بنفسه', () {
      expect(
        SupabaseOperationSender.retryCouldDuplicate(
          PendingOperationType.sale,
          PostgrestException(message: 'timeout', code: null),
        ),
        isFalse,
      );
    });

    test('عميل + رفض واضح من السيرفر: مش مؤقت أصلاً', () {
      expect(
        SupabaseOperationSender.retryCouldDuplicate(
          PendingOperationType.customer,
          PostgrestException(message: 'permission denied', code: '42501'),
        ),
        isFalse,
      );
    });
  });

  test('العمليات اللي كانت شغالة وقت ما التطبيق اتقفل بتترجع للطابور', () async {
    final OperationQueue queue = await newQueue();
    final PendingOperation stuck = operation(PendingOperationType.visit, 's1')
        .copyWith(status: PendingOperationStatus.processing);
    await queue.enqueue(stuck);

    final _RecordingSender sender = _RecordingSender();
    final OperationProcessor processor = OperationProcessor(
      queue: queue,
      sender: sender,
    );
    await processor.processAll(companyId: 'c1');

    // الزيارة معندهاش client_uuid، فمش بتتبعت تاني لوحدها بعد قفلة وسط الإرسال.
    final PendingOperation after = queue.byUuid('s1')!;
    expect(after.isFailed, isTrue);
    expect(after.lastError, uncertainDeliveryMessage);
    expect(sender.sent, isEmpty);
  });

  test('البيع اللي كان شغال وقت القفلة بيرجع يتبعت عادي', () async {
    final OperationQueue queue = await newQueue();
    await queue.enqueue(
      operation(PendingOperationType.sale, 's2')
          .copyWith(status: PendingOperationStatus.processing),
    );

    final _RecordingSender sender = _RecordingSender();
    final OperationProcessor processor = OperationProcessor(
      queue: queue,
      sender: sender,
    );
    await processor.processAll(companyId: 'c1');

    expect(sender.sent.single.type, PendingOperationType.sale);
    expect(queue.byUuid('s2'), isNull);
  });
}
