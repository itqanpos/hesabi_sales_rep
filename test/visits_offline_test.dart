// test/visits_offline_test.dart
//
// الزيارات جزء من شغل المندوب اليومي، ولازم تتقرا والنت قاطع عشان يعرف زار
// مين وفاضل مين.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/core/local/snapshot_cache.dart';
import 'package:hesabi_sales_rep/features/visits/data/visits_repository.dart';
import 'package:hesabi_sales_rep/features/visits/domain/visit_models.dart';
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

  test('الزيارات بتتحفظ وبتقرا والنت قاطع', () async {
    await _fresh();
    final VisitsRepository online = VisitsRepository(_onlineClient());
    final CachedResult<List<VisitEntry>> first = await online.listVisits(
      companyId: 'c1',
      salesRepId: 'r1',
      from: DateTime(2026, 12, 11),
    );
    expect(first.fromCache, isFalse);

    final VisitsRepository offline = VisitsRepository(_offlineClient());
    final CachedResult<List<VisitEntry>> cached = await offline.listVisits(
      companyId: 'c1',
      salesRepId: 'r1',
      from: DateTime(2026, 12, 11),
    );
    expect(cached.fromCache, isTrue);
    expect(cached.savedAt, isNotNull);
  });

  test('فترة ما اتقرتش قبل كده بتقول مفيش نسخة', () async {
    await _fresh();
    await expectLater(
      VisitsRepository(_offlineClient())
          .listVisits(companyId: 'c1', salesRepId: 'r1'),
      throwsA(isA<SnapshotMissingException>()),
    );
  });
}
