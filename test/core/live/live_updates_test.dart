// test/core/live/live_updates_test.dart
//
// فاتورة واحدة بتعمل حركة مخزون لكل سطر، والحدث بيوصل لكل صف على حدة. الاشتراك
// لازم يلمّهم في قراءة واحدة، وما يعملش حاجة بعد ما الشاشة تتقفل.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/core/live/live_updates.dart';

void main() {
  test('أحداث متتابعة بتتجمع في تحديث واحد', () async {
    int flushes = 0;
    final LiveUpdates feed = LiveUpdates(
      client: null,
      companyId: 'company-a',
      onFlush: () => flushes++,
    );

    // مفيش كلاينت في التست: القناة ما بتفتحش، والتجميع بيتجرب لوحده.
    expect(feed.start(), isFalse);

    feed.handleChange();
    feed.handleChange();
    feed.handleChange();
    expect(flushes, 0, reason: 'التنفيذ مؤجل لحد ما الأحداث تهدى');

    await Future<void>.delayed(
      LiveUpdates.coalesceWindow + const Duration(milliseconds: 250),
    );
    expect(flushes, 1);

    feed.dispose();
  });

  test('حدث جديد بعد التحديث بيعمل تحديث تاني', () async {
    int flushes = 0;
    final LiveUpdates feed = LiveUpdates(
      client: null,
      companyId: 'company-a',
      onFlush: () => flushes++,
    );

    feed.handleChange();
    await Future<void>.delayed(
      LiveUpdates.coalesceWindow + const Duration(milliseconds: 250),
    );
    feed.handleChange();
    await Future<void>.delayed(
      LiveUpdates.coalesceWindow + const Duration(milliseconds: 250),
    );

    expect(flushes, 2);
    feed.dispose();
  });

  test('بعد الإغلاق مفيش تحديث', () async {
    int flushes = 0;
    final LiveUpdates feed = LiveUpdates(
      client: null,
      companyId: 'company-a',
      onFlush: () => flushes++,
    );

    feed.handleChange();
    feed.dispose();
    await Future<void>.delayed(
      LiveUpdates.coalesceWindow + const Duration(milliseconds: 250),
    );

    expect(flushes, 0);
  });
}
