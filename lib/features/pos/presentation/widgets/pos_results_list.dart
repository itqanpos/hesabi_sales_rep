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
      return const Center(
        child: Text('لا توجد نتائج',
            style: TextStyle(color: AppColors.textSecondary, fontSize: AppFontSize.s13)),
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
