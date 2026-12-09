// lib/features/sales/presentation/widgets/receipt_raster.dart

import 'dart:math' show max;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

import '../../data/invoice_settings_repository.dart';
import '../../domain/receipt_settlement.dart';
import '../../domain/sales_models.dart';
import 'print_failure.dart';

/// Draws a receipt and hands it back as an image ready for the printer.
///
/// `esc_pos_utils_plus` encodes every string with Latin-1, so a receipt that
/// contains Arabic throws `Invalid argument (string): Contains invalid
/// characters.` before a single byte reaches the printer. Thermal printers
/// also have no reliable Arabic code page, so the receipt is drawn as pixels:
/// Flutter shapes the Arabic and handles the right-to-left order, and the
/// printer only receives a bitmap.
class ReceiptRaster {
  const ReceiptRaster._();

  /// A 58 mm printer addresses 384 dots across, an 80 mm one 576.
  static const int dots58 = 384;
  static const int dots80 = 576;

  static Future<img.Image> invoice({
    required InvoiceSettings settings,
    required SaleDetail sale,
    required String companyName,
    required String branchName,
    required String companyPhone,
    String? repName,
    String? fontFamily,
    ReceiptSettlement? settlement,
  }) {
    // الورق يعرض كل اللي اتقبض: الفاتورة + أي سداد لرصيد قديم. من غير تسوية
    // بنرجع لمبلغ الفاتورة زي الأول.
    final ReceiptSettlement receipt =
        settlement ?? ReceiptSettlement.simple(collected: sale.paidAmount);
    final double newBalance = receipt.balanceAfter(sale.total);
    // طرح الأرقام العشرية بيسيب ذرات سالبة زي -1e-14، وبتتطبع «-0.00».
    final double remaining = newBalance.abs() < 0.005 ? 0 : newBalance;
    final List<_Block> blocks = <_Block>[
      _Block.text(companyName, bold: true, scale: 1.5, align: TextAlign.center),
      if (branchName.trim().isNotEmpty)
        _Block.text(branchName, align: TextAlign.center),
      if (companyPhone.trim().isNotEmpty)
        _Block.text(companyPhone, align: TextAlign.center),
      const _Block.rule(),
      _Block.text(
        'فاتورة مبيعات',
        bold: true,
        scale: 1.25,
        align: TextAlign.center,
      ),
      const _Block.rule(),
      _Block.text('رقم الفاتورة: ${sale.invoiceNumber ?? '—'}'),
      _Block.text('التاريخ: ${_date(sale.saleDate)}'),
      if (repName != null && repName.trim().isNotEmpty)
        _Block.text('المندوب: $repName'),
      if (sale.customerName.trim().isNotEmpty)
        _Block.text('العميل: ${sale.customerName}'),
      const _Block.rule(),
      const _Block.row(<_Cell>[
        _Cell('الإجمالي', flex: 3, align: TextAlign.left, bold: true),
        _Cell('السعر', flex: 3, align: TextAlign.center, bold: true),
        _Cell('الكمية', flex: 2, align: TextAlign.center, bold: true),
        _Cell('الصنف', flex: 4, bold: true),
      ]),
      const _Block.rule(),
      for (final line in sale.items)
        _Block.row(<_Cell>[
          _Cell(line.lineTotal.toStringAsFixed(2), flex: 3, align: TextAlign.left),
          _Cell(line.unitPrice.toStringAsFixed(2), flex: 3, align: TextAlign.center),
          _Cell(_qty(line.quantity), flex: 2, align: TextAlign.center),
          _Cell(line.productName, flex: 4),
        ]),
      const _Block.rule(),
      _Block.row(<_Cell>[
        _Cell('إجمالي الفاتورة', flex: 8, bold: true),
        _Cell(
          sale.total.toStringAsFixed(2),
          flex: 4,
          align: TextAlign.left,
          bold: true,
        ),
      ]),
      if (receipt.hasPreviousBalance)
        _Block.row(<_Cell>[
          _Cell('الرصيد السابق', flex: 8),
          _Cell(receipt.previousBalance.toStringAsFixed(2),
              flex: 4, align: TextAlign.left),
        ]),
      if (receipt.hasPreviousBalance)
        _Block.row(<_Cell>[
          _Cell('المطلوب', flex: 8, bold: true),
          _Cell(receipt.requiredFor(sale.total).toStringAsFixed(2),
              flex: 4, align: TextAlign.left, bold: true),
        ]),
      _Block.row(<_Cell>[
        _Cell('المدفوع', flex: 8),
        _Cell(receipt.collected.toStringAsFixed(2), flex: 4, align: TextAlign.left),
      ]),
      if (receipt.hasBalancePayment)
        _Block.row(<_Cell>[
          _Cell('منه سداد رصيد سابق', flex: 8),
          _Cell(receipt.balancePaid.toStringAsFixed(2),
              flex: 4, align: TextAlign.left),
        ]),
      if (receipt.hasPreviousBalance || remaining.abs() > 0.001)
        _Block.row(<_Cell>[
          _Cell(receipt.hasPreviousBalance ? 'الرصيد الجديد' : 'المتبقي',
              flex: 8, bold: true),
          _Cell(remaining.toStringAsFixed(2), flex: 4, align: TextAlign.left, bold: true),
        ]),
      if (receipt.hasPendingBalance)
        _Block.text(
          'دفعة الرصيد ${receipt.pendingBalance.toStringAsFixed(2)} لسه مش متسجلة على حساب العميل',
          bold: true,
          align: TextAlign.center,
        ),
      const _Block.rule(),
      if (settings.receiptFooter.trim().isNotEmpty)
        _Block.text(settings.receiptFooter, align: TextAlign.center),
    ];

    return _render(
      width: settings.is58mm ? dots58 : dots80,
      blocks: blocks,
      fontFamily: fontFamily,
    );
  }

