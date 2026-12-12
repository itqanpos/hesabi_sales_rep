// lib/features/notifications/data/notifications_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/app_notification.dart';

/// خطأ إشعارات برسالة عربية جاهزة للعرض.
class NotificationsException implements Exception {
  const NotificationsException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// بيترجم أخطاء PostgREST لأسباب مفهومة للمندوب.
///
/// أهم حالة: الدوال لسه مش موجودة على السيرفر (الـmigration ما اتنفذش)،
/// ودي بتطلع PGRST202 أو 42883 بدل ما الشاشة تفضل فاضية من غير سبب.
String translateNotificationsError(Object error) {
  if (error is NotificationsException) return error.message;
  if (error is PostgrestException) {
    switch (error.code) {
      case 'PGRST202':
      case '42883':
        return 'الإشعارات لسه مش مفعّلة على السيرفر.';
      case '42501':
        return 'مالكش صلاحية على إشعارات الشركة دي.';
    }
    return 'تعذّر تحميل الإشعارات.';
  }
  return 'تعذّر الاتصال بالخادم.';
}

/// قراءة صندوق الإشعارات وتعليم المقروء.
///
/// كل حاجة بتعدي على RPCs السيرفر: التطبيق ما بيكتبش إشعار ولا بيقرا صفوف
/// مش من حقه، وده اللي بيخلي إشعار اعتماد طلب مندوب يظهر لصاحبه بس.
class NotificationsRepository {
  const NotificationsRepository(this._client);

  final SupabaseClient? _client;

  SupabaseClient get _db {
    final SupabaseClient? client = _client;
    if (client == null) {
      throw const NotificationsException('تعذّر الاتصال بالخادم.');
    }
    return client;
  }

  /// أحدث إشعارات [companyId] مع حالة القراءة بتاعة المستخدم الحالي.
  Future<List<AppNotification>> list({
    required String companyId,
    int limit = 50,
    bool onlyUnread = false,
  }) async {
    try {
      final dynamic res = await _db.rpc(
        'my_notifications',
        params: <String, dynamic>{
          'p_company_id': companyId,
          'p_limit': limit,
          'p_only_unread': onlyUnread,
        },
      );

      if (res is! List) return const <AppNotification>[];

      final List<AppNotification> rows = <AppNotification>[];
      for (final dynamic row in res) {
        if (row is Map) {
          rows.add(AppNotification.fromMap(Map<String, dynamic>.from(row)));
        }
      }
      return rows;
    } on PostgrestException catch (error) {
      throw NotificationsException(translateNotificationsError(error));
    }
  }

  /// عدد الإشعارات اللي المستخدم لسه ما قراهاش.
  ///
  /// أي فشل بيرجّع صفر: الجرس مايفشّلش الشاشة اللي شايله.
  /// رابط التحميل المباشر للإصدار اللي صف الإشعار بيشاور عليه
  /// (`entity_id` هو صف `app_releases`).
  ///
  /// الرابط مش منسوخ في الإشعار: بيتقرأ من الإصدار وقت الطلب، فلو اتصلّح
  /// الرابط بيوصل لكل الناس من غير ما نعدّل إشعارات اتسلّمت خلاص.
  ///
  /// بيرجع null لو الإصدار مالوش رابط أو لو الصف مش مقروء.
  Future<String?> appReleaseDownloadUrl(String releaseId) async {
    try {
      final Map<String, dynamic>? row = await _db
          .from('app_releases')
          .select('download_url')
          .eq('id', releaseId)
          .maybeSingle();
      final String url = ((row?['download_url'] as String?) ?? '').trim();
      return url.isEmpty ? null : url;
    } on PostgrestException catch (_) {
      return null;
    }
  }

  Future<int> unreadCount(String companyId) async {
    try {
      final dynamic res = await _db.rpc(
        'my_unread_notification_count',
        params: <String, dynamic>{'p_company_id': companyId},
      );
      return res is num ? res.toInt() : 0;
    } on Object {
      return 0;
    }
  }

  /// تعليم إشعار واحد كمقروء للمستخدم الحالي.
  Future<void> markRead(String notificationId) async {
    try {
      await _db.rpc(
        'mark_notification_read',
        params: <String, dynamic>{'p_notification_id': notificationId},
      );
    } on PostgrestException catch (error) {
      throw NotificationsException(translateNotificationsError(error));
    }
  }

  /// تعليم كل الإشعارات المتاحة للمستخدم كمقروءة. بيرجّع العدد اللي اتغيّر.
  Future<int> markAllRead() async {
    try {
      final dynamic res = await _db.rpc('mark_all_notifications_read');
      return res is num ? res.toInt() : 0;
    } on PostgrestException catch (error) {
      throw NotificationsException(translateNotificationsError(error));
    }
  }
}
