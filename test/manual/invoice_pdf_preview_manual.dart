// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
//   flutter test test/manual/invoice_pdf_preview_manual.dart
//
// Draws the PDF invoice (PdfInvoiceBuilder) for the same cases as the thermal
// one, so the two papers can be compared side by side. Output: /tmp/receipts.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart'
    show PaymentEntry;
import 'package:hesabi_sales_rep/features/sales/data/invoice_settings_repository.dart';
import 'package:hesabi_sales_rep/features/sales/domain/receipt_settlement.dart';
import 'package:hesabi_sales_rep/features/sales/domain/sales_models.dart';
import 'package:hesabi_sales_rep/features/sales/presentation/widgets/invoice_pdf_builder.dart';

const String _out = '/tmp/receipts';

InvoiceSettings _settings({String paperWidth = '80mm'}) => InvoiceSettings(
      paperWidth: paperWidth,
      fontScale: 1.0,
      fontWeight: 'normal',
      receiptFooter: 'شكرا لتعاملكم معنا',
      showCurrencySymbol: false,
      showQrOnPrint: false,
      showTaxNumberOnPrint: false,
      showCommercialRegisterOnPrint: false,
      printDirectEnabled: true,
    );

SaleDetail _invoice0132() => SaleDetail(
      id: 'sale-0132',
      invoiceNumber: 'INV-2026-0132',
      customerId: 'c-youssef',
      customerName: 'يوسف معاطي',
      customerPhone: null,
      saleDate: DateTime(2026, 12, 11, 10, 32),
      status: 'confirmed',
      paymentStatus: 'unpaid',
      subtotal: 243.68,
      discount: 0,
      taxAmount: 0,
      total: 243.68,
      paidAmount: 0,
      items: <SaleItemLine>[
        SaleItemLine(
          id: 'l1',
          productId: 'p1',
          productName: 'أرز بسمتي - 2',
          unitId: 'u1',
          unitName: 'كجم',
          quantity: 1,
          unitPrice: 78.98,
          lineTotal: 78.98,
        ),
        SaleItemLine(
          id: 'l2',
          productId: 'p2',
          productName: 'أرز بسمتي - 2',
          unitId: 'u2',
          unitName: 'لتر',
          quantity: 2,
          unitPrice: 82.35,
          lineTotal: 164.70,
        ),
      ],
      previousBalance: 17.96,
      totalRequired: 261.64,
      paidAtSale: 0,
      newBalance: 261.64,
      balanceSnapshotAt: DateTime(2026, 12, 11, 10, 32),
    );

SaleDetail _cashSale() => SaleDetail(
      id: 'sale-cash',
      invoiceNumber: 'INV-2026-0133',
      customerId: null,
      customerName: 'عميل نقدي',
      customerPhone: null,
      saleDate: DateTime(2026, 12, 11, 10, 45),
      status: 'confirmed',
      paymentStatus: 'paid',
      subtotal: 82.35,
      discount: 0,
      taxAmount: 0,
      total: 82.35,
      paidAmount: 82.35,
      items: <SaleItemLine>[
        SaleItemLine(
          id: 'l3',
          productId: 'p2',
          productName: 'أرز بسمتي - 2',
          unitId: 'u2',
          unitName: 'لتر',
          quantity: 1,
          unitPrice: 82.35,
          lineTotal: 82.35,
        ),
      ],
      previousBalance: 0,
      totalRequired: 82.35,
      paidAtSale: 82.35,
      newBalance: 0,
      balanceSnapshotAt: DateTime(2026, 12, 11, 10, 45),
    );

SaleDetail _settledSale() => SaleDetail(
      id: 'sale-0127',
      invoiceNumber: 'INV-2026-0127',
      customerId: 'c-1',
      customerName: 'يوسف معاطي',
      customerPhone: null,
      saleDate: DateTime(2026, 12, 10, 13, 12),
      status: 'confirmed',
      paymentStatus: 'paid',
      subtotal: 12.24,
      discount: 0,
      taxAmount: 0,
      total: 12.24,
      paidAmount: 12.24,
      items: <SaleItemLine>[
        SaleItemLine(
          id: 'l4',
          productId: 'p4',
          productName: 'شاي العروسة 250 جم',
          unitId: 'u4',
          unitName: 'قطعة',
          quantity: 1,
          unitPrice: 12.24,
          lineTotal: 12.24,
        ),
      ],
      previousBalance: 110.49,
      totalRequired: 122.73,
      paidAtSale: 122.73,
      newBalance: 0,
      balanceSnapshotAt: DateTime(2026, 12, 10, 13, 12),
    );

Future<void> _write(
  String name, {
  required SaleDetail sale,
  required ReceiptSettlement settlement,
  List<PaymentEntry>? payments,
  String paperWidth = '80mm',
}) async {
  final Uint8List bytes = await PdfInvoiceBuilder.build(
    sale: sale,
    companyName: 'شركة محمد',
    branchName: 'الفرع الرئيسي',
    companyPhone: '01531884455',
    settings: _settings(paperWidth: paperWidth),
    repName: 'علي',
    settlement: settlement,
    payments: payments,
  );
  File('$_out/$name.pdf')
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(bytes);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('renders the PDF invoice cases to /tmp/receipts', () async {
    await _write(
      'pdf_80mm_inv0132_credit',
      sale: _invoice0132(),
      settlement: const ReceiptSettlement(
        previousBalance: 17.96,
        collected: 0,
        balancePaid: 0,
      ),
      payments: const <PaymentEntry>[],
    );

    await _write(
      'pdf_80mm_cash',
      sale: _cashSale(),
      settlement: const ReceiptSettlement.simple(collected: 82.35),
      payments: const <PaymentEntry>[
        PaymentEntry(method: 'cash', amount: 82.35),
      ],
    );

    await _write(
      'pdf_80mm_settled_balance',
      sale: _settledSale(),
      settlement: const ReceiptSettlement(
        previousBalance: 110.49,
        collected: 122.73,
        balancePaid: 110.49,
      ),
      payments: const <PaymentEntry>[
        PaymentEntry(method: 'cash', amount: 122.73),
      ],
    );

    await _write(
      'pdf_58mm_inv0132_credit',
      sale: _invoice0132(),
      settlement: const ReceiptSettlement(
        previousBalance: 17.96,
        collected: 0,
        balancePaid: 0,
      ),
      payments: const <PaymentEntry>[],
      paperWidth: '58mm',
    );

    for (final String name in <String>[
      'pdf_80mm_inv0132_credit',
      'pdf_80mm_cash',
      'pdf_80mm_settled_balance',
      'pdf_58mm_inv0132_credit',
    ]) {
      expect(File('$_out/$name.pdf').existsSync(), isTrue, reason: name);
    }
  });
}
