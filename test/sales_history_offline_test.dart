// test/sales_history_offline_test.dart
//
// سجل الفواتير لازم يفتح والنت قاطع: المندوب بيدور على فاتورة قديمة أو عايز
// يشوف تفاصيلها. النسخة على الجهاز بتتحفظ من أول قراءة ناجحة، وكل فلتر أو
// بحث ليه نسخته.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/core/local/snapshot_cache.dart';
import 'package:hesabi_sales_rep/features/sales/data/sales_history_repository.dart';
import 'package:hesabi_sales_rep/features/sales/domain/sales_models.dart';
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

  test('السجل بيتحفظ وبعدها بيتقرا والنت قاطع', () async {
    await _fresh();
    final SalesHistoryRepository online =
        SalesHistoryRepository(_onlineClient());
    final CachedResult<List<SaleSummary>> first = await online.listSales(
      companyId: 'c1',
      salesRepId: 'r1',
      fromDate: DateTime(2026, 12, 11),
    );
    expect(first.fromCache, isFalse);

    final SalesHistoryRepository offline =
        SalesHistoryRepository(_offlineClient());
    final CachedResult<List<SaleSummary>> cached = await offline.listSales(
      companyId: 'c1',
      salesRepId: 'r1',
      fromDate: DateTime(2026, 12, 11),
    );
    expect(cached.fromCache, isTrue);
    expect(cached.savedAt, isNotNull);
  });

  test('البحث ليه نسخته، والبحث اللي ما اتحفظش بيقول مفيش نسخة', () async {
    await _fresh();
    final SalesHistoryRepository online =
        SalesHistoryRepository(_onlineClient());
    await online.listSales(
      companyId: 'c1',
      salesRepId: 'r1',
      search: 'أحمد',
    );

    final SalesHistoryRepository offline =
        SalesHistoryRepository(_offlineClient());
    expect(
      (await offline.listSales(companyId: 'c1', salesRepId: 'r1', search: 'أحمد'))
          .fromCache,
      isTrue,
    );
    await expectLater(
      offline.listSales(companyId: 'c1', salesRepId: 'r1', search: 'محمود'),
      throwsA(isA<SnapshotMissingException>()),
    );
  });

  test('تفاصيل الفاتورة بتتحفظ وبتفتح تاني بلا نت', () async {
    await _fresh();
    final SalesHistoryRepository online =
        SalesHistoryRepository(_onlineClient());
    await online.getSaleDetail(saleId: 'sale-1', companyId: 'c1');

    final SalesHistoryRepository offline =
        SalesHistoryRepository(_offlineClient());
    final CachedResult<SaleDetail?> detail =
        await offline.getSaleDetail(saleId: 'sale-1', companyId: 'c1');
    expect(detail.fromCache, isTrue);
    expect(detail.data, isNull);
  });
}
