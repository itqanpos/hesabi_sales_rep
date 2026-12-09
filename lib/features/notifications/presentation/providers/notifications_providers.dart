// lib/features/notifications/presentation/providers/notifications_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase, SupabaseClient;

import '../../data/notifications_repository.dart';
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
    .family<int, String>((ref, String companyId) {
  return ref.read(notificationsRepositoryProvider).unreadCount(companyId);
});
