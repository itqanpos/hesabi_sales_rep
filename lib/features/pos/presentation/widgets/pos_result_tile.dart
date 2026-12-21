import 'package:flutter/material.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';

import '../../domain/pos_models.dart';

class PosResultTile extends StatelessWidget {
  final PosProduct product;
  final VoidCallback onTap;

  /// الرقم جنب الصنف رصيد عهدة (شارة «عهدة») ولا رصيد مخزن الفرع (شارة
  /// «مخزن»)؟ مندوب بلا عهدة بيبيع من المخزن مباشرة، والشارة لازم تقول كده.
  final bool isCustody;

  const PosResultTile({
    super.key,
    required this.product,
    required this.onTap,
    this.isCustody = true,
  });

  @override
  Widget build(BuildContext context) {
    final inStock = product.hasStock;
    final qty = product.stockQty.toInt();
    // شارة الرصيد: «عهدة 22» لمندوب عنده عهدة، و«مخزن 22» لمندوب بيبيع من
    // مخزن الفرع، و«نفد» لما الرصيد صفر. الشارة القديمة كانت بتقول «متاح».
    final bool low = qty <= 10;
    final Color badgeBg = !inStock
        ? AppColors.dangerLight
        : (low ? AppColors.warningLight : AppColors.successLight);
    final Color badgeFg =
        !inStock ? AppColors.danger : (low ? AppColors.warning : AppColors.success);
    final String badgeText =
        inStock ? '${isCustody ? 'عهدة' : 'مخزن'} $qty' : 'نفد';

    return InkWell(
      onTap: inStock ? onTap : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            // أيقونة مربعة (يسار)
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.inventory_2_outlined,
                  color: AppColors.primary, size: 22),
            ),
            const SizedBox(width: 10),

            // الاسم + الوحدة (وسط)
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    product.name,
                    style: const TextStyle(
                        fontSize: AppFontSize.s135, fontWeight: FontWeight.w700),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    product.defaultUnitName,
                    style: const TextStyle(
                        fontSize: AppFontSize.s11, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),

            // شارة المخزون + السعر + سهم
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    badgeText,
                    style: TextStyle(
                        fontSize: AppFontSize.s10,
                        fontWeight: FontWeight.w700,
                        color: badgeFg),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${product.defaultPrice.toStringAsFixed(2)} ج.م',
                  style: const TextStyle(
                      fontSize: AppFontSize.s125,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary),
                ),
              ],
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_left, size: 18, color: AppColors.textSecondary),
          ],
        ),
      ),
    );
  }
}

