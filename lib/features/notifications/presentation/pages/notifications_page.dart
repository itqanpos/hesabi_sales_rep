// lib/features/notifications/presentation/pages/notifications_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/push/notification_routes.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';
import 'package:hesabi_sales_rep/core/ui/screen_header.dart';

import '../../data/notifications_repository.dart';
import '../../domain/app_notification.dart';
import '../providers/notifications_providers.dart';
import '../widgets/push_enable_card.dart';

/// صندوق إشعارات المندوب: إشعارات الشركة + الإشعارات الموجّهة له شخصياً.
class NotificationsPage extends ConsumerWidget {
  const NotificationsPage({super.key, required this.companyId});

  final String companyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<AppNotification>> async =
        ref.watch(notificationsListProvider(companyId));

    return Scaffold(
      appBar: screenHeaderBar(
        context,
        title: 'الإشعارات',
        actions: <ScreenAction>[
          ScreenAction('تعليم الكل كمقروء', () => _markAllRead(context, ref)),
        ],
      ),
      body: Column(
        children: <Widget>[
          const PushEnableCard(),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async => _refresh(ref),
              child: async.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (Object error, StackTrace _) => _ErrorView(
                  message: translateNotificationsError(error),
                  onRetry: () => _refresh(ref),
                ),
                data: (List<AppNotification> notifications) {
                  if (notifications.isEmpty) {
                    return const _EmptyView();
                  }
                  return ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: notifications.length,
                    separatorBuilder: (BuildContext _, int __) =>
                        const Divider(height: 1),
                    itemBuilder: (BuildContext context, int index) =>
                        _NotificationTile(
                      notification: notifications[index],
                      onTap: () => _open(context, ref, notifications[index]),
                      onDownload: notifications[index].type == 'app_update'
                          ? () => _downloadRelease(
                                context, ref, notifications[index])
                          : null,
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(notificationsListProvider(companyId));
    ref.invalidate(unreadNotificationsProvider(companyId));
    await ref.read(notificationsListProvider(companyId).future);
  }

  Future<void> _markAllRead(BuildContext context, WidgetRef ref) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      final int marked =
          await ref.read(notificationsRepositoryProvider).markAllRead();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              marked > 0
                  ? 'تم تعليم $marked إشعار كمقروء.'
                  : 'كل الإشعارات مقروءة.',
            ),
          ),
        );
      await _refresh(ref);
    } on Object {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('تعذّر تعليم الإشعارات كمقروءة.')),
        );
    }
  }

  /// يفتح رابط التحميل المباشر لإشعار تحديث. الرابط بيتقرأ من صف الإصدار
  /// وقت الطلب، فلو الإصدار مالوش رابط بنقول للمستخدم يتواصل مع الدعم بدل
  /// ما الزرار يعمل حاجة غير مفهومة.
  Future<void> _downloadRelease(
    BuildContext context,
    WidgetRef ref,
    AppNotification notification,
  ) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final String? releaseId = notification.entityId;
    String? url;
    if (releaseId != null && releaseId.isNotEmpty) {
      url = await ref
          .read(notificationsRepositoryProvider)
          .appReleaseDownloadUrl(releaseId);
    }
    if (!context.mounted) return;
    if (url == null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('رابط التحميل مش متاح. تواصل مع الدعم.'),
          ),
        );
      return;
    }
    final Uri? uri = Uri.tryParse(url);
    // `externalApplication` مش مدعوم على كل منصة (الويب بيحبه platformDefault)،
    // فبنجرب الأول وبعدين نحاول بالوضع الافتراضي قبل ما نقول إن الرابط فشل.
    bool opened = false;
    if (uri != null) {
      try {
        opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } on Object {
        opened = false;
      }
      if (!opened) {
        try {
          opened = await launchUrl(uri, mode: LaunchMode.platformDefault);
        } on Object {
          opened = false;
        }
      }
    }
    if (!opened) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('تعذّر فتح الرابط: $url')),
        );
    }
  }

  /// بيعلّم الإشعار مقروء ثم يفتح الشاشة اللي بيشاور عليها، لو فيه.
  Future<void> _open(
    BuildContext context,
    WidgetRef ref,
    AppNotification notification,
  ) async {
    if (!notification.isRead) {
      try {
        await ref
            .read(notificationsRepositoryProvider)
            .markRead(notification.id);
      } on Object {
        // تعليم المقروء مش شرط لفتح الشاشة.
      }
    }
    if (!context.mounted) return;

    ref.invalidate(notificationsListProvider(companyId));
    ref.invalidate(unreadNotificationsProvider(companyId));

    // نفس خريطة لينك الإشعار، فالصف والضغطة من برّه بيوصلوا لنفس الشاشة.
    context.push(
      NotificationRoutes.pathFor(notification.route, app: 'rep'),
      extra: <String, dynamic>{'companyId': companyId},
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({
    required this.notification,
    required this.onTap,
    this.onDownload,
  });

  final AppNotification notification;
  final VoidCallback onTap;

  /// لإشعارات `app_update`: يفتح رابط التحميل المباشر للإصدار.
  final VoidCallback? onDownload;

  @override
  Widget build(BuildContext context) {
    final Color color = _severityColor(context, notification.severity);
    final bool unread = !notification.isRead;

    return ListTile(
      onTap: onTap,
      tileColor: unread ? color.withValues(alpha: 0.04) : null,
      leading: CircleAvatar(
        radius: 20,
        backgroundColor: color.withValues(alpha: 0.12),
        child: Icon(_typeIcon(notification.type), size: 20, color: color),
      ),
      title: Text(
        notification.title,
        style: TextStyle(
          fontWeight: unread ? FontWeight.w800 : FontWeight.w500,
        ),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if ((notification.body ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(notification.body!),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              _relativeTime(notification.createdAt),
              style: TextStyle(fontSize: AppFontSize.s11, color: Colors.grey.shade600),
            ),
          ),
          if (onDownload != null)
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 4),
              child: OutlinedButton.icon(
                onPressed: onDownload,
                icon: const Icon(Icons.download_outlined, size: 18),
                label: const Text('تحميل مباشر'),
              ),
            ),
        ],
      ),
      trailing: unread ? Icon(Icons.circle, size: 10, color: color) : null,
      isThreeLine: (notification.body ?? '').isNotEmpty,
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView();

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: <Widget>[
        const SizedBox(height: 96),
        Icon(Icons.notifications_none, size: 64, color: Colors.grey.shade400),
        const SizedBox(height: 12),
        const Center(
          child: Text(
            'لا توجد إشعارات',
            style: TextStyle(fontSize: AppFontSize.s16, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 6),
        const Center(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              'هيظهر هنا رد الإدارة على طلبات البضاعة، وتنبيهات المخزون، وأي جديد يخص شغلك.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey),
            ),
          ),
        ),
      ],
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: <Widget>[
        const SizedBox(height: 96),
        Icon(Icons.cloud_off, size: 56, color: Colors.grey.shade400),
        const SizedBox(height: 12),
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(message, textAlign: TextAlign.center),
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('إعادة المحاولة'),
          ),
        ),
      ],
    );
  }
}

