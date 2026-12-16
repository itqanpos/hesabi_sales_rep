// lib/features/sales/presentation/widgets/invoice_totals_card.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../pos/domain/pos_models.dart' show PaymentEntry;
import '../../domain/sales_models.dart';

/// The invoice's totals, in the same rows and the same order as the printed
/// invoice, because the rep holds the paper next to the phone.
///
/// المجموع الفرعي → خصم → ضريبة → إجمالي الفاتورة → الرصيد السابق → المطلوب
/// → طريقة الدفع → المدفوع → الرصيد الجديد.
///
/// المجموع الفرعي هو مجموع البنود **قبل** الخصم والضريبة (زي ما القاعدة
/// بتخزّنه)، والخصم والضريبة بيظهروا بس لما يكونوا أكبر من صفر.
///
/// Every balance figure comes from the snapshot frozen on the invoice when it
/// was confirmed, never from the customer's current ledger: an invoice printed
/// today has to show what it showed the day it was made. An invoice with no
/// snapshot says so and shows only its own numbers.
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
    final bool hasCustomer = sale.customerId != null;
    final bool hasSnapshot = sale.hasBalanceSnapshot;
    final double previous = sale.previousBalance ?? 0;
    final bool hasPrevious = hasSnapshot && previous.abs() > 0.005;

    // المطلوب: الفاتورة + الرصيد القديم. الرصيد الجديد: المطلوب ناقص اللي
    // اتقبض — الأرقام دي متجمّدة على الفاتورة وقت تأكيدها.
    final double required = sale.totalRequired ?? (sale.total + previous);
    final double collected = sale.paidAtSale ?? _collected;
    final double newBalance = sale.newBalance ?? (required - collected);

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
            _row('المجموع الفرعي', sale.subtotal),

            // من غير السطرين دول، إجمالي الفاتورة بيبقى أقل من مجموع البنود
            // من غير أي تفسير — العميل بيشوف 64 في البند و59 في الإجمالي.
            if (sale.discount.abs() > 0.005) ...<Widget>[
              _divider(),
              _row('خصم', -sale.discount),
            ],

            if (sale.taxAmount.abs() > 0.005) ...<Widget>[
              _divider(),
              _row('ضريبة', sale.taxAmount),
            ],

            _divider(),
            _row('إجمالي الفاتورة', sale.total),

            if (hasPrevious) ...<Widget>[
              _divider(),
              _row(
                'الرصيد السابق',
                previous.abs(),
                color: previous > 0 ? _P.danger : _P.success,
              ),
            ],

            // «المطلوب» only exists once there is an old balance to add. With
            // no old balance it would just repeat إجمالي الفاتورة on the line
            // above, which reads like a bug.
            if (hasPrevious) ...<Widget>[
              _divider(),
              _row(
                'المطلوب',
                required,
                emphasized: true,
                color: _P.primaryDark,
              ),
            ],

            _divider(),
            ..._paymentRows(),

            _divider(),
            _row('المدفوع', collected, emphasized: true, color: _P.success),

            if (hasSnapshot) ...<Widget>[
              _divider(),
              _row(
                newBalance < -0.005
                    ? 'الرصيد الجديد (له عندنا)'
                    : (newBalance > 0.005
                        ? 'الرصيد الجديد على العميل'
                        : 'الرصيد الجديد'),
                newBalance.abs(),
                emphasized: true,
                color: newBalance > 0.005 ? _P.danger : _P.success,
              ),
            ],

            if (hasCustomer && !hasSnapshot) ...<Widget>[
              const SizedBox(height: 8),
              const Text(
                'أرقام الرصيد مش محفوظة للفاتورة دي، فالمعروض أرقام الفاتورة لوحدها.',
                style: TextStyle(
                  fontSize: 10.5,
                  color: _P.warning,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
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
  static const Color warning = Color(0xFFE65100);
  static const Color danger = Color(0xFFC62828);
  static const Color surface = Colors.white;
  static const Color border = Color(0xFFE0E0E0);
  static const Color text = Color(0xFF1A1A1A);
}
