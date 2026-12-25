// test/features/visits/visit_last_visit_label_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/core/time/company_time.dart';
import 'package:hesabi_sales_rep/features/visits/domain/visit_models.dart';

/// سبب الملف: شاشة الزيارات → «خطة النهاردة» كانت بتكتب «آخر زيارة امبارح»
/// على زيارة ٢٣/١٢ ٢:٠٢ م، واليوم ٢٥/١٢ — يعني قبل يومين. السبب إن
/// `difference().inDays` بيقصّ الكسر (٤٢ ساعة = ١)، مش إن الوقت UTC.
void main() {
  setUp(() => CompanyTime.use('Africa/Cairo'));

  // «دلوقتي» = ٢٥/١٢/٢٠٢٦ الساعة ٨:٥٦ ص بتوقيت القاهرة = ٦:٥٦ UTC.
  final DateTime now = DateTime.utc(2026, 12, 25, 6, 56);

  test('زيارة ٢٣/١٢ ٢:٠٢ م يوم ٢٥/١٢ ٨:٥٦ ص = قبل يومين مش امبارح', () {
    // ٢٣/١٢ ٢:٠٢ م القاهرة = ١٢:٠٢ UTC — نفس بيانات QA.
    expect(
      lastVisitLabelOf(DateTime.utc(2026, 12, 23, 12, 2), now: now),
      'آخر زيارة من يومين',
    );
  });

  test('زيارة امبارح بالليل بتفضل «امبارح» مش «النهاردة»', () {
    // ٢٤/١٢ ١٠:٠٠ م القاهرة = ٢٠:٠٠ UTC (١٠ ساعات بس قبل «دلوقتي»).
    expect(
      lastVisitLabelOf(DateTime.utc(2026, 12, 24, 20), now: now),
      'آخر زيارة امبارح',
    );
  });

  test('زيارة النهاردة', () {
    expect(
      lastVisitLabelOf(DateTime.utc(2026, 12, 25, 4), now: now),
      'اتزار النهاردة',
    );
  });

  test('أقدم من ١٠ أيام: «من 11 يوم»', () {
    expect(
      lastVisitLabelOf(DateTime.utc(2026, 12, 14, 20), now: now),
      'آخر زيارة من 11 يوم',
    );
  });

  test('مفيش زيارة مسجلة', () {
    expect(lastVisitLabelOf(null, now: now), 'ما اتزارش قبل كده');
  });

  test('اليوم بيتحسب بتوقيت القاهرة: ٠٠:٣٠ القاهرة = النهاردة مش امبارح', () {
    // ٢٥/١٢ ١٢:٣٠ ص القاهرة = ٢٤/١٢ ١٠:٣٠ م UTC. لو الحساب كان UTC
    // هيرجع «امبارح» — ده اللي اتأكدنا إنه مش سبب الباج.
    expect(
      lastVisitLabelOf(DateTime.utc(2026, 12, 24, 22, 30), now: now),
      'اتزار النهاردة',
    );
  });

  test('صف «خطة النهاردة» بيقرا last_visit_at وبيطلع «قبل يومين»', () {
    final VisitPlanEntry entry = VisitPlanEntry.fromJson(<String, dynamic>{
      'plan_id': 'p1',
      'customer_id': 'c1',
      'customer_name': 'عميل رصيد 9',
      'balance': 9,
      'last_visit_at': '2026-12-23T12:02:00Z',
      'source': 'auto',
    });
    expect(entry.lastVisitAt, isNotNull);
    expect(
      lastVisitLabelOf(entry.lastVisitAt, now: now),
      'آخر زيارة من يومين',
    );
  });
}
