// test/home_quick_actions_test.dart
//
// شريط التبويبات السفلي اتشال من التطبيق، فكل تنقّل الرئيسية بقى من
// «إجراءات سريعة». التست ده بيقفل التلات حاجات اللي لو اتكسروا المستخدم
// هيقف: الترتيب والأسماء (١١ زرار زي التصميم)، إن كل زرار بينادي فعله هو
// مش فعل جاره، وإن كل مسار مكتوب في الشاشة موجود فعلًا في الراوتر.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/core/routing/app_router.dart';
import 'package:hesabi_sales_rep/features/home/home_screen.dart';
import 'package:hesabi_sales_rep/features/home/widgets/quick_actions_grid.dart';

/// (الاسم على الزرار، المسار اللي لازم يفتحه) — بترتيب التصميم المعتمد.
const List<(String, String)> _expected = <(String, String)>[
  ('بيع جديد', '/pos'),
  ('فواتير', '/sales'),
  ('عملاء', '/customers'),
  ('تحصيل', '/collections'),
  ('العهدة', '/custody'),
  ('مرتجعات', '/returns'),
  ('الوردية', '/shifts'),
  ('الزيارات', '/visits'),
  ('التقارير', '/reports'),
  ('الأهداف', '/targets'),
  ('الإعدادات', '/settings'),
];

/// أفعال بترتيب الشبكة، وكل واحد بيسجّل نفسه في [fired].
HomeQuickActions _actions(List<String> fired, {VoidCallback? onAdminReps}) {
  return HomeQuickActions(
    onSell: () => fired.add('sell'),
    onInvoices: () => fired.add('invoices'),
    onCustomers: () => fired.add('customers'),
    onCollections: () => fired.add('collections'),
    onCustody: () => fired.add('custody'),
    onReturns: () => fired.add('returns'),
    onShifts: () => fired.add('shifts'),
    onVisits: () => fired.add('visits'),
    onReports: () => fired.add('reports'),
    onTargets: () => fired.add('targets'),
    onSettings: () => fired.add('settings'),
    onAdminReps: onAdminReps,
  );
}

void main() {
  test('١١ زرار بترتيب التصميم، وكل واحد بينادي فعله هو', () {
    final List<String> fired = <String>[];
    final List<QuickActionSpec> specs = homeQuickActionSpecs(_actions(fired));

    expect(specs.length, 11);
    expect(
      specs.map((QuickActionSpec s) => s.label).toList(),
      _expected.map(((String, String) e) => e.$1).toList(),
    );

    for (final QuickActionSpec spec in specs) {
      spec.onTap();
    }
    // نفس ترتيب الشبكة: لو زرار اتوصّل بفعل جاره، الترتيب ده بيتكسر.
    expect(fired, <String>[
      'sell',
      'invoices',
      'customers',
      'collections',
      'custody',
      'returns',
      'shifts',
      'visits',
      'reports',
      'targets',
      'settings',
    ]);
  });

  test('المدير بيشوف «المندوبين» كزرار زيادة — المندوب لأ', () {
    final List<String> fired = <String>[];
    final List<QuickActionSpec> repSpecs = homeQuickActionSpecs(_actions(fired));
    expect(repSpecs.length, 11);
    expect(repSpecs.map((QuickActionSpec s) => s.label), isNot(contains('المندوبين')));

    int adminTaps = 0;
    final List<QuickActionSpec> managerSpecs = homeQuickActionSpecs(
      _actions(fired, onAdminReps: () => adminTaps++),
    );
    expect(managerSpecs.length, 12);
    expect(managerSpecs.last.label, 'المندوبين');
    managerSpecs.last.onTap();
    expect(adminTaps, 1);
  });

  test('كل مسار مكتوب على زرار موجود فعلًا في الراوتر', () {
    for (final (String label, String path) in _expected) {
      final bool found =
          !appRouter.configuration.findMatch(Uri.parse(path)).isError;
      expect(found, isTrue, reason: '«$label» بيشاور على $path ومش موجود');
    }
  });

  testWidgets('الشبكة بترسم ١١ زرار على ٣٩٠ و٣٦٠ من غير overflow',
      (WidgetTester tester) async {
    for (final double width in <double>[390, 360]) {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      int sellTaps = 0;
      final HomeQuickActions actions = HomeQuickActions(
        onSell: () => sellTaps++,
        onInvoices: () {},
        onCustomers: () {},
        onCollections: () {},
        onCustody: () {},
        onReturns: () {},
        onShifts: () {},
        onVisits: () {},
        onReports: () {},
        onTargets: () {},
        onSettings: () {},
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: QuickActionsGrid(actions: homeQuickActionSpecs(actions)),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull, reason: 'على $width');
      for (final (String label, _) in _expected) {
        expect(find.text(label), findsOneWidget, reason: '«$label» على $width');
      }

      await tester.tap(find.text('بيع جديد'));
      expect(sellTaps, 1);
    }
  });
}
