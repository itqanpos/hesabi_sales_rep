/// What the customer actually handed over for one sale, and how that money
/// splits between the invoice and any balance he already owed.
///
/// The sale row keeps `paid_amount` capped at the invoice total: the database
/// has a CHECK that forbids a higher value, so the part that settles an old
/// balance travels as a separate customer payment. A receipt built from
/// `paid_amount` alone therefore prints a settled balance as if it were still
/// owed, which is exactly what the customer reads on the paper.
class ReceiptSettlement {
  const ReceiptSettlement({
    required this.previousBalance,
    required this.collected,
    required this.balancePaid,
    this.pendingBalance = 0,
  });

  /// A sale that carries no balance movement: the receipt shows what the
  /// invoice says and nothing else.
  const ReceiptSettlement.simple({required this.collected})
      : previousBalance = 0,
        balancePaid = 0,
        pendingBalance = 0;

  /// The customer's balance before this sale (0 for a cash customer).
  final double previousBalance;

  /// Every pound collected in this operation: the invoice part plus the part
  /// that went against the old balance.
  final double collected;

  /// The part of [collected] that went to the old balance instead of the
  /// invoice.
  final double balancePaid;

  /// The part of [balancePaid] the server has not accepted yet, so it is not
  /// on the customer's account until the app sends it.
  final double pendingBalance;

  bool get hasPreviousBalance => previousBalance.abs() > 0.005;

  bool get hasBalancePayment => balancePaid.abs() > 0.005;

  bool get hasPendingBalance => pendingBalance > 0.005;

  /// What this sale asks for: the invoice plus the old balance.
  double requiredFor(double saleTotal) => previousBalance + saleTotal;

  /// What the customer is left owing: what he owed, plus this invoice, minus
  /// everything he paid.
  double balanceAfter(double saleTotal) =>
      previousBalance + saleTotal - collected;
}
