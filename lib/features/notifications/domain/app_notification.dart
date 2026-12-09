// lib/features/notifications/domain/app_notification.dart

/// إشعار واحد كما يرجّعه public.my_notifications.
///
/// نفس الجدول بيستخدمه تطبيق Hesaby. الإشعار إما بيخص الشركة كلها (كل
/// الأعضاء بيشوفوه) أو موجّه لمستخدم واحد بس، والسيرفر هو اللي بيحدد مين
/// يشوف إيه، فالتطبيق هنا مالوش دعوة بالفلترة.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.companyId,
    required this.type,
    required this.severity,
    required this.title,
    required this.body,
    required this.route,
    required this.entityId,
    required this.createdAt,
    required this.isRead,
  });

  factory AppNotification.fromMap(Map<String, dynamic> map) {
    return AppNotification(
      id: map['id'] as String,
      companyId: map['company_id'] as String? ?? '',
      type: map['type'] as String? ?? 'info',
      severity: map['severity'] as String? ?? 'info',
      title: map['title'] as String? ?? '',
      body: map['body'] as String?,
      route: map['route'] as String?,
      entityId: map['entity_id'] as String?,
      createdAt:
          DateTime.tryParse(map['created_at'] as String? ?? '')?.toLocal() ??
              DateTime.now(),
      isRead: map['is_read'] as bool? ?? false,
    );
  }

  final String id;
  final String companyId;

  /// نوع الإشعار: low_stock, out_of_stock, unpaid_sales,
  /// subscription_expiring, stock_request, stock_request_status، وأي نوع
  /// جديد يضيفه السيرفر بعدين.
  final String type;

  /// info, warning, critical.
  final String severity;

  final String title;
  final String? body;

  /// مسار في التطبيق يتفتح لما الإشعار يتضغط (custody, …). null معناها
  /// الإشعار مالوش وجهة.
  final String? route;

  final String? entityId;
  final DateTime createdAt;

  /// حالة القراءة بتاعة المستخدم الحالي، مش بتاعة الشركة.
  final bool isRead;

  AppNotification copyWith({bool? isRead}) {
    return AppNotification(
      id: id,
      companyId: companyId,
      type: type,
      severity: severity,
      title: title,
      body: body,
      route: route,
      entityId: entityId,
      createdAt: createdAt,
      isRead: isRead ?? this.isRead,
    );
  }
}
