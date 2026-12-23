// lib/core/routing/app_router.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/login_screen.dart';
import '../network/presentation/pending_operations_page.dart';
import '../session/rep_context.dart';
import '../telemetry/telemetry.dart';
import '../../features/admin/rep_management_screen.dart';
import '../../features/collections/presentation/pages/collections_page.dart';
import '../../features/custody/presentation/pages/my_custody_page.dart'; // ⬅️ جديد
import '../../features/customers/presentation/pages/customers_page.dart';
import '../../features/customers/presentation/pages/customer_profile_page.dart';
import '../../features/customers/presentation/pages/customer_statement_page.dart';
import '../../features/home/home_screen.dart';
import '../../features/notifications/presentation/pages/notifications_page.dart';
import '../../features/pos/presentation/pages/pos_page.dart';
import '../../features/reports/presentation/pages/reports_page.dart';
import '../../features/returns/presentation/pages/returns_page.dart';
import '../../features/sales/presentation/pages/sales_history_page.dart';
import '../../features/settings/presentation/pages/settings_page.dart';
import '../../features/shifts/presentation/pages/shifts_page.dart';
import '../../features/targets/presentation/pages/targets_page.dart';
import '../../features/visits/presentation/pages/visits_page.dart';

/// بيربط الشاشة الحالية (سياق أي خطأ) وزمن فتحها بالراوتر.
/// main بيربطه بعد الإنشاء لأنه بيقرا المسار من الراوتر نفسه.
final TelemetryRouteObserver telemetryRouteObserver = TelemetryRouteObserver();

