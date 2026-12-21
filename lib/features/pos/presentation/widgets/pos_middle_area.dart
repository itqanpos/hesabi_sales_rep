// lib/features/pos/presentation/widgets/pos_middle_area.dart
//
// المنطقة اللي في نص نقطة البيع: نتائج البحث + السلة.
//
// ليه ودجت لوحده؟ لأن التوزيع هنا هو اللي كان بيكسر الشاشة: الكيبور بياكل
// ثلث الشاشة على 390×844، والفوتر مثبّت فوقه، فلو النتائج خدت مساحة ثابتة
// (أو فضلت موجودة وهي فاضية) السلة بتتزنق لصفر والكاشير مايشوفش الأصناف.
//
// القاعدة هنا: السلة ليها حد أدنى مضمون، والنتائج بتاخد الباقي بس، ولو مفيش
// مكان لصف نتيجة واحد بنخفي قسم النتائج خالص بدل ما نعرض صف مقصوص.

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../domain/pos_models.dart';
import 'pos_cart_list.dart';
import 'pos_results_list.dart';
import 'pos_section_label.dart';

/// سقف نتائج البحث لما يكون فيه مكان: ٣ صفوف.
const double kPosResultsCapNormal = 172;

/// ارتفاع صف نتيجة واحدة تقريبًا (الصف ≈ ٥٦ + فاصل).
const double kPosResultRowHeight = 58;

/// عنوانا «الأصناف» و«السلة».
const double kPosLabelsHeight = 48;

/// الحد الأدنى المضمون للسلة: صفين.
const double kPosCartMinHeight = 120;

class PosMiddleArea extends StatelessWidget {
  const PosMiddleArea({
    super.key,
    required this.isSearching,
    required this.products,
    required this.cartLines,
    required this.catalogueTitle,
    required this.isCustodyCatalogue,
    required this.onProductTap,
    required this.onQuantityChanged,
    required this.onPriceChanged,
    required this.onRemove,
    this.header,
    this.onBarcodeScanned,
    this.scannerMode,
    this.focusLineKey,
    this.onFocusConsumed,
  });

  final bool isSearching;
  final List<PosProduct> products;
  final List<PosCartLine> cartLines;
  final String catalogueTitle;
  final bool isCustodyCatalogue;
  final ValueChanged<PosProduct> onProductTap;
  final double Function(int index, double newQty) onQuantityChanged;
  final void Function(int index, double newPrice) onPriceChanged;
  final void Function(int index) onRemove;

  /// تنبيه/تلميح فوق الأقسام (رسالة الكتالوج أو سطر «ابحث لتظهر الأصناف»).
  final Widget? header;

  final ValueChanged<String>? onBarcodeScanned;
  final ValueListenable<bool>? scannerMode;
  final String? focusLineKey;
  final VoidCallback? onFocusConsumed;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double available = constraints.maxHeight;
        final double resultsRoom =
            available - kPosLabelsHeight - kPosCartMinHeight;
        final bool showResults = isSearching &&
            products.isNotEmpty &&
            resultsRoom >= kPosResultRowHeight;
        final double resultsCap = showResults
            ? (resultsRoom > kPosResultsCapNormal
                ? kPosResultsCapNormal
                : resultsRoom)
            : 0;

        return Column(
          children: <Widget>[
            if (header != null) header!,
            if (showResults) ...<Widget>[
              PosSectionLabel(
                text: catalogueTitle,
                icon: Icons.search,
                accent: true,
              ),
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: resultsCap),
                child: PosResultsList(
                  products: products,
                  onProductTap: onProductTap,
                  isCustody: isCustodyCatalogue,
                ),
              ),
              Container(height: 1, color: const Color(0xFFE0E0E0)),
            ],
            const PosSectionLabel(
              text: 'السلة',
              icon: Icons.shopping_cart_outlined,
            ),
            // السلة بتاخد كل الباقي — ومش بتقل عن حدها الأدنى لأن المساحة
            // محسوبة قبلها.
            Expanded(
              child: PosCartList(
                lines: cartLines,
                onBarcodeScanned: onBarcodeScanned,
                scannerMode: scannerMode,
                focusLineKey: focusLineKey,
                onFocusConsumed: onFocusConsumed,
                onQuantityChanged: onQuantityChanged,
                onPriceChanged: onPriceChanged,
                onRemove: onRemove,
              ),
            ),
          ],
        );
      },
    );
  }
}