  /// The paper the settings page prints to check the printer and the Arabic.
  static Future<img.Image> testPage({
    required InvoiceSettings settings,
    String? fontFamily,
  }) {
    final List<_Block> blocks = <_Block>[
      _Block.text(
        'اختبار الطباعة',
        bold: true,
        scale: 1.4,
        align: TextAlign.center,
      ),
      const _Block.rule(),
      _Block.text('شركة حسابي', bold: true, scale: 1.2, align: TextAlign.center),
      _Block.text('حجم الورق: ${settings.paperWidth}', align: TextAlign.center),
      const _Block.rule(),
      _Block.text(
        'هذا نص تجريبي لاختبار الطباعة العربية',
        align: TextAlign.center,
      ),
      _Block.text('الفاتورة رقم 1024 — 125.50 ج.م', align: TextAlign.center),
      _Block.text(
        'إذا كانت القراءة واضحة، الطباعة تعمل بنجاح.',
        align: TextAlign.center,
      ),
      const _Block.rule(),
      if (settings.receiptFooter.trim().isNotEmpty)
        _Block.text(settings.receiptFooter, align: TextAlign.center),
    ];
    return _render(
      width: settings.is58mm ? dots58 : dots80,
      blocks: blocks,
      fontFamily: fontFamily,
    );
  }

  static Future<img.Image> _render({
    required int width,
    required List<_Block> blocks,
    String? fontFamily,
  }) async {
    final _Layout layout = _Layout(width: width, fontFamily: fontFamily);
    final double height = layout.measure(blocks);
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, width.toDouble(), height),
      Paint()..color = const Color(0xFFFFFFFF),
    );
    layout.paint(canvas, blocks);

    final ui.Picture picture = recorder.endRecording();
    final ui.Image image = await picture.toImage(width, height.ceil());
    picture.dispose();
    final ByteData? data = await image.toByteData(
      format: ui.ImageByteFormat.png,
    );
    image.dispose();
    if (data == null) {
      throw const PrintFailure('تعذّر تجهيز صورة الفاتورة للطباعة.');
    }
    final img.Image? decoded = img.decodePng(data.buffer.asUint8List());
    if (decoded == null) {
      throw const PrintFailure('تعذّر تجهيز صورة الفاتورة للطباعة.');
    }
    return decoded;
  }

  static String _date(DateTime value) {
    final String month = value.month.toString().padLeft(2, '0');
    final String day = value.day.toString().padLeft(2, '0');
    return '${value.year}/$month/$day';
  }

  static String _qty(double value) {
    if (value == value.roundToDouble()) return value.toStringAsFixed(0);
    return value.toStringAsFixed(2);
  }
}

