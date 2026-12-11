// Manual render harness — NOT *_test.dart, so CI never runs it.
//   flutter test test/manual/invoice_logo_preview_manual.dart
//
// Renders the paper for INV-2026-0132 twice through the real print path
// (ReceiptRaster + CompanyLogo): once for a company with no logo saved in its
// settings, once with a logo. The logo bytes come from a stand-in image on
// disk, because only the company's own settings can supply the real one.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:hesabi_sales_rep/core/printing/company_logo.dart';
import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart'
    show PaymentEntry;
import 'package:hesabi_sales_rep/features/sales/data/invoice_settings_repository.dart';
import 'package:hesabi_sales_rep/features/sales/domain/receipt_settlement.dart';
import 'package:hesabi_sales_rep/features/sales/domain/sales_models.dart';
import 'package:hesabi_sales_rep/features/sales/presentation/widgets/receipt_raster.dart';

const String _out = '/tmp/receipts';

InvoiceSettings _settings({String? logoUrl}) => InvoiceSettings(
      paperWidth: '80mm',
      fontScale: 1.0,
      fontWeight: 'normal',
      receiptFooter: 'شكرا لتعاملكم معنا',
      showCurrencySymbol: false,
      showQrOnPrint: false,
      showTaxNumberOnPrint: false,
      showCommercialRegisterOnPrint: false,
      printDirectEnabled: true,
      logoUrl: logoUrl,
    );

/// Same fixture as the PDF harness, so the two papers can be compared row by row.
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

Future<void> _render(
  String name, {
  String? logoUrl,
  Uint8List? logoBytesOverride,
}) async {
  final InvoiceSettings settings = _settings(logoUrl: logoUrl);
  // نفس اللي بيحصل في الطباعة: الشعار من إعدادات الشركة، ولو مفيش بيبقى null.
  final Uint8List? logoBytes =
      logoBytesOverride ?? await CompanyLogo.load(settings.logoUrl);

  final img.Image paper = await ReceiptRaster.invoice(
    settings: settings,
    sale: _invoice0132(),
    companyName: 'شركة محمد',
    branchName: 'الفرع الرئيسي',
    companyPhone: '01531884455',
    repName: 'علي',
    settlement: const ReceiptSettlement(
      previousBalance: 17.96,
      collected: 0,
      balancePaid: 0,
    ),
    // زي الشاشة: فاتورة آجلة من غير أي صف دفع ← «طريقة الدفع: أجل».
    payments: const <PaymentEntry>[],
    logoBytes: logoBytes,
    pixelRatio: 4,
  );

  File('$_out/$name').writeAsBytesSync(img.encodePng(paper));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('paper without a saved company logo', () async {
    await _render('paper_80mm_inv0132_no_logo.png');
  });

  test('paper with a saved company logo', () async {
    // الشعار الحقيقي بييجي من إعدادات الشركة كرابط. الاختبار ده بيحط صورة
    // بديلة مكان البايتات اللي CompanyLogo بيرجعها، لأن flutter_test بيمنع
    // أي اتصال شبكة. في التطبيق المصدر الوحيد هو settings.logoUrl.
    final Uint8List sample =
        File('/tmp/company_logo_sample.png').readAsBytesSync();
    await _render(
      'paper_80mm_inv0132_with_logo.png',
      logoBytesOverride: sample,
    );
  });
}
