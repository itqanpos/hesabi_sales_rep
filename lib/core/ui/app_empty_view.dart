// lib/core/ui/app_empty_view.dart
import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_font_size.dart';

/// الحالة الفاضية الموحّدة: أيقونة + سطر أساسي + سطر توضيحي اختياري.
///
/// قبل كده كان كل شاشة بتبني الحالة الفاضية بإيدها (حجم أيقونة مختلف،
/// مسافات مختلفة، وأحيانًا لون نص مختلف)، فكانت الشاشات الفاضية بتبان
/// كأنها من تطبيقين.
class AppEmptyView extends StatelessWidget {
  const AppEmptyView({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 56, color: AppColors.textSecondary),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: AppFontSize.s15,
                color: AppColors.textSecondary,
              ),
            ),
            if (message != null) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: AppFontSize.s13,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            if (action != null) ...<Widget>[
              const SizedBox(height: 16),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}
