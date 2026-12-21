// lib/core/ui/app_search_field.dart
import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// خانة البحث الموحّدة: عرض كامل، ارتفاع 44، نص واحد، ومفيش زرار جواها.
///
/// قبل كده كل شاشة كانت بتعمل خانة بحشو وارتفاع وحد مختلف، وفيها زرار
/// جوه الخانة بياكل مساحة النص فالـplaceholder بيتقص. القاعدة: البحث بحث،
/// وأي إجراء مكانه صف لوحده فوق القايمة.
class AppSearchField extends StatelessWidget {
  const AppSearchField({
    super.key,
    required this.controller,
    this.focusNode,
    this.hint = 'ابحث',
    this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
    this.onClear,
    this.showClear = false,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String hint;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;

  /// زر المسح (X) — بيظهر بس لما [showClear] يبقى true والنص مش فاضي.
  /// استثناء مقصود على قاعدة «مفيش زر جوه صف البحث»: المسح جزء من البحث نفسه،
  /// ومسح النص بالإيد أسوأ من زر صغير جوه الخانة.
  final VoidCallback? onClear;
  final bool showClear;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        autofocus: autofocus,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        textInputAction: TextInputAction.search,
        style: AppType.body,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: AppType.body.copyWith(color: AppColors.textSecondary),
          prefixIcon: const Icon(Icons.search,
              size: 20, color: AppColors.textSecondary),
          prefixIconConstraints:
              const BoxConstraints(minWidth: 40, minHeight: 40),
          suffixIcon: showClear && controller.text.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.close,
                      size: 18, color: AppColors.textSecondary),
                  onPressed: onClear,
                  tooltip: 'مسح',
                )
              : null,
          filled: true,
          fillColor: AppColors.surfaceGray,
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: AppSpace.l, vertical: 10),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.card),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.card),
            borderSide: const BorderSide(color: AppColors.border, width: 0.5),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.card),
            borderSide: const BorderSide(color: AppColors.primary),
          ),
        ),
      ),
    );
  }
}
