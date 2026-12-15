// test/user_message_test.dart
//
// الشاشة ما بتعرضش نص استثناء. المندوب واقف في الشارع وعايز يعرف يعمل إيه،
// مش يقرا host ولا URL ولا errno. الاختبارات دي بتقفل الباب ده: أي خطأ
// بيطلع جملة عربي قصيرة، ومفيش أي أثر تقني في الكلام.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/core/errors/user_message.dart';
import 'package:hesabi_sales_rep/core/local/snapshot_cache.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

/// مفيش أي حاجة تقنية تتسرب للشاشة.
void expectNoTechnicalText(String message) {
  final String lower = message.toLowerCase();
  for (final String bad in <String>[
    'http',
    'https',
    'socket',
    'errno',
    'exception',
    'rest/v1',
    'select=',
    'supabase',
    'uri=',
  ]) {
    expect(lower.contains(bad), isFalse, reason: '«$bad» ظهر في: $message');
  }
}

void main() {
  test('فشل الشبكة بيقول مفيش اتصال والجهاز شغال', () {
    final String message = userMessage(
      http.ClientException(
        "Failed host lookup: 'abc.supabase.co' (OS Error: No address "
        'associated with hostname, errno = 7), '
        'uri=https://abc.supabase.co//rest/v1/rpc/get_rep_collections',
        Uri.parse('https://abc.supabase.co/rest/v1/rpc/get_rep_collections'),
      ),
    );

    expect(message, contains('مفيش اتصال'));
    expect(message, contains('البيانات المحفوظة'));
    expectNoTechnicalText(message);
  });

  test('نص الموديل المفقود بيقول إيه الناقص بالاسم', () {
    final String message = userMessage(
      SnapshotMissingException('الأصناف', StateError('offline')),
    );

    expect(message, contains('الأصناف'));
    expect(message, contains('نسخة محفوظة'));
    expectNoTechnicalText(message);
  });

  test('رفض السيرفر التجاري بالعربي بيوصل زي ما هو', () {
    final String message = userMessage(
      const PostgrestException(message: 'الوردية مطلوبة قبل الحركة', code: 'P0001'),
    );

    expect(message, 'الوردية مطلوبة قبل الحركة');
  });

  test('رسالة السيرفر التقنية بتتحول لجملة قصيرة', () {
    final String message = userMessage(
      const PostgrestException(
        message: 'duplicate key value violates unique constraint "x"',
        code: '23505',
      ),
    );

    expect(message, 'مسجل قبل كده.');
    expectNoTechnicalText(message);
  });

  test('أكواد الصلاحيات والتضارب ليها رسالة مفهومة', () {
    expect(
      userMessage(const PostgrestException(message: 'permission denied', code: '42501')),
      contains('صلاحية'),
    );
    // رفض العهدة (نص فيه custody) ليه رسالته اللي بتقول للمندوب يعمل إيه.
    expect(
      userMessage(const PostgrestException(
          message: 'Insufficient custody stock', code: '23514')),
      contains('عهدتك'),
    );
    // وقيد تاني من نفس العيلة ما بينسبش للمندوب سبب مش موجود.
    expect(
      userMessage(const PostgrestException(message: 'null value', code: '23502')),
      isNot(contains('عهدتك')),
    );
    expect(
      userMessage(const PostgrestException(message: 'boom', code: '500')),
      contains('السيرفر مش رادّ'),
    );
  });

  test('الانقطاع والتايم أوت نفس الرسالة، والغريب رسالة عامة', () {
    expect(userMessage(TimeoutException('took too long')), contains('مفيش اتصال'));
    expect(userMessage(StateError('weird')), contains('غير متوقع'));
    expect(userMessage(StateError('weird')), isNot(contains('StateError')));
  });

  test('صيغة «الفعل فشل — السبب»', () {
    final String message = userMessageFor(
      TimeoutException('x'),
      action: 'مقدرناش نحفظ',
    );
    expect(message, startsWith('مقدرناش نحفظ — '));
    expect(message, contains('مفيش اتصال'));
  });
}
