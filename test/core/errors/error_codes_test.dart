// خرائط أكواد الأخطاء العربية: مكان واحد للبانر والـsnack.

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:hesabi_sales_rep/core/errors/user_message.dart';

PostgrestException _err(String message, {String? code}) =>
    PostgrestException(message: message, code: code);

void main() {
  test('كود الوردية المفتوحة من يوم فات', () {
    expect(
      userMessage(_err('P0001 shift_previous_day_open', code: 'P0001')),
      'عندك وردية مفتوحة من يوم فات — اقفلها الأول عشان تقدر تسجل حركة كاش.',
    );
  });

  test('دفعات ناقصة', () {
    expect(
      userMessage(_err('SALE_PAYMENT_LEGS_MISSING')),
      'الفاتورة من غير طرق دفع — راجع شاشة الدفع.',
    );
  });

  test('مرتجع من غير عميل', () {
    expect(
      userMessage(_err('standalone return without a customer must be a cash refund')),
      'المرتجع من غير عميل لازم يكون استرداد نقدي.',
    );
  });

  test('مرتجع من غير أصناف', () {
    expect(
      userMessage(_err('Cannot confirm a return without items')),
      'المرتجع من غير أصناف.',
    );
  });

  test('رسالة مخزون عربية بتعدي زي ما هي بالرقم المتاح', () {
    const String stock = 'الكمية المتاحة 22، مش 999999';
    expect(userMessage(_err(stock)), stock);
  });

  test('كود مش معروف بيظهر كنصه الخام', () {
    expect(userMessage(_err('some_unknown_guard_failed')), 'some_unknown_guard_failed');
  });

  test('نص تقني طويل ما بيتسرّبش', () {
    const String sql = 'select=* from public.sales where x=1 and this is a very long '
        'technical message that should never reach the cashier screen at all';
    expect(userMessage(_err(sql)), isNot(contains('select=')));
  });
}
