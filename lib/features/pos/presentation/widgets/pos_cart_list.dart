import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';

import '../../domain/pos_models.dart';
import 'pos_cart_line_tile.dart';

class PosCartList extends StatefulWidget {
  final List<PosCartLine> lines;
  /// بيرجّع الكمية اللي اتطبّقت فعلاً (مقصوصة على المتاح).
  final double Function(int index, double newQty) onQuantityChanged;
  final void Function(int index, double newPrice) onPriceChanged;
  final void Function(int index) onRemove;

  /// رسالة قصيرة للمستخدم من سطر في السلة (سعر مرفوض، صنف مقفول).
  final ValueChanged<String>? onMessage;

  /// مسحة باركود وقعت في خانة كمية/سعر سطر.
  final ValueChanged<String>? onBarcodeScanned;

  /// مسحة شغالة على الشاشة دلوقتي — كل خانة بترفض الإدخال لحد ما تخلص.
  final ValueListenable<bool>? scannerMode;

  /// نسخة مضغوطة بسطر واحد لكل صنف (وانت بتكتب في البحث).
  final bool compact;

  /// مفتاح السطر الذي يجب التركيز عليه (`productId::unitId`)
  final String? focusLineKey;
  final VoidCallback? onFocusConsumed;

  const PosCartList({
    super.key,
    required this.lines,
    required this.onQuantityChanged,
    required this.onPriceChanged,
    required this.onRemove,
    this.onMessage,
    this.onBarcodeScanned,
    this.scannerMode,
    this.compact = false,
    this.focusLineKey,
    this.onFocusConsumed,
  });

  @override
  State<PosCartList> createState() => _PosCartListState();
}

class _PosCartListState extends State<PosCartList> {
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// السلة بتسكرول لوحدها على آخر صف لما يتضاف صنف: الصنف الجديد كان
  /// بيتضاف تحت الشاشة (وتحت الكيبور)، فالكاشير ما كانش شايف اللي ضافه.
  /// تعديل كمية سطر موجود مش بيعمل سكرول عشان ما يزقّش الشاشة وانت بتكتب.
  @override
  void didUpdateWidget(PosCartList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.lines.length > oldWidget.lines.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<PosCartLine> lines = widget.lines;
    if (lines.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.shopping_cart_outlined,
                size: 56, color: AppColors.disabled),
            SizedBox(height: 10),
            Text('السلة فارغة',
                style: TextStyle(
                    fontSize: AppFontSize.s14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary)),
            SizedBox(height: 4),
            Text('ابحث عن منتج أو امسح الباركود لإضافته.',
                style: TextStyle(fontSize: AppFontSize.s11, color: AppColors.textSecondary)),
          ],
        ),
      );
    }
    return ListView.separated(
      controller: _scroll,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      itemCount: lines.length,
      separatorBuilder: (_, __) => const SizedBox.shrink(),
      itemBuilder: (_, i) {
        final line = lines[i];
        return PosCartLineTile(
          key: ValueKey(line.key),
          line: line,
          compact: widget.compact,
          shouldFocus: widget.focusLineKey == line.key,
          onFocusConsumed: widget.onFocusConsumed,
          onQuantityChanged: (q) => widget.onQuantityChanged(i, q),
          onPriceChanged: (p) => widget.onPriceChanged(i, p),
          onRemove: () => widget.onRemove(i),
          onMessage: widget.onMessage,
          onBarcodeScanned: widget.onBarcodeScanned,
          scannerMode: widget.scannerMode,
        );
      },
    );
  }
}
