import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/boot/supabase_boot.dart';
import 'core/local/connection_status.dart';
import 'core/local/master_data_warmup.dart';
import 'core/network/offline_queue.dart';
import 'core/network/operation_queue.dart';
import 'core/routing/app_router.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'features/pos/data/balance_payment_queue.dart';

class HesabiSalesRepApp extends StatefulWidget {
  /// `false` لما Supabase ما قدرش يتهيّأ (مفيش نت أول تشغيل): بنوري شاشة
  /// «مفيش نت» بدل ما نعلّق على اللوجو.
  final bool supabaseReady;

  const HesabiSalesRepApp({super.key, this.supabaseReady = true});

  @override
  State<HesabiSalesRepApp> createState() => _HesabiSalesRepAppState();
}

class _HesabiSalesRepAppState extends State<HesabiSalesRepApp> {
  AppLifecycleListener? _lifecycle;
  Timer? _syncTimer;
  late bool _ready = widget.supabaseReady;
  bool _retrying = false;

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

  /// إعادة المحاولة من شاشة «مفيش نت»: أول ما الشبكة ترجع التهيئة تنجح
  /// والتطبيق يكمل عادي، والطابور بيتحرّك.
  Future<void> _retry() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    final bool ok = await initSupabaseOfflineSafe();
    if (!mounted) return;
    setState(() => _retrying = false);
    if (!ok) return;
    setState(() => _ready = true);
    unawaited(OfflineQueue.flush());
    unawaited(BalancePaymentQueue.instance.flush());
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return MaterialApp(
        title: 'حسابي - المندوب',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        locale: const Locale('ar', 'EG'),
        supportedLocales: const [Locale('ar', 'EG'), Locale('en', 'US')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: _OfflineBootView(retrying: _retrying, onRetry: _retry),
      );
    }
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

/// شاشة الإقلاع بدون نت: بتقول للمستخدم إيه اللي حاصل بدل شاشة معلقة،
/// وفيها إعادة محاولة يدوية.
class _OfflineBootView extends StatelessWidget {
  const _OfflineBootView({required this.retrying, required this.onRetry});

  final bool retrying;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.wifi_off_rounded,
                  size: 64, color: AppColors.textSecondary),
              const SizedBox(height: 16),
              const Text('مفيش نت',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              const Text(
                'التطبيق هيفتح لما الشبكة ترجع. البيانات المحفوظة على الجهاز '
                'هتفضل زي ما هي.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: retrying ? null : () => onRetry(),
                icon: retrying
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh),
                label: Text(retrying ? 'بيحاول…' : 'إعادة المحاولة'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
