// test/pos_catalogue_custody_key_test.dart
//
// النسخة المحفوظة على الجهاز من كتالوج البيع لازم تكون مربوطة بالمستخدم، مش
// بالشركة والفرع بس. جهاز بيستخدمه أكتر من مندوب كان بياخد كتالوج زميله من
// الكاش لما الشبكة تقع، فمندوب عهدته فاضية يشوف أصناف مش في عهدته.

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hesabi_sales_rep/core/local/snapshot_cache.dart';
import 'package:hesabi_sales_rep/features/pos/data/pos_repository.dart';

void main() {
  test('the cache key carries the user, not just the company and branch', () {
    final String key = PosRepository.catalogueKey(
      'company-1',
      'branch-1',
      userId: 'rep-a',
    );

    expect(key, contains('company-1'));
    expect(key, contains('branch-1'));
    expect(key, contains('rep-a'));
  });

  test('two reps on the same device do not share a catalogue copy', () {
    expect(
      PosRepository.catalogueKey('c', 'b', userId: 'rep-a'),
      isNot(PosRepository.catalogueKey('c', 'b', userId: 'rep-b')),
    );
  });

  test('the key version moved past the branch-catalogue copies', () {
    // مش بنثبّت رقم النسخة: كل ما نرفعها (زي v4 لما الباركود دخل الكتالوج)
    // التست ده مايقعش، بشرط إنها تفضل أحدث من v2 اللي كانت بتحمل كتالوج
    // الفرع ونسخة مشتركة بين المندوبين.
    final String key = PosRepository.catalogueKey('c', 'b', userId: 'rep-a');
    final RegExpMatch? version = RegExp(r'pos\.catalogue\.v(\d+)\.').firstMatch(key);
    expect(version, isNotNull, reason: 'المفتاح لازم يحمل رقم نسخة');
    expect(
      int.parse(version!.group(1)!),
      greaterThan(2),
      reason: 'v2 keys held branch catalogues and one shared rep copy',
    );
  });

  test('a successful empty catalogue replaces the stored copy', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SnapshotCache cache = await LocalSnapshots.instance();
    const String key = 'pos.catalogue.test';
    await cache.write(key, <Object>[
      <String, Object?>{'product_id': 'old'},
    ]);

    final CachedResult<Object?> result = await loadJsonCached(
      cache: cache,
      key: key,
      what: 'الأصناف',
      fetch: () async => <Object>[],
    );

    expect(result.fromCache, isFalse);
    expect(result.data, isEmpty);

    final StoredSnapshot? stored = await cache.read(key);
    expect(
      stored?.value,
      isEmpty,
      reason: 'السيرفر قال فاضي: النسخة القديمة لازم تتمسح مش تفضل',
    );
  });
}
