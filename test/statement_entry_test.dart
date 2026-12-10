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
  String? status,
  String id = 'e',
  DateTime? date,
}) {
  return StatementEntry(
    type: type,
    id: id,
    date: date ?? DateTime(2026, 12, 10, 1, 37),
    amount: amount,
    remaining: remaining,
    paidAmount: paidAmount,
    method: method,
    status: status,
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

  group('فاتورة ملغاة', () {
    test('تأثيرها صفر مهما كان الباقي عليها', () {
      expect(
        _entry(type: 'sale', amount: 85.73, remaining: 85.73, status: 'cancelled')
            .balanceEffect,
        0,
      );
    });

    test('المؤكدة بتتحسب عادي', () {
      expect(
        _entry(type: 'sale', amount: 85.73, remaining: 85.73, status: 'confirmed')
            .balanceEffect,
        85.73,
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

  group('previousBalanceFrom', () {
    final DateTime invoiceAt = DateTime.utc(2026, 12, 10, 8, 37);

    test('بيستبعد المستند نفسه بالـid', () {
      final entries = <StatementEntry>[
        _entry(type: 'sale', amount: 82.35, remaining: 0, id: 'sale-0127', date: invoiceAt),
      ];
      expect(previousBalanceFrom(entries, before: invoiceAt, excludeId: 'sale-0127'), 0);
    });

    test('سطر بنفس توقيت الفاتورة مايتحسبش', () {
      final entries = <StatementEntry>[
        _entry(type: 'sale', amount: 82.35, remaining: 82.35, date: invoiceAt),
      ];
      expect(previousBalanceFrom(entries, before: invoiceAt), 0);
    });

    test('سطر بعده مايتحسبش', () {
      final entries = <StatementEntry>[
        _entry(type: 'sale', amount: 50, remaining: 50,
            date: invoiceAt.add(const Duration(hours: 2))),
      ];
      expect(previousBalanceFrom(entries, before: invoiceAt), 0);
    });

    test('فاتورة 0127: الرصيد السابق يطلع 0.00', () {
      // 0125 متبقي 32.35، دفعة نقدية 32.35، 0126 متبقي 0.00، والفاتورة
      // نفسها متبقى 0.00 — نفس حركات الكشف الحقيقية.
      final entries = <StatementEntry>[
        _entry(type: 'sale', amount: 82.35, remaining: 32.35, paidAmount: 50,
            id: 'sale-0125', date: DateTime.utc(2026, 12, 10, 7, 46)),
        _entry(type: 'payment', amount: 32.35, method: 'cash',
            id: 'pay-1', date: DateTime.utc(2026, 12, 10, 7, 47)),
        _entry(type: 'sale', amount: 85.73, remaining: 0, paidAmount: 85.73,
            id: 'sale-0126', date: DateTime.utc(2026, 12, 10, 7, 47)),
        _entry(type: 'sale', amount: 82.35, remaining: 0, paidAmount: 82.35,
            id: 'sale-0127', date: invoiceAt),
      ];
      expect(
        previousBalanceFrom(entries, before: invoiceAt, excludeId: 'sale-0127'),
        0,
      );
    });

    test('الفاتورة المدفوعة اللي ملهاش remaining مابتزيدش الرصيد', () {
      final entries = <StatementEntry>[
        _entry(type: 'sale', amount: 85.73, paidAmount: 85.73,
            id: 'sale-0126', date: DateTime.utc(2026, 12, 10, 7, 47)),
      ];
      expect(previousBalanceFrom(entries, before: invoiceAt), 0);
    });

    test('السالب والموجب بيتجمعوا صح مع مرتجع credit_note', () {
      final entries = <StatementEntry>[
        _entry(type: 'sale', amount: 100, remaining: 100,
            id: 'a', date: DateTime.utc(2026, 12, 9)),
        _entry(type: 'payment', amount: 40, id: 'b', date: DateTime.utc(2026, 12, 9)),
        _entry(type: 'return', amount: 10, method: 'credit_note',
            id: 'c', date: DateTime.utc(2026, 12, 9)),
      ];
      expect(previousBalanceFrom(entries, before: invoiceAt), 50);
    });
  });
}
