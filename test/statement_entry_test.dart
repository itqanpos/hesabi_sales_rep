// test/statement_entry_test.dart
//
// القاعدة اللي بيتبعها الكشف: المرتجع بينقص رصيد العميل، والمرتجع النقدي
// مبيلمسش الرصيد خالص، وفاتورة البيع بتزوّد بالباقي عليها.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/features/customers/domain/customer_models.dart';

StatementEntry _entry({
  required String type,
  required double amount,
  double? remaining,
  double? paidAmount,
  String? method,
}) {
  return StatementEntry(
    type: type,
    id: 'e-$type',
    date: DateTime(2026, 12, 10, 1, 37),
    amount: amount,
    remaining: remaining,
    paidAmount: paidAmount,
    method: method,
  );
}

void main() {
  group('فاتورة بيع', () {
    test('بتزوّد بالباقي عليها', () {
      expect(
        _entry(type: 'sale', amount: 82.35, remaining: 82.35).balanceEffect,
        82.35,
      );
    });

    test('لو مدفوعة بالكامل تأثيرها صفر', () {
      expect(
        _entry(type: 'sale', amount: 82.35, remaining: 0).balanceEffect,
        0,
      );
    });

    test('من غير remaining بتحسب بالإجمالي لما مفيش مدفوع', () {
      expect(_entry(type: 'sale', amount: 82.35).balanceEffect, 82.35);
    });

    test('من غير remaining بتخصم المدفوع بدل ما تحسب الإجمالي', () {
      // فاتورة 0126 المدفوعة بالكامل: الكشف ما رجّعش remaining، وكانت
      // بتتحسب 85.73 دَين كامل في الرصيد السابق.
      expect(
        _entry(type: 'sale', amount: 85.73, paidAmount: 85.73).balanceEffect,
        0,
      );
      expect(
        _entry(type: 'sale', amount: 82.35, paidAmount: 50).balanceEffect,
        closeTo(32.35, 0.001),
      );
    });
  });

  group('مرتجع', () {
    test('credit_note بمبلغ موجب بينقص الرصيد', () {
      expect(
        _entry(type: 'return', amount: 82.35, method: 'credit_note')
            .balanceEffect,
        -82.35,
      );
    });

    test('نفس المرتجع لو الكشف رجّعه بمبلغ سالب بينقص برضه', () {
      expect(
        _entry(type: 'return', amount: -82.35, method: 'credit_note')
            .balanceEffect,
        -82.35,
      );
    });

    test('من غير طريقة استرداد بيتعامل كـcredit_note', () {
      expect(_entry(type: 'return', amount: 82.35).balanceEffect, -82.35);
    });

    test('المرتجع النقدي مبيلمسش الرصيد', () {
      expect(
        _entry(type: 'return', amount: 82.35, method: 'cash').balanceEffect,
        0,
      );
      expect(
        _entry(type: 'return', amount: -82.35, method: 'cash').balanceEffect,
        0,
      );
    });

    test('نوع sale_return بيتعامل زي return', () {
      expect(
        _entry(type: 'sale_return', amount: 82.35, method: 'credit_note')
            .balanceEffect,
        -82.35,
      );
    });
  });

  group('دفعة', () {
    test('بتنقص الرصيد بمبلغها', () {
      expect(
        _entry(type: 'payment', amount: 118.08).balanceEffect,
        -118.08,
      );
    });
  });

  group('الرصيد السابق على كشف مختلط', () {
    test('فاتورة + دفعة + مرتجع credit_note', () {
      final entries = <StatementEntry>[
        _entry(type: 'sale', amount: 100, remaining: 100),
        _entry(type: 'payment', amount: 40),
        _entry(type: 'return', amount: 10, method: 'credit_note'),
      ];
      final double balance = entries.fold<double>(
        0,
        (double sum, StatementEntry e) => sum + e.balanceEffect,
      );
      expect(balance, 50);
    });

    test('مرتجع نقدي في النص مبيغيّرش الناتج', () {
      final withCash = <StatementEntry>[
        _entry(type: 'sale', amount: 100, remaining: 100),
        _entry(type: 'payment', amount: 40),
        _entry(type: 'return', amount: 25, method: 'cash'),
      ].fold<double>(0, (double s, StatementEntry e) => s + e.balanceEffect);
      expect(withCash, 60);
    });
  });
}
