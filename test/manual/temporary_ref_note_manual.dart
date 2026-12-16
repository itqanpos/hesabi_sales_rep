// Manual render harness — NOT named *_test.dart, so the CI test glob never
// picks it up.
//
//   flutter test --dart-define=use_arabic=true \
//     test/manual/temporary_ref_note_manual.dart
//
// Renders the two papers a pending (offline) sale can print — the PDF invoice
// and the 80mm thermal receipt — with the temporary-reference note, so the
// line can be looked at before it ships. Output: /tmp/tmpnote/*.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:intl/date_symbol_data_local.dart';

import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart'
    show PaymentEntry;
import 'package:hesabi_sales_rep/features/sales/data/invoice_settings_repository.dart';
import 'package:hesabi_sales_rep/features/sales/domain/receipt_settlement.dart';
import 'package:hesabi_sales_rep/features/sales/domain/sales_models.dart';
import 'package:hesabi_sales_rep/features/sales/presentation/widgets/invoice_pdf_builder.dart';
import 'package:hesabi_sales_rep/features/sales/presentation/widgets/receipt_raster.dart';

const String _out = '/tmp/tmpnote';

/// نفس النص اللي في `pos_page.dart`.
const String _note =
    'مرجع مؤقت — الفاتورة هتاخد رقمها النهائي بعد المزامنة';

InvoiceSettings _settings() => InvoiceSettings(
      paperWidth: '80mm',
      fontScale: 1.0,
      fontWeight: 'normal',
      receiptFooter: 'شكرا لتعاملكم معنا',
      showCurrencySymbol: false,
      showQrOnPrint: false,
      showTaxNumberOnPrint: false,
      showCommercialRegisterOnPrint: false,
      printDirectEnabled: true,
    );

/// بيعة لسه على الجهاز: مرجعها المحلي «م-4»، والعميل دفع كاش.
SaleDetail _pendingSale() => SaleDetail(
      id: 'client-uuid-0004',
      invoiceNumber: 'م-4',
      customerId: null,
      customerName: 'عميل نقدي',
      customerPhone: null,
      saleDate: DateTime(2026, 12, 16, 19, 5),
      status: 'pending',
      paymentStatus: 'paid',
      subtotal: 84,
      discount: 5,
      taxAmount: 0,
      total: 79,
      paidAmount: 79,
      items: const <SaleItemLine>[
        SaleItemLine(
          id: 'l1',
          productId: 'p1',
          productName: 'أرز مصري',
          unitId: 'u1',
          unitName: 'كيس',
          quantity: 2,
          unitPrice: 32,
          lineTotal: 64,
        ),
        SaleItemLine(
          id: 'l2',
          productId: 'p2',
          productName: 'سكر',
          unitId: 'u2',
          unitName: 'كيس',
          quantity: 1,
          unitPrice: 20,
          lineTotal: 20,
        ),
      ],
      previousBalance: 0,
      totalRequired: 79,
      paidAtSale: 79,
      newBalance: 0,
      balanceSnapshotAt: DateTime(2026, 12, 16, 19, 5),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('ar');
    Directory(_out).createSync(recursive: true);
  });

  test('PDF + thermal receipt with the temporary-reference note', () async {
    final FontLoader cairo = FontLoader('Cairo');
    for (final String name in <String>[
      'assets/fonts/Cairo-Regular.ttf',
      'assets/fonts/Cairo-Bold.ttf',
    ]) {
      final File file = File(name);
      if (!file.existsSync()) continue;
      cairo.addFont(
        file.readAsBytes().then((List<int> b) => ByteData.sublistView(
              Uint8List.fromList(b),
            )),
      );
    }
    await cairo.load();

    final SaleDetail sale = _pendingSale();

    final Uint8List withNote = await PdfInvoiceBuilder.build(
      sale: sale,
      companyName: 'شركة محمد',
      branchName: 'الفرع الرئيسي',
      companyPhone: '01531884455',
      settings: _settings(),
      repName: 'علي',
      settlement: const ReceiptSettlement(
        previousBalance: 0,
        collected: 79,
        balancePaid: 0,
      ),
      payments: const <PaymentEntry>[
        PaymentEntry(method: 'cash', amount: 79),
      ],
      temporaryReferenceNote: _note,
    );
    File('$_out/pending_invoice.pdf').writeAsBytesSync(withNote);

    final Uint8List without = await PdfInvoiceBuilder.build(
      sale: sale,
      companyName: 'شركة محمد',
      branchName: 'الفرع الرئيسي',
      companyPhone: '01531884455',
      settings: _settings(),
      repName: 'علي',
      settlement: const ReceiptSettlement(
        previousBalance: 0,
        collected: 79,
        balancePaid: 0,
      ),
      payments: const <PaymentEntry>[
        PaymentEntry(method: 'cash', amount: 79),
      ],
    );
    File('$_out/normal_invoice.pdf').writeAsBytesSync(without);

    final img.Image receipt = await ReceiptRaster.invoice(
      settings: _settings(),
      sale: sale,
      companyName: 'شركة محمد',
      branchName: 'الفرع الرئيسي',
      companyPhone: '01531884455',
      repName: 'علي',
      fontFamily: 'Cairo',
      settlement: const ReceiptSettlement(
        previousBalance: 0,
        collected: 79,
        balancePaid: 0,
      ),
      payments: const <PaymentEntry>[
        PaymentEntry(method: 'cash', amount: 79),
      ],
      temporaryNote: _note,
    );
    File('$_out/pending_receipt.png')
        .writeAsBytesSync(img.encodePng(receipt));

    // ignore: avoid_print
    print('wrote $_out/pending_invoice.pdf, normal_invoice.pdf, '
        'pending_receipt.png');
  });
}
