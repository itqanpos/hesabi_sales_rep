// lib/features/sales/presentation/widgets/receipt_raster.dart

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader, rootBundle;
import 'package:image/image.dart' as img;
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';

import '../../../pos/domain/pos_models.dart' show PaymentEntry;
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
///
/// The layout is Hesabi's: the same header order, the same boxed invoice title,
/// the same grid table with the serial column and the subtotal row, the same
/// boxed totals block, the same dividers, the same Cairo font and the same
/// Arabic labels. A rep's paper and a cashier's paper have to be one paper.
class ReceiptRaster {
  const ReceiptRaster._();

  /// A 58 mm printer addresses 384 dots across, an 80 mm one 576.
  static const int dots58 = 384;
  static const int dots80 = 576;

  static const String _regularKey = 'CairoReceipt';
  static const String _boldKey = 'CairoReceiptBold';

  static String? _regularFamily;
  static String? _boldFamily;
  static bool _fontsResolved = false;

  /// Registers the bundled Cairo files once. Hesabi draws its receipts with
  /// the same two files, so the two papers share one typeface.
  ///
  /// When the fonts are not in the bundle (unit tests run without the build
  /// step that downloads them) [fallback] is used instead, and a null family
  /// means the platform font.
  static Future<void> _ensureFonts(String? fallback) async {
    if (_fontsResolved) return;
    _fontsResolved = true;
    try {
      final ByteData regular =
          await rootBundle.load('assets/fonts/Cairo-Regular.ttf');
      final ByteData bold =
          await rootBundle.load('assets/fonts/Cairo-Bold.ttf');

      await (FontLoader(_regularKey)
            ..addFont(Future<ByteData>.value(regular)))
          .load();
      await (FontLoader(_boldKey)..addFont(Future<ByteData>.value(bold)))
          .load();

      _regularFamily = _regularKey;
      _boldFamily = _boldKey;
    } on Object {
      _regularFamily = fallback;
      _boldFamily = fallback;
    }
  }

  static Future<img.Image> invoice({
    required InvoiceSettings settings,
    required SaleDetail sale,
    required String companyName,
    required String branchName,
    required String companyPhone,
    String? repName,
    String? fontFamily,
    ReceiptSettlement? settlement,
    List<PaymentEntry>? payments,
    Uint8List? logoBytes,
    /// سطر بيقول إن رقم الفاتورة مؤقت — بيتطبع بس لما البيعة لسه على الجهاز
    /// ومرجعها المحلي («م-4») هو اللي على الورق.
    String? temporaryNote,
    double pixelRatio = 1.0,
  }) async {
    await _ensureFonts(fontFamily);

    final int width = settings.is58mm ? dots58 : dots80;
    final ui.Image? logo = logoBytes == null || logoBytes.isEmpty
        ? null
        : await _decodeImage(logoBytes);

    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final ui.Canvas canvas = ui.Canvas(recorder);
    // الـPDF بيطلب نفس الرسم بدقة أعلى من دقة الطابعة، فالرسم كله بيتعمل
    // بمقياس واحد قبل التسجيل عشان يفضل حاد مش صورة مكبّرة.
    if (pixelRatio != 1.0) {
      canvas.scale(pixelRatio);
    }
    final _Painter painter = _Painter(
      canvas: canvas,
      paperWidthDots: width,
      settings: settings,
      regularFamily: _regularFamily,
      boldFamily: _boldFamily,
    );

    painter.paintInvoice(
      sale: sale,
      companyName: companyName,
      branchName: branchName,
      companyPhone: companyPhone,
      repName: repName,
      // من غير تسوية (إعادة طباعة قديمة) بنرجع لمبلغ الفاتورة زي الأول.
      receipt:
          settlement ?? ReceiptSettlement.simple(collected: sale.paidAmount),
      payments: payments,
      logo: logo,
      temporaryNote: temporaryNote,
    );
    logo?.dispose();

    return _toImage(
      recorder,
      (width * pixelRatio).round(),
      painter.totalHeight * pixelRatio,
    );
  }

  static Future<ui.Image?> _decodeImage(Uint8List bytes) async {
    try {
      final ui.Codec codec = await ui.instantiateImageCodec(bytes);
      final ui.FrameInfo info = await codec.getNextFrame();
      return info.image;
    } on Object {
      return null;
    }
  }

