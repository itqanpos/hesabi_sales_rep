// test/returns_offline_test.dart
//
// المرتجعات محتاجة نفس اللي البيع محتاجه: تفتح والنت قاطع. القائمة، فواتير
// العميل القابلة للارتجاع، وبنود الفاتورة كلهم بيتحفظوا من أول قراءة ناجحة.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/core/local/snapshot_cache.dart';
import 'package:hesabi_sales_rep/features/returns/data/returns_repository.dart';
import 'package:hesabi_sales_rep/features/returns/domain/return_models.dart';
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

SupabaseClient _onlineClient() => _client(MockClient(
      (http.Request request) async => http.Response(
        '[]',
        200,
        headers: <String, String>{'content-type': 'application/json'},
        request: request,
      ),
    ));

SupabaseClient _offlineClient() => _client(MockClient(
      (http.Request request) async =>
          throw http.ClientException('offline', request.url),
    ));

Future<void> _fresh() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  LocalSnapshots.reset(SnapshotCache(prefs));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('قائمة المرتجعات بتتحفظ وبتقرا والنت قاطع', () async {
    await _fresh();
    final ReturnsRepository online = ReturnsRepository(_onlineClient());
    final CachedResult<List<ReturnEntry>> first = await online.listReturns(
      companyId: 'c1',
      salesRepId: 'r1',
      from: DateTime(2026, 12, 11),
    );
    expect(first.fromCache, isFalse);

    final ReturnsRepository offline = ReturnsRepository(_offlineClient());
    final CachedResult<List<ReturnEntry>> cached = await offline.listReturns(
      companyId: 'c1',
      salesRepId: 'r1',
      from: DateTime(2026, 12, 11),
    );
    expect(cached.fromCache, isTrue);
    expect(cached.savedAt, isNotNull);
  });

  test('فواتير العميل وبنودها بيتحفظوا كمان', () async {
    await _fresh();
    final ReturnsRepository online = ReturnsRepository(_onlineClient());
    await online.getReturnableSales(companyId: 'c1', customerId: 'cust-1');
    await online.getReturnableSaleItems(companyId: 'c1', saleId: 'sale-1');

    final ReturnsRepository offline = ReturnsRepository(_offlineClient());
    expect(
      (await offline.getReturnableSales(companyId: 'c1', customerId: 'cust-1'))
          .fromCache,
      isTrue,
    );
    expect(
      (await offline.getReturnableSaleItems(companyId: 'c1', saleId: 'sale-1'))
          .fromCache,
      isTrue,
    );
  });

  test('العميل اللي ما اتقراش قبل كده بيقول مفيش نسخة', () async {
    await _fresh();
    await expectLater(
      ReturnsRepository(_offlineClient())
          .getReturnableSales(companyId: 'c1', customerId: 'cust-9'),
      throwsA(isA<SnapshotMissingException>()),
    );
  });
}
