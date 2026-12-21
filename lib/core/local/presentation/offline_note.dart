// lib/core/local/presentation/offline_note.dart

import 'package:flutter/material.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';
import '../../time/company_time.dart';

/// «مفيش اتصال — دي نسخة الجهاز (آخر تحديث …)».
///
/// الشاشة اللي بتقرا من نسخة الجهاز لازم تقول كده، عشان المندوب يفرّق بين
/// رقم حالته دلوقتي ورقم من آخر مرة كان فيها نت.
class OfflineSnapshotNote extends StatelessWidget {
  const OfflineSnapshotNote({super.key, required this.savedAt, this.margin});

  final DateTime? savedAt;
  final EdgeInsetsGeometry? margin;

  static String label(DateTime? savedAt) {
    if (savedAt == null) return 'آخر تحديث غير معروف';
    // savedAt مخزّن UTC، وبيتعرض بتوقيت الشركة.
    final DateTime at = CompanyTime.of(savedAt);
    final String day = at.day.toString().padLeft(2, '0');
    final String month = at.month.toString().padLeft(2, '0');
    final String hour = at.hour.toString().padLeft(2, '0');
    final String minute = at.minute.toString().padLeft(2, '0');
    return 'آخر تحديث $day/$month الساعة $hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin ?? const EdgeInsets.fromLTRB(12, 8, 12, 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.warningSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.warningBorder),
      ),
      child: Row(children: <Widget>[
        const Icon(Icons.cloud_off, size: 16, color: AppColors.warningStrong),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'مفيش اتصال — دي نسخة الجهاز (${label(savedAt)}).',
            style: const TextStyle(
              fontSize: AppFontSize.s12,
              fontWeight: FontWeight.w600,
              color: AppColors.warningStrong,
            ),
          ),
        ),
      ]),
    );
  }
}
