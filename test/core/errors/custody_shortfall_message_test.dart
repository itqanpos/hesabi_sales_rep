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
    expect(message, contains('المطلوب 1'));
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

  test('another constraint failure uses the same clear sentence', () {
    final PostgrestException error = PostgrestException(
      message: 'insert or update on table "sales" violates foreign key constraint',
      code: '23503',
    );

    expect(
      userMessage(error),
      'الصنف مش متاح في عهدتك أو رصيده خلص. حدّث الأصناف وجرّب تاني.',
    );
  });

  test('a duplicate invoice keeps its own message', () {
    final PostgrestException error = PostgrestException(
      message: 'duplicate key value violates unique constraint',
      code: '23505',
    );

    expect(userMessage(error), 'مسجل قبل كده.');
  });
}
