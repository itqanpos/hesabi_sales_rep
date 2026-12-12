// Manual render harness — NOT named *_test.dart, so the CI test glob never
// picks it up. Renders the delegate invoice PDF with the real builder so the
// footer, the credit line and the totals lines can be eyeballed.
//
//   flutter test test/manual/receipt_preview_manual.dart
//
// Writes /tmp/delegate_invoice_preview.pdf

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:hesabi_sales_rep/features/sales/data/invoice_settings_repository.dart';
import 'package:hesabi_sales_rep/features/sales/domain/sales_models.dart';
import 'package:hesabi_sales_rep/features/sales/presentation/widgets/invoice_pdf_builder.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async => initializeDateFormatting('ar'));

  test('render the delegate invoice PDF', () async {
    final SaleDetail sale = SaleDetail(
      id: 'preview',
      invoiceNumber: 'INV-2026-5322',
      customerName: 'عميل نقدي',
      customerPhone: null,
      saleDate: DateTime(2026, 12, 12, 10, 40),
      status: 'confirmed',
      paymentStatus: 'paid',
      subtotal: 30,
      discount: 0,
      taxAmount: 0,
      total: 30,
      paidAmount: 90,
      items: const <SaleItemLine>[
        SaleItemLine(
          id: 'i1',
          productId: 'p1',
          productName: 'منتج تجريبي',
          unitId: 'u1',
          unitName: 'قطعة',
          quantity: 1,
          unitPrice: 30,
          lineTotal: 30,
        ),
      ],
      previousBalance: 60,
      paidAtSale: 90,
      newBalance: 0,
    );

    final Uint8List bytes = await PdfInvoiceBuilder.build(
      sale: sale,
      companyName: 'مؤسسة النور للتجارة',
      branchName: 'الفرع الرئيسي',
      companyPhone: '01000000000',
      settings: InvoiceSettings.defaults(),
      repName: 'مندوب 1',
      previousBalance: 60,
      newBalance: 0,
    );
    File('/tmp/delegate_invoice_preview.pdf').writeAsBytesSync(bytes);
    // ignore: avoid_print
    print('wrote /tmp/delegate_invoice_preview.pdf (${bytes.length} bytes)');
  });
}
