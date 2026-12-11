// test/reports_offline_test.dart
//
// التقرير لازم يفتح والنت قاطع، وكل فترة (اليوم/الأسبوع/الشهر/العام) ليها
// نسختها عشان ما تختلطش الأرقام.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/core/local/snapshot_cache.dart';
import 'package:hesabi_sales_rep/features/reports/data/reports_repository.dart';
import 'package:hesabi_sales_rep/features/reports/domain/report_models.dart';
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
        '{}',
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

  test('التقرير بيتحفظ وبيقرا والنت قاطع', () async {
    await _fresh();
    final ReportsRepository online = ReportsRepository(_onlineClient());
    final CachedResult<RepReport?> first = await online.loadReport(
      companyId: 'c1',
      salesRepId: 'r1',
      from: DateTime(2026, 12, 11),
      to: DateTime(2026, 12, 11),
    );
    expect(first.fromCache, isFalse);

    final ReportsRepository offline = ReportsRepository(_offlineClient());
    final CachedResult<RepReport?> cached = await offline.loadReport(
      companyId: 'c1',
      salesRepId: 'r1',
      from: DateTime(2026, 12, 11),
      to: DateTime(2026, 12, 11),
    );
    expect(cached.fromCache, isTrue);
    expect(cached.savedAt, isNotNull);
  });

  test('فترة ما اتقرتش قبل كده بتقول مفيش نسخة', () async {
    await _fresh();
    await expectLater(
      ReportsRepository(_offlineClient()).loadReport(
        companyId: 'c1',
        salesRepId: 'r1',
        from: DateTime(2026, 1, 1),
        to: DateTime(2026, 1, 31),
      ),
      throwsA(isA<SnapshotMissingException>()),
    );
  });
}
