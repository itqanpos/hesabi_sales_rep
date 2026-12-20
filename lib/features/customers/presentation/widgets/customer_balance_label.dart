import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';

/// A customer balance as a person reads it: which way it points, then the
/// signed number.
///
/// `customers.balance` is signed — positive = the customer owes the shop,
/// negative = the shop owes the customer — and every screen that shows it uses
/// this label so the same number never reads two ways:
///
///   عليه + 250.00   (red)   he owes us
///   له − 40.00      (green) he is in credit
///   مسدَّد          (grey)  nothing owed either way
class CustomerBalanceLabel extends StatelessWidget {
  const CustomerBalanceLabel({
    required this.balance,
    this.fontSize = 15,
    this.showWord = true,
    this.withCurrency = true,
    super.key,
  });

  /// Signed balance: positive = owes the shop, negative = in credit.
  final double balance;
  final double fontSize;
  final bool showWord;
  final bool withCurrency;

  static bool isDebit(double balance) => balance > 0.005;
  static bool isCredit(double balance) => balance < -0.005;

  static String wordOf(double balance) {
    if (isDebit(balance)) return 'عليه';
    if (isCredit(balance)) return 'له';
    return 'مسدَّد';
  }

  /// Thousands grouped the same way Hesaby groups them (`1,250.75`), so the
  /// two apps read alike.
  static final NumberFormat _amount = NumberFormat('#,##0.00', 'en_US');

  /// `+ 250.00` / `− 40.00` / `0.00` — the sign is part of the number.
  static String amountOf(double balance) {
    final String magnitude = _amount.format(balance.abs());
    if (isDebit(balance)) return '+ $magnitude';
    if (isCredit(balance)) return '− $magnitude';
    return '0.00';
  }

  static String textOf(double balance, {bool withCurrency = true}) {
    if (!isDebit(balance) && !isCredit(balance)) return 'مسدَّد';
    final String amount = amountOf(balance);
    return withCurrency
        ? '${wordOf(balance)} $amount ج.م'
        : '${wordOf(balance)} $amount';
  }

  static Color colorOf(double balance) {
    if (isDebit(balance)) return AppColors.danger;
    if (isCredit(balance)) return AppColors.success;
    return AppColors.textSecondary;
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      showWord
          ? textOf(balance, withCurrency: withCurrency)
          : amountOf(balance),
      style: TextStyle(
        fontSize: fontSize,
        fontWeight: FontWeight.w800,
        color: colorOf(balance),
      ),
    );
  }
}
