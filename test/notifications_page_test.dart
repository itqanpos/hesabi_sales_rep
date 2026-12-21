// test/notifications_page_test.dart
//
// صندوق إشعارات المندوب: القائمة، وحالة الفاضي، وحالة إن الميزة لسه مش
// مفعّلة على السيرفر، وتعليم الكل كمقروء.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:hesabi_sales_rep/features/notifications/data/notifications_repository.dart';
import 'package:hesabi_sales_rep/features/notifications/domain/app_notification.dart';
import 'package:hesabi_sales_rep/features/notifications/presentation/pages/notifications_page.dart';
import 'package:hesabi_sales_rep/features/notifications/presentation/providers/notifications_providers.dart';

/// عميل مش بيعمل شبكة ولا بيشغّل مؤقت تجديد الجلسة: الاختبار عن الشاشة بس.
SupabaseClient _client() => SupabaseClient(
      'http://localhost',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );

AppNotification _notification({
  String id = 'n1',
  String type = 'stock_request_status',
  String severity = 'info',
  String title = 'تم اعتماد طلب التوريد',
  String? body = 'اتعمد طلبك لـ 3 صنف.',
  String? route = 'custody',
  bool isRead = false,
}) {
  return AppNotification(
    id: id,
    companyId: 'c1',
    type: type,
    severity: severity,
    title: title,
    body: body,
    route: route,
    entityId: null,
    createdAt: DateTime.now().subtract(const Duration(minutes: 5)),
    isRead: isRead,
  );
}

class _FakeRepo extends NotificationsRepository {
  _FakeRepo(this.rows) : super(_client());

  final List<AppNotification> rows;
  int markAllCalls = 0;
  final List<String> readIds = <String>[];

  @override
  Future<List<AppNotification>> list({
    required String companyId,
    int limit = 50,
    bool onlyUnread = false,
  }) async =>
      rows;

  @override
  Future<int> unreadCount(String companyId) async =>
      rows.where((AppNotification n) => !n.isRead).length;

  @override
  Future<void> markRead(String notificationId) async {
    readIds.add(notificationId);
  }

  @override
  Future<int> markAllRead() async {
    markAllCalls += 1;
    return rows.length;
  }
}

/// نفس اللي بيحصل لما الـmigration بتاع الإشعارات مايكونش متطبق.
class _MissingFeatureRepo extends NotificationsRepository {
  _MissingFeatureRepo() : super(_client());

  @override
  Future<List<AppNotification>> list({
    required String companyId,
    int limit = 50,
    bool onlyUnread = false,
  }) async =>
      throw const NotificationsException('الإشعارات لسه مش مفعّلة على السيرفر.');
}

Widget _page(NotificationsRepository repo) {
  return ProviderScope(
    overrides: <Override>[
      notificationsRepositoryProvider.overrideWithValue(repo),
    ],
    child: const MaterialApp(home: NotificationsPage(companyId: 'c1')),
  );
}

void main() {
  testWidgets('بيعرض إشعارات الشركة والإشعارات الشخصية مع بعض',
      (WidgetTester tester) async {
    final _FakeRepo repo = _FakeRepo(<AppNotification>[
      _notification(),
      _notification(
        id: 'n2',
        type: 'low_stock',
        severity: 'warning',
        title: 'مخزون منخفض: صنف',
        body: 'المتبقي 2',
        route: 'inventory',
        isRead: true,
      ),
    ]);

    await tester.pumpWidget(_page(repo));
    await tester.pumpAndSettle();

    expect(find.text('تم اعتماد طلب التوريد'), findsOneWidget);
    expect(find.text('مخزون منخفض: صنف'), findsOneWidget);
    expect(find.text('اتعمد طلبك لـ 3 صنف.'), findsOneWidget);
  });

  testWidgets('بيقول «لا توجد إشعارات» لما القائمة فاضية',
      (WidgetTester tester) async {
    await tester.pumpWidget(_page(_FakeRepo(const <AppNotification>[])));
    await tester.pumpAndSettle();

    expect(find.text('لا توجد إشعارات'), findsOneWidget);
  });

  testWidgets('بيوري سبب الفشل لما الميزة مش مفعّلة على السيرفر',
      (WidgetTester tester) async {
    await tester.pumpWidget(_page(_MissingFeatureRepo()));
    await tester.pumpAndSettle();

    expect(
      find.text('الإشعارات لسه مش مفعّلة على السيرفر.'),
      findsOneWidget,
    );
    expect(find.text('إعادة المحاولة'), findsOneWidget);
  });

  testWidgets('«تعليم الكل كمقروء» بينادي السيرفر مرة واحدة',
      (WidgetTester tester) async {
    final _FakeRepo repo = _FakeRepo(<AppNotification>[_notification()]);

    await tester.pumpWidget(_page(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('إجراءات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تعليم الكل كمقروء').last);
    await tester.pumpAndSettle();

    expect(repo.markAllCalls, 1);
    expect(find.text('تم تعليم 1 إشعار كمقروء.'), findsOneWidget);
  });
}
