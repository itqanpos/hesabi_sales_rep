import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/features/pos/domain/catalogue_freshness.dart';

void main() {
  final DateTime now = DateTime(2026, 12, 25, 12);

  test('كتالوج من السيرفر مش قديم مهما كان الوقت', () {
    expect(
      isCatalogueStale(
        fromDevice: false,
        savedAt: now.subtract(const Duration(days: 3)),
        now: now,
      ),
      isFalse,
    );
  });

  test('كتالوج من الجهاز أقدم من ١٢ ساعة يمنع البيع', () {
    expect(
      isCatalogueStale(
        fromDevice: true,
        savedAt: now.subtract(const Duration(hours: 13)),
        now: now,
      ),
      isTrue,
    );
  });

  test('كتالوج من الجهاز لسه طازج يسمح بالبيع', () {
    expect(
      isCatalogueStale(
        fromDevice: true,
        savedAt: now.subtract(const Duration(hours: 2)),
        now: now,
      ),
      isFalse,
    );
  });

  test('كتالوج من الجهاز من غير وقت حفظ يُعتبر قديم', () {
    expect(
      isCatalogueStale(fromDevice: true, savedAt: null, now: now),
      isTrue,
    );
  });
}
