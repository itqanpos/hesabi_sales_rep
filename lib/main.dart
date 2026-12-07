import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/app_config.dart';
import 'core/network/offline_queue.dart';
import 'features/pos/data/balance_payment_queue.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    anonKey: AppConfig.supabaseAnonKey,
  );

  // دفعات زيادة وبيوع اتحفظت على الجهاز من مرة فاتت ومستنية الخادم يقبلها.
  unawaited(BalancePaymentQueue.instance.flush());
  unawaited(OfflineQueue.flush());

  runApp(const ProviderScope(child: HesabiSalesRepApp()));
}