IconData _typeIcon(String type) {
  switch (type) {
    case 'low_stock':
      return Icons.inventory_2_outlined;
    case 'out_of_stock':
      return Icons.remove_shopping_cart_outlined;
    case 'unpaid_sales':
      return Icons.receipt_long_outlined;
    case 'subscription_expiring':
      return Icons.event_busy_outlined;
    case 'stock_request':
      return Icons.assignment_outlined;
    case 'stock_request_status':
      return Icons.local_shipping_outlined;
    default:
      return Icons.notifications_outlined;
  }
}

Color _severityColor(BuildContext context, String severity) {
  switch (severity) {
    case 'critical':
      return Theme.of(context).colorScheme.error;
    case 'warning':
      return AppColors.warning;
    default:
      return AppColors.info;
  }
}

/// وقت نسبي بالعربي، ولو أقدم من أسبوع بيبقى تاريخ كامل.
String _relativeTime(DateTime time) {
  final Duration diff = DateTime.now().difference(time);
  if (diff.inMinutes < 1) return 'الآن';
  if (diff.inMinutes < 60) return 'منذ ${diff.inMinutes} دقيقة';
  if (diff.inHours < 24) return 'منذ ${diff.inHours} ساعة';
  if (diff.inDays == 1) return 'أمس';
  if (diff.inDays < 7) return 'منذ ${diff.inDays} أيام';
  return DateFormat('yyyy/MM/dd HH:mm').format(time);
}
