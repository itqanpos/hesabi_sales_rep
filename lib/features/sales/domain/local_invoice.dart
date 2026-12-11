import 'sales_models.dart';

/// فاتورة اتعملت على الجهاز.
///
/// بتتحفظ لحظة البيع — سواء البيعة وصلت للسيرفر على طول أو استنت في الطابور.
/// وجودها على الجهاز هو اللي بيخلي المندوب يقدر يعيد طباعتها وهو مش على
/// النت، ولما تزامن يعرف رقمها الرسمي بدل المرجع المحلي.
class LocalInvoice {
  const LocalInvoice({
    required this.clientUuid,
    required this.companyId,
    required this.localRef,
    required this.createdAt,
    required this.customerName,
    required this.subtotal,
    required this.discount,
    required this.total,
    required this.paidAmount,
    required this.paymentStatus,
    required this.items,
    this.customerId,
    this.customerPhone,
    this.isPending = true,
    this.saleId,
    this.invoiceNumber,
    this.syncedAt,
  });

  /// الـclient_uuid اللي البيعة اتولدت بيه. مفتاح الربط بين الفاتورة على
  /// الجهاز والبيعة على السيرفر.
  final String clientUuid;
  final String companyId;

  /// المرجع اللي بيتطبع والبيعة لسه ما اتزامنتش (مثال: م-12).
  final String localRef;
  final DateTime createdAt;

  final String? customerId;
  final String customerName;
  final String? customerPhone;

  final double subtotal;
  final double discount;
  final double total;
  final double paidAmount;

  /// 'paid' | 'partial' | 'unpaid'
  final String paymentStatus;

  final List<SaleItemLine> items;

  /// لسه في الطابور ومستنية النت.
  final bool isPending;

  /// معرّف البيعة على السيرفر بعد المزامنة.
  final String? saleId;

  /// الرقم الرسمي اللي السيرفر أداه للفاتورة بعد المزامنة.
  final String? invoiceNumber;

  final DateTime? syncedAt;

  bool get isSynced => !isPending;

  /// اللي بيتطبع على الورق: الرقم الرسمي لو اتعرف، وإلا المرجع المحلي.
  String get printedNumber => invoiceNumber ?? localRef;

  /// الفاتورة بشكلها اللي الطابعة بتفهمه.
  SaleDetail toDetail() => SaleDetail(
        id: saleId ?? clientUuid,
        invoiceNumber: printedNumber,
        customerId: customerId,
        customerName: customerName,
        customerPhone: customerPhone,
        saleDate: createdAt,
        status: isPending ? 'pending_sync' : 'confirmed',
        paymentStatus: paymentStatus,
        subtotal: subtotal,
        discount: discount,
        taxAmount: 0,
        total: total,
        paidAmount: paidAmount,
        items: items,
      );

  /// بيبني الفاتورة المحلية من نفس التفاصيل اللي الكاشير شافها على الشاشة،
  /// عشان الورق والشاشة ما يختلفوش.
  factory LocalInvoice.fromDetail(
    SaleDetail detail, {
    required String companyId,
    required String localRef,
    required bool isPending,
    String? saleId,
    String? invoiceNumber,
    DateTime? syncedAt,
  }) =>
      LocalInvoice(
        clientUuid: detail.id,
        companyId: companyId,
        localRef: localRef,
        createdAt: detail.saleDate,
        customerId: detail.customerId,
        customerName: detail.customerName,
        customerPhone: detail.customerPhone,
        subtotal: detail.subtotal,
        discount: detail.discount,
        total: detail.total,
        paidAmount: detail.paidAmount,
        paymentStatus: detail.paymentStatus,
        items: detail.items,
        isPending: isPending,
        saleId: saleId,
        invoiceNumber: invoiceNumber,
        syncedAt: syncedAt,
      );

  LocalInvoice copyWith({
    bool? isPending,
    String? saleId,
    String? invoiceNumber,
    DateTime? syncedAt,
  }) =>
      LocalInvoice(
        clientUuid: clientUuid,
        companyId: companyId,
        localRef: localRef,
        createdAt: createdAt,
        customerId: customerId,
        customerName: customerName,
        customerPhone: customerPhone,
        subtotal: subtotal,
        discount: discount,
        total: total,
        paidAmount: paidAmount,
        paymentStatus: paymentStatus,
        items: items,
        isPending: isPending ?? this.isPending,
        saleId: saleId ?? this.saleId,
        invoiceNumber: invoiceNumber ?? this.invoiceNumber,
        syncedAt: syncedAt ?? this.syncedAt,
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'client_uuid': clientUuid,
        'company_id': companyId,
        'local_ref': localRef,
        'created_at': createdAt.toIso8601String(),
        'customer_id': customerId,
        'customer_name': customerName,
        'customer_phone': customerPhone,
        'subtotal': subtotal,
        'discount': discount,
        'total': total,
        'paid_amount': paidAmount,
        'payment_status': paymentStatus,
        'items': <Map<String, Object?>>[
          for (final SaleItemLine line in items)
            <String, Object?>{
              'id': line.id,
              'product_id': line.productId,
              'product_name': line.productName,
              'unit_id': line.unitId,
              'unit_name': line.unitName,
              'quantity': line.quantity,
              'unit_price': line.unitPrice,
              'line_total': line.lineTotal,
            },
        ],
        'is_pending': isPending,
        'sale_id': saleId,
        'invoice_number': invoiceNumber,
        'synced_at': syncedAt?.toIso8601String(),
      };

  factory LocalInvoice.fromJson(Map<String, dynamic> j) => LocalInvoice(
        clientUuid: j['client_uuid'] as String,
        companyId: j['company_id'] as String,
        localRef: j['local_ref'] as String? ?? '',
        createdAt:
            DateTime.tryParse(j['created_at'] as String? ?? '') ?? DateTime.now(),
        customerId: j['customer_id'] as String?,
        customerName: j['customer_name'] as String? ?? 'عميل نقدي',
        customerPhone: j['customer_phone'] as String?,
        subtotal: (j['subtotal'] as num?)?.toDouble() ?? 0,
        discount: (j['discount'] as num?)?.toDouble() ?? 0,
        total: (j['total'] as num?)?.toDouble() ?? 0,
        paidAmount: (j['paid_amount'] as num?)?.toDouble() ?? 0,
        paymentStatus: j['payment_status'] as String? ?? 'unpaid',
        items: <SaleItemLine>[
          for (final Object? raw in (j['items'] as List? ?? const <Object?>[]))
            if (raw is Map)
              SaleItemLine(
                id: raw['id'] as String? ?? '',
                productId: raw['product_id'] as String? ?? '',
                productName: raw['product_name'] as String? ?? 'منتج',
                unitId: raw['unit_id'] as String? ?? '',
                unitName: raw['unit_name'] as String? ?? 'قطعة',
                quantity: (raw['quantity'] as num?)?.toDouble() ?? 0,
                unitPrice: (raw['unit_price'] as num?)?.toDouble() ?? 0,
                lineTotal: (raw['line_total'] as num?)?.toDouble() ?? 0,
              ),
        ],
        isPending: j['is_pending'] as bool? ?? true,
        saleId: j['sale_id'] as String?,
        invoiceNumber: j['invoice_number'] as String?,
        syncedAt: DateTime.tryParse(j['synced_at'] as String? ?? ''),
      );
}
