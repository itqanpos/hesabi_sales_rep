// lib/features/sales/presentation/widgets/invoice_totals_card.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../pos/domain/pos_models.dart' show PaymentEntry;
import '../../domain/sales_models.dart';

/// The invoice's own totals, in the same rows and order as the printed
/// invoice: إجمالي الفاتورة، طريقة الدفع، المدفوع، المتبقي.
///
/// The customer's previous balance is deliberately not shown here. The ledger
/// the app can read (`get_customer_statement`) does not agree with the stored
/// customer balance on returns, so a previous-balance row would print a debt
/// the customer may not owe. Until that figure has a source the app can trust,
/// the card shows only what this invoice itself says.
class InvoiceTotalsCard extends StatelessWidget {
  const InvoiceTotalsCard({
    super.key,
    required this.sale,
    this.payments,
  });

  final SaleDetail sale;

  /// The invoice's own payment rows. Null when they could not be read, in
  /// which case the method row is left out instead of guessing «آجل».
  final List<PaymentEntry>? payments;

  @override
  Widget build(BuildContext context) {
    final double collected = _collected;
    final double remaining = sale.total - collected;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _P.surface,
        border: Border.all(color: _P.border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          border: Border.all(color: _P.border),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _row(
              'إجمالي الفاتورة',
              sale.total,
              emphasized: true,
              color: _P.primaryDark,
            ),

            if (payments != null) ...<Widget>[
              _divider(),
              ..._paymentRows(),
            ],

            _divider(),
            _row('المدفوع', collected, emphasized: true, color: _P.success),

            // Only what is still owed on this invoice. A payment larger than
            // the invoice settled an old balance; that money belongs to a
            // balance this card does not show, so there is nothing to label.
            if (remaining > 0.005) ...<Widget>[
              _divider(),
              _row(
                'المتبقي',
                remaining,
                emphasized: true,
                color: _P.danger,
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// What the customer handed over for this invoice. The sale row's
  /// `paid_amount` is capped at the invoice total, so the payment rows are the
  /// better source when they could be read.
  double get _collected {
    final List<PaymentEntry>? rows = payments;
    if (rows == null || rows.isEmpty) return sale.paidAmount;
    return rows.fold<double>(0, (double sum, PaymentEntry p) => sum + p.amount);
  }

  List<Widget> _paymentRows() {
    final List<PaymentEntry>? rows = payments;
    if (rows == null) {
      // Could not read them: say nothing rather than print «آجل» on an
      // invoice that was paid.
      return <Widget>[];
    }
    if (rows.isEmpty) {
      return <Widget>[_row('طريقة الدفع', null, text: 'آجل')];
    }
    if (rows.length == 1) {
      return <Widget>[
        _row('طريقة الدفع', null, text: PaymentEntry.label(rows.first.method)),
      ];
    }
    return <Widget>[
      for (final PaymentEntry p in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: _row(PaymentEntry.label(p.method), p.amount),
        ),
    ];
  }

  Widget _divider() =>
      const Divider(height: 16, thickness: 1, color: _P.border);

  Widget _row(
    String label,
    double? value, {
    String? text,
    Color? color,
    bool emphasized = false,
  }) {
    final Color ink = color ?? _P.text;
    final TextStyle style = TextStyle(
      fontSize: emphasized ? 15 : 13,
      fontWeight: emphasized ? FontWeight.bold : FontWeight.w500,
      color: ink,
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        Expanded(child: Text(label, style: style)),
        Text(text ?? '${_money.format(value ?? 0)} ج.م', style: style),
      ],
    );
  }
}

final NumberFormat _money = NumberFormat('#,##0.00', 'en');

class _P {
  static const Color primaryDark = Color(0xFF00695C);
  static const Color success = Color(0xFF2E7D32);
  static const Color danger = Color(0xFFC62828);
  static const Color surface = Colors.white;
  static const Color border = Color(0xFFE0E0E0);
  static const Color text = Color(0xFF1A1A1A);
}
