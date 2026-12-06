// test/receipt_raster_test.dart

import 'dart:convert' show latin1;

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi_sales_rep/features/sales/data/invoice_settings_repository.dart';
import 'package:hesabi_sales_rep/features/sales/domain/sales_models.dart';
import 'package:hesabi_sales_rep/features/sales/presentation/widgets/receipt_raster.dart';
import 'package:image/image.dart' as img;

InvoiceSettings _settings(String paperWidth) {
  return InvoiceSettings.fromJson(<String, dynamic>{
    'paper_width': paperWidth,
  });
}

SaleDetail _sale({String productName = 'شاي العروسة 250 جم'}) {
  return SaleDetail(
    id: 's1',
    invoiceNumber: 'INV-1024',
    customerName: 'أحمد محمود',
    saleDate: DateTime(2026, 12, 6),
    status: 'confirmed',
    paymentStatus: 'partial',
    subtotal: 157.96,
    discount: 0,
    taxAmount: 0,
    total: 157.96,
    paidAmount: 100,
    items: <SaleItemLine>[
      SaleItemLine(
        id: 'l1',
        productId: 'p1',
        productName: productName,
        unitId: 'u1',
        unitName: 'قطعة',
        quantity: 2,
        unitPrice: 78.98,
        lineTotal: 157.96,
      ),
    ],
  );
}

/// Small amounts on purpose: with one-digit numbers every cell but the name
/// fits on a single line, so the receipt height is driven by the name alone.
SaleDetail _tinySale(String productName) {
  return SaleDetail(
    id: 's2',
    invoiceNumber: 'INV-2',
    customerName: 'أحمد',
    saleDate: DateTime(2026, 12, 6),
    status: 'confirmed',
    paymentStatus: 'paid',
    subtotal: 1,
    discount: 0,
    taxAmount: 0,
    total: 1,
    paidAmount: 1,
    items: <SaleItemLine>[
      SaleItemLine(
        id: 'l2',
        productId: 'p2',
        productName: productName,
        unitId: 'u2',
        unitName: 'قطعة',
        quantity: 1,
        unitPrice: 1,
        lineTotal: 1,
      ),
    ],
  );
}

int _darkPixels(img.Image image) {
  int dark = 0;
  for (int y = 0; y < image.height; y++) {
    for (int x = 0; x < image.width; x++) {
      final img.Pixel pixel = image.getPixel(x, y);
      if (pixel.r < 128 && pixel.g < 128 && pixel.b < 128) dark++;
    }
  }
  return dark;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('why the receipt is drawn instead of typed', () {
    test('the ESC/POS text encoder is Latin-1, so Arabic throws', () {
      expect(() => latin1.encode('شركة محمد'), throwsArgumentError);
    });
  });

  group('ReceiptRaster.invoice', () {
    test('draws an Arabic invoice at the 58 mm dot width', () async {
      final img.Image receipt = await ReceiptRaster.invoice(
        settings: _settings('58mm'),
        sale: _sale(),
        companyName: 'شركة محمد',
        branchName: 'الفرع الرئيسي',
        companyPhone: '01000000000',
        repName: 'محمد',
      );

      expect(receipt.width, ReceiptRaster.dots58);
      expect(receipt.height, greaterThan(100));
      expect(_darkPixels(receipt), greaterThan(500));
    });

    test('draws at the 80 mm dot width', () async {
      final img.Image receipt = await ReceiptRaster.invoice(
        settings: _settings('80mm'),
        sale: _sale(),
        companyName: 'شركة محمد',
        branchName: 'الفرع الرئيسي',
        companyPhone: '',
        repName: null,
      );

      expect(receipt.width, ReceiptRaster.dots80);
      expect(_darkPixels(receipt), greaterThan(500));
    });

    // The test font advances a full em per character, so in this environment
    // the amount columns already wrap and a taller row proves nothing. What is
    // worth checking is that the name reaches the page and the paper width
    // stays put.
    test('a long product name is drawn without widening the paper', () async {
      final img.Image shortReceipt = await ReceiptRaster.invoice(
        settings: _settings('58mm'),
        sale: _tinySale('Tea'),
        companyName: 'شركة محمد',
        branchName: '',
        companyPhone: '',
        repName: null,
      );
      final img.Image longReceipt = await ReceiptRaster.invoice(
        settings: _settings('58mm'),
        sale: _tinySale(
          'Chocolate Biscuit Family Pack 250g Extra Large Box',
        ),
        companyName: 'شركة محمد',
        branchName: '',
        companyPhone: '',
        repName: null,
      );

      expect(longReceipt.width, shortReceipt.width);
      expect(_darkPixels(longReceipt), isNot(_darkPixels(shortReceipt)));
    });
  });

  group('ReceiptRaster.testPage', () {
    test('draws the Arabic test page', () async {
      final img.Image page = await ReceiptRaster.testPage(
        settings: _settings('58mm'),
      );

      expect(page.width, ReceiptRaster.dots58);
      expect(_darkPixels(page), greaterThan(300));
    });
  });
}
