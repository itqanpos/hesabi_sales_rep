// test/core/errors/custody_shortfall_message_test.dart
//
// رفض العهدة من apply_stock_movement لازم يوصل للمندوب بجملة مفهومة فيها
// المتاح والمطلوب، مش «البيانات مش متوافقة مع اللي على السيرفر».

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:hesabi_sales_rep/core/errors/user_message.dart';

void main() {
  test('custody shortfall shows the available and the attempted', () {
    final PostgrestException error = PostgrestException(
      message: 'Insufficient custody stock for product "اندومي - كيس صغير": '
          'available 0, attempted 1',
      code: '23514',
    );

    final String message = userMessage(error);

    expect(message, contains('المتاح 0'));
    expect(message, contains('اندومي'));
    expect(message.contains('مش متوافقة'), isFalse);
  });

  test('a custody rejection without numbers still says what to do', () {
    final PostgrestException error = PostgrestException(
      message: 'Insufficient custody stock',
      code: '23514',
    );

    expect(
      userMessage(error),
      'الصنف مش متاح في عهدتك أو رصيده خلص. حدّث الأصناف وجرّب تاني.',
    );
  });

  test('paid more than the total says so instead of blaming custody', () {
    final PostgrestException error = PostgrestException(
      message: 'new row for relation "sales" violates check constraint '
          '"sales_paid_amount_not_exceeding_total"',
      code: '23514',
    );

    final String message = userMessage(error);

    expect(message, 'المبلغ المدفوع أكبر من إجمالي الفاتورة. راجع مبلغ الدفع وجرّب تاني.');
    expect(message.contains('عهدتك'), isFalse);
  });

  test('an unrelated constraint failure does not claim a custody shortfall', () {
    final PostgrestException error = PostgrestException(
      message: 'insert or update on table "sales" violates foreign key constraint',
      code: '23503',
    );

    final String message = userMessage(error);

    expect(message.contains('عهدتك'), isFalse);
    expect(message, contains('مش متوافقة'));
  });

  test('a duplicate invoice keeps its own message', () {
    final PostgrestException error = PostgrestException(
      message: 'duplicate key value violates unique constraint',
      code: '23505',
    );

    expect(userMessage(error), 'مسجل قبل كده.');
  });

  group('رسالة رفض العهدة بالمعرّف', () {
    const String productId = '9f1d3c2b-1111-4a2b-8c3d-000000000001';

    test('بيحوّل معرّف الصنف لاسمه من السلة', () {
      final PostgrestException error = PostgrestException(
        message: 'Insufficient custody stock for product $productId: '
            'available 10, attempted 11',
        code: '23514',
      );

      final String message = userMessage(
        error,
        productNamesById: <String, String>{productId: 'أرز مصري'},
      );

      expect(
        message,
        'الكمية المطلوبة أكبر من عهدتك من أرز مصري — المتاح 10.',
      );
    });

    test('بيتعرف على رفض العهدة كرفض متوقع مش خطأ', () {
      expect(
        isCustodyShortfall(PostgrestException(
          message: 'Insufficient custody stock for product $productId: '
              'available 10, attempted 11',
          code: '23514',
        )),
        isTrue,
      );
      expect(
        isCustodyShortfall(PostgrestException(
          message: 'duplicate key value violates unique constraint',
          code: '23505',
        )),
        isFalse,
      );
    });
  });
}