class _Cell {
  const _Cell(
    this.text, {
    this.flex = 1,
    this.align = TextAlign.right,
    this.bold = false,
  });

  final String text;
  final int flex;
  final TextAlign align;
  final bool bold;
}

class _Block {
  const _Block.text(
    String this.text, {
    this.align = TextAlign.right,
    this.bold = false,
    this.scale = 1,
  }) : cells = null;

  const _Block.row(List<_Cell> this.cells)
      : text = null,
        align = TextAlign.right,
        bold = false,
        scale = 1;

  const _Block.rule()
      : text = null,
        cells = null,
        align = TextAlign.right,
        bold = false,
        scale = 1;

  final String? text;
  final List<_Cell>? cells;
  final TextAlign align;
  final bool bold;
  final double scale;

  bool get isRule => text == null && cells == null;
}

class _PaintedCell {
  const _PaintedCell(this.painter, this.width);

  final TextPainter painter;
  final double width;
}

class _Layout {
  _Layout({required this.width, this.fontFamily});

  final int width;
  final String? fontFamily;

  static const double _padding = 6;
  static const double _gap = 5;
  static const double _cellPad = 3;

  double get _contentWidth => width - _padding * 2;

  double get _base => width >= 500 ? 30 : 22;

  TextPainter _painter(
    String text, {
    required double fontSize,
    required bool bold,
    required TextAlign align,
    required double maxWidth,
  }) {
    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: const Color(0xFF000000),
          fontFamily: fontFamily,
          fontSize: fontSize,
          fontWeight: bold ? FontWeight.bold : FontWeight.normal,
          height: 1.25,
        ),
      ),
      textAlign: align,
      textDirection: TextDirection.rtl,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    return painter;
  }

  List<_PaintedCell> _cells(List<_Cell> cells) {
    final int flexSum = cells.fold<int>(0, (int sum, _Cell c) => sum + c.flex);
    return <_PaintedCell>[
      for (final _Cell cell in cells)
        _PaintedCell(
          _painter(
            cell.text,
            fontSize: _base,
            bold: cell.bold,
            align: cell.align,
            maxWidth: _contentWidth * cell.flex / flexSum - _cellPad * 2,
          ),
          _contentWidth * cell.flex / flexSum,
        ),
    ];
  }

  double measure(List<_Block> blocks) {
    double y = _padding;
    for (final _Block block in blocks) {
      if (block.isRule) {
        y += 1 + _gap * 2;
      } else if (block.cells != null) {
        final List<_PaintedCell> cells = _cells(block.cells!);
        y += cells.map((_PaintedCell c) => c.painter.height).reduce(max) + _gap;
      } else {
        y += _painter(
              block.text!,
              fontSize: _base * block.scale,
              bold: block.bold,
              align: block.align,
              maxWidth: _contentWidth,
            ).height +
            _gap;
      }
    }
    return y + _padding;
  }

  void paint(Canvas canvas, List<_Block> blocks) {
    final Paint ink = Paint()..color = const Color(0xFF000000);
    double y = _padding;
    for (final _Block block in blocks) {
      if (block.isRule) {
        canvas.drawRect(
          Rect.fromLTWH(_padding, y + _gap, _contentWidth, 1),
          ink,
        );
        y += 1 + _gap * 2;
      } else if (block.cells != null) {
        final List<_PaintedCell> cells = _cells(block.cells!);
        double x = width - _padding;
        for (final _PaintedCell cell in cells) {
          x -= cell.width;
          cell.painter.paint(canvas, Offset(x + _cellPad, y));
        }
        y += cells.map((_PaintedCell c) => c.painter.height).reduce(max) + _gap;
      } else {
        final TextPainter painter = _painter(
          block.text!,
          fontSize: _base * block.scale,
          bold: block.bold,
          align: block.align,
          maxWidth: _contentWidth,
        );
        painter.paint(canvas, Offset(_padding, y));
        y += painter.height + _gap;
      }
    }
  }
}
