import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:hesabi_sales_rep/core/errors/user_message.dart';

/// رفض السعر من السيرفر بيوصل بتوكن إنجليزي (`PRICE_BELOW_FLOOR:`) وكان
/// بيظهر للمندوب زي ما هو. الاختبار بيثبّت إن الرسالة عربية وفيها الرقم
/// ومن غير التوكن.
void main() {
  test('أرضية السعر بتتحول لرسالة عربية فيها الرقم', () {
    final PostgrestException e = PostgrestException(
      message: 'PRICE_BELOW_FLOOR: السعر 10.00 أقل من الحد المسموح 26.00 (التكلفة)',
    );
    final String msg = userMessage(e);
    expect(msg.contains('PRICE_BELOW_FLOOR'), isFalse);
    expect(msg, contains('26.00'));
    expect(msg, contains('السعر أقل من الحد المسموح'));
  });

  test('سقف السعر ليه رسالته', () {
    final PostgrestException e = PostgrestException(
      message: 'PRICE_ABOVE_CEILING: السعر 90.00 أعلى من الحد المسموح 80.00',
    );
    final String msg = userMessage(e);
    expect(msg.contains('PRICE_ABOVE_CEILING'), isFalse);
    expect(msg, contains('80.00'));
    expect(msg, contains('السعر أعلى من الحد المسموح'));
  });

  test('رفض السعر من غير رقم لسه بيقول للمندوب يعمل إيه', () {
    final PostgrestException e =
        PostgrestException(message: 'PRICE_BELOW_FLOOR');
    final String msg = userMessage(e);
    expect(msg.contains('PRICE_BELOW_FLOOR'), isFalse);
    expect(msg, contains('عدّل السعر'));
  });
}
