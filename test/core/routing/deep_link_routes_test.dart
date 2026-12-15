// test/core/routing/deep_link_routes_test.dart
//
// طارق 2026-12-15: `#/sell` بيفتح «Page Not Found»، و`#/invoices` بيفتح سجل
// الفواتير بس الـhash بيتحول لـ`#/sales`. الاتنين مسارات لينك مباشر لازم
// يشتغلوا زي ما المستخدم كتبهم.

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:hesabi_sales_rep/core/routing/app_router.dart';

GoRoute _route(String path) {
  for (final RouteBase route in appRouter.configuration.routes) {
    if (route is GoRoute && route.path == path) return route;
  }
  fail('المسار $path مش موجود في الراوتر');
}

void main() {
  test('كل مسارات اللينك المباشر موجودة', () {
    final Set<String> paths = appRouter.configuration.routes
        .whereType<GoRoute>()
        .map((GoRoute r) => r.path)
        .toSet();

    expect(
      paths,
      containsAll(<String>[
        '/home',
        '/pos',
        '/sell',
        '/sales',
        '/invoices',
      ]),
    );
  });

  test('‏/sell بيفتح الشاشة نفسها اللي /pos بيفتحها مش تحويل', () {
    final GoRoute sell = _route('/sell');
    final GoRoute pos = _route('/pos');

    expect(sell.redirect, isNull,
        reason: 'التحويل بيسيب الـhash على مسار تاني');
    expect(sell.builder, isNotNull);
    // نفس الـbuilder بالظبط: شاشة واحدة، مسارين.
    expect(identical(sell.builder, pos.builder), isTrue);
  });

  test('‏/invoices بيعرض سجل الفواتير من غير ما يغيّر الـhash', () {
    final GoRoute invoices = _route('/invoices');
    final GoRoute sales = _route('/sales');

    expect(invoices.redirect, isNull);
    expect(identical(invoices.builder, sales.builder), isTrue);
  });
}
