// lib/core/ui/app_filter_chip.dart
import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// شيب فلتر واحد: ارتفاع 34، حشو 12/6، نص [AppType.label].
///
/// مختار: خلفية [AppColors.brandSurface] + حد ولون [AppColors.primary].
/// غير مختار: خلفية بيضا + حد [AppColors.border]. مفيش أي زر جوه الشيب —
/// الإجراءات مكانها صف لوحدها فوق القايمة.
class AppFilterChip extends StatelessWidget {
  const AppFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.l, vertical: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.brandSurface : AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
            width: 0.5,
          ),
        ),
        child: Text(
          label,
          style: selected
              ? AppType.label.copyWith(color: AppColors.primary)
              : AppType.label.copyWith(color: AppColors.textSecondary),
        ),
      ),
    );
  }
}
