// test/features/pos/barcode_input_test.dart
//
// تفريق الباركود عن البحث بالاسم: اللي بيمسح باركود بيمسح ورا بعضه، فالتركيز
// لازم يفضل على خانة البحث (القارئ بيبعت الأرقام للمكان اللي عليه التركيز).
// واللي بيدوّر بالاسم بيكتب الكمية بعد ما يختار.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/features/pos/domain/barcode_input.dart';

void main() {
  test('13 رقم = باركود', () {
    expect(looksLikeBarcode('6221001234567'), isTrue);
  });

  test('8 أرقام = باركود (أقل طول مقبول)', () {
    expect(looksLikeBarcode('12345678'), isTrue);
    expect(looksLikeBarcode('1234567'), isFalse);
  });

  test('المسافات حوالين الباركود مش بتفرق', () {
    expect(looksLikeBarcode('  6221001234567  '), isTrue);
  });

  test('الأرقام العربية-الهندية بتتحسب أرقام', () {
    expect(looksLikeBarcode('٦٢٢١٠٠١٢٣٤٥٦٧'), isTrue);
  });

  test('أي حرف = بحث بالاسم مش باركود', () {
    expect(looksLikeBarcode('أرز 6221001234567'), isFalse);
    expect(looksLikeBarcode('RICE-6221001234567'), isFalse);
  });

  test('نص فاضي مش باركود', () {
    expect(looksLikeBarcode(''), isFalse);
    expect(looksLikeBarcode('   '), isFalse);
  });

  test('الباركود بيرجّع التركيز على البحث', () {
    expect(searchAfterAddFor('6221001234567'),
        SearchAfterAdd.clearKeepSearchFocus);
  });

  test('البحث بالاسم بيرجّع التركيز على الكمية', () {
    expect(searchAfterAddFor('أرز'), SearchAfterAdd.clearFocusQuantity);
    expect(searchAfterAddFor('6221001'), SearchAfterAdd.clearFocusQuantity);
  });

  test('باركود مش موجود: الخانة بتتفضّى', () {
    expect(shouldClearAfterFailedSubmit('6221000100001'), isTrue);
    expect(shouldClearAfterFailedSubmit('  6221000100001  '), isTrue);
  });

  test('مسحة اتضافت على نص قديم: الخانة بتتفضّى كمان', () {
    expect(shouldClearAfterFailedSubmit('سكر6221000100001'), isTrue);
  });

  test('بحث بالاسم مالقاش حاجة: النص بيفضل عشان يتصحّح', () {
    expect(shouldClearAfterFailedSubmit('أرز'), isFalse);
    expect(shouldClearAfterFailedSubmit('سكر'), isFalse);
    expect(shouldClearAfterFailedSubmit('6221001'), isFalse);
  });

  test('مسحة اتضافت على رقم قديم: آخر النص أرقام مسحة', () {
    // «79» في خانة المبلغ + مسحة = «796221031040115».
    expect(hasBarcodeDigitsAtEnd('796221031040115'), isTrue);
    expect(hasBarcodeDigitsAtEnd('64.006221031040115'), isTrue);
    // مبلغ عادي بأرقام قليلة: مش مسحة.
    expect(hasBarcodeDigitsAtEnd('150000'), isFalse);
    expect(hasBarcodeDigitsAtEnd('79.00'), isFalse);
  });
}
