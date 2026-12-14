import 'package:flutter/material.dart';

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
        ? _C.dangerLight
        : (low ? _C.warningLight : _C.successLight);
    final Color badgeFg =
        !inStock ? _C.danger : (low ? _C.warning : _C.success);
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
                color: _C.primaryLight,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.inventory_2_outlined,
                  color: _C.primary, size: 22),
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
                        fontSize: 13.5, fontWeight: FontWeight.w700),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    product.defaultUnitName,
                    style: const TextStyle(
                        fontSize: 11, color: _C.textSecondary),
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
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: badgeFg),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${product.defaultPrice.toStringAsFixed(2)} ج.م',
                  style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: _C.primary),
                ),
              ],
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_left, size: 18, color: _C.textSecondary),
          ],
        ),
      ),
    );
  }
}

class _C {
  static const primary = Color(0xFF00897B);
  static const primaryLight = Color(0xFFE0F2F1);
  static const success = Color(0xFF2E7D32);
  static const successLight = Color(0xFFE8F5E9);
  static const warning = Color(0xFFE65100);
  static const warningLight = Color(0xFFFFF3E0);
  static const danger = Color(0xFFC62828);
  static const dangerLight = Color(0xFFFFEBEE);
  static const textSecondary = Color(0xFF757575);
}
