import 'package:flutter/material.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';

import '../state/pos_cart_state.dart';

class PosActionsSheet extends StatelessWidget {
  final bool hasCart;
  final PosCartState? heldCart;
  final VoidCallback onHold;
  final VoidCallback onRestore;
  final VoidCallback onReturns;

  /// «الوردية والخزنة»: الشريط اللازق اتشال من شاشة البيع واتنقل هنا.
  final VoidCallback? onShift;

  const PosActionsSheet({
    super.key,
    required this.hasCart,
    required this.heldCart,
    required this.onHold,
    required this.onRestore,
    required this.onReturns,
    this.onShift,
  });

  static Future<void> show(
    BuildContext context, {
    required bool hasCart,
    required PosCartState? heldCart,
    required VoidCallback onHold,
    required VoidCallback onRestore,
    required VoidCallback onReturns,
    VoidCallback? onShift,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => PosActionsSheet(
        hasCart: hasCart,
        heldCart: heldCart,
        onHold: onHold,
        onRestore: onRestore,
        onReturns: onReturns,
        onShift: onShift,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Text('خيارات',
                style:
                    TextStyle(fontSize: AppFontSize.s18, fontWeight: FontWeight.w800)),
          ),
          _tile(
            icon: Icons.pause_circle_outline,
            title: 'تعليق الفاتورة',
            subtitle: 'حفظ السلة مؤقتاً وبدء سلة جديدة',
            enabled: hasCart,
            onTap: () {
              Navigator.pop(context);
              onHold();
            },
          ),
          _tile(
            icon: Icons.restore,
            title: 'استعادة السلة المعلقة',
            subtitle: heldCart != null
                ? '${heldCart!.lineCount} صنف'
                : 'لا توجد سلة معلقة',
            enabled: heldCart != null,
            onTap: () {
              Navigator.pop(context);
              onRestore();
            },
          ),
          const Divider(height: 1),
          if (onShift != null)
            _tile(
              icon: Icons.account_balance_wallet_outlined,
              title: 'الوردية والخزنة',
              subtitle: 'فتح وردية · إغلاق · حركة الخزنة',
              enabled: true,
              onTap: () {
                Navigator.pop(context);
                onShift!();
              },
            ),
          _tile(
            icon: Icons.assignment_return_outlined,
            title: 'إنشاء فاتورة مرتجع',
            subtitle: 'إرجاع أي صنف إلى المخزون',
            enabled: true,
            onTap: () {
              Navigator.pop(context);
              onReturns();
            },
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _tile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return ListTile(
      enabled: enabled,
      leading: Icon(icon,
          color: enabled ? AppColors.primary : AppColors.textSecondary, size: 22),
      title: Text(title,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: AppFontSize.s14)),
      subtitle:
          Text(subtitle, style: const TextStyle(fontSize: AppFontSize.s11)),
      trailing: enabled
          ? const Icon(Icons.chevron_left, color: AppColors.textSecondary)
          : null,
      onTap: enabled ? onTap : null,
    );
  }
}

