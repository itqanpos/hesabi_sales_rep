// test/features/pos/amount_input_test.dart
//
// خانة المبلغ في شاشة الدفع: حد واضح للرقم، ورسالة بتتعرض في الشيت نفسه.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/features/pos/domain/amount_input.dart';

void main() {
  test('الخانة بترفض أي رقم يعدّي الحد (٧ أرقام صحيح وعشريتين)', () {
    final AmountInput tooLong = readAmountInput(
      previous: '1234567',
      next: '12345678',
    );
    expect(tooLong.text, '1234567');
    expect(tooLong.message, kAmountLimitMessage);

    final AmountInput tooManyDecimals = readAmountInput(
      previous: '12.50',
      next: '12.505',
    );
    expect(tooManyDecimals.text, '12.50');
    expect(tooManyDecimals.message, kAmountLimitMessage);

    final AmountInput fine = readAmountInput(previous: '12.5', next: '12.55');
    expect(fine.text, '12.55');
    expect(fine.message, isNull);
  });

  test('الرفض بيرجّع القيمة اللي كانت قبل التعديل مش البادئة', () {
    // الكاشير كتب 13 رقم حرف ورا حرف: كل خطوة بترفض، والرجوع لازم يكون
    // لـ32.00 (قبل التعديل) مش لآخر نص مقبول (1234567).
    String field = '32.00';
    const String snapshot = '32.00';
    for (final String digit in '1234567890123'.split('')) {
      final AmountInput step = readAmountInput(
        previous: field,
        next: '$field$digit',
        restore: snapshot,
      );
      field = step.text;
    }
    expect(field, '32.00', reason: 'الخانة ما تسيبش رقمًا أكبر من الحد');
  });

  test('لصق رقم أطول من الحد مرة واحدة بيرجّع النص القديم زي ما كان', () {
    final AmountInput paste = readAmountInput(
      previous: '32.00',
      next: '32.00123456789',
    );
    expect(paste.text, '32.00');
    expect(paste.amount, 32);
    // ٩ أرقام مرة واحدة مش ممكن تتفرّق عن مسحة قارئ، فالرسالة رسالة المسحة.
    expect(paste.message, isNotNull);

    final AmountInput fromEmpty = readAmountInput(
      previous: '',
      next: '123456789',
    );
    expect(fromEmpty.text, '');
    expect(fromEmpty.message, isNotNull);
  });

  test('مسحة باركود في خانة المبلغ بترجع الرقم وبتطلع رسالة', () {
    final AmountInput scan = readAmountInput(
      previous: '32.00',
      next: '32.006221031040115',
    );
    expect(scan.text, '32.00');
    expect(scan.amount, 32);
    expect(scan.message, kBarcodeAsAmountMessage);

    final AmountInput fromEmpty = readAmountInput(
      previous: '',
      next: '6221031040115',
    );
    expect(fromEmpty.text, '');
    expect(fromEmpty.message, kBarcodeAsAmountMessage);
  });
}
