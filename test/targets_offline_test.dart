// test/targets_offline_test.dart
//
// الأهداف والعمولات لازم تفتح والنت قاطع: المندوب بيشوف أرقامه وهو في الشارع.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/core/local/snapshot_cache.dart';
import 'package:hesabi_sales_rep/features/targets/data/targets_repository.dart';
import 'package:hesabi_sales_rep/features/targets/domain/targets_models.dart';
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

  test('الأهداف بتتحفظ وبتقرا والنت قاطع', () async {
    await _fresh();
    final TargetsRepository online = TargetsRepository(_onlineClient());
    final CachedResult<RepTargetInfo?> first =
        await online.load(companyId: 'c1', salesRepId: 'r1');
    expect(first.fromCache, isFalse);

    final TargetsRepository offline = TargetsRepository(_offlineClient());
    final CachedResult<RepTargetInfo?> cached =
        await offline.load(companyId: 'c1', salesRepId: 'r1');
    expect(cached.fromCache, isTrue);
    expect(cached.savedAt, isNotNull);
  });

  test('مندوب ما اتقراش قبل كده بيقول مفيش نسخة', () async {
    await _fresh();
    await expectLater(
      TargetsRepository(_offlineClient()).load(companyId: 'c1', salesRepId: 'r2'),
      throwsA(isA<SnapshotMissingException>()),
    );
  });
}
