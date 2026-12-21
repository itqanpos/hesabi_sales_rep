// lib/features/custody/presentation/widgets/custody_snapshot_note.dart

import 'package:flutter/material.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';

/// «دي نسخة الجهاز» — المندوب لازم يعرف إن الأرقام دي من آخر تحديث، مش
/// لحظة القراءة.
class CustodySnapshotNote extends StatelessWidget {
  const CustodySnapshotNote({super.key, required this.savedAt, this.what});

  /// آخر مرة الشاشة عرفت فيها حاجة من السيرفر.
  final DateTime? savedAt;

  /// اللي النسخة دي بتخصه («بضاعتك»، «عهدتك»...) — بيفضل فاضي فيبقى الكلام
  /// عام على شاشة العهدة كلها.
  final String? what;

  @override
  Widget build(BuildContext context) {
    final DateTime? at = savedAt;
    final String when = at == null
        ? 'آخر تحديث غير معروف'
        : 'آخر تحديث ${at.day.toString().padLeft(2, '0')}/'
            '${at.month.toString().padLeft(2, '0')} الساعة '
            '${at.hour.toString().padLeft(2, '0')}:'
            '${at.minute.toString().padLeft(2, '0')}';

    final String subject = what == null ? '' : '$what — ';

    return Container(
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
            'مفيش اتصال — $subjectدي نسخة الجهاز ($when).',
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
