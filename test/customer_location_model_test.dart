import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/features/customers/domain/customer_models.dart';

void main() {
  group('CustomerLocation', () {
    test('عنوان وإحداثيات كاملة', () {
      final CustomerLocation l = CustomerLocation.fromJson(<String, dynamic>{
        'address': ' شارع الجيش، المنصورة ',
        'latitude': 31.0409,
        'longitude': 31.3785,
      });
      expect(l.address, 'شارع الجيش، المنصورة');
      expect(l.hasAddress, isTrue);
      expect(l.hasCoordinates, isTrue);
    });

    test('عنوان فاضي بيتحول لـnull — مش نص فاضي', () {
      final CustomerLocation l = CustomerLocation.fromJson(<String, dynamic>{
        'address': '   ',
        'latitude': null,
        'longitude': null,
      });
      expect(l.address, isNull);
      expect(l.hasAddress, isFalse);
      expect(l.hasCoordinates, isFalse);
    });

    test('خط عرض لوحده مش موقع', () {
      final CustomerLocation l = CustomerLocation.fromJson(<String, dynamic>{
        'address': 'المنصورة',
        'latitude': 31.0409,
        'longitude': null,
      });
      expect(l.hasCoordinates, isFalse);
    });

    test('الإحداثيات بتتقري من int كمان', () {
      final CustomerLocation l = CustomerLocation.fromJson(<String, dynamic>{
        'latitude': 31,
        'longitude': 31,
      });
      expect(l.latitude, 31.0);
      expect(l.hasCoordinates, isTrue);
    });
  });
}
