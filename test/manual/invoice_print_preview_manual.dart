// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
//   flutter test test/manual/invoice_print_preview_manual.dart
//
// Draws the thermal invoice the rep app actually prints (ReceiptRaster) with
// the real invoice from Mohamed's photo — شركة محمد، INV-2026-0132 — so the
// paper can be looked at before anything ships. Output: /tmp/receipts/*.png.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart'
    show PaymentEntry;
import 'package:hesabi_sales_rep/features/sales/data/invoice_settings_repository.dart';
import 'package:hesabi_sales_rep/features/sales/domain/receipt_settlement.dart';
import 'package:hesabi_sales_rep/features/sales/domain/sales_models.dart';
import 'package:hesabi_sales_rep/features/sales/presentation/widgets/receipt_raster.dart';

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

/// الفاتورة اللي في صورة محمد بالحرف: INV-2026-0132، صنفين أرز، عميل آجل.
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

/// بيع نقدي عادي: صف دفع واحد.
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

/// فاتورة قديمة اتسدد رصيدها معاها (حالة 0127 اللي اشتكى منها قبل كده).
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
  final img.Image image = await ReceiptRaster.invoice(
    settings: _settings(paperWidth: paperWidth),
    sale: sale,
    companyName: 'شركة محمد',
    branchName: 'الفرع الرئيسي',
    companyPhone: '01531884455',
    repName: 'علي',
    fontFamily: 'Cairo',
    settlement: settlement,
    payments: payments,
  );
  final File file = File('$_out/$name.png');
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(img.encodePng(image));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('renders the printed invoice cases to /tmp/receipts', () async {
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

    // 1) الفاتورة اللي في الصورة: آجلة، عليها رصيد سابق.
    await _write(
      'after_80mm_inv0132_credit',
      sale: _invoice0132(),
      settlement: const ReceiptSettlement(
        previousBalance: 17.96,
        collected: 0,
        balancePaid: 0,
      ),
      payments: const <PaymentEntry>[],
    );

    // 2) نفس الفاتورة على ورق 58 مم.
    await _write(
      'after_58mm_inv0132_credit',
      sale: _invoice0132(),
      settlement: const ReceiptSettlement(
        previousBalance: 17.96,
        collected: 0,
        balancePaid: 0,
      ),
      payments: const <PaymentEntry>[],
      paperWidth: '58mm',
    );

    // 3) بيع نقدي عادي بصف دفع.
    await _write(
      'after_80mm_cash',
      sale: _cashSale(),
      settlement: const ReceiptSettlement.simple(collected: 82.35),
      payments: const <PaymentEntry>[
        PaymentEntry(method: 'cash', amount: 82.35),
      ],
    );

    // 4) فاتورة + سداد رصيد قديم.
    await _write(
      'after_80mm_settled_balance',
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

    for (final String name in <String>[
      'after_80mm_inv0132_credit',
      'after_58mm_inv0132_credit',
      'after_80mm_cash',
      'after_80mm_settled_balance',
    ]) {
      expect(File('$_out/$name.png').existsSync(), isTrue, reason: name);
    }
  });
}
