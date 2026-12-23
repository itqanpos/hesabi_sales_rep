import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/boot/supabase_boot.dart';
import 'core/push/notification_routes.dart';
import 'core/routing/app_router.dart';
import 'core/telemetry/telemetry.dart';
import 'core/utils/logger.dart';
import 'core/network/offline_queue.dart';
import 'core/push/push_registrar.dart';
import 'core/push/push_service.dart';
import 'features/pos/data/balance_payment_queue.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // لوحة التحكم: أي خطأ غير متوقع بيتبعت best-effort، من غير ما يوقف التطبيق.
  FlutterError.onError = (FlutterErrorDetails details) {
    Telemetry.reportFlutterError(details);
    FlutterError.presentError(details);
  };
  WidgetsBinding.instance.platformDispatcher.onError =
      (Object error, StackTrace stackTrace) {
    Telemetry.reportError(error, stackTrace, kind: 'platform');
    return true;
  };

  // إقلاع مشروط بالشبكة: بدون نت بنفتح التطبيق برضه ونوري «مفيش نت»
  // بدل ما نعلّق على شاشة اللوجو للأبد.
  final bool supabaseReady = await initSupabaseOfflineSafe();

  if (supabaseReady) {
    // دفعات زيادة وبيوع اتحفظت على الجهاز من مرة فاتت ومستنية الخادم يقبلها.
    unawaited(BalancePaymentQueue.instance.flush());
    unawaited(OfflineQueue.flush());

    // نسخة التطبيق وتسجيل الجهاز لو فيه جلسة محفوظة (الدخول الجديد بيسجّل من
    // شاشة الدخول).
    unawaited(Telemetry.warmUp().then((_) {
      if (Supabase.instance.client.auth.currentUser != null) {
        return Telemetry.registerDevice();
      }
    }));

    // توكن الإشعارات: تسجيل تلقائي بعد الدخول (أو فتح التطبيق بجلسة محفوظة)،
    // ومسح عند الخروج. المستمع بيعيش مع التطبيق كله.
    PushRegistrar(
      PushService(Supabase.instance.client),
      Supabase.instance.client.auth.onAuthStateChange,
    ).start();

    // ضغطة الإشعار بتفتح الشاشة اللي الإشعار بيخصها، بنفس خريطة
    // NotificationRoutes اللي صفحة الإشعارات بتستخدمها.
    unawaited(_wireNotificationTaps());
  }

  // الربط بعد الإنشاء: المراقب بيقرا المسار الحالي من الراوتر وقت التنقّل.
  telemetryRouteObserver.attachRouter(appRouter);

  runApp(ProviderScope(child: HesabiSalesRepApp(supabaseReady: supabaseReady)));
}

/// توجيه ضغطة الإشعار جوه التطبيق.
///
/// لينك الويب بيتحل في الـservice worker، لكن الإشعار اللي بيوصل والتطبيق
/// مفتوح (أو اللي فتح التطبيق من الخلفية) بيوصل كـ`RemoteMessage`، ولازم
/// التطبيق يودّي المستخدم لنفس الشاشة بنفس الخريطة.
Future<void> _wireNotificationTaps() async {
  try {
    final RemoteMessage? initial =
        await FirebaseMessaging.instance.getInitialMessage();
    final Object? initialRaw = initial?.data['route'];
    if (initialRaw is String && initialRaw.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        appRouter.go(NotificationRoutes.pathFor(initialRaw, app: 'rep'));
      });
    }

    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      final Object? raw = message.data['route'];
      final String route = raw is String ? raw : '';
      if (route.isEmpty) return;
      appRouter.go(NotificationRoutes.pathFor(route, app: 'rep'));
    });
  } on Object catch (error) {
    // Firebase مش مهيّأ (بناء بدون google-services): مفيش ضغطة تتوجّه.
    AppLogger.warning('Notification taps are not wired: $error');
  }
}
