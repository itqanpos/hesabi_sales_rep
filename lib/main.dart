import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/app_config.dart';
import 'core/push/push_service.dart';
import 'core/routing/app_router.dart';
import 'core/telemetry/telemetry.dart';
import 'core/network/offline_queue.dart';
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

  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    anonKey: AppConfig.supabaseAnonKey,
  );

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

  // الإشعارات: تسجيل الجهاز بهدوء بعد الدخول (أو لو الجلسة محفوظة)، من غير
  // أي برومبت — البرومبت في كارت صفحة الإشعارات.
  final PushService push = PushService(Supabase.instance.client);
  if (Supabase.instance.client.auth.currentUser != null) {
    unawaited(push.registerIfPermitted());
  }
  Supabase.instance.client.auth.onAuthStateChange.listen((
    AuthState state,
  ) {
    if (state.event == AuthChangeEvent.signedIn) {
      unawaited(push.registerIfPermitted());
    }
  });

  // الربط بعد الإنشاء: المراقب بيقرا المسار الحالي من الراوتر وقت التنقّل.
  telemetryRouteObserver.attachRouter(appRouter);

  runApp(const ProviderScope(child: HesabiSalesRepApp()));
}
