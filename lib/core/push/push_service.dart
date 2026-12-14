// lib/core/push/push_service.dart

import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/logger.dart';
import 'platform/notification_channel.dart';
import 'platform/web_push_platform.dart';
import 'push_config.dart';

/// Whether this build can do push at all.
enum PushAvailability {
  /// The platform has no push support in this build.
  unsupported,

  /// Push is possible: the APK carries google-services.json, or the web build
  /// has a complete Firebase configuration.
  ready,

  /// Push is possible but Firebase could not start.
  notConfigured,
}

/// The answer to "may we send you notifications?".
enum PushPermission { granted, denied, notAsked }

/// What this browser can do about web push.
enum PushSupport {
  /// Ready to ask.
  supported,

  /// Firebase configuration is incomplete.
  notConfigured,

  /// iOS opened in a Safari tab: Apple only allows push to a site added to
  /// the home screen and running standalone.
  needsHomeScreen,

  /// iOS older than 16.4, which has no web push at all.
  iosTooOld,

  /// An in-app browser or a browser without the notification APIs.
  unsupported,
}

/// Registers this phone for push notifications.
///
/// The token is what the server pushes to, so it is stored per user rather
/// than per company: a rep who moves between companies should keep getting
/// the alerts of whichever one they are signed into.
///
/// Android reads its Firebase configuration from `google-services.json`,
/// which the release workflow copies into the generated `android/` project.
/// There is nothing to configure here.
class PushService {
  PushService(this._client);

  final SupabaseClient? _client;

  bool _initialised = false;

  /// The initialisation in flight, so two callers cannot both call
  /// `Firebase.initializeApp()`: the second one throws `duplicate-app`, and its
  /// caller then reports "no token" for a reason that has nothing to do with
  /// the token.
  Future<bool>? _initialising;

  /// Why the last attempt failed, kept so the screen can show it instead of a
  /// guess. Null when nothing failed.
  String? lastError;

  /// Where the app stores tokens. Created by
  /// `supabase/migrations/202612090003_device_tokens.sql`.
  static const String tableName = 'device_tokens';

  PushAvailability get availability {
    if (!kIsWeb) {
      // Android reads its configuration from google-services.json, so the
      // build either has it or the app cannot start Firebase at all.
      return PushAvailability.ready;
    }
    return PushConfig.hasWebConfig
        ? PushAvailability.ready
        : PushAvailability.notConfigured;
  }

  /// Initialises Firebase once. Safe to call from every screen.
  Future<bool> ensureInitialised() async {
    if (_initialised) return true;
    return _initialising ??= _initialise();
  }

  Future<bool> _initialise() async {
    try {
      if (Firebase.apps.isEmpty) {
        if (kIsWeb) {
          await Firebase.initializeApp(
            options: const FirebaseOptions(
              apiKey: PushConfig.webApiKey,
              appId: PushConfig.webAppId,
              messagingSenderId: PushConfig.messagingSenderId,
              projectId: PushConfig.projectId,
              authDomain: PushConfig.authDomain,
              storageBucket: PushConfig.storageBucket,
            ),
          );
        } else {
          await Firebase.initializeApp();
        }
      }
      // Android drops a push that names a channel the app never created,
      // so the channel exists before the first token is even registered.
      await ensureNotificationChannel();
      _initialised = true;
      AppLogger.info('Firebase initialised for push notifications.');
      return true;
    } on Object catch (error, stackTrace) {
      lastError = _short(error);
      AppLogger.error('Firebase could not be initialised.', error, stackTrace);
      // Let the next tap try again instead of caching the failure forever.
      _initialising = null;
      return false;
    }
  }

  /// A one-line reason for the screen: the first line of the exception, short
  /// enough to fit in a banner.
  static String _short(Object error) {
    final String text = error.toString().split('\n').first.trim();
    return text.length <= 120 ? text : '${text.substring(0, 120)}…';
  }