  /// The paper the settings page prints to check the printer and the Arabic.
  static Future<img.Image> testPage({
    required InvoiceSettings settings,
    String? fontFamily,
  }) async {
    await _ensureFonts(fontFamily);

    final int width = settings.is58mm ? dots58 : dots80;
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final ui.Canvas canvas = ui.Canvas(recorder);
    final _Painter painter = _Painter(
      canvas: canvas,
      paperWidthDots: width,
      settings: settings,
      regularFamily: _regularFamily,
      boldFamily: _boldFamily,
    );
    painter.paintTestPage();
    return _toImage(recorder, width, painter.totalHeight);
  }

  static Future<img.Image> _toImage(
    ui.PictureRecorder recorder,
    int width,
    double height,
  ) async {
    final ui.Picture picture = recorder.endRecording();
    final ui.Image image =
        await picture.toImage(width, height.ceil().clamp(1, 100000));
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
}

// ============================================================================
// Painter — the same geometry Hesabi's EscPosReceiptBuilder uses, at the same
// 576-dot reference width, so a 58 mm roll is a scaled copy and not a
// different design.
// ============================================================================

class _Painter {
  _Painter({
    required this.canvas,
    required this.paperWidthDots,
    required this.settings,
    required this.regularFamily,
    required this.boldFamily,
  }) : _scale = paperWidthDots / 576.0;

  final ui.Canvas canvas;
  final int paperWidthDots;
  final InvoiceSettings settings;
  final String? regularFamily;
  final String? boldFamily;

  final double _scale;

  double _y = 0;
  String _currency = '';

  static const Color _black = AppColors.black;
  static const Color _grey = AppColors.grey;
  static const Color _danger = AppColors.danger;
  static const Color _dividerColor = AppColors.receiptDivider;

  double get _fontScale => settings.fontScale.clamp(0.8, 2.5);

  double _font(double base) => base * _fontScale;

  ({String? family, FontWeight weight}) _fontFor({bool emphasized = false}) {
    if (emphasized) return (family: boldFamily, weight: FontWeight.w700);
    switch (settings.fontWeight) {
      case 'bold':
        return (family: boldFamily, weight: FontWeight.w700);
      case 'medium':
        return (family: regularFamily, weight: FontWeight.w600);
      default:
        return (family: regularFamily, weight: FontWeight.w400);
    }
  }

  double get _paddingTop => 12 * _scale;
  double get _paddingBottom => 16 * _scale;
  double get _paddingH => 14 * _scale;
  double get _sectionGap => 8 * _scale;
  double get _contentWidth => paperWidthDots - 2 * _paddingH;
  double get totalHeight => _y + _paddingBottom;

  void paintInvoice({
    required SaleDetail sale,
    required String companyName,
    required String branchName,
    required String companyPhone,
    required ReceiptSettlement receipt,
    String? repName,
    List<PaymentEntry>? payments,
    ui.Image? logo,
    String? temporaryNote,
  }) {
    _currency = settings.showCurrencySymbol ? 'ج.م' : '';
    canvas.drawRect(
      Rect.fromLTWH(0, 0, paperWidthDots.toDouble(), 100000),
      Paint()..color = AppColors.surface,
    );
    _y = _paddingTop;

    if (logo != null) {
      _logo(logo);
      _gap(_sectionGap * 0.5);
    }

    _header(
      companyName: companyName,
      branchName: branchName,
      companyPhone: companyPhone,
    );
    _gap(_sectionGap);
    _meta(sale, repName: repName);
    if (temporaryNote != null) {
      _gap(_sectionGap * 0.5);
      _text(
        temporaryNote,
        fontSize: _font(15),
        emphasized: true,
        color: AppColors.danger,
        align: TextAlign.center,
      );
    }
    _gap(_sectionGap);
    _doubleDivider();
    _gap(_sectionGap);
    _itemsTable(sale);
    _gap(_sectionGap);
    _totalsBox(sale, receipt: receipt, payments: payments);
    _gap(_sectionGap * 1.5);
    _divider();
    _gap(_sectionGap);
    _footer();
  }

