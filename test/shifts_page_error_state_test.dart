// test/shifts_page_error_state_test.dart
//
// «مفيش وردية مفتوحة» جملة بتأكد حقيقة. لما قراءة الوردية تفشل، الشاشة ما ينفعش
// تقولها ولا تعرض زرار «افتح وردية»، لأن الكاشير ممكن يفتح درج تاني وهو عنده
// درج مفتوح. الفشل ليه كلمته، والفاضي ليه كلمته.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:hesabi_sales_rep/core/local/snapshot_cache.dart';
import 'package:hesabi_sales_rep/features/shifts/data/shifts_repository.dart';
import 'package:hesabi_sales_rep/features/shifts/domain/shift_models.dart';
import 'package:hesabi_sales_rep/features/shifts/presentation/pages/shifts_page.dart';

/// عميل مش بيعمل شبكة ولا بيشغّل مؤقت تجديد الجلسة: الاختبار عن الشاشة بس.
SupabaseClient _client() => SupabaseClient(
      'http://localhost',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );

final Uri _failingUri = Uri.parse(
  'https://example.supabase.co//rest/v1/shifts?select=%2A&status=eq.open',
);

/// نفس فشل الشبكة اللي ظهر على الجهاز: ClientException من طبقة http.
class _FailingRepo extends ShiftsRepository {
  _FailingRepo() : super(_client());

  @override
  Future<CachedResult<Shift?>> currentOpenShift({
    required String companyId,
    required String userId,
  }) async {
    throw http.ClientException('Load failed', _failingUri);
  }

  @override
  Future<CachedResult<List<Shift>>> recentShifts({
    required String companyId,
    required String userId,
    int limit = 20,
  }) async {
    throw http.ClientException('Load failed', _failingUri);
  }
}

/// قراءة نجحت ومفيش وردية ولا ورديات مسجلة.
class _EmptyRepo extends ShiftsRepository {
  _EmptyRepo() : super(_client());

  @override
  Future<CachedResult<Shift?>> currentOpenShift({
    required String companyId,
    required String userId,
  }) async =>
      CachedResult<Shift?>(
        data: null,
        savedAt: DateTime.utc(2026, 12, 11, 9),
        fromCache: false,
      );

  @override
  Future<CachedResult<List<Shift>>> recentShifts({
    required String companyId,
    required String userId,
    int limit = 20,
  }) async =>
      CachedResult<List<Shift>>(
        data: const <Shift>[],
        savedAt: DateTime.utc(2026, 12, 11, 9),
        fromCache: false,
      );
}

Widget _page(ShiftsRepository repo) => MaterialApp(
      home: ShiftsPage(
        companyId: 'company-1',
        userId: 'user-1',
        repository: repo,
      ),
    );

void main() {
  testWidgets('فشل القراءة ما بيقولش «مفيش وردية مفتوحة»',
      (WidgetTester tester) async {
    await tester.pumpWidget(_page(_FailingRepo()));
    await tester.pumpAndSettle();

    expect(find.text('تعذّر تحميل حالة الوردية'), findsOneWidget);
    expect(find.text('تعذّر تحميل آخر الورديات'), findsOneWidget);

    expect(find.text('مفيش وردية مفتوحة'), findsNothing);
    expect(find.text('افتح وردية'), findsNothing);
    expect(find.text('مفيش ورديات مسجلة لسه.'), findsNothing);

    expect(find.text('إعادة المحاولة'), findsNWidgets(2));
  });

  testWidgets('القراءة الفاضية بتقول «مفيش وردية مفتوحة»',
      (WidgetTester tester) async {
    await tester.pumpWidget(_page(_EmptyRepo()));
    await tester.pumpAndSettle();

    expect(find.text('مفيش وردية مفتوحة'), findsOneWidget);
    expect(find.text('افتح وردية'), findsOneWidget);
    expect(find.text('مفيش ورديات مسجلة لسه.'), findsOneWidget);

    expect(find.text('تعذّر تحميل حالة الوردية'), findsNothing);
    expect(find.text('تعذّر تحميل آخر الورديات'), findsNothing);
  });
}
