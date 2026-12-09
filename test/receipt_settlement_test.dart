import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/features/sales/domain/receipt_settlement.dart';

/// The receipt must read from the money that was actually collected. The sale
/// row only keeps the invoice part (paid_amount is capped by a database CHECK),
/// so a settled balance printed as still owed is the bug these cases lock down.
void main() {
  group('ReceiptSettlement', () {
    test('cash sale that also settles an old balance reads as fully paid', () {
      const ReceiptSettlement receipt = ReceiptSettlement(
        previousBalance: 110.49,
        collected: 122.73,
        balancePaid: 110.49,
      );

      expect(receipt.requiredFor(12.24), closeTo(122.73, 0.001));
      expect(receipt.balanceAfter(12.24), closeTo(0, 0.001));
      expect(receipt.hasPreviousBalance, isTrue);
      expect(receipt.hasBalancePayment, isTrue);
      expect(receipt.hasPendingBalance, isFalse);
    });

    test('plain cash sale is unchanged: invoice only, nothing left owed', () {
      const ReceiptSettlement receipt =
          ReceiptSettlement.simple(collected: 12.24);

      expect(receipt.requiredFor(12.24), closeTo(12.24, 0.001));
      expect(receipt.balanceAfter(12.24), closeTo(0, 0.001));
      expect(receipt.hasPreviousBalance, isFalse);
      expect(receipt.hasBalancePayment, isFalse);
    });

    test('credit sale adds the invoice to the old balance', () {
      const ReceiptSettlement receipt = ReceiptSettlement(
        previousBalance: 110.49,
        collected: 0,
        balancePaid: 0,
      );

      expect(receipt.balanceAfter(12.24), closeTo(122.73, 0.001));
      expect(receipt.hasBalancePayment, isFalse);
    });

    test('partial payment leaves the rest on the balance', () {
      const ReceiptSettlement receipt = ReceiptSettlement(
        previousBalance: 50,
        collected: 60,
        balancePaid: 0,
      );

      expect(receipt.requiredFor(100), closeTo(150, 0.001));
      expect(receipt.balanceAfter(100), closeTo(90, 0.001));
    });

    test('paying past the old balance leaves a credit, not a zero floor', () {
      const ReceiptSettlement receipt = ReceiptSettlement(
        previousBalance: 10,
        collected: 20,
        balancePaid: 7.76,
      );

      expect(receipt.balanceAfter(12.24), closeTo(2.24, 0.001));
    });

    test('a customer in credit keeps his credit after a cash sale', () {
      const ReceiptSettlement receipt = ReceiptSettlement(
        previousBalance: -40,
        collected: 0,
        balancePaid: 0,
      );

      expect(receipt.balanceAfter(12.24), closeTo(-27.76, 0.001));
    });

    test('a balance payment still in the queue is flagged', () {
      const ReceiptSettlement receipt = ReceiptSettlement(
        previousBalance: 110.49,
        collected: 122.73,
        balancePaid: 110.49,
        pendingBalance: 110.49,
      );

      expect(receipt.hasPendingBalance, isTrue);
      expect(receipt.balanceAfter(12.24), closeTo(0, 0.001));
    });

    test('rounding dust is not treated as a balance movement', () {
      const ReceiptSettlement receipt = ReceiptSettlement(
        previousBalance: 0.004,
        collected: 12.24,
        balancePaid: 0.003,
      );

      expect(receipt.hasPreviousBalance, isFalse);
      expect(receipt.hasBalancePayment, isFalse);
    });
  });
}
