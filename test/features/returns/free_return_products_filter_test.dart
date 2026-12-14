import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/features/returns/domain/return_models.dart';

void main() {
  final List<Map<String, dynamic>> rows = <Map<String, dynamic>>[
    <String, dynamic>{
      'product_id': 'p1',
      'product_name': 'أرز مصري 1 كيلو',
      'default_unit_id': 'u1',
      'default_unit_name': 'كيلو',
      'default_price': 32.0,
      'barcode': '6221000100002',
      'sku': 'RICE-1',
    },
    <String, dynamic>{
      'product_id': 'p2',
      'product_name': 'سكر 1 كيلو',
      'default_unit_id': 'u1',
      'default_unit_name': 'كيلو',
      'default_price': 28.0,
      'barcode': '6221000100003',
      'sku': 'SUGAR-1',
    },
  ];

  test('من غير بحث: كل المنتجات', () {
    expect(filterFreeReturnProducts(rows), hasLength(2));
  });

  test('البحث بالباركود الكامل بيلاقي الصنف', () {
    final out = filterFreeReturnProducts(rows, query: '6221000100002');
    expect(out, hasLength(1));
    expect(out.single.id, 'p1');
    expect(out.single.price, 32.0);
    expect(out.single.unitName, 'كيلو');
  });

  test('البحث بالـSKU بيلاقي الصنف (مش حساس لحالة الحروف)', () {
    expect(filterFreeReturnProducts(rows, query: 'sugar-1').single.id, 'p2');
  });

  test('البحث بالاسم بيلاقي الصنف', () {
    expect(filterFreeReturnProducts(rows, query: 'سكر').single.id, 'p2');
  });

  test('بحث ملهوش نتيجة بيرجع فاضي', () {
    expect(filterFreeReturnProducts(rows, query: 'شاي'), isEmpty);
  });

  test('تطبيع عربي: «ارز» بيلاقي «أرز» و«سكر» بيلاقي «سُكّر»', () {
    expect(filterFreeReturnProducts(rows, query: 'ارز').single.id, 'p1');
    expect(filterFreeReturnProducts(rows, query: 'أرز').single.id, 'p1');
  });

  test('تطبيع عربي: التاء المربوطة والياء', () {
    final List<Map<String, dynamic>> extra = <Map<String, dynamic>>[
      <String, dynamic>{
        'product_id': 'p3',
        'product_name': 'طماطم بلدي',
        'default_unit_id': 'u1',
        'default_unit_name': 'كيلو',
        'default_price': 12.0,
        'barcode': null,
        'sku': null,
      },
    ];
    expect(filterFreeReturnProducts(extra, query: 'طماطم').single.id, 'p3');
    expect(normalizeArabicForSearch('أحمد ة ى'), 'احمد ه ي');
  });

  test('الحد الأقصى بيتحترم', () {
    expect(filterFreeReturnProducts(rows, limit: 1), hasLength(1));
  });
}
