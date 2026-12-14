// الوقت في تطبيق المندوب لازم يطلع بتوقيت الشركة، مش UTC.

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:hesabi_sales_rep/core/time/company_time.dart';

void main() {
  setUpAll(() async {
    // DateFormat بلوكيل 'ar' محتاج بيانات اللوكيل.
    await initializeDateFormatting('ar');
  });

  test('UTC بيتحول لتوقيت القاهرة', () {
    CompanyTime.use('Africa/Cairo');
    // 13:31 UTC = 15:31 القاهرة (شتاء، +2).
    final DateTime utc = DateTime.utc(2026, 12, 14, 13, 31);
    expect(CompanyTime.format(utc, 'HH:mm'), '15:31');
  });

  test('الصيف بياخد التوقيت الصيفي (+3)', () {
    CompanyTime.use('Africa/Cairo');
    final DateTime utc = DateTime.utc(2026, 7, 14, 12, 31);
    expect(CompanyTime.format(utc, 'HH:mm'), '15:31');
  });

  test('منطقة غير معروفة بترجع للقاهرة بدل ما ترمي', () {
    CompanyTime.use('Not/AZone');
    expect(CompanyTime.zoneName, CompanyTime.fallbackZone);
    final DateTime utc = DateTime.utc(2026, 12, 14, 13, 31);
    expect(CompanyTime.format(utc, 'HH:mm'), '15:31');
  });

  test('اسم فاضي بترجع للقاهرة', () {
    CompanyTime.use('');
    expect(CompanyTime.zoneName, CompanyTime.fallbackZone);
  });

  test('قيمة محلية بتتحول زي الـUTC بنفس اللحظة', () {
    CompanyTime.use('Africa/Cairo');
    final DateTime utc = DateTime.utc(2026, 12, 14, 13, 31);
    expect(CompanyTime.format(utc.toLocal(), 'HH:mm'), '15:31');
  });
}