  void paintTestPage() {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, paperWidthDots.toDouble(), 100000),
      Paint()..color = AppColors.surface,
    );
    _y = _paddingTop;

    _chip('اختبار الطباعة', fontSize: _font(20));
    _gap(_sectionGap);
    _text('شركة حسابي', fontSize: _font(20), emphasized: true, align: TextAlign.center);
    _gap(_sectionGap);
    _divider();
    _gap(_sectionGap);
    _text('حجم الورق: ${settings.paperWidth}', fontSize: _font(16), align: TextAlign.center);
    _gap(2 * _scale);
    _text('هذا نص تجريبي لاختبار الطباعة العربية',
        fontSize: _font(16), align: TextAlign.center);
    _gap(2 * _scale);
    _text('الفاتورة رقم 1024 — 125.50 ج.م',
        fontSize: _font(16), align: TextAlign.center);
    _gap(2 * _scale);
    _text('إذا كانت القراءة واضحة، الطباعة تعمل بنجاح.',
        fontSize: _font(16), align: TextAlign.center);
    _gap(_sectionGap);
    _divider();
    _gap(_sectionGap);
    _footer();
  }

  // ─── Header ────────────────────────────────────────────────────────────

  void _header({
    required String companyName,
    required String branchName,
    required String companyPhone,
  }) {
    _text(companyName,
        fontSize: _font(28), emphasized: true, align: TextAlign.center);

    if (companyPhone.trim().isNotEmpty) {
      _gap(2 * _scale);
      _text(companyPhone,
          fontSize: _font(15), color: _grey, align: TextAlign.center);
    }
    if (branchName.trim().isNotEmpty) {
      _gap(2 * _scale);
      _text(branchName,
          fontSize: _font(18), color: _grey, align: TextAlign.center);
    }

    _gap(_sectionGap);
    _chip('فاتورة مبيعات', fontSize: _font(20));
  }

  /// شعار الشركة فوق الاسم، بنفس هندسة حسابي: 70% من عرض الورق وبحد أقصى
  /// 180 نقطة ارتفاع، عشان الشعار الطويل ما يبلعش الفاتورة.
  void _logo(ui.Image logo) {
    final double targetW = _contentWidth * 0.70;
    final double ratio = logo.height / logo.width;
    final double naturalH = targetW * ratio;
    final double maxH = 180 * _scale;
    final double targetH = naturalH > maxH ? maxH : naturalH;
    final double finalW = targetH / ratio;
    final double x = _paddingH + (_contentWidth - finalW) / 2;

    canvas.drawImageRect(
      logo,
      Rect.fromLTWH(0, 0, logo.width.toDouble(), logo.height.toDouble()),
      Rect.fromLTWH(x, _y, finalW, targetH),
      Paint()..filterQuality = FilterQuality.high,
    );

    _y += targetH;
  }

  // ─── Invoice data ──────────────────────────────────────────────────────

  void _meta(SaleDetail sale, {String? repName}) {
    _metaRow('رقم الفاتورة', sale.invoiceNumber ?? '—', bold: true);
    _metaRow('التاريخ', _dayAndDate(sale.saleDate));
    if (repName != null && repName.trim().isNotEmpty) {
      _metaRow('المندوب', repName);
    }
    if (sale.customerName.trim().isNotEmpty) {
      _metaRow('العميل', sale.customerName);
    }
    if (sale.customerPhone != null && sale.customerPhone!.trim().isNotEmpty) {
      _metaRow('هاتف العميل', sale.customerPhone!);
    }
  }

  void _metaRow(String label, String value, {bool bold = false}) {
    final double fontSize = _font(16);

    final TextPainter labelPainter = _measure('$label:',
        fontSize: fontSize,
        bold: true,
        align: TextAlign.right,
        maxWidth: double.infinity);
    final double gap = 8 * _scale;
    final double naturalLabelW = labelPainter.width + gap;
    final double maxLabelW = _contentWidth * 0.6;
    final double labelW = naturalLabelW < maxLabelW ? naturalLabelW : maxLabelW;
    final double valueMaxW = _contentWidth - labelW;

    final TextPainter valuePainter = _measure(value,
        fontSize: fontSize,
        bold: bold,
        align: TextAlign.left,
        maxWidth: valueMaxW);
    final double rowH = labelPainter.height > valuePainter.height
        ? labelPainter.height
        : valuePainter.height;

    labelPainter.paint(
        canvas, Offset(_paddingH + _contentWidth - labelPainter.width, _y));
    valuePainter.paint(canvas, Offset(_paddingH, _y));

    _y += rowH + 3 * _scale;
  }

  // ─── Items ─────────────────────────────────────────────────────────────

  void _itemsTable(SaleDetail sale) {
    final double w = _contentWidth;
    final double colNumW = 36 * _scale;
    final double colQtyW = w * 0.20;
    final double colPriceW = w * 0.20;
    final double colTotalW = w * 0.24;
    final double colNameW = w - colNumW - colQtyW - colPriceW - colTotalW;

    double totalQuantity = 0;
    for (final SaleItemLine line in sale.items) {
      totalQuantity += line.quantity;
    }

    _row(
      cells: <_Cell>[
        _Cell('م', width: colNumW, bold: true, align: TextAlign.center),
        _Cell('الصنف', width: colNameW, bold: true, align: TextAlign.right),
        _Cell('الكمية', width: colQtyW, bold: true, align: TextAlign.center),
        _Cell('السعر', width: colPriceW, bold: true, align: TextAlign.center),
        _Cell('الإجمالي',
            width: colTotalW, bold: true, align: TextAlign.center),
      ],
      fontSize: _font(15),
      topPad: 8 * _scale,
      bottomPad: 8 * _scale,
    );

    for (int i = 0; i < sale.items.length; i++) {
      final SaleItemLine line = sale.items[i];
      _row(
        cells: <_Cell>[
          _Cell('${i + 1}', width: colNumW, align: TextAlign.center),
          _Cell(line.productName, width: colNameW, align: TextAlign.right),
          _Cell('${_qty(line.quantity)} ${line.unitName}',
              width: colQtyW, align: TextAlign.center),
          _Cell(_money(line.unitPrice),
              width: colPriceW, align: TextAlign.center),
          _Cell(_money(line.lineTotal),
              width: colTotalW, bold: true, align: TextAlign.center),
        ],
        fontSize: _font(15),
        topPad: 8 * _scale,
        bottomPad: 8 * _scale,
      );
    }

    _row(
      cells: <_Cell>[
        _Cell('', width: colNumW, align: TextAlign.center),
        _Cell('المجموع الفرعي',
            width: colNameW, bold: true, align: TextAlign.right),
        _Cell(_qty(totalQuantity), width: colQtyW, align: TextAlign.center),
        _Cell('', width: colPriceW, align: TextAlign.center),
        _Cell(_money(sale.subtotal),
            width: colTotalW, bold: true, align: TextAlign.center),
      ],
      fontSize: _font(15),
      topPad: 8 * _scale,
      bottomPad: 8 * _scale,
    );

    if (sale.discount.abs() > 0.005) {
      _row(
        cells: <_Cell>[
          _Cell('', width: colNumW, align: TextAlign.center),
          _Cell('الخصم',
              width: colNameW, bold: true, align: TextAlign.right),
          _Cell('', width: colQtyW, align: TextAlign.center),
          _Cell('', width: colPriceW, align: TextAlign.center),
          // \u200E (LRM) قبل السالب: من غيره السطر العربي بيقلبه ويطبع «5 -»
          // بدل «-5». العلامة نفسها مش بتتطبع، بس بتخلي الرقم يمشي LTR.
          _Cell('\u200E-${_money(sale.discount)}',
              width: colTotalW, bold: true, align: TextAlign.center),
        ],
        fontSize: _font(15),
        topPad: 8 * _scale,
        bottomPad: 8 * _scale,
      );
    }

    if (sale.taxAmount.abs() > 0.005) {
      _row(
        cells: <_Cell>[
          _Cell('', width: colNumW, align: TextAlign.center),
          _Cell('الضريبة',
              width: colNameW, bold: true, align: TextAlign.right),
          _Cell('', width: colQtyW, align: TextAlign.center),
          _Cell('', width: colPriceW, align: TextAlign.center),
          _Cell(_money(sale.taxAmount),
              width: colTotalW, bold: true, align: TextAlign.center),
        ],
        fontSize: _font(15),
        topPad: 8 * _scale,
        bottomPad: 8 * _scale,
      );
    }
  }

  void _row({
    required List<_Cell> cells,
    required double fontSize,
    required double topPad,
    required double bottomPad,
  }) {
    final double cellInsetH = 4 * _scale;
    final List<TextPainter> painters = <TextPainter>[];
    double maxH = 0;

    for (final _Cell cell in cells) {
      final TextPainter painter = _measure(cell.text,
          fontSize: fontSize,
          bold: cell.bold,
          align: cell.align,
          maxWidth: cell.width - cellInsetH * 2);
      painters.add(painter);
      if (painter.height > maxH) maxH = painter.height;
    }

    final double rowH = maxH + topPad + bottomPad;
    final Paint gridPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8 * _scale
      ..color = _black;

    double x = _paddingH + _contentWidth;
    for (int i = 0; i < cells.length; i++) {
      final _Cell cell = cells[i];
      x -= cell.width;
      final TextPainter painter = painters[i];
      final double contentY = _y + topPad + (maxH - painter.height) / 2;
      painter.paint(canvas, Offset(x + cellInsetH, contentY));
      canvas.drawRect(Rect.fromLTWH(x, _y, cell.width, rowH), gridPaint);
    }

    canvas.drawRect(
        Rect.fromLTWH(
            _paddingH, _y + rowH - 0.5 * _scale, _contentWidth, 0.5 * _scale),
        Paint()..color = AppColors.receiptGrey);
    _y += rowH;
  }

  // ─── Totals ────────────────────────────────────────────────────────────

  void _totalsBox(
    SaleDetail sale, {
    required ReceiptSettlement receipt,
    List<PaymentEntry>? payments,
  }) {
    final List<_TotalsRow> rows = <_TotalsRow>[];

    final bool hasPrevious = receipt.hasPreviousBalance;
    final double required = receipt.requiredFor(sale.total);
    // طرح الأرقام العشرية بيسيب ذرات سالبة زي -1e-14، وبتتطبع «0.00».
    final double rawBalance = receipt.balanceAfter(sale.total);
    final double newBalance = rawBalance.abs() < 0.005 ? 0 : rawBalance;

    rows.add(_TotalsRow.text(
      'إجمالي الفاتورة',
      _money(sale.total),
      emphasized: !hasPrevious,
    ));

    if (hasPrevious) {
      rows.add(_TotalsRow.text(
        'الرصيد السابق',
        _money(receipt.previousBalance.abs()),
      ));
      rows.add(const _TotalsRow.divider());
      rows.add(_TotalsRow.text(
        'المطلوب',
        _money(required),
        emphasized: true,
      ));
    }

    rows.add(const _TotalsRow.divider());

    // طريقة الدفع: من صفوف الدفع الحقيقية للفاتورة. لو مش متاحة بنسيب السطر
    // بدل ما نخمّن «آجل» — إلا لو الفاتورة فعلًا آجلة (مفيش أي مبلغ مدفوع).
    if (payments != null && payments.isNotEmpty) {
      if (payments.length == 1) {
        rows.add(_TotalsRow.text(
          'طريقة الدفع',
          PaymentEntry.label(payments.first.method),
        ));
      } else {
        for (final PaymentEntry payment in payments) {
          rows.add(_TotalsRow.text(
            PaymentEntry.label(payment.method),
            _money(payment.amount),
          ));
        }
      }
    } else if (payments != null && receipt.collected.abs() < 0.005) {
      rows.add(_TotalsRow.text('طريقة الدفع', 'آجل'));
    }

    rows.add(const _TotalsRow.divider());
    rows.add(_TotalsRow.text(
      'المدفوع',
      _money(receipt.collected),
      emphasized: true,
    ));

    if (hasPrevious || newBalance.abs() > 0.005) {
      rows.add(const _TotalsRow.divider());
      final String label = newBalance > 0.005
          ? 'الرصيد الجديد على العميل'
          : (newBalance < -0.005
              ? 'الرصيد الجديد (له عندنا)'
              : 'الرصيد الجديد');
      rows.add(_TotalsRow.text(
        label,
        _money(newBalance.abs()),
        emphasized: true,
      ));
    }

    _drawTotalsBox(rows);

    if (receipt.hasPendingBalance) {
      _gap(4 * _scale);
      _text(
        'دفعة الرصيد ${_money(receipt.pendingBalance)} لسه مش متسجلة على حساب العميل',
        fontSize: _font(13),
        bold: true,
        color: _danger,
        align: TextAlign.center,
      );
    }
  }

  void _drawTotalsBox(List<_TotalsRow> rows) {
    final double boxPadH = 12 * _scale;
    final double boxPadV = 10 * _scale;
    final double rowGap = 5 * _scale;
    final double dividerGap = 6 * _scale;

    final List<TextPainter?> labelPainters = <TextPainter?>[];
    final List<TextPainter?> valuePainters = <TextPainter?>[];
    double contentH = 0;
    int textRows = 0;

    for (final _TotalsRow row in rows) {
      if (row.isDivider) {
        labelPainters.add(null);
        valuePainters.add(null);
        contentH += dividerGap;
      } else {
        final double fontSize = _font(row.emphasized ? 18 : 16);
        final TextPainter lp = _measure(
          row.label,
          fontSize: fontSize,
          emphasized: true,
        );
        final TextPainter vp = _measure(
          row.value,
          fontSize: fontSize,
          emphasized: row.emphasized,
        );
        labelPainters.add(lp);
        valuePainters.add(vp);
        final double rowH = lp.height > vp.height ? lp.height : vp.height;
        contentH += rowH + (textRows > 0 ? rowGap : 0);
        textRows++;
      }
    }

    final double totalBoxH = contentH + 2 * boxPadV;

    canvas.drawRect(
      Rect.fromLTWH(_paddingH, _y, _contentWidth, totalBoxH),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 * _scale
        ..color = _black,
    );

    double currentY = _y + boxPadV;
    bool isFirstText = true;

    for (int i = 0; i < rows.length; i++) {
      final _TotalsRow row = rows[i];

      if (row.isDivider) {
        final double dy = currentY + dividerGap / 2;
        canvas.drawRect(
          Rect.fromLTWH(
            _paddingH + 4 * _scale,
            dy,
            _contentWidth - 8 * _scale,
            0.6 * _scale,
          ),
          Paint()..color = _dividerColor,
        );
        currentY += dividerGap;
        isFirstText = true;
        continue;
      }

      final TextPainter lp = labelPainters[i]!;
      final TextPainter vp = valuePainters[i]!;
      final double rowH = lp.height > vp.height ? lp.height : vp.height;

      if (!isFirstText) currentY += rowGap;

      lp.paint(
        canvas,
        Offset(_paddingH + _contentWidth - boxPadH - lp.width, currentY),
      );
      vp.paint(canvas, Offset(_paddingH + boxPadH, currentY));

      currentY += rowH;
      isFirstText = false;
    }

    _y += totalBoxH + 4 * _scale;
  }

  // ─── Primitives ────────────────────────────────────────────────────────

  /// Printed under the company's own footer line.
  static const String _systemCredit = 'بواسطة شركة إتقان — نظام حسابي';

  void _footer() {
    final String footer = settings.receiptFooter.trim();
    if (footer.isNotEmpty) {
      _text(footer,
          fontSize: _font(15), color: _grey, align: TextAlign.center);
    }
    _text(_systemCredit,
        fontSize: _font(12), color: _grey, align: TextAlign.center);
    // Paper to cut without slicing the last line.
    for (int i = 0; i < 3; i++) {
      _text(' ', fontSize: _font(14), color: _grey, align: TextAlign.center);
    }
  }

  void _text(
    String text, {
    required double fontSize,
    bool bold = false,
    bool emphasized = false,
    Color color = _black,
    TextAlign align = TextAlign.right,
  }) {
    if (align == TextAlign.center) {
      final TextPainter natural = _measure(text,
          fontSize: fontSize,
          bold: bold,
          emphasized: emphasized,
          color: color,
          align: TextAlign.left,
          maxWidth: double.infinity);
      if (natural.width <= _contentWidth) {
        natural.paint(canvas,
            Offset(_paddingH + (_contentWidth - natural.width) / 2, _y));
        _y += natural.height;
        return;
      }
    }
    final TextPainter painter = _measure(text,
        fontSize: fontSize,
        bold: bold,
        emphasized: emphasized,
        color: color,
        align: align);
    painter.paint(canvas, Offset(_paddingH, _y));
    _y += painter.height;
  }

  void _chip(String text, {required double fontSize}) {
    final TextPainter painter = _measure(text,
        fontSize: fontSize, emphasized: true, align: TextAlign.center);

    final double padH = 24 * _scale;
    final double padV = 8 * _scale;
    final double chipW = painter.width + padH * 2;
    final double chipH = painter.height + padV * 2;
    final double chipX = (_contentWidth - chipW) / 2 + _paddingH;

    final RRect rrect = RRect.fromRectAndRadius(
        Rect.fromLTWH(chipX, _y, chipW, chipH), Radius.circular(4 * _scale));
    canvas.drawRRect(
        rrect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2 * _scale
          ..color = _black);
    painter.paint(canvas, Offset(chipX + padH, _y + padV));

    _y += chipH;
  }

  void _divider() {
    canvas.drawRect(
        Rect.fromLTWH(_paddingH, _y, _contentWidth, 0.7 * _scale),
        Paint()..color = AppColors.receiptGreyDark);
    _y += 1 * _scale;
  }

  void _doubleDivider() {
    _divider();
    _gap(2 * _scale);
    _divider();
  }

  void _gap(double pixels) {
    _y += pixels;
  }

  TextPainter _measure(
    String text, {
    required double fontSize,
    bool bold = false,
    bool emphasized = false,
    Color color = _black,
    TextAlign align = TextAlign.right,
    double? maxWidth,
  }) {
    final ({String? family, FontWeight weight}) style =
        _fontFor(emphasized: bold || emphasized);

    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: fontSize * _scale,
          color: color,
          fontFamily: style.family,
          fontWeight: style.weight,
          height: 1.15,
        ),
      ),
      textDirection: TextDirection.rtl,
      textAlign: align,
    );
    painter.layout(maxWidth: maxWidth ?? _contentWidth);
    return painter;
  }

  // ─── Numbers and dates ─────────────────────────────────────────────────

  /// `1,250.50` with the currency label when the company prints one. Whole
  /// amounts drop the `.00`, exactly as Hesabi's receipts do.
  String _money(double value) {
    final double abs = value.abs();
    final String absFixed = abs.toStringAsFixed(2);
    final bool negative = value < 0 && absFixed != '0.00';

    final String body;
    if (abs == abs.roundToDouble()) {
      body = _thousands(abs.toInt().toString());
    } else {
      final int dot = absFixed.indexOf('.');
      body =
          '${_thousands(absFixed.substring(0, dot))}${absFixed.substring(dot)}';
    }
    final String text = '${negative ? '-' : ''}$body';
    return _currency.isEmpty ? text : '$text $_currency';
  }

  static String _thousands(String digits) {
    final StringBuffer buffer = StringBuffer();
    for (int i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }

  static String _qty(double value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value.toStringAsFixed(2);
  }

  static const List<String> _days = <String>[
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  static String _dayAndDate(DateTime value) {
    final DateTime local = value.toLocal();
    final String day = _days[(local.weekday - 1).clamp(0, 6)];
    final String y = local.year.toString().padLeft(4, '0');
    final String m = local.month.toString().padLeft(2, '0');
    final String d = local.day.toString().padLeft(2, '0');
    final int h24 = local.hour;
    final int h12 = h24 == 0 ? 12 : (h24 > 12 ? h24 - 12 : h24);
    final String ampm = h24 >= 12 ? 'م' : 'ص';
    final String hh = h12.toString().padLeft(2, '0');
    final String mm = local.minute.toString().padLeft(2, '0');
    return '$day، $y/$m/$d — $hh:$mm $ampm';
  }
}

class _Cell {
  const _Cell(
    this.text, {
    required this.width,
    this.bold = false,
    this.align = TextAlign.right,
  });

  final String text;
  final double width;
  final bool bold;
  final TextAlign align;
}

class _TotalsRow {
  const _TotalsRow.text(this.label, this.value, {this.emphasized = false})
      : isDivider = false;

  const _TotalsRow.divider()
      : label = '',
        value = '',
        emphasized = false,
        isDivider = true;

  final String label;
  final String value;
  final bool emphasized;
  final bool isDivider;
}
