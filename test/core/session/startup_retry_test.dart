import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/core/session/startup_retry.dart';

void main() {
  test('بتجدد الجلسة قبل كل محاولة وبتوقف عند أول نجاح', () async {
    int refreshes = 0;
    int attempts = 0;
    final bool ok = await runStartupWithRetry(
      refreshSession: () async => refreshes++,
      attempt: () async => ++attempts >= 2,
      delays: const <Duration>[Duration.zero, Duration.zero],
    );
    expect(ok, isTrue);
    expect(attempts, 2);
    expect(refreshes, 2);
  });

  test('فشل التجديد مش بيوقف المحاولة', () async {
    int attempts = 0;
    final bool ok = await runStartupWithRetry(
      refreshSession: () async => throw Exception('Failed to fetch'),
      attempt: () async => ++attempts >= 1,
      delays: const <Duration>[Duration.zero],
    );
    expect(ok, isTrue);
    expect(attempts, 1);
  });

  test('بتجرّب ٣ مرات بالظبط وبترجع false لو كله فشل', () async {
    int attempts = 0;
    final bool ok = await runStartupWithRetry(
      refreshSession: () async {},
      attempt: () async {
        attempts++;
        return false;
      },
      delays: const <Duration>[Duration.zero, Duration.zero],
    );
    expect(ok, isFalse);
    expect(attempts, 3);
  });
}
