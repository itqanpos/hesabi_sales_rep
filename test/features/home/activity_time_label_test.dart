// test/features/home/activity_time_label_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:hesabi_sales_rep/core/time/company_time.dart';
import 'package:hesabi_sales_rep/features/home/domain/activity_time_label.dart';

void main() {
  setUpAll(() => initializeDateFormatting('en'));

  setUp(() => CompanyTime.use('Africa/Cairo'));

  // «النهاردة» = 2026-12-15 12:00 بتوقيت القاهرة.
  final DateTime now = DateTime.utc(2026, 12, 15, 10); // 12:00 القاهرة

  test('حركة النهاردة: الساعة بس', () {
    expect(activityWhenLabel(DateTime.utc(2026, 12, 15, 8), now: now), '10:00');
  });

  test('حركة امبارح بتقول امبارح مش ساعة بس', () {
    expect(
      activityWhenLabel(DateTime.utc(2026, 12, 14, 8), now: now),
      'امبارح 10:00',
    );
  });

  test('قبل يومين', () {
    expect(
      activityWhenLabel(DateTime.utc(2026, 12, 13, 8), now: now),
      'قبل يومين 10:00',
    );
  });

  test('أقدم من كده: التاريخ كامل — ده اللي كان بيضلّل QA', () {
    expect(
      activityWhenLabel(DateTime.utc(2026, 12, 13, 21, 1), now: DateTime.utc(2026, 12, 20, 9)),
      '13/12/2026 · 23:01',
    );
  });

  test('حدود اليوم بتوقيت الشركة مش UTC', () {
    // 2026-12-14 23:30 UTC = 2026-12-15 01:30 القاهرة → «النهاردة».
    expect(
      activityWhenLabel(DateTime.utc(2026, 12, 14, 23, 30), now: now),
      '01:30',
    );
  });
}
