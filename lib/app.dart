import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/network/offline_queue.dart';
import 'core/routing/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/pos/data/balance_payment_queue.dart';

class HesabiSalesRepApp extends StatefulWidget {
  const HesabiSalesRepApp({super.key});

  @override
  State<HesabiSalesRepApp> createState() => _HesabiSalesRepAppState();
}

class _HesabiSalesRepAppState extends State<HesabiSalesRepApp> {
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    // الفلاش بيعمل حاجتين بس: عند فتح التطبيق (في main) وعند الرجوع له.
    // من غير ده، بيعة اتحفظت والتطبيق في الجيب بتفضل مستنية لحد ما
    // المستخدم يقفل التطبيق ويفتحه — والكاشير مش عارف إنها مستنية.
    _lifecycle = AppLifecycleListener(
      onResume: () {
        unawaited(BalancePaymentQueue.instance.flush());
        unawaited(OfflineQueue.flush());
      },
    );
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'حسابي - المندوب',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      locale: const Locale('ar', 'EG'),
      supportedLocales: const [
        Locale('ar', 'EG'),
        Locale('en', 'US'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: appRouter,
      builder: (context, child) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
