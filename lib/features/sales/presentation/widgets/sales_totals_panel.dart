// lib/features/sales/presentation/widgets/sales_totals_panel.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../domain/sales_models.dart';

/// The totals block above the invoices list.
///
/// It sums the invoices the page is currently showing into the same figures
/// the printed invoice carries (الإجمالي، المدفوع، المتبقي), plus the subtotal
/// and discount when there is one, so the rep reads one set of numbers in the
/// app and on the paper.
///
/// Cancelled invoices are left out of every figure, matching the list's own
/// "عدد الفواتير" count.
class SalesTotalsPanel extends StatelessWidget {
  const SalesTotalsPanel({super.key, required this.sales, this.truncatedAt});

  final List<SaleSummary> sales;

  /// When the page stopped loading at a cap, the cap. The panel then says the
  /// totals cover only the newest [truncatedAt] invoices instead of quietly
  /// reporting a partial sum as the period's total.
  final int? truncatedAt;

  @override
  Widget build(BuildContext context) {
    final SalesTotals totals = SalesTotals.from(sales);
    if (totals.count == 0) return const SizedBox.shrink();

    final bool overpaid = totals.remaining < -0.005;
    final Color remainingColor = overpaid || totals.remaining <= 0.005
        ? _P.success
        : _P.danger;

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: _P.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _P.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.summarize_outlined, size: 16, color: _P.primary),
              const SizedBox(width: 6),
              const Text(
                'الإجماليات',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: _P.text,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: _P.primaryLight,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  _invoiceCountLabel(totals.count),
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: _P.primaryDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Divider(height: 1, color: _P.border),
          const SizedBox(height: 8),

          // Only shown when there is a discount, so the totals still add up
          // for the rep who gave one.
          if (totals.discount > 0.005) ...<Widget>[
            _TotalsLine(label: 'المجموع الفرعي', value: totals.subtotal),
            const SizedBox(height: 6),
            _TotalsLine(
              label: 'الخصم',
              value: totals.discount,
              color: _P.danger,
            ),
            const SizedBox(height: 6),
          ],

          _TotalsLine(
            label: 'الإجمالي',
            value: totals.total,
            color: _P.primaryDark,
            bold: true,
            fontSize: 16,
          ),
          const SizedBox(height: 8),
          const Divider(height: 1, color: _P.border),
          const SizedBox(height: 8),
          _TotalsLine(label: 'المدفوع', value: totals.paid, color: _P.success),
          const SizedBox(height: 6),
          _TotalsLine(
            label: overpaid ? 'مدفوع زيادة' : 'المتبقي',
            value: overpaid ? -totals.remaining : totals.remaining,
            color: remainingColor,
            bold: true,
          ),

          if (truncatedAt != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              'الإجماليات على آخر $truncatedAt فاتورة فقط، ضيّق الفترة عشان تشوف إجمالي الفترة كامل.',
              style: const TextStyle(
                fontSize: 10.5,
                color: _P.warning,
                fontWeight: FontWeight.w600,
                height: 1.3,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Sums of the invoices on screen. Every field comes straight from the
/// invoice rows, so the panel never invents a figure the print does not have.
@immutable
class SalesTotals {
  const SalesTotals({
    required this.count,
    required this.subtotal,
    required this.discount,
    required this.total,
    required this.paid,
  });

  factory SalesTotals.from(Iterable<SaleSummary> sales) {
    int count = 0;
    double subtotal = 0;
    double discount = 0;
    double total = 0;
    double paid = 0;
    for (final SaleSummary sale in sales) {
      if (sale.isCancelled) continue;
      count++;
      subtotal += sale.subtotal;
      discount += sale.discount;
      total += sale.total;
      paid += sale.paidAmount;
    }
    return SalesTotals(
      count: count,
      subtotal: subtotal,
      discount: discount,
      total: total,
      paid: paid,
    );
  }

  final int count;
  final double subtotal;
  final double discount;
  final double total;
  final double paid;

  double get remaining => total - paid;
}

class _TotalsLine extends StatelessWidget {
  const _TotalsLine({
    required this.label,
    required this.value,
    this.color,
    this.bold = false,
    this.fontSize = 13,
  });

  final String label;
  final double value;
  final Color? color;
  final bool bold;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final Color ink = color ?? _P.text;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        Text(
          label,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: bold ? FontWeight.bold : FontWeight.w500,
            color: ink,
          ),
        ),
        Text(
          '${_money.format(value)} ج.م',
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: bold ? FontWeight.bold : FontWeight.w600,
            color: ink,
          ),
        ),
      ],
    );
  }
}

/// Arabic plural for the invoice count chip.
String _invoiceCountLabel(int count) {
  if (count == 1) return 'فاتورة واحدة';
  if (count == 2) return 'فاتورتين';
  if (count <= 10) return '$count فواتير';
  return '$count فاتورة';
}

/// Latin digits with thousands separators, like the rest of the app.
final NumberFormat _money = NumberFormat('#,##0.00', 'en');

/// The invoices page palette, kept here so the panel looks like the page it
/// sits on.
class _P {
  static const Color primary = Color(0xFF00897B);
  static const Color primaryDark = Color(0xFF00695C);
  static const Color primaryLight = Color(0xFFE0F2F1);
  static const Color success = Color(0xFF2E7D32);
  static const Color warning = Color(0xFFE65100);
  static const Color danger = Color(0xFFC62828);
  static const Color surface = Colors.white;
  static const Color border = Color(0xFFE0E0E0);
  static const Color text = Color(0xFF1A1A1A);
}
