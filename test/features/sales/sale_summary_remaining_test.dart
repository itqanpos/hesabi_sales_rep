import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/features/sales/domain/sales_models.dart';

/// الفاتورة اللي اتغطت من رصيد سابق: مدفوع 0.00 والمطلوب 0.00 — السجل كان
/// بيقول «آجلة» و«متبقي 32.00» لأن المتبقي كان `total - paid`.
SaleSummary _summary({
  required double total,
  required double paid,
  double? totalRequired,
  String paymentStatus = 'unpaid',
}) =>
    SaleSummary(
      id: 's1',
      customerName: 'عميل',
      saleDate: DateTime(2026, 12, 21),
      subtotal: total,
      discount: 0,
      total: total,
      paidAmount: paid,
      paymentStatus: paymentStatus,
      status: 'confirmed',
      itemCount: 1,
      totalRequired: totalRequired,
    );

void main() {
  test('رصيد سابق غطّى الفاتورة: المتبقي صفر والشارة مسدد', () {
    final SaleSummary s =
        _summary(total: 32, paid: 0, totalRequired: 0);
    expect(s.remaining, 0);
    expect(s.isSettled, isTrue);
    expect(s.isPaid, isTrue);
  });

  test('فاتورة آجلة فعلاً: المتبقي كامل', () {
    final SaleSummary s =
        _summary(total: 32, paid: 0, totalRequired: 32);
    expect(s.remaining, 32);
    expect(s.isSettled, isFalse);
  });

  test('دفع جزئي: المتبقي فرق المطلوب', () {
    final SaleSummary s =
        _summary(total: 32, paid: 10, totalRequired: 32, paymentStatus: 'partial');
    expect(s.remaining, 22);
    expect(s.isSettled, isFalse);
  });

  test('من غير عمود total_required (نسخة سيرفر قديمة): يرجع للإجمالي', () {
    final SaleSummary s = _summary(total: 32, paid: 32);
    expect(s.remaining, 0);
    expect(s.isSettled, isTrue);
  });
}
