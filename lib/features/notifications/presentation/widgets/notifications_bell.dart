// lib/features/notifications/presentation/widgets/notifications_bell.dart

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';

import '../providers/notifications_providers.dart';

/// جرس الإشعارات في رأس الرئيسية: عدّاد غير المقروء + فتح الصندوق.
///
/// مفيش push لسه، فالتحديث بيحصل بثلاث طرق: كل دقيقة والتطبيق مفتوح، وكل مرة
/// يرجع من الخلفية، وعند الرجوع من صفحة الإشعارات. لما push يشتغل ده يبقى
/// احتياطي مش الأساس.
class NotificationsBell extends ConsumerStatefulWidget {
  const NotificationsBell({super.key, required this.companyId});

  final String companyId;

  @override
  ConsumerState<NotificationsBell> createState() => _NotificationsBellState();
}

class _NotificationsBellState extends ConsumerState<NotificationsBell>
    with WidgetsBindingObserver {
  static const Duration _refreshEvery = Duration(minutes: 1);

  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(_refreshEvery, (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  void _refresh() {
    if (!mounted) return;
    ref.invalidate(unreadNotificationsProvider(widget.companyId));
  }

  Future<void> _open() async {
    await context.push(
      '/notifications',
      extra: <String, dynamic>{'companyId': widget.companyId},
    );
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final int unread =
        ref.watch(unreadNotificationsProvider(widget.companyId)).valueOrNull ??
            0;

    return IconButton(
      tooltip: unread > 0 ? '$unread إشعار غير مقروء' : 'الإشعارات',
      onPressed: _open,
      icon: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          const Icon(Icons.notifications_outlined),
          if (unread > 0)
            PositionedDirectional(
              end: -6,
              top: -6,
              child: _UnreadBadge(count: unread),
            ),
        ],
      ),
    );
  }
}

/// عدّاد صغير فوق الجرس، بيختفي لما يبقى صفر.
class _UnreadBadge extends StatelessWidget {
  const _UnreadBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.error,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: scheme.surface, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        child: Text(
          count > 99 ? '99+' : '$count',
          style: TextStyle(
            color: scheme.onError,
            fontSize: AppFontSize.s10,
            fontWeight: FontWeight.w800,
            height: 1.2,
          ),
        ),
      ),
    );
  }
}
