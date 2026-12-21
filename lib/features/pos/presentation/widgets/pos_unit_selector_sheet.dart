import 'package:flutter/material.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';

import '../../domain/pos_models.dart';

/// اختيار الوحدة + الكمية + السعر اللي المندوب هينزّل بيهم الصنف في السلة.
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

/// شيت الوحدة: بيعرض سعر الوحدة المختارة، وبيسمح بتعديل الكمية والسعر.
///
/// قبل كده الشيت كان بيختار الوحدة بس ويرجّعها، والكمية دايمًا 1 والسعر سعر
/// الكتالوج — فمندوب بيبيع نص كرتونة أو بسعر مختلف مكنش قادر يعملها من
/// الشاشة. الحدود هنا **نفس قواعد حسابي**: الكمية مقفولة على المتاح في عهدة
/// المندوب بالوحدة المختارة، والسعر مقفول بين أقل وأعلى سعر مسموح للوحدة.
class PosUnitSelectorSheet extends StatefulWidget {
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

  @override
  State<PosUnitSelectorSheet> createState() => _PosUnitSelectorSheetState();
}

class _PosUnitSelectorSheetState extends State<PosUnitSelectorSheet> {
  late PosProductUnit _unit;
  late final TextEditingController _qtyCtrl;
  late final TextEditingController _priceCtrl;
  String? _error;

  PosProduct get _product => widget.product;

  @override
  void initState() {
    super.initState();
    _unit = _product.allUnits.first;
    _qtyCtrl = TextEditingController(text: '1');
    _priceCtrl =
        TextEditingController(text: _fmt(_unit.effectivePrice(_product.defaultPrice)));
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  /// أقصى كمية ممكنة للوحدة دي من المتاح في العهدة (المتاح بالوحدة الأساسية).
  double get _maxQty {
    final double factor = _unit.conversionFactor <= 0 ? 1 : _unit.conversionFactor;
    final double available = _product.stockQty / factor;
    if (available <= 0) return 0;
    return double.parse(available.toStringAsFixed(3));
  }

  double get _minPrice => _unit.effectiveMin(_product.minPrice) ?? 0;
  double get _maxPrice =>
      _unit.effectiveMax(_product.maxPrice) ?? double.infinity;

  void _selectUnit(PosProductUnit unit) {
    setState(() {
      _unit = unit;
      _priceCtrl.text = _fmt(unit.effectivePrice(_product.defaultPrice));
      _error = null;
    });
  }

  void _submit() {
    final double? qty = double.tryParse(_qtyCtrl.text.trim());
    final double? price = double.tryParse(_priceCtrl.text.trim());
    if (qty == null || qty <= 0) {
      setState(() => _error = 'اكتب كمية أكبر من صفر.');
      return;
    }
    final double maxQty = _maxQty;
    if (maxQty > 0 && qty > maxQty) {
      setState(() => _error =
          'المتاح ${_fmt(maxQty)} ${_unit.unitName} بس في عهدتك.');
      return;
    }
    if (price == null || price <= 0) {
      // سعر صفر ممنوع من الشيت كمان، مش من السلة بس.
      setState(() => _error = 'السعر لازم يكون أكبر من صفر.');
      return;
    }
    if (price < _minPrice) {
      setState(() => _error = 'أقل سعر مسموح ${_fmt(_minPrice)} ج.م.');
      return;
    }
    if (price > _maxPrice) {
      setState(() => _error = 'أعلى سعر مسموح ${_fmt(_maxPrice)} ج.م.');
      return;
    }
    Navigator.pop(
      context,
      PosUnitSelection(unit: _unit, quantity: qty, price: price),
    );
  }

  static String _fmt(double v) {
    final String s = v.toStringAsFixed(2);
    return s.endsWith('.00') ? s.substring(0, s.length - 3) : s;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.all(16),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                Row(
                  children: <Widget>[
                    const Icon(Icons.inventory_2, color: AppColors.primary),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('الوحدة والكمية',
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
                Text(_product.name,
                    style: const TextStyle(
                        fontSize: AppFontSize.s12,
                        color: AppColors.textSecondary)),
                const SizedBox(height: 12),
                for (final PosProductUnit unit in _product.allUnits)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _UnitCard(
                      unit: unit,
                      product: _product,
                      selected: unit.unitId == _unit.unitId,
                      onTap: () => _selectUnit(unit),
                    ),
                  ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _qtyCtrl,
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          labelText: 'الكمية (${_unit.unitName})',
                          helperText: _maxQty > 0
                              ? 'المتاح ${_fmt(_maxQty)}'
                              : 'مفيش متاح في العهدة',
                          isDense: true,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _priceCtrl,
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'سعر الوحدة',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_error != null) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(_error!,
                      style: const TextStyle(
                          fontSize: AppFontSize.s12, color: AppColors.danger)),
                ],
              ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
                SizedBox(
                  height: 46,
                  child: ElevatedButton.icon(
                    onPressed: _submit,
                    icon: const Icon(Icons.add_shopping_cart, size: 20),
                    label: const Text('أضف للسلة',
                        style: TextStyle(
                            fontSize: AppFontSize.s15,
                            fontWeight: FontWeight.w800)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(23)),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UnitCard extends StatelessWidget {
  final PosProductUnit unit;
  final PosProduct product;
  final bool selected;
  final VoidCallback onTap;

  const _UnitCard({
    required this.unit,
    required this.product,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final double price = unit.effectivePrice(product.defaultPrice);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? AppColors.primaryLight : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: selected ? AppColors.primary : AppColors.border,
              width: selected ? 1.5 : 1),
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                    color: selected ? AppColors.primary : AppColors.border,
                    width: 2),
              ),
              child: selected
                  ? Center(
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                            shape: BoxShape.circle, color: AppColors.primary),
                      ),
                    )
                  : null,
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
                        : '${unit.conversionFactor.toInt()} ${product.defaultUnitName}',
                    style: const TextStyle(
                        fontSize: AppFontSize.s11,
                        color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
            Text(
              '${price.toStringAsFixed(2)} ج.م',
              style: TextStyle(
                  fontSize: AppFontSize.s15,
                  fontWeight: FontWeight.w800,
                  color: selected ? AppColors.primary : AppColors.text),
            ),
          ],
        ),
      ),
    );
  }
}