final appRouter = GoRouter(
  initialLocation: '/login',
  observers: <NavigatorObserver>[telemetryRouteObserver],
  redirect: (context, state) {
    final session = Supabase.instance.client.auth.currentSession;
    final loggingIn = state.matchedLocation == '/login';
    if (session == null && !loggingIn) return '/login';
    if (session != null && loggingIn) return '/home';
    return null;
  },
  routes: [
    GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
    GoRoute(
      path: '/pending-operations',
      builder: (_, __) => const PendingOperationsPage(),
    ),
    GoRoute(path: '/home', builder: (_, __) => const HomeScreen()),

    // الإشعارات: محتاجة companyId، فبنتجيبها من extra زي /custody.
    GoRoute(
      path: '/notifications',
      builder: (context, state) => RepContextPage(
        extra: state.extra as Map<String, dynamic>?,
        builder: (ctx, _) => NotificationsPage(companyId: ctx.companyId),
      ),
    ),

    GoRoute(
      path: '/settings',
      builder: (_, __) => const SettingsPage(),
    ),

    // ⬇️ جديد — عهدة المندوب
    GoRoute(
      path: '/custody',
      builder: (context, state) => RepContextPage(
        extra: state.extra as Map<String, dynamic>?,
        builder: (ctx, _) => MyCustodyPage(
          companyId: ctx.companyId,
          // الفرع بيدي كتالوج بضاعة المندوب (نفس اللي نقطة البيع بتقرا بيه).
          branchId: ctx.branchId ?? '',
        ),
      ),
    ),

    // ⬇️ جديد — وردية المندوب وخزنته
    GoRoute(
      path: '/shifts',
      builder: (context, state) => RepContextPage(
        extra: state.extra as Map<String, dynamic>?,
        builder: (ctx, _) => ShiftsPage(companyId: ctx.companyId),
      ),
    ),

    GoRoute(
      path: '/admin/reps',
      builder: (context, state) => RepManagementScreen(
          companyId: state.extra as String?),
    ),
    GoRoute(path: '/pos', builder: _sellScreen),
    // «بيع» في التاب السفلي بيفتح /pos. المسار ده لللينكات المباشرة
    // (`#/sell`) والاختصارات اللي بتحفظ المسار بدل ما تفتح Page Not Found.
    GoRoute(path: '/sell', builder: _sellScreen),
    GoRoute(path: '/sales', builder: _salesHistoryScreen),
    // بعض اللينكات القديمة بتحفظ /invoices. بيفتح نفس شاشة الفواتير، بس من
    // غير ما الـhash يتغيّر لـ/sales: اللينك اللي المستخدم حفظه يفضل هو هو.
    GoRoute(path: '/invoices', builder: _salesHistoryScreen),
    GoRoute(
      path: '/collections',
      builder: (context, state) => RepContextPage(
        extra: state.extra as Map<String, dynamic>?,
        builder: (ctx, extra) => CollectionsPage(
          companyId: ctx.companyId,
          salesRepId: ctx.salesRepId!,
          // لو الشاشة اتفتحت من زيارة: العميل جاهز والإيصال هيتنسب للزيارة.
          visitId: extra?['visitId'] as String?,
          initialCustomerId: extra?['customerId'] as String?,
        ),
      ),
    ),
    GoRoute(
      path: '/customers',
      builder: (context, state) => RepContextPage(
        extra: state.extra as Map<String, dynamic>?,
        builder: (ctx, _) => CustomersPage(companyId: ctx.companyId),
      ),
    ),
    GoRoute(
      path: '/customer-profile',
      builder: (context, state) {
        final data = state.extra as Map<String, dynamic>?;
        if (data == null || data['customerId'] == null) {
          return const Scaffold(
            body: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'افتح بطاقة العميل من شاشة العملاء.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          );
        }
        return Consumer(
          builder: (BuildContext context, WidgetRef ref, Widget? _) {
            final RepContext? rep = ref.watch(repContextProvider).valueOrNull;
            return CustomerProfilePage(
              companyId: data['companyId'] as String,
              customerId: data['customerId'] as String,
              customerName: data['customerName'] as String? ?? 'عميل',
              customerPhone: data['customerPhone'] as String?,
              customerBalance:
                  (data['customerBalance'] as num?)?.toDouble() ?? 0.0,
              // سجل الزيارات بيتبني من مندوب الجلسة.
              salesRepId: rep?.salesRepId,
            );
          },
        );
      },
    ),
    GoRoute(
      path: '/customer-statement',
      builder: (context, state) {
        final data = state.extra as Map<String, dynamic>?;
        if (data == null || data['customerId'] == null) {
          return const Scaffold(
            body: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'افتح كشف الحساب من شاشة العملاء — الكشف محتاج عميل محدد.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          );
        }
        return CustomerStatementPage(
          companyId: data['companyId'] as String,
          customerId: data['customerId'] as String,
          customerName: data['customerName'] as String? ?? 'عميل',
          customerPhone: data['customerPhone'] as String?,
          customerBalance:
              (data['customerBalance'] as num?)?.toDouble() ?? 0.0,
        );
      },
    ),
    GoRoute(
      path: '/returns',
      builder: (context, state) => RepContextPage(
        extra: state.extra as Map<String, dynamic>?,
        builder: (ctx, _) => ReturnsPage(
          companyId: ctx.companyId,
          salesRepId: ctx.salesRepId!,
        ),
      ),
    ),
    GoRoute(
      path: '/reports',
      builder: (context, state) => RepContextPage(
        extra: state.extra as Map<String, dynamic>?,
        builder: (ctx, _) => ReportsPage(
          companyId: ctx.companyId,
          salesRepId: ctx.salesRepId!,
        ),
      ),
    ),
    GoRoute(
      path: '/visits',
      builder: (context, state) => RepContextPage(
        extra: state.extra as Map<String, dynamic>?,
        builder: (ctx, _) => VisitsPage(
          companyId: ctx.companyId,
          salesRepId: ctx.salesRepId!,
        ),
      ),
    ),
    GoRoute(
      path: '/targets',
      builder: (context, state) => RepContextPage(
        extra: state.extra as Map<String, dynamic>?,
        builder: (ctx, _) => TargetsPage(
          companyId: ctx.companyId,
          salesRepId: ctx.salesRepId!,
        ),
      ),
    ),
  ],
);

// ---------------------------------------------------------------------------
// Builders shared by more than one path
// ---------------------------------------------------------------------------

/// شاشة البيع. مسارين بيوصلوا لها: `/pos` (التاب السفلي) و`/sell` (لينك
/// مباشر)، والاتنين لازم يفتحوا نفس الحاجة بالحرف.
Widget _sellScreen(BuildContext context, GoRouterState state) => RepContextPage(
      extra: state.extra as Map<String, dynamic>?,
      builder: (ctx, extra) => PosPage(
        companyId: ctx.companyId,
        branchId: ctx.branchId ?? '',
        // لو الشاشة اتفتحت من زيارة: العميل جاهز والزيارة هتتربط بالفاتورة.
        visitId: extra?['visitId'] as String?,
        initialCustomerId: extra?['customerId'] as String?,
      ),
    );

/// سجل الفواتير. مسارين بيوصلوا له: `/sales` و`/invoices`.
Widget _salesHistoryScreen(BuildContext context, GoRouterState state) =>
    RepContextPage(
      extra: state.extra as Map<String, dynamic>?,
      builder: (ctx, _) => SalesHistoryPage(
        companyId: ctx.companyId,
        salesRepId: ctx.salesRepId!,
      ),
    );
