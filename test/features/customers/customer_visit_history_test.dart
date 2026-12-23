// سجل الزيارات في بطاقة العميل: آخر ١٠ زيارات، كل سطر التاريخ + المندوب +
// الحالة (تمت/لم تتم)، و«مفيش زيارات مسجلة» في سطر واحد لو مفيش.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:hesabi_sales_rep/core/theme/app_theme.dart';
import 'package:hesabi_sales_rep/features/customers/data/customers_repository.dart';
import 'package:hesabi_sales_rep/features/customers/domain/customer_models.dart';
import 'package:hesabi_sales_rep/features/customers/presentation/pages/customer_profile_page.dart';
import 'package:hesabi_sales_rep/features/visits/domain/visit_models.dart';

class _FakeCustomersRepo extends CustomersRepository {
  _FakeCustomersRepo()
      : super(SupabaseClient(
          'http://localhost',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ));

  @override
  Future<CustomerLocation> getCustomerLocation({
    required String companyId,
    required String customerId,
  }) async =>
      const CustomerLocation(address: 'شارع الجيش، المنصورة');
}

VisitEntry _visit({
  required String id,
  required DateTime at,
  String? outcome,
}) =>
    VisitEntry(
      id: id,
      customerId: 'c-1',
      customerName: 'سوبر ماركت الأمانة',
      visitDate: at,
      purpose: 'general',
      outcome: outcome,
    );

Future<void> _pump(
  WidgetTester tester, {
  required List<VisitEntry> visits,
}) async {
  tester.view.physicalSize = const Size(390, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      locale: const Locale('ar', 'EG'),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: CustomerProfilePage(
          companyId: 'co-1',
          customerId: 'c-1',
          customerName: 'سوبر ماركت الأمانة',
          customerPhone: '01001234567',
          customerBalance: 1240.5,
          repository: _FakeCustomersRepo(),
          visitsLoader: () async => visits,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar_EG', null);
  });

  testWidgets('بيعرض القسم بالتاريخ والحالة لكل زيارة',
      (WidgetTester tester) async {
    await _pump(tester, visits: <VisitEntry>[
      _visit(id: 'v1', at: DateTime(2026, 12, 20, 10), outcome: kOutcomeSale),
      _visit(
          id: 'v2', at: DateTime(2026, 12, 18, 12), outcome: kOutcomeRefused),
    ]);

    expect(find.text('سجل الزيارات'), findsOneWidget);
    expect(find.text('20/12/2026'), findsOneWidget);
    expect(find.text('18/12/2026'), findsOneWidget);
    // أي زيارة مسجّلة «تمت» — حتى «مش عايز» و«مغلق»: المندوب راح فعلًا.
    expect(find.text('تمت'), findsNWidgets(2));
    expect(find.text('لم تتم'), findsNothing);
    // المندوب: من الجلسة، وفي الاختبار مفيش جلسة فالاسم الافتراضي.
    expect(find.text('المندوب'), findsNWidgets(2));
  });

  testWidgets('مفيش زيارات: سطر واحد واضح', (WidgetTester tester) async {
    await _pump(tester, visits: const <VisitEntry>[]);

    expect(find.text('سجل الزيارات'), findsOneWidget);
    expect(find.text('مفيش زيارات مسجلة'), findsOneWidget);
    expect(find.text('تمت'), findsNothing);
  });

  testWidgets('فشل التحميل مبيتدّعيش إن مفيش زيارات', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('ar', 'EG'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: CustomerProfilePage(
            companyId: 'co-1',
            customerId: 'c-1',
            customerName: 'سوبر ماركت الأمانة',
            customerPhone: '01001234567',
            customerBalance: 1240.5,
            repository: _FakeCustomersRepo(),
            visitsLoader: () async => throw Exception('offline'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('تعذّر تحميل سجل الزيارات'), findsOneWidget);
    expect(find.text('مفيش زيارات مسجلة'), findsNothing);
  });

  testWidgets('الزيارة المسجّلة بيع بتتحسب «تمت»',
      (WidgetTester tester) async {
    await _pump(tester, visits: <VisitEntry>[
      _visit(id: 'v1', at: DateTime(2026, 12, 20, 10), outcome: kOutcomeSale),
    ]);

    expect(find.text('20/12/2026'), findsOneWidget);
    expect(find.text('تمت'), findsOneWidget);
    expect(find.text('لم تتم'), findsNothing);
  });
}
