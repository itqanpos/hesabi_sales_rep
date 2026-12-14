// lib/core/push/push_registrar.dart

import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/logger.dart';
import 'push_service.dart';

/// بيسجّل توكن الجهاز لوحده بعد الدخول، وبيمسحه عند الخروج.
///
/// قبل كده التسجيل كان زرار في صفحة الإشعارات، فمحدش بيدوسه — والنتيجة إن
/// كل التوكنات المسجلة كانت ويب ومفيش ولا توكن أندرويد. المستمع هنا بيشتغل
/// من بدء التطبيق، مش من شاشة.
class PushRegistrar {
  PushRegistrar(this._service, this._authChanges);

  final PushRegistration _service;

  /// مجرى تغيّرات الجلسة. بيتاخد كـStream بدل الـclient عشان الـregistrar
  /// يتختبر من غير Supabase ولا شبكة.
  final Stream<AuthState> _authChanges;

  StreamSubscription<AuthState>? _auth;
  StreamSubscription<String>? _refreshes;

  /// مستمع واحد على حالة الدخول. `initialSession` بتغطي فتح التطبيق بجلسة
  /// محفوظة، و`signedIn` بتغطي الدخول الجديد.
  void start() {
    _auth ??= _authChanges.listen(
      (AuthState state) {
        switch (state.event) {
          case AuthChangeEvent.signedIn:
          case AuthChangeEvent.initialSession:
          case AuthChangeEvent.tokenRefreshed:
            unawaited(registerSilently());
          case AuthChangeEvent.signedOut:
            unawaited(_service.unregisterToken());
          case AuthChangeEvent.userUpdated:
          case AuthChangeEvent.userDeleted:
          case AuthChangeEvent.passwordRecovery:
          case AuthChangeEvent.mfaChallengeVerified:
            break;
        }
      },
      onError: (Object error) {
        AppLogger.warning('Auth listener for push failed: $error');
      },
    );
  }

  /// بيسجّل لو الإذن ممنوح من قبل.
  ///
  /// **مش بيطلب الإذن.** المتصفح بيرفض طلب الإذن من غير لمسة من المستخدم،
  /// والطلب المفاجئ بيقفل الإشعارات على المتصفح نهائياً — الكارت في صفحة
  /// الإشعارات هو اللي بيطلب، لما المستخدم يدوس.
  Future<void> registerSilently() async {
    try {
      if (!await _service.ensureInitialised()) return;
      if (await _service.currentPermission() != PushPermission.granted) return;

      final String? token = await _service.token();
      if (token == null || token.isEmpty) return;

      await _service.registerToken(token);

      // FCM بيغيّر التوكن من غير ما حد يلمس حاجة؛ لو ما سجّلناهوش، الإشعارات
      // بتقف بلا سبب ظاهر للمستخدم.
      _refreshes ??= _service.tokenRefreshes.listen(
        (String fresh) => unawaited(_service.registerToken(fresh)),
        onError: (Object error) {
          AppLogger.warning('Push token refresh failed: $error');
        },
      );
    } on Object catch (error) {
      AppLogger.warning('Silent push registration failed: $error');
    }
  }

  Future<void> dispose() async {
    await _auth?.cancel();
    await _refreshes?.cancel();
    _auth = null;
    _refreshes = null;
  }
}
