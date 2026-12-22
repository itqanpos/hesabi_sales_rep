import 'package:flutter/foundation.dart';

@immutable
class SaleSummary {
  final String id;
  final String? invoiceNumber;
  final String? customerId;
  final String customerName;
  final DateTime saleDate;
  final double subtotal;
  final double discount;
  final double total;
  final double paidAmount;
  final String paymentStatus; // 'unpaid' | 'partial' | 'paid'

  /// المطلوب بعد تطبيق أي رصيد سابق على العميل (`sales.total_required`).
  ///
  /// null لما يكون الرد جاي من نسخة قديمة من `get_rep_sales` مش بترجّع العمود
  /// — ساعتها بنرجع لسلوك الإجمالي زي الأول بدل ما نخمّن.
  final double? totalRequired;
  final String status;        // 'confirmed' | 'cancelled'
  final int itemCount;

  const SaleSummary({
    required this.id, this.invoiceNumber, this.customerId,
    required this.customerName, required this.saleDate,
    required this.subtotal, required this.discount, required this.total,
    required this.paidAmount, required this.paymentStatus,
    required this.status, required this.itemCount,
    this.totalRequired,
  });

  factory SaleSummary.fromJson(Map<String, dynamic> j) => SaleSummary(
    id: j['id'] as String,
    invoiceNumber: j['invoice_number'] as String?,
    customerId: j['customer_id'] as String?,
    customerName: j['customer_name'] as String? ?? 'عميل نقدي',
    saleDate: DateTime.parse(j['sale_date'] as String),
    subtotal: (j['subtotal'] as num?)?.toDouble() ?? 0,
    discount: (j['discount'] as num?)?.toDouble() ?? 0,
    total: (j['total'] as num?)?.toDouble() ?? 0,
    paidAmount: (j['paid_amount'] as num?)?.toDouble() ?? 0,
    totalRequired: (j['total_required'] as num?)?.toDouble(),
    paymentStatus: j['payment_status'] as String? ?? 'unpaid',
    status: j['status'] as String? ?? 'confirmed',
    itemCount: (j['item_count'] as num?)?.toInt() ?? 0,
  );

  /// المتبقي الحقيقي على الفاتورة.
  ///
  /// قبل كده كان `total - paidAmount`، وده كان بيوري «متبقي 32.00» على فاتورة
  /// اتغطت بالكامل من رصيد سابق (مدفوع 0.00 والمطلوب 0.00) — لأن المبلغ اللي
  /// غطّاه الرصيد مش موجود في `paid_amount` (تقرير تيست على INV-2026-5375).
  /// دلوقتي الأساس هو `total_required` (نفس اللي شاشة الفاتورة بتحسب منه
  /// «المطلوب»)، ومن غير عمود نرجع للإجمالي.
  double get remaining {
    final double due = totalRequired ?? total;
    final double left = due - paidAmount;
    return left > 0 ? left : 0;
  }

  /// الفاتورة اتغطّت بالكامل — سواء بمدفوع أو برصيد سابق مطبّق.
  bool get isSettled => remaining <= 0.004;

  bool get isPaid => paymentStatus == 'paid' || isSettled;
  bool get isPartial => paymentStatus == 'partial';
  bool get isUnpaid => paymentStatus == 'unpaid';
  bool get isCancelled => status == 'cancelled';
}

@immutable
class SaleItemLine {
  final String id;
  final String productId;
  final String productName;
  final String unitId;
  final String unitName;
  final double quantity;
  final double unitPrice;
  final double lineTotal;

  const SaleItemLine({
    required this.id, required this.productId, required this.productName,
    required this.unitId, required this.unitName,
    required this.quantity, required this.unitPrice, required this.lineTotal,
  });

  factory SaleItemLine.fromJson(Map<String, dynamic> j) => SaleItemLine(
    id: j['id'] as String,
    productId: j['product_id'] as String,
    productName: j['product_name'] as String? ?? 'منتج',
    unitId: j['unit_id'] as String,
    unitName: j['unit_name'] as String? ?? 'قطعة',
    quantity: (j['quantity'] as num).toDouble(),
    unitPrice: (j['unit_price'] as num).toDouble(),
    lineTotal: (j['line_total'] as num).toDouble(),
  );
}

@immutable
class SaleDetail {
  final String id;
  final String? invoiceNumber;
  final String? customerId;
  final String customerName;
  final String? customerPhone;
  final DateTime saleDate;
  final String status;
  final String paymentStatus;
  final double subtotal;
  final double discount;
  final double taxAmount;
  final double total;
  final double paidAmount;
  final String? notes;
  final List<SaleItemLine> items;

  /// The balance figures frozen on the invoice when it was confirmed, written
  /// by the database trigger. Null means this invoice has no snapshot (created
  /// before snapshots existed and not backfilled yet), and the screen must say
  /// the figures are unavailable instead of computing them again: a printed
  /// invoice has to keep showing the same numbers months later.
  final double? previousBalance;
  final double? totalRequired;
  final double? paidAtSale;
  final double? newBalance;
  final DateTime? balanceSnapshotAt;

  const SaleDetail({
    required this.id, this.invoiceNumber, this.customerId,
    required this.customerName, this.customerPhone,
    required this.saleDate, required this.status, required this.paymentStatus,
    required this.subtotal, required this.discount, required this.taxAmount,
    required this.total, required this.paidAmount, this.notes,
    required this.items,
    this.previousBalance, this.totalRequired, this.paidAtSale,
    this.newBalance, this.balanceSnapshotAt,
  });

  bool get hasBalanceSnapshot => balanceSnapshotAt != null;

  factory SaleDetail.fromJson(Map<String, dynamic> j) => SaleDetail(
    id: j['id'] as String,
    invoiceNumber: j['invoice_number'] as String?,
    customerId: j['customer_id'] as String?,
    customerName: j['customer_name'] as String? ?? 'عميل نقدي',
    customerPhone: j['customer_phone'] as String?,
    saleDate: DateTime.parse(j['sale_date'] as String),
    status: j['status'] as String? ?? 'confirmed',
    paymentStatus: j['payment_status'] as String? ?? 'unpaid',
    subtotal: (j['subtotal'] as num?)?.toDouble() ?? 0,
    discount: (j['discount'] as num?)?.toDouble() ?? 0,
    taxAmount: (j['tax_amount'] as num?)?.toDouble() ?? 0,
    total: (j['total'] as num?)?.toDouble() ?? 0,
    paidAmount: (j['paid_amount'] as num?)?.toDouble() ?? 0,
    notes: j['notes'] as String?,
    items: ((j['items'] as List?) ?? [])
        .map((e) => SaleItemLine.fromJson(e as Map<String, dynamic>))
        .toList(),
    previousBalance: (j['previous_balance'] as num?)?.toDouble(),
    totalRequired: (j['total_required'] as num?)?.toDouble(),
    paidAtSale: (j['paid_at_sale'] as num?)?.toDouble(),
    newBalance: (j['new_balance'] as num?)?.toDouble(),
    balanceSnapshotAt: j['balance_snapshot_at'] == null
        ? null
        : DateTime.tryParse(j['balance_snapshot_at'] as String),
  );

  double get remaining => total - paidAmount;
}
