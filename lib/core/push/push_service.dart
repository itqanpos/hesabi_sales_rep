// lib/core/push/push_service.dart

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/logger.dart';
import 'platform/notification_channel.dart';

/// Whether this build can do push at all.
enum PushAvailability {
  /// Push is possible: the APK carries google-services.json.
  ready,

  /// Push is possible but Firebase could not start.
  notConfigured,
}

/// The answer to "may we send you notifications?".
enum PushPermission { granted, denied, notAsked }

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

  /// Where the app stores tokens. Created by
  /// `supabase/migrations/202612090003_device_tokens.sql`.
  static const String tableName = 'device_tokens';

  PushAvailability get availability => PushAvailability.ready;

  /// Initialises Firebase once. Safe to call from every screen.
  Future<bool> ensureInitialised() async {
    if (_initialised) return true;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      // Android drops a push that names a channel the app never created,
      // so the channel exists before the first token is even registered.
      await ensureNotificationChannel();
      _initialised = true;
      AppLogger.info('Firebase initialised for push notifications.');
      return true;
    } on Object catch (error, stackTrace) {
      AppLogger.error('Firebase could not be initialised.', error, stackTrace);
      return false;
    }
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
      // The replacement API needs a stream listener; this path asks once.
      // ignore: deprecated_member_use
      return await FirebaseMessaging.instance.getToken();
    } on Object catch (error) {
      AppLogger.warning('Could not read the push token: $error');
      return null;
    }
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

    try {
      await client.from(tableName).upsert(
        <String, dynamic>{
          'user_id': user.id,
          'token': token,
          'platform': 'android',
          'app': 'rep',
          'last_seen_at': DateTime.now().toUtc().toIso8601String(),
        },
        onConflict: 'token',
      );
      AppLogger.info('Push token registered for the rep app.');
      return true;
    } on Object catch (error) {
      AppLogger.warning('Push token could not be stored: $error');
      return false;
    }
  }
}
