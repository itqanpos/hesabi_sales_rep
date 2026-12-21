import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/features/returns/domain/return_models.dart';

/// «اتركه فارغاً لعرض الكل» وعد في الشاشة، والفلتر لازم ينفّذه: بحث فاضي
/// معناها كل الأصناف، مش صفر.
void main() {
  final List<Map<String, dynamic>> rows = <Map<String, dynamic>>[
    <String, dynamic>{
      'product_id': 'p1',
      'product_name': 'سكر',
      'default_unit_id': 'u1',
      'default_unit_name': 'كيس',
      'default_price': 22.0,
    },
    <String, dynamic>{
      'product_id': 'p2',
      'product_name': 'أرز مصري',
      'default_unit_id': 'u1',
      'default_unit_name': 'كيس',
      'default_price': 30.0,
    },
  ];

  test('البحث الفاضي بيرجّع كل الأصناف', () {
    final List<FreeReturnProduct> all =
        filterFreeReturnProducts(rows, query: '');
    expect(all.length, 2);
    expect(all.map((FreeReturnProduct p) => p.name), containsAll(<String>['سكر', 'أرز مصري']));
  });

  test('البحث بالاسم بيفلتر', () {
    final List<FreeReturnProduct> sugar =
        filterFreeReturnProducts(rows, query: 'سكر');
    expect(sugar.length, 1);
    expect(sugar.single.name, 'سكر');
  });

  test('الحد الأقصى بيتحترم', () {
    expect(filterFreeReturnProducts(rows, query: '', limit: 1).length, 1);
  });
}
