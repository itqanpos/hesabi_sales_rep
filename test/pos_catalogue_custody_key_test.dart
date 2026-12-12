// test/pos_catalogue_custody_key_test.dart
//
// شاشة البيع عند المندوب بقت تقرا كتالوج عهدته (`get_rep_pos_catalogue`) مش
// كتالوج الفرع. النسخة المحفوظة على الجهاز لازم تتبدل مع التغيير، وإلا جهاز
// فيه نسخة قديمة هيفضل يعرض أصناف الفرع كلها — وده بالظبط اللي بيخلي المندوب
// يبيع صنف مش في عهدته.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/features/pos/data/pos_repository.dart';

void main() {
  test('the catalogue cache key changed with the custody catalogue', () {
    final String key = PosRepository.catalogueKey('company-1', 'branch-1');

    expect(
      key,
      contains('v2'),
      reason: 'a device holding the branch catalogue must not reuse it',
    );
    expect(key, contains('company-1'));
    expect(key, contains('branch-1'));
  });

  test('the key is stable for the same company and branch', () {
    expect(
      PosRepository.catalogueKey('c', 'b'),
      PosRepository.catalogueKey('c', 'b'),
    );
    expect(
      PosRepository.catalogueKey('c', 'b'),
      isNot(PosRepository.catalogueKey('c', 'b2')),
    );
  });
}
