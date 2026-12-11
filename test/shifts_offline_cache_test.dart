// test/shifts_offline_cache_test.dart
//
// الوردية لازم تتقري والنت قاطع: الجهاز محتفظ بآخر حالة. الشاشة بتقول إنها
// نسخة قديمة بدل ما تفشل، و«مفيش وردية» من النسخة دي بتتقال كحالة غير مؤكدة.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:hesabi_sales_rep/core/local/snapshot_cache.dart';
import 'package:hesabi_sales_rep/features/shifts/data/shifts_repository.dart';
import 'package:hesabi_sales_rep/features/shifts/domain/shift_models.dart';
import 'package:hesabi_sales_rep/features/shifts/presentation/pages/shifts_page.dart';

SupabaseClient _client() => SupabaseClient(
      'http://localhost',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );

/// قراءة من نسخة الجهاز: النت قاطع، والبيانات اللي عندنا من آخر مرة.
class _CachedRepo extends ShiftsRepository {
  _CachedRepo({this.open, this.history = const <Shift>[]}) : super(_client());

  final Shift? open;
  final List<Shift> history;
  final DateTime savedAt = DateTime(2026, 12, 11, 9, 15);

  @override
  Future<CachedResult<Shift?>> currentOpenShift({
    required String companyId,
    required String userId,
  }) async =>
      CachedResult<Shift?>(
        data: open,
        savedAt: savedAt,
        fromCache: true,
      );

  @override
  Future<CachedResult<List<Shift>>> recentShifts({
    required String companyId,
    required String userId,
    int limit = 20,
  }) async =>
      CachedResult<List<Shift>>(
        data: history,
        savedAt: savedAt,
        fromCache: true,
      );
}

Shift _openShift() => Shift(
      id: 'shift-1',
      companyId: 'company-1',
      userId: 'user-1',
      status: 'open',
      openedAt: DateTime(2026, 12, 11, 8, 30),
      businessDate: DateTime(2026, 12, 11),
      openingFloat: 500,
    );

Widget _page(ShiftsRepository repo) => MaterialApp(
      home: ShiftsPage(
        companyId: 'company-1',
        userId: 'user-1',
        repository: repo,
      ),
    );

void main() {
  testWidgets('وردية مفتوحة من نسخة الجهاز بتتعرض مع تاريخ آخر تحديث',
      (WidgetTester tester) async {
    await tester.pumpWidget(_page(_CachedRepo(open: _openShift())));
    await tester.pumpAndSettle();

    expect(find.text('ورديتك مفتوحة'), findsOneWidget);
    expect(find.textContaining('مفيش اتصال'), findsOneWidget);
    expect(find.textContaining('11/12 الساعة 09:15'), findsOneWidget);
    // مفيش رسالة خطأ: الجهاز عنده إجابة.
    expect(find.text('تعذّر تحميل حالة الوردية'), findsNothing);
  });

  testWidgets('«مفيش وردية» من نسخة قديمة بتتقال كحالة غير مؤكدة',
      (WidgetTester tester) async {
    await tester.pumpWidget(_page(_CachedRepo()));
    await tester.pumpAndSettle();

    expect(find.text('مفيش وردية مفتوحة'), findsOneWidget);
    expect(find.textContaining('دي آخر حالة معروفة'), findsOneWidget);
    expect(find.textContaining('مفيش اتصال'), findsOneWidget);
  });
}
