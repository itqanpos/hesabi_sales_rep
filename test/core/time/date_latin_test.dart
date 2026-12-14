// التاريخ لازم يطلع بأرقام لاتينية وترتيب محمي من الـbidi.

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:hesabi_sales_rep/core/time/company_time.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
    CompanyTime.use('Africa/Cairo');
  });

  test('تاريخ لاتيني بترتيب محمي', () {
    final String s = CompanyTime.dateTimeLatin(DateTime.utc(2026, 12, 14, 13, 31));
    expect(s.contains('2026/12/14'), isTrue);
    expect(s.startsWith('\u202A'), isTrue);
    expect(s.endsWith('\u202C'), isTrue);
    expect(s.contains('3:31'), isTrue);
  });

  test('من غير وقت', () {
    final String s = CompanyTime.dateTimeLatin(
      DateTime.utc(2026, 12, 14, 13, 31),
      withTime: false,
    );
    expect(s, '\u202A2026/12/14\u202C');
  });

  test('مفيش أرقام عربية-هندية في النص', () {
    final String s = CompanyTime.dateTimeLatin(DateTime.utc(2026, 1, 2, 3, 4));
    expect(RegExp(r'[\u0660-\u0669]').hasMatch(s), isFalse);
  });
}
