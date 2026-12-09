// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
//   flutter test test/manual/receipt_render_manual.dart
//
// Builds the shipped receipt (PdfInvoiceBuilder) for the cases that matter and
// writes each PDF to /tmp/receipts/, so the paper can be looked at before the
// change ships. The build workflows download Cairo into assets/fonts/ at build
// time, so put it there before running this:
//
//   cp /tmp/h/assets/fonts/Cairo-*.ttf assets/fonts/

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:hesabi_sales_rep/features/sales/data/invoice_settings_repository.dart';
import 'package:hesabi_sales_rep/features/sales/domain/receipt_settlement.dart';
import 'package:hesabi_sales_rep/features/sales/domain/sales_models.dart';
import 'package:hesabi_sales_rep/features/sales/presentation/widgets/invoice_pdf_builder.dart';
import 'package:hesabi_sales_rep/features/sales/presentation/widgets/receipt_raster.dart';

const String _out = '/tmp/receipts';

InvoiceSettings _settings() => const InvoiceSettings(
      paperWidth: '80mm',
      fontScale: 1.0,
      fontWeight: 'normal',
      receiptFooter: 'شكرا لتعاملكم معنا',
      showCurrencySymbol: true,
      showQrOnPrint: false,
      showTaxNumberOnPrint: false,
      showCommercialRegisterOnPrint: false,
      printDirectEnabled: false,
    );

SaleDetail _sale({
  required double total,
  required double paidAmount,
  double quantity = 1,
  String product = 'اندومي - 1 كجم',
  String? invoiceNumber = 'INV-2026-0117',
  String customer = 'يوسف معاطي',
}) {
  final double unitPrice = total / quantity;
  return SaleDetail(
    id: 'sale-1',
    invoiceNumber: invoiceNumber,
    customerId: 'c-1',
    customerName: customer,
    customerPhone: '01212133580',
    saleDate: DateTime(2026, 12, 9, 13, 24),
    status: 'confirmed',
    paymentStatus: paidAmount >= total ? 'paid' : 'partial',
    subtotal: total,
    discount: 0,
    taxAmount: 0,
    total: total,
    paidAmount: paidAmount,
    items: <SaleItemLine>[
      SaleItemLine(
        id: 'l1',
        productId: 'p1',
        productName: product,
        unitId: 'u1',
        unitName: 'كيلوجرام',
        quantity: quantity,
        unitPrice: unitPrice,
        lineTotal: total,
      ),
    ],
  );
}

Future<void> _write(String name, SaleDetail sale, ReceiptSettlement settlement) async {
  final Uint8List bytes = await PdfInvoiceBuilder.build(
    sale: sale,
    companyName: 'شركة اختبار — Instinct',
    branchName: 'الفرع الرئيسي',
    companyPhone: '01000000000',
    settings: _settings(),
    repName: 'محمد السنباطي',
    settlement: settlement,
  );
  final File file = File('$_out/$name.pdf');
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(bytes);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('renders the receipt cases to /tmp/receipts', () async {
    await initializeDateFormatting('ar');
    // 1) نقد مع رصيد سابق — الحالة اللي محمد بلّغ عنها: المفروض مدفوع 122.73
    //    وسداد رصيد سابق 110.49 والرصيد الجديد صفر.
    await _write(
      '01_cash_with_previous_balance',
      _sale(total: 12.24, paidAmount: 12.24),
      const ReceiptSettlement(
        previousBalance: 110.49,
        collected: 122.73,
        balancePaid: 110.49,
      ),
    );

    // 2) نقد عادي بدون رصيد — لازم تفضل زي ما هي بالظبط.
    await _write(
      '02_cash_plain',
      _sale(total: 12.24, paidAmount: 12.24, customer: 'عميل نقدي'),
      const ReceiptSettlement.simple(collected: 12.24),
    );

    // 3) آجل — مدفوع صفر والرصيد الجديد = السابق + الفاتورة.
    await _write(
      '03_credit',
      _sale(total: 12.24, paidAmount: 0),
      const ReceiptSettlement(
        previousBalance: 110.49,
        collected: 0,
        balancePaid: 0,
      ),
    );

    // 4) دفع جزئي — الباقي على الرصيد.
    await _write(
      '04_partial',
      _sale(total: 100, paidAmount: 60, quantity: 2),
      const ReceiptSettlement(
        previousBalance: 50,
        collected: 60,
        balancePaid: 0,
      ),
    );

    // 5) نفس الحالة الأولى لكن دفعة الرصيد لسه في الطابور.
    await _write(
      '05_balance_payment_pending',
      _sale(total: 12.24, paidAmount: 12.24),
      const ReceiptSettlement(
        previousBalance: 110.49,
        collected: 122.73,
        balancePaid: 110.49,
        pendingBalance: 110.49,
      ),
    );

    for (final String name in <String>[
      '01_cash_with_previous_balance',
      '02_cash_plain',
      '03_credit',
      '04_partial',
      '05_balance_payment_pending',
    ]) {
      expect(File('$_out/$name.pdf').existsSync(), isTrue, reason: name);
    }
  });

  test('renders the thermal (Android raster) receipt cases', () async {
    final FontLoader cairo = FontLoader('Cairo');
    for (final String name in <String>['Cairo-Regular.ttf', 'Cairo-Bold.ttf']) {
      final File file = File('/tmp/h/assets/fonts/$name');
      if (!file.existsSync()) continue;
      cairo.addFont(
        file.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
      );
    }
    await cairo.load();

    Future<void> writeRaster(
      String name,
      SaleDetail sale,
      ReceiptSettlement settlement,
    ) async {
      final img.Image image = await ReceiptRaster.invoice(
        settings: _settings(),
        sale: sale,
        companyName: 'شركة اختبار — Instinct',
        branchName: 'الفرع الرئيسي',
        companyPhone: '01000000000',
        repName: 'محمد السنباطي',
        fontFamily: 'Cairo',
        settlement: settlement,
      );
      File('$_out/$name.png').writeAsBytesSync(img.encodePng(image));
    }

    await writeRaster(
      '06_raster_cash_with_previous_balance',
      _sale(total: 12.24, paidAmount: 12.24),
      const ReceiptSettlement(
        previousBalance: 110.49,
        collected: 122.73,
        balancePaid: 110.49,
      ),
    );
    await writeRaster(
      '07_raster_cash_plain',
      _sale(total: 12.24, paidAmount: 12.24, customer: 'عميل نقدي'),
      const ReceiptSettlement.simple(collected: 12.24),
    );
  });
}
