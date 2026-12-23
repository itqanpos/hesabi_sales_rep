import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/local/connection_status.dart';
import 'core/local/master_data_warmup.dart';
import 'core/network/offline_queue.dart';
import 'core/network/operation_queue.dart';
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
  Timer? _syncTimer;

  @override
  void initState() {
    super.initState();
    // الفلاش بيعمل حاجتين بس: عند فتح التطبيق (في main) وعند الرجوع له.
    // من غير ده، بيعة اتحفظت والتطبيق في الجيب بتفضل مستنية لحد ما
    // المستخدم يقفل التطبيق ويفتحه — والكاشير مش عارف إنها مستنية.
    _lifecycle = AppLifecycleListener(onResume: _flushNow);
    // الشبكة بترجع والتطبيق مفتوح على نفس الشاشة، ومفيش حاجة بتقول للطابور
    // يتحرك. المؤقت ده بيسد الثغرة: كل دقيقة بيحاول يبعت اللي مستني، ولو
    // الطابور فاضي ما بيعملش حاجة.
    _syncTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _flushNow(),
    );
  }

  /// Tries everything the device is holding. Does nothing when the queue is
  /// empty, so it costs one prefs read per minute while the app is open.
  Future<void> _flushNow() async {
    final OperationQueue queue = await OfflineQueue.instance();
    if (queue.all().isNotEmpty) {
      final int delivered = await OfflineQueue.flush();
      if (delivered > 0) ConnectionStatus.instance.markReachable();
    }
    await BalancePaymentQueue.instance.flush();
    // الماستر داتا اللي البيع محتاجها: بتتحضّر عند الفتح والرجوع للتطبيق،
    // وبتتحدّث بس لو النسخة المحفوظة بقت قديمة.
    unawaited(MasterDataWarmup.runForLastSessionWhenSignedIn());
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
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
