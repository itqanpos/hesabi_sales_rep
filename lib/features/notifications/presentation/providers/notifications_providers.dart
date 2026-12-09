// lib/features/notifications/presentation/providers/notifications_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase, SupabaseClient;

import '../../data/notifications_repository.dart';
import '../../../../core/push/platform/app_badge.dart';
import '../../domain/app_notification.dart';

final notificationsRepositoryProvider = Provider<NotificationsRepository>((ref) {
  SupabaseClient? client;
  try {
    client = Supabase.instance.client;
  } on Object {
    client = null;
  }
  return NotificationsRepository(client);
});

/// صندوق إشعارات الشركة الحالية للمستخدم الحالي.
final notificationsListProvider = FutureProvider.autoDispose
    .family<List<AppNotification>, String>((ref, String companyId) {
  return ref.read(notificationsRepositoryProvider).list(companyId: companyId);
});

/// عدد غير المقروء، لجرس الهوم.
final unreadNotificationsProvider = FutureProvider.autoDispose
    .family<int, String>((ref, String companyId) async {
  final int unread =
      await ref.read(notificationsRepositoryProvider).unreadCount(companyId);
  // أيقونة التطبيق بتحمل نفس الرقم اللي على الجرس. كل مرة الرقم ده يتحدّث
  // (إشعار جديد، رجوع للتطبيق، فتح الصندوق) الأيقونة بتتحدّث معاه.
  await setAppBadge(unread);
  return unread;
});
