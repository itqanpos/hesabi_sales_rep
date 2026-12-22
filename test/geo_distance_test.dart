import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/features/customers/domain/geo_distance.dart';

void main() {
  group('distanceMeters', () {
    test('نفس النقطة = صفر', () {
      expect(distanceMeters(30.0444, 31.2357, 30.0444, 31.2357), 0);
    });

    test('القاهرة ← الإسكندرية حوالي ١٨٠ كم', () {
      // 30.0444,31.2357 ← 31.2001,29.9187
      final double m = distanceMeters(30.0444, 31.2357, 31.2001, 29.9187);
      expect(m / 1000, closeTo(180, 5));
    });

    test('المنصورة ← طلخا (عبر النيل) أقل من ٥ كم', () {
      // 31.0409,31.3785 ← 31.0539,31.3767
      final double m = distanceMeters(31.0409, 31.3785, 31.0539, 31.3767);
      expect(m, lessThan(5000));
      expect(m, greaterThan(1000));
    });
  });

  group('formatDistance', () {
    test('أقل من كيلومتر بالأمتار', () {
      expect(formatDistance(0), '0 م');
      expect(formatDistance(240), '240 م');
      expect(formatDistance(999), '999 م');
    });

    test('كيلومتر بمنزلة عشرية واحدة تحت العشرة', () {
      expect(formatDistance(1000), '1.0 كم');
      expect(formatDistance(2430), '2.4 كم');
      expect(formatDistance(9999), '10.0 كم');
    });

    test('فوق العشرة كيلومتر بلا كسور', () {
      expect(formatDistance(10000), '10 كم');
      expect(formatDistance(18450), '18 كم');
    });

    test('قيمة غلط بتظهر «—» مش صفر', () {
      expect(formatDistance(-1), '—');
      expect(formatDistance(double.nan), '—');
      expect(formatDistance(double.infinity), '—');
    });
  });
}
