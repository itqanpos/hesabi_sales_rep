import 'package:flutter/material.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';

import '../../domain/pos_models.dart';
import 'pos_result_tile.dart';

class PosResultsList extends StatelessWidget {
  final List<PosProduct> products;
  final ValueChanged<PosProduct> onProductTap;
  final bool isLoading;

  /// الكتالوج كتالوج عهدة؟ بيغيّر شارة الرصيد: «عهدة 6» أو «مخزن 6».
  final bool isCustody;

  const PosResultsList({
    super.key,
    required this.products,
    required this.onProductTap,
    this.isLoading = false,
    this.isCustody = true,
  });

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Center(
          child: CircularProgressIndicator(color: AppColors.primary));
    }
    if (products.isEmpty) {
      // «مفيش نتائج» لوحدها مش بتفرّق بين صنف مش موجود أصلاً وصنف موجود في
      // المخزن بس مش في عهدة المندوب — والاتنين ليهم تصرّف مختلف.
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.search_off,
                  size: 28, color: AppColors.textSecondary),
              const SizedBox(height: 8),
              Text(
                isCustody
                    ? 'الصنف ده مش في عهدتك'
                    : 'الصنف ده مش موجود في مخزن الفرع',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: AppColors.text,
                    fontSize: AppFontSize.s13,
                    fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                isCustody
                    ? 'لو الصنف موجود في المخزن، لازم يتحوّل لعهدتك الأول — كلّم الإدارة.'
                    : 'راجع الاسم أو امسح الباركود، أو كلّم الإدارة لو الصنف جديد.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: AppColors.textSecondary, fontSize: AppFontSize.s12),
              ),
            ],
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      itemCount: products.length,
      separatorBuilder: (_, __) =>
          const Divider(height: 1, color: AppColors.border),
      itemBuilder: (_, i) => PosResultTile(
        product: products[i],
        onTap: () => onProductTap(products[i]),
        isCustody: isCustody,
      ),
    );
  }
}
