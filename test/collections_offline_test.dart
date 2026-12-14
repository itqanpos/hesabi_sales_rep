// test/collections_offline_test.dart
//
// التحصيل هو تاني أكتر حاجة المندوب بيحتاجها في الشارع بعد البيع. لازم يتقرا
// والنت قاطع، ويقول إنه نسخة قديمة، وكل فلتر (اليوم/الأسبوع/الشهر/الكل) ليه
// نسخته.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/core/local/snapshot_cache.dart';
import 'package:hesabi_sales_rep/features/collections/data/collections_repository.dart';
import 'package:hesabi_sales_rep/features/collections/domain/collection_models.dart';
import 'package:hesabi_sales_rep/features/collections/presentation/pages/collections_page.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

SupabaseClient _client(MockClient mock) => SupabaseClient(
      'http://localhost',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: mock,
    );

/// سيرفر بيرد بقائمة تحصيل فاضية.
SupabaseClient _onlineClient() => _client(MockClient(
      (http.Request request) async => http.Response(
            '[]',
            200,
            headers: <String, String>{'content-type': 'application/json'},
            request: request,
          ),
    ));

/// نت قاطع.
SupabaseClient _offlineClient() => _client(MockClient(
      (http.Request request) async =>
          throw http.ClientException('offline', request.url),
    ));

Future<void> _fresh() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  LocalSnapshots.reset(SnapshotCache(prefs));
}

class _FakeRepo extends CollectionsRepository {
  _FakeRepo() : super(_offlineClient());

  @override
  Future<CachedResult<List<CollectionEntry>>> listCollections({
    required String companyId,
    required String salesRepId,
    DateTime? from,
    DateTime? to,
  }) async =>
      CachedResult<List<CollectionEntry>>(
        data: const <CollectionEntry>[],
        savedAt: DateTime.utc(2026, 12, 11, 9, 15),
        fromCache: true,
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('قراءة ناجحة بتتحفظ، وبعدها النت القاطع بيرجّع النسخة', () async {
    await _fresh();
    final CollectionsRepository repo = CollectionsRepository(_onlineClient());

    final CachedResult<List<CollectionEntry>> online =
        await repo.listCollections(companyId: 'c1', salesRepId: 'r1');
    expect(online.fromCache, isFalse);
    expect(online.data, isEmpty);

    final CollectionsRepository offline =
        CollectionsRepository(_offlineClient());
    final CachedResult<List<CollectionEntry>> cached =
        await offline.listCollections(companyId: 'c1', salesRepId: 'r1');
    expect(cached.fromCache, isTrue);
    expect(cached.savedAt, isNotNull);
  });

  test('كل فلتر ليه نسخته، والقديم ما بيلخبطش الجديد', () async {
    await _fresh();
    final CollectionsRepository online = CollectionsRepository(_onlineClient());
    await online.listCollections(
      companyId: 'c1',
      salesRepId: 'r1',
      from: DateTime(2026, 12, 11),
    );

    final CollectionsRepository offline =
        CollectionsRepository(_offlineClient());
    // نفس الفلتر: من الكاش.
    final CachedResult<List<CollectionEntry>> sameDay = await offline
        .listCollections(
            companyId: 'c1', salesRepId: 'r1', from: DateTime(2026, 12, 11));
    expect(sameDay.fromCache, isTrue);

    // فلتر تاني ما اتحفظش: بيقول مفيش نسخة بدل ما يوريه أرقام غلط.
    await expectLater(
      offline.listCollections(
          companyId: 'c1', salesRepId: 'r1', from: DateTime(2026, 11, 1)),
      throwsA(isA<SnapshotMissingException>()),
    );
  });

  testWidgets('الشاشة بتعرض «دي نسخة الجهاز» بتاريخ آخر تحديث',
      (WidgetTester tester) async {
    await _fresh();
    await tester.pumpWidget(MaterialApp(
      home: CollectionsPage(
        companyId: 'c1',
        salesRepId: 'r1',
        repository: _FakeRepo(),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.textContaining('مفيش اتصال'), findsOneWidget);
    expect(find.textContaining('11/12 الساعة 09:15'), findsOneWidget);
  });
}
