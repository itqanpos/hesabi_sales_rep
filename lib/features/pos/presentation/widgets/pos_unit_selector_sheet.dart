import 'package:flutter/material.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';

import '../../domain/pos_models.dart';

/// اختيار الوحدة اللي المندوب هينزّل بيها الصنف في السلة.
class PosUnitSelection {
  const PosUnitSelection({
    required this.unit,
    required this.quantity,
    required this.price,
  });

  final PosProductUnit unit;
  final double quantity;
  final double price;
}

/// شيت «اختر وحدة البيع» — نفس شيت حسابي بالحرف: الوحدات بس.
///
/// مفيش كمية ولا سعر ولا زرار «أضف للسلة» هنا (قرار محمد 24/12/2026: «عايز
/// طريق اختيار الوحدات في المندوب مثل حسابي بدون الكمية والسعر وبدون زر أضف
/// للسله»). دوسة على الوحدة بترجّعها لنقطة البيع على طول بكمية ١ وسعر
/// الكتالوج، والكمية والسعر بيتظبطوا بعد كده على سطر السلة نفسه — السطر فيه
/// خانة كمية وخانة سعر بنفس حدود حسابي.
class PosUnitSelectorSheet extends StatelessWidget {
  final PosProduct product;

  const PosUnitSelectorSheet({super.key, required this.product});

  static Future<PosUnitSelection?> show(
      BuildContext context, PosProduct product) {
    return showModalBottomSheet<PosUnitSelection>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => PosUnitSelectorSheet(product: product),
    );
  }

  /// كمية ١ وسعر الكتالوج للوحدة المختارة.
  PosUnitSelection _selectionFor(PosProductUnit unit) => PosUnitSelection(
        unit: unit,
        quantity: 1,
        price: unit.effectivePrice(product.defaultPrice),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                const Expanded(
                  child: Text('اختر وحدة البيع',
                      style: TextStyle(
                          fontSize: AppFontSize.s18,
                          fontWeight: FontWeight.w800)),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            Text('المنتج: ${product.name}',
                style: const TextStyle(
                    fontSize: AppFontSize.s12, color: AppColors.textSecondary)),
            const SizedBox(height: 12),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (final PosProductUnit unit in product.allUnits)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _UnitCard(
                          unit: unit,
                          product: product,
                          onTap: () => Navigator.pop(
                              context, _selectionFor(unit)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UnitCard extends StatelessWidget {
  final PosProductUnit unit;
  final PosProduct product;
  final VoidCallback onTap;

  const _UnitCard({
    required this.unit,
    required this.product,
    required this.onTap,
  });

  /// «للوحدة» للوحدة الأساسية، و«للكرتونه» لباقي الوحدات (زي حسابي).
  String get _priceLabel {
    if (unit.isBase) return 'للوحدة';
    final String name = unit.unitName;
    final String trimmed =
        name.endsWith('ة') ? '${name.substring(0, name.length - 1)}ه' : name;
    return 'لل$trimmed';
  }

  @override
  Widget build(BuildContext context) {
    final double price = unit.effectivePrice(product.defaultPrice);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.border, width: 2),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(unit.unitName,
                      style: const TextStyle(
                          fontSize: AppFontSize.s14,
                          fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(
                    unit.isBase
                        ? 'الوحدة الأساسية'
                        : 'عدد ${unit.conversionFactor.toInt()} ${product.defaultUnitName}',
                    style: const TextStyle(
                        fontSize: AppFontSize.s11,
                        color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  price.toStringAsFixed(2),
                  style: const TextStyle(
                      fontSize: AppFontSize.s15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary),
                ),
                const SizedBox(height: 2),
                Text(_priceLabel,
                    style: const TextStyle(
                        fontSize: AppFontSize.s10,
                        color: AppColors.textSecondary)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