  /// Whether this browser can do web push, and why not when it cannot.
  ///
  /// Firebase is started first on purpose: `isSupported()` is answered by the
  /// Firebase messaging script, and asking before that script is loaded
  /// reports "unsupported" on every browser, iOS included.
  Future<PushSupport> support() async {
    if (!kIsWeb) return PushSupport.supported;
    if (!PushConfig.hasWebConfig) return PushSupport.notConfigured;
    if (!await ensureInitialised()) return PushSupport.notConfigured;

    bool firebaseSaysSupported = false;
    try {
      firebaseSaysSupported = await FirebaseMessaging.instance.isSupported();
    } on Object catch (error) {
      AppLogger.warning('Firebase could not answer isSupported: $error');
    }
    if (firebaseSaysSupported) return PushSupport.supported;

    final WebPushPlatform platform = readWebPushPlatform();
    if (platform.isIos) {
      // Safari in a tab never gets push, whatever the version: Apple requires
      // the site to be on the home screen and opened standalone.
      if (!platform.isStandalone) return PushSupport.needsHomeScreen;
      if (!platform.hasPushManager || !platform.hasNotificationApi) {
        return PushSupport.iosTooOld;
      }
    }
    return PushSupport.unsupported;
  }

  /// The permission as it already stands, without asking the user.
  Future<PushPermission> currentPermission() async {
    if (!await ensureInitialised()) return PushPermission.notAsked;

    try {
      final NotificationSettings settings =
          await FirebaseMessaging.instance.getNotificationSettings();
      switch (settings.authorizationStatus) {
        case AuthorizationStatus.authorized:
        case AuthorizationStatus.provisional:
          return PushPermission.granted;
        case AuthorizationStatus.denied:
        case AuthorizationStatus.deniedPermanently:
          return PushPermission.denied;
        case AuthorizationStatus.notDetermined:
          return PushPermission.notAsked;
      }
    } on Object catch (error) {
      AppLogger.warning('Could not read the push permission: $error');
      return PushPermission.notAsked;
    }
  }

  /// Asks the phone for permission. On Android 13 and later this is a real
  /// prompt; older versions answer granted without showing anything.
  Future<PushPermission> requestPermission() async {
    if (!await ensureInitialised()) return PushPermission.notAsked;

    try {
      final NotificationSettings settings =
          await FirebaseMessaging.instance.requestPermission();
      switch (settings.authorizationStatus) {
        case AuthorizationStatus.authorized:
        case AuthorizationStatus.provisional:
          return PushPermission.granted;
        case AuthorizationStatus.denied:
        case AuthorizationStatus.deniedPermanently:
          return PushPermission.denied;
        case AuthorizationStatus.notDetermined:
          return PushPermission.notAsked;
      }
    } on Object catch (error) {
      AppLogger.warning('Push permission request failed: $error');
      return PushPermission.notAsked;
    }
  }

  /// The FCM token of this device.
  Future<String?> token() async {
    if (!await ensureInitialised()) return null;
    try {
      if (kIsWeb) {
        if (!PushConfig.hasWebPushConfig) {
          lastError = 'web push has no VAPID key configured';
          return null;
        }
        // The worker is registered here instead of being left to the plugin:
        // its default path is `/firebase-messaging-sw.js` at the origin root,
        // and this app is served from a sub-path, where that URL is a 404.
        // ignore: deprecated_member_use
        final String? webValue = await FirebaseMessaging.instance.getToken(
          vapidKey: PushConfig.vapidKey,
          serviceWorkerScriptPath: webServiceWorkerPath(),
        );
        if (webValue == null || webValue.isEmpty) {
          lastError = 'getToken returned nothing';
          return null;
        }
        lastError = null;
        return webValue;
      }
      // The replacement API needs a stream listener; this path asks once.
      // ignore: deprecated_member_use
      final String? value = await FirebaseMessaging.instance.getToken();
      if (value == null || value.isEmpty) {
        lastError = 'getToken returned nothing';
        return null;
      }
      lastError = null;
      return value;
    } on Object catch (error) {
      lastError = _short(error);
      AppLogger.warning('Could not read the push token: $error');
      return null;
    }
  }

  /// Throws the current token away and asks for a fresh one.
  ///
  /// A registration that failed halfway leaves a token the server never heard
  /// of; asking again without deleting it hands back the same dead value.
  Future<String?> refreshToken() async {
    if (!await ensureInitialised()) return null;
    try {
      await FirebaseMessaging.instance.deleteToken();
    } on Object catch (error) {
      AppLogger.warning('Could not delete the old push token: $error');
    }
    return token();
  }

  /// المفتاح اللي بنحفظ فيه آخر توكن على الجهاز.
  ///
  /// الحفظ المحلي مش رفاهية: عند تسجيل الخروج محتاجين التوكن عشان نمسح
  /// صفه، و`getToken()` مش مضمون بعد الخروج ولا من غير إذن.
  static const String _tokenPrefsKey = 'hesabi.rep.push.last_token';

