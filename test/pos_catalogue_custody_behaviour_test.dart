// test/pos_catalogue_custody_behaviour_test.dart
//
// كتالوج البيع عند المندوب: أونلاين، وأوفلاين، ومندوب من غير عهدة.
//
// السيرفر (ميجريشن 053/062/066) هو اللي بيقرر: مندوب عنده عهدة بياخد أصناف
// عهدته بس، ومندوب من غير عهدة بياخد كتالوج الفرع. المستودع هنا بيسلّم اللي
// رجع بالحرف — مفيش فلتر محلي. الفلتر اللي بيهم المستخدم في
// `pos_product_filter.dart`: الشاشة بتخفي كتالوج الفرع لأن القسم اسمه «أصناف
// عهدتك»، والاختبار ده بيثبت إن المستودع ما بيلغيش قرار السيرفر ولا بيعدّل
// الأرقام اللي رجعت.

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:hesabi_sales_rep/core/local/snapshot_cache.dart';
import 'package:hesabi_sales_rep/features/pos/data/pos_repository.dart';
import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart';

SupabaseClient _client(MockClient mock) => SupabaseClient(
      'http://localhost',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: mock,
    );

Map<String, Object?> _row({
  required String id,
  required String name,
  required double stock,
}) =>
    <String, Object?>{
      'product_id': id,
      'product_name': name,
      'default_unit_id': 'unit-$id',
      'default_unit_name': 'شيكارة',
      'default_price': 850,
      'min_price': null,
      'max_price': null,
      'barcode': null,
      'sku': null,
      'stock_qty': stock,
      'extra_units': <Object?>[],
    };

http.Response _ok(http.Request request, List<Map<String, Object?>> rows) =>
    http.Response(
      _encode(rows),
      200,
      headers: <String, String>{'content-type': 'application/json'},
      request: request,
    );

String _encode(Object? value) {
  // Small JSON writer, so the test does not need dart:convert imports sprinkled
  // through the helpers.
  if (value is List) {
    return '[${value.map(_encode).join(',')}]';
  }
  if (value is Map) {
    return '{${value.entries.map((MapEntry<Object?, Object?> e) =>
        '"${e.key}":${_encode(e.value)}').join(',')}}';
  }
  if (value == null) return 'null';
  if (value is num || value is bool) return '$value';
  return '"${value.toString().replaceAll('"', r'\"')}"';
}

Future<void> _freshDevice() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  LocalSnapshots.reset(SnapshotCache(prefs));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('online: reads the custody catalogue and asks for the rep RPC', () async {
    await _freshDevice();
    http.Request? seen;
    final SupabaseClient client = _client(MockClient((http.Request request) async {
      seen = request;
      return _ok(request, <Map<String, Object?>>[
        _row(id: 'p1', name: 'أرز', stock: 5),
      ]);
    }));

    final CachedResult<List<PosProduct>> result =
        await PosRepository(client).loadProducts('c1', 'b1');

    expect(seen, isNotNull);
    expect(seen!.url.path, contains('get_rep_pos_catalogue'),
        reason: 'المندوب لازم يقرا كتالوج عهدته، مش كتالوج الفرع');
    expect(seen!.body, contains('p_company_id'));
    expect(seen!.body, contains('p_branch_id'));

    expect(result.fromCache, isFalse);
    expect(result.data, hasLength(1));
    expect(result.data.single.name, 'أرز');
    expect(result.data.single.stockQty, 5);

    // والنسخة المحفوظة على الجهاز اتكتبت تحت المفتاح الجديد.
    final SnapshotCache cache = await LocalSnapshots.instance();
    final StoredSnapshot? stored =
        await cache.read(PosRepository.catalogueKey('c1', 'b1'));
    expect(stored, isNotNull);
  });

  test('offline: serves the device copy and says it is a copy', () async {
    await _freshDevice();
    final SupabaseClient online = _client(MockClient((http.Request request) async {
      return _ok(request, <Map<String, Object?>>[
        _row(id: 'p1', name: 'أرز', stock: 5),
      ]);
    }));
    await PosRepository(online).loadProducts('c1', 'b1');

    final SupabaseClient offline = _client(MockClient(
      (http.Request request) async =>
          throw http.ClientException('offline', request.url),
    ));
    final CachedResult<List<PosProduct>> cached =
        await PosRepository(offline).loadProducts('c1', 'b1');

    expect(cached.fromCache, isTrue);
    expect(cached.savedAt, isNotNull);
    expect(cached.data.single.name, 'أرز',
        reason: 'المندوب بيفضل يشوف آخر كتالوج نزل على الجهاز');
  });

  test('a rep with no custody gets the branch catalogue untouched', () async {
    await _freshDevice();
    // السيرفر بيرجّع كتالوج الفرع كامل (صنف برصيد صفر كمان) لمندوب من غير
    // عهدة. المستودع بيسلّمه زي ما هو؛ الشاشة هي اللي بتخفي القسم.
    final SupabaseClient client = _client(MockClient((http.Request request) async {
      return _ok(request, <Map<String, Object?>>[
        _row(id: 'p1', name: 'أرز', stock: 5),
        _row(id: 'p2', name: 'سكر', stock: 0),
      ]);
    }));

    final CachedResult<List<PosProduct>> result =
        await PosRepository(client).loadProducts('c1', 'b1');

    expect(result.data, hasLength(2),
        reason: 'مفيش فلتر محلي بيشيل حاجة السيرفر بعتها');
    expect(result.data.map((PosProduct p) => p.id), <String>['p1', 'p2']);
    expect(result.data.last.hasStock, isFalse,
        reason: 'الصفر بيتعرض زي ما هو؛ الشاشة بتقرر تعرضه إزاي');
  });

  test('a refusal from the server is not hidden behind the device copy',
      () async {
    await _freshDevice();
    final SupabaseClient online = _client(MockClient((http.Request request) async {
      return _ok(request, <Map<String, Object?>>[
        _row(id: 'p1', name: 'أرز', stock: 5),
      ]);
    }));
    await PosRepository(online).loadProducts('c1', 'b1');

    // 42501 = permission denied: مش عطل شبكة، فمفيش رجوع لنسخة قديمة.
    final SupabaseClient denied = _client(MockClient((http.Request request) async {
      return http.Response(
        '{"code":"42501","message":"Permission denied: not a member of company"}',
        403,
        headers: <String, String>{'content-type': 'application/json'},
        request: request,
      );
    }));

    await expectLater(
      PosRepository(denied).loadProducts('c1', 'b1'),
      throwsA(isA<PostgrestException>()),
    );
  });
}
