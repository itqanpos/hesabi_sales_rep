// test/snapshot_cache_test.dart
//
// The device's copy of the server's data is what makes the POS open with no
// network. These tests pin the three behaviours the screen depends on: a
// successful read is stored, a network failure serves the stored copy, and a
// server rejection is not hidden behind stale data.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/core/local/connection_status.dart';
import 'package:hesabi_sales_rep/core/local/snapshot_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Stands in for a successful server read.
class _Fetcher {
  _Fetcher(this.result);

  final Object? result;
  int calls = 0;

  Future<Object?> call() async {
    calls++;
    return result;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ConnectionStatus.instance.reset();
  });

  Future<SnapshotCache> newCache() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return SnapshotCache(prefs);
  }

  test('a stored value comes back with the time it was stored', () async {
    final SnapshotCache cache = await newCache();
    await cache.write('pos.customers.c1', <Map<String, Object?>>[
      <String, Object?>{'id': 'a', 'name': 'أحمد'},
    ]);

    final StoredSnapshot? stored = await cache.read('pos.customers.c1');
    expect(stored, isNotNull);
    expect(stored!.savedAt, isNotNull);
    expect((stored.value as List).first, containsPair('name', 'أحمد'));
  });

  test('nothing stored yet reads as null, not as an error', () async {
    final SnapshotCache cache = await newCache();
    expect(await cache.read('pos.customers.c1'), isNull);
  });

  test('a successful read is written to the device', () async {
    final SnapshotCache cache = await newCache();
    final _Fetcher fetcher = _Fetcher(<Map<String, Object?>>[
      <String, Object?>{'product_id': 'p1'},
    ]);

    final CachedResult<Object?> result = await loadJsonCached(
      cache: cache,
      key: 'pos.catalogue.c1.b1',
      what: 'الأصناف',
      fetch: fetcher.call,
    );

    expect(result.fromCache, isFalse);
    expect(ConnectionStatus.instance.offline.value, isFalse);
    expect(await cache.read('pos.catalogue.c1.b1'), isNotNull);
  });

  test('no network serves the stored copy and says it is old', () async {
    final SnapshotCache cache = await newCache();
    await loadJsonCached(
      cache: cache,
      key: 'pos.catalogue.c1.b1',
      what: 'الأصناف',
      fetch: _Fetcher(<Map<String, Object?>>[
        <String, Object?>{'product_id': 'p1'},
      ]).call,
    );

    final CachedResult<Object?> offline = await loadJsonCached(
      cache: cache,
      key: 'pos.catalogue.c1.b1',
      what: 'الأصناف',
      fetch: () async => throw const SocketExceptionStub(),
    );

    expect(offline.fromCache, isTrue);
    expect(offline.savedAt, isNotNull);
    expect((offline.data as List).first, containsPair('product_id', 'p1'));
    expect(ConnectionStatus.instance.offline.value, isTrue);
  });

  test('no network and nothing stored says exactly that', () async {
    final SnapshotCache cache = await newCache();

    await expectLater(
      loadJsonCached(
        cache: cache,
        key: 'pos.customers.c1',
        what: 'العملاء',
        fetch: () async => throw const SocketExceptionStub(),
      ),
      throwsA(isA<SnapshotMissingException>()),
    );
    expect(ConnectionStatus.instance.offline.value, isTrue);
  });

  test('a rejection from the server is not hidden behind the copy', () async {
    final SnapshotCache cache = await newCache();
    await cache.write('pos.customers.c1', <Map<String, Object?>>[
      <String, Object?>{'id': 'old'},
    ]);

    await expectLater(
      loadJsonCached(
        cache: cache,
        key: 'pos.customers.c1',
        what: 'العملاء',
        fetch: () async => throw PostgrestException(
          message: 'permission denied',
          code: '42501',
        ),
      ),
      throwsA(isA<PostgrestException>()),
    );

    // The old copy is still there for the next offline read; nothing was
    // replaced by the failed attempt.
    final StoredSnapshot? stored = await cache.read('pos.customers.c1');
    expect((stored!.value as List).first, containsPair('id', 'old'));
    expect(ConnectionStatus.instance.offline.value, isFalse);
  });

  test('the next successful read clears the offline flag', () async {
    final SnapshotCache cache = await newCache();
    await expectLater(
      loadJsonCached(
        cache: cache,
        key: 'pos.customers.c1',
        what: 'العملاء',
        fetch: () async => throw const SocketExceptionStub(),
      ),
      throwsA(isA<SnapshotMissingException>()),
    );
    expect(ConnectionStatus.instance.offline.value, isTrue);

    await loadJsonCached(
      cache: cache,
      key: 'pos.customers.c1',
      what: 'العملاء',
      fetch: () async => <Map<String, Object?>>[
        <String, Object?>{'id': 'new'},
      ],
    );
    expect(ConnectionStatus.instance.offline.value, isFalse);
  });

  test('القراءة الناجحة بتسجّل وقت آخر تحديث عشان شارة الهيدر', () async {
    final SnapshotCache cache = await newCache();
    expect(ConnectionStatus.instance.lastSyncedAt.value, isNull);

    final DateTime before = DateTime.now();
    await loadJsonCached(
      cache: cache,
      key: 'session.rep.u1.c1',
      what: 'سجل المندوب',
      fetch: () async => <Map<String, Object?>>[
        <String, Object?>{'id': 'r1'},
      ],
    );

    final DateTime? synced = ConnectionStatus.instance.lastSyncedAt.value;
    expect(synced, isNotNull);
    expect(synced!.isBefore(before), isFalse);
  });

  test('القراءة من النسخة المحفوظة مش بتغيّر وقت آخر تحديث', () async {
    final SnapshotCache cache = await newCache();
    await loadJsonCached(
      cache: cache,
      key: 'session.rep.u1.c1',
      what: 'سجل المندوب',
      fetch: () async => <Map<String, Object?>>[
        <String, Object?>{'id': 'r1'},
      ],
    );
    final DateTime? firstSync = ConnectionStatus.instance.lastSyncedAt.value;

    await loadJsonCached(
      cache: cache,
      key: 'session.rep.u1.c1',
      what: 'سجل المندوب',
      fetch: () async => throw const SocketExceptionStub(),
    );

    expect(ConnectionStatus.instance.offline.value, isTrue);
    expect(ConnectionStatus.instance.lastSyncedAt.value, firstSync);
  });
}

/// A transport failure the way it reaches the app: an exception whose type the
/// processor classifies as environmental.
class SocketExceptionStub implements Exception {
  const SocketExceptionStub();

  @override
  String toString() => 'SocketException: no route to host';
}