  bool _listeningForRefresh = false;

  /// يسجّل الجهاز بهدوء لو الإذن ممنوح من قبل — من غير أي برومبت.
  ///
  /// بيتنادى بعد تسجيل الدخول وعند فتح التطبيق. الإذن مش ممنوح مش خطأ:
  /// المستخدم ما طلبش، والكارت اليدوي فاضل مكانه في صفحة الإشعارات.
  Future<bool> registerIfPermitted() async {
    if (await currentPermission() != PushPermission.granted) return false;

    final String? deviceToken = await token();
    if (deviceToken == null || deviceToken.isEmpty) return false;

    if (!_listeningForRefresh) {
      _listeningForRefresh = true;
      // ignore: deprecated_member_use
      FirebaseMessaging.instance.onTokenRefresh.listen((String fresh) {
        unawaited(registerToken(fresh));
      });
    }

    return registerToken(deviceToken);
  }

  /// آخر توكن اتسجل من الجهاز ده، أو `null`.
  Future<String?> storedToken() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? stored = prefs.getString(_tokenPrefsKey);
    return (stored == null || stored.isEmpty) ? null : stored;
  }

  Future<void> _rememberToken(String token) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenPrefsKey, token);
  }

  Future<void> _forgetToken() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenPrefsKey);
  }

  /// مسح توكن الجهاز ده عند الخروج الصريح.
  ///
  /// من غير كده الجهاز المشترك يفضل يستقبل إشعارات الحساب اللي خرج. بيتنادى
  /// **قبل** `signOut()` لأن الصلاحية بتروح مع الخروج.
  Future<void> unregisterCurrentToken() async {
    final String? stored = await storedToken();
    final SupabaseClient? client = _client;
    if (stored == null || client == null) return;
    try {
      await client.from(tableName).delete().eq('token', stored);
    } on Object catch (error) {
      AppLogger.warning('Push token could not be removed: $error');
    }
    await _forgetToken();
  }

  /// Stores the token for the signed-in user so the server knows where to
  /// send. Returns false when the row could not be written.
  Future<bool> registerToken(String token) async {
    final SupabaseClient? client = _client;
    if (client == null || token.isEmpty) return false;

    final User? user = client.auth.currentUser;
    if (user == null) {
      AppLogger.warning('No signed-in user; push token not registered.');
      return false;
    }

    const String platform = kIsWeb ? 'web' : 'android';

    // الجهاز الواحد ممكن يتسجل لحسابين (تبديل حساب من غير خروج صريح). الـRLS
    // بيمنع العميل يعدّل صف مستخدم تاني، فالتسليم بيحصل في دالة
    // `register_device_token` (SECURITY DEFINER) اللي بتنقل الصف للمستخدم
    // الحالي. لو الميجريشن لسه ما اتنفذش، بنرجع للـupsert القديم.
    try {
      await client.rpc(
        'register_device_token',
        params: <String, dynamic>{
          'p_token': token,
          'p_platform': platform,
          'p_app': 'rep',
        },
      );
      await _rememberToken(token);
      AppLogger.info('Push token registered for the rep app.');
      return true;
    } on PostgrestException catch (error) {
      if (!_isMissingFunction(error)) {
        AppLogger.warning('Push token could not be stored: ${error.message}');
        return false;
      }
      AppLogger.info(
        'register_device_token is not deployed yet; falling back to the '
        'direct write.',
      );
    } on Object catch (error) {
      AppLogger.warning('Push token could not be stored: $error');
      return false;
    }

    try {
      await client.from(tableName).upsert(
        <String, dynamic>{
          'user_id': user.id,
          'token': token,
          'platform': platform,
          'app': 'rep',
          'last_seen_at': DateTime.now().toUtc().toIso8601String(),
        },
        onConflict: 'token',
      );
      await _rememberToken(token);
      AppLogger.info('Push token registered for the rep app.');
      return true;
    } on Object catch (error) {
      AppLogger.warning('Push token could not be stored: $error');
      return false;
    }
  }

  /// الدالة لسه مش موجودة على السيرفر (الميجريشن ما اتنفذش).
  static bool _isMissingFunction(PostgrestException error) {
    if (error.code == 'PGRST202' || error.code == 'PGRST203') return true;
    final String text = error.message.toLowerCase();
    return text.contains('could not find the function') ||
        text.contains('does not exist');
  }
}
