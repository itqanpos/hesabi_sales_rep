// test/features/sales/temporary_ref_note_test.dart
//
// بيعة لسه على الجهاز بمرجع مؤقت «م-4». محمد قرر إن الورقة تطلع بالمرجع
// المؤقت ومعاها سطر واضح إنه مؤقت، بدل ما الطباعة تتوقف والمندوب يفضل من غير
// إيصال. الاختبار بيثبت إن السطر بيتطبع فعلًا على الورق الحراري وإن الـPDF
// بيتغيّر لما السطر يتطلب.

import 'dart:typed_data';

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

SaleDetail _pendingSale() => SaleDetail(
      id: 'client-uuid-0004',
      invoiceNumber: 'م-4',
      customerName: 'عميل نقدي',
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
    );

const ReceiptSettlement _settlement = ReceiptSettlement(
  previousBalance: 0,
  collected: 79,
  balancePaid: 0,
);

const List<PaymentEntry> _payments = <PaymentEntry>[
  PaymentEntry(method: 'cash', amount: 79),
];

Future<img.Image> _receipt({String? note}) => ReceiptRaster.invoice(
      settings: _settings(),
      sale: _pendingSale(),
      companyName: 'شركة محمد',
      branchName: 'الفرع الرئيسي',
      companyPhone: '01531884455',
      repName: 'علي',
      settlement: _settlement,
      payments: _payments,
      temporaryNote: note,
    );

Future<Uint8List> _pdf({String? note}) => PdfInvoiceBuilder.build(
      sale: _pendingSale(),
      companyName: 'شركة محمد',
      branchName: 'الفرع الرئيسي',
      companyPhone: '01531884455',
      settings: _settings(),
      repName: 'علي',
      settlement: _settlement,
      payments: _payments,
      temporaryReferenceNote: note,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async => initializeDateFormatting('ar'));

  test('سطر المرجع المؤقت بيطول الورق الحراري', () async {
    final img.Image plain = await _receipt();
    final img.Image noted = await _receipt(note: _note);

    expect(noted.height, greaterThan(plain.height),
        reason: 'السطر لازم يتطبع على الورق، مش يتحسب في الفراغ');
  });

  test('الـPDF بيتغيّر لما السطر يتطلب', () async {
    final Uint8List plain = await _pdf();
    final Uint8List noted = await _pdf(note: _note);

    expect(noted.length, greaterThan(plain.length),
        reason: 'الفاتورة اللي عليها سطر المرجع المؤقت مش نفس الملف');
  });
}
