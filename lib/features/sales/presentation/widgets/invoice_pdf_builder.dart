import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import '../../../../core/time/company_time.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../pos/domain/pos_models.dart'; // لاستخدام PaymentEntry
import '../../data/invoice_settings_repository.dart';
import '../../domain/receipt_settlement.dart';
import '../../domain/sales_models.dart';

class PdfInvoiceBuilder {
  // Cache
  static pw.Font? _regularFontCache;
  static pw.Font? _boldFontCache;
  static String? _logoUrlCache;
  static pw.Image? _logoImageCache;

  static Future<pw.Font> _loadRegularFont() async {
    _regularFontCache ??= pw.Font.ttf(
        await rootBundle.load('assets/fonts/Cairo-Regular.ttf'));
    return _regularFontCache!;
  }

  static Future<pw.Font> _loadBoldFont() async {
    _boldFontCache ??= pw.Font.ttf(
        await rootBundle.load('assets/fonts/Cairo-Bold.ttf'));
    return _boldFontCache!;
  }

  static Future<pw.Image?> _loadLogo(String? url) async {
    if (url == null || url.trim().isEmpty) return null;
    if (_logoUrlCache == url) return _logoImageCache;

    try {
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        _logoImageCache = pw.Image(
          pw.MemoryImage(response.bodyBytes),
          height: 45,
        );
        _logoUrlCache = url;
        return _logoImageCache;
      }
    } catch (_) {}
    return null;
  }

  static Future<Uint8List> build({
    required SaleDetail sale,
    required String companyName,
    required String branchName,
    required String companyPhone,
    required InvoiceSettings settings,
    String? repName,
    // ⬇️ بيانات إضافية لمطابقة Hesabi
    double? previousBalance,
    double? newBalance,
    ReceiptSettlement? settlement,
    List<PaymentEntry>? payments,
    String? customerAddress,
    /// سطر بيقول إن رقم الفاتورة مؤقت (بيعة لسه على الجهاز). null في الطباعة
    /// العادية.
    String? temporaryReferenceNote,
  }) async {
    final fontRegular = await _loadRegularFont();
    final fontBold = await _loadBoldFont();
    final companyLogo = await _loadLogo(settings.logoUrl);

    final theme = pw.ThemeData.withFont(base: fontRegular, bold: fontBold);

    // ارتفاع ديناميكي
    final lineCount = sale.items.length;
    // +25mm of blank paper under the footer so the slip can be cut or torn
    // without clipping the last line.
    final baseMm = 205.0 +
        (lineCount * 14.0) +
        (payments != null ? payments.length * 5 : 0) +
        (temporaryReferenceNote != null ? 14.0 : 0);
    final pageFormat = PdfPageFormat(
      settings.paperWidthMm * PdfPageFormat.mm,
      baseMm * PdfPageFormat.mm,
    );

    final document = pw.Document(
      theme: theme,
      title: 'Invoice ${sale.invoiceNumber ?? ''}',
      author: companyName,
    );

    document.addPage(
      pw.Page(
        pageFormat: pageFormat,
        margin: const pw.EdgeInsets.all(4),
        textDirection: pw.TextDirection.rtl,
        build: (pw.Context context) => pw.Container(
          color: PdfColors.white,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              _buildHeader(
                title: 'فاتورة مبيعات',
                companyName: companyName,
                branchName: branchName,
                companyPhone: companyPhone,
                logo: companyLogo,
                settings: settings,
              ),
              pw.SizedBox(height: 6),
              _divider(),
              pw.SizedBox(height: 6),
              _buildMetaBlock(
                sale,
                repName: repName,
                customerAddress: customerAddress,
                settings: settings,
              ),
              if (temporaryReferenceNote != null) ...[
                pw.SizedBox(height: 6),
                _buildTemporaryNote(temporaryReferenceNote, settings),
              ],
              pw.SizedBox(height: 6),
              _divider(),
              pw.SizedBox(height: 6),
              _buildItemsTable(sale, settings),
              pw.SizedBox(height: 8),
              _buildTotalsSection(
                sale,
                previousBalance: previousBalance,
                newBalance: newBalance,
                settlement: settlement,
                payments: payments,
                settings: settings,
              ),
              if (settings.showQrOnPrint) ...[
                pw.SizedBox(height: 8),
                _buildQrCode(sale),
              ],
              pw.SizedBox(height: 12),
              _buildFooter(settings),
            ],
          ),
        ),
      ),
    );

    return document.save();
  }

  static pw.TextStyle _style({
    required double baseSize,
    required InvoiceSettings settings,
    bool forceBold = false,
  }) {
    final size = baseSize * (baseSize > 10 ? settings.fontScale : 1.0);
    return pw.TextStyle(
      fontSize: size,
      fontWeight: (forceBold || settings.isBold)
          ? pw.FontWeight.bold
          : pw.FontWeight.normal,
      color: PdfColors.black,
      // مكتبة الـPDF بتحسب عرض المسافة أضيق من الطبيعي (~0.1em بدل ~0.25em)،
      // فالكلمات العربية بتطلع ملزوقة («أرزمصري»). الضرب في 2.5 بيرجّعها
      // لعرض طبيعي — مقاس على PDF مطبوع ومقارن بمسافات الإيصال الحراري.
      wordSpacing: _wordSpacing,
    );
  }

  /// إطار أحمر بسطر واحد: المرجع المؤقت مش رقم الفاتورة النهائي.
  static pw.Widget _buildTemporaryNote(
    String note,
    InvoiceSettings settings,
  ) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.red700, width: 0.8),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(2)),
      ),
      child: pw.Text(
        note,
        textAlign: pw.TextAlign.center,
        style: _style(baseSize: 8, settings: settings, forceBold: true)
            .copyWith(color: PdfColors.red700),
      ),
    );
  }

  static pw.Widget _buildHeader({
    required String title,
    required String companyName,
    required String branchName,
    required String companyPhone,
    required pw.Image? logo,
    required InvoiceSettings settings,
  }) {
    return pw.Column(
      children: [
        if (logo != null) ...[
          pw.Center(child: logo),
          pw.SizedBox(height: 4),
        ],
        pw.Text(companyName, style: _style(baseSize: 12, settings: settings, forceBold: true), textAlign: pw.TextAlign.center),
        pw.SizedBox(height: 2),
        pw.Text(branchName, style: _style(baseSize: 8, settings: settings), textAlign: pw.TextAlign.center),
        if (companyPhone.isNotEmpty) ...[
          pw.SizedBox(height: 2),
          pw.Text(companyPhone, style: _style(baseSize: 8, settings: settings), textAlign: pw.TextAlign.center),
        ],
        pw.SizedBox(height: 8),
        pw.Center(
          child: pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.black, width: 0.8),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
            ),
            child: pw.Text(title, style: _style(baseSize: 10, settings: settings, forceBold: true)),
          ),
        ),
      ],
    );
  }

  static pw.Widget _buildMetaBlock(
    SaleDetail sale, {
    String? repName,
    String? customerAddress,
    required InvoiceSettings settings,
  }) {
    // بتوقيت الشركة، مش UTC: التواريخ بتيجي من Supabase كـUTC، وطباعتها
    // زي ما هي كانت بتطلع الوقت متأخر ساعتين (بيعة 3:31 م → «1:31 م»).
    final DateTime saleAt = CompanyTime.of(sale.saleDate);
    final dayName = DateFormat('EEEE', 'ar').format(saleAt);
    final datePart = DateFormat('yyyy/MM/dd', 'en').format(saleAt);
    final hour = saleAt.hour;
    final hour12 = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour);
    final minute = saleAt.minute.toString().padLeft(2, '0');
    final ampm = hour >= 12 ? 'م' : 'ص';
    final formattedDate = '$dayName $datePart - ${hour12.toString().padLeft(2, '0')}:$minute $ampm';

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        _metaRow('رقم الفاتورة', sale.invoiceNumber ?? '-', settings: settings),
        _metaRow('التاريخ', formattedDate, settings: settings),
        if (repName != null && repName.trim().isNotEmpty)
          _metaRow('المندوب', repName, settings: settings),
        if (sale.customerName.isNotEmpty)
          _metaRow('العميل', sale.customerName, settings: settings),
        if (customerAddress != null && customerAddress.trim().isNotEmpty)
          _metaRow('العنوان', customerAddress, settings: settings),
        if (sale.customerPhone != null && sale.customerPhone!.isNotEmpty)
          _metaRow('هاتف العميل', sale.customerPhone!, settings: settings),
      ],
    );
  }

  static pw.Widget _metaRow(String label, String value, {required InvoiceSettings settings}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 60,
            child: pw.Text('$label:', style: _style(baseSize: 8, settings: settings, forceBold: true), textAlign: pw.TextAlign.right),
          ),
          pw.SizedBox(width: 4),
          pw.Expanded(
            child: pw.Text(value, style: _style(baseSize: 8, settings: settings), textAlign: pw.TextAlign.left),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildItemsTable(SaleDetail sale, InvoiceSettings settings) {
    final columnWidths = <int, pw.TableColumnWidth>{
      0: const pw.FlexColumnWidth(2.0), // الإجمالي
      1: const pw.FlexColumnWidth(1.5), // السعر
      2: const pw.FlexColumnWidth(1.5), // الكمية
      3: const pw.FlexColumnWidth(4.0), // الصنف
      4: const pw.FlexColumnWidth(0.5), // م
    };

    double totalQuantity = 0;
    for (final line in sale.items) {
      totalQuantity += line.quantity;
    }

    final rows = <pw.TableRow>[
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: PdfColors.grey300),
        children: [
          _cell('الإجمالي', settings: settings, bold: true, center: true),
          _cell('السعر', settings: settings, bold: true, center: true),
          _cell('الكمية', settings: settings, bold: true, center: true),
          _cell('الصنف', settings: settings, bold: true, right: true),
          _cell('م', settings: settings, bold: true, center: true),
        ],
      ),
    ];

    for (int i = 0; i < sale.items.length; i++) {
      final line = sale.items[i];
      rows.add(pw.TableRow(
        children: [
          _cell(_money(line.lineTotal, settings), settings: settings, center: true, bold: true),
          _cell(_money(line.unitPrice, settings), settings: settings, center: true),
          _cell('${_formatQty(line.quantity)}\n${line.unitName}', settings: settings, center: true),
          _cell(line.productName, settings: settings, right: true),
          _cell('${i + 1}', settings: settings, center: true),
        ],
      ));
    }

    // المجموع الفرعي = مجموع البنود **قبل** الخصم والضريبة، زي ما القاعدة
    // بتخزّنه (create_offline_sale: subtotal = Σ qty×price، و
    // total = subtotal − discount + tax). قبل كده كان بيطبع `sale.total` هنا،
    // فالبند يطلع 64 والصف يقول 59 من غير سطر خصم يفسّر الفرق.
    rows.add(pw.TableRow(
      decoration: const pw.BoxDecoration(color: PdfColors.grey100),
      children: [
        _cell(_money(sale.subtotal, settings), settings: settings, center: true, bold: true),
        _cell('', settings: settings),
        _cell(_formatQty(totalQuantity), settings: settings, center: true, bold: true),
        _cell('المجموع الفرعي', settings: settings, bold: true, right: true),
        _cell('', settings: settings),
      ],
    ));

    // الخصم والضريبة بينهم وبين الإجمالي: من غيرهم الورق بيبقى فيه رقمين
    // مختلفين لنفس الحاجة، والعميل بيشوف 64 في البند و59 في الإجمالي.
    if (sale.discount.abs() > 0.005) {
      rows.add(_amountRow('خصم', '- ${_money(sale.discount, settings)}',
          settings: settings));
    }
    if (sale.taxAmount.abs() > 0.005) {
      rows.add(_amountRow('ضريبة', _money(sale.taxAmount, settings),
          settings: settings));
    }

    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey700, width: 0.4),
      defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
      columnWidths: columnWidths,
      children: rows,
    );
  }

  /// سطر مبلغ في نفس جدول البنود (الخصم والضريبة): المبلغ في عمود
  /// «الإجمالي» والاسم في عمود «الصنف».
  static pw.TableRow _amountRow(
    String label,
    String value, {
    required InvoiceSettings settings,
  }) {
    return pw.TableRow(
      children: [
        _cell(value, settings: settings, center: true, bold: true),
        _cell('', settings: settings),
        _cell('', settings: settings),
        _cell(label, settings: settings, bold: true, right: true),
        _cell('', settings: settings),
      ],
    );
  }

  static pw.Widget _cell(String text, {required InvoiceSettings settings, bool bold = false, bool center = false, bool right = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 2, vertical: 4),
      child: pw.Text(
        text,
        style: _style(baseSize: 7, settings: settings, forceBold: bold),
        textAlign: center ? pw.TextAlign.center : (right ? pw.TextAlign.right : pw.TextAlign.left),
        maxLines: 2,
        overflow: pw.TextOverflow.clip,
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //   Totals Section (مطابق لـ Hesabi)
  // ═══════════════════════════════════════════════════════════════════════════
  static pw.Widget _buildTotalsSection(
    SaleDetail sale, {
    double? previousBalance,
    double? newBalance,
    ReceiptSettlement? settlement,
    List<PaymentEntry>? payments,
    required InvoiceSettings settings,
  }) {
    // مع تسوية: الورق بيتحسب من كل اللي اتقبض فعلًا، مش من paid_amount
    // المسقوف عند إجمالي الفاتورة. من غير تسوية (إعادة طباعة قديمة) بنرجع
    // لنفس السلوك القديم.
    final double prevBal = settlement?.previousBalance ?? previousBalance ?? 0;
    final double totalRequired = sale.total + prevBal;
    final double collected = settlement?.collected ?? sale.paidAmount;
    final double newBal = settlement?.balanceAfter(sale.total) ??
        newBalance ??
        (totalRequired - sale.paidAmount);
    final double pending = settlement?.pendingBalance ?? 0;

    return pw.Container(
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.black, width: 0.8),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          _row('إجمالي الفاتورة', _money(sale.total, settings), settings: settings, bold: false),

          // Printed even when it is zero: the paper has to carry the same
          // lines as the حسابي template, and a missing row reads as a bug.
          _miniDivider(),
          _row('الرصيد السابق', _money(prevBal, settings), settings: settings, bold: false),
          _miniDivider(),
          _row('المطلوب', _money(totalRequired, settings), settings: settings, bold: true),

          if (payments != null && payments.isNotEmpty) ...[
            _miniDivider(),
            ...payments.map((p) => _row(
                  PaymentEntry.label(p.method),
                  _money(p.amount, settings),
                  settings: settings,
                  bold: false,
                )),
          ] else if (collected > 0) ...[
            _miniDivider(),
            _row('طريقة الدفع', 'نقدي', settings: settings, bold: false),
          ],

          _miniDivider(),
          _row('المدفوع', _money(collected, settings), settings: settings, bold: true),

          if (prevBal != 0 || newBal != 0) ...[
            _miniDivider(),
            _row('الرصيد الجديد', _money(newBal.abs(), settings), settings: settings, bold: true),
            if (newBal < -0.005)
              pw.Text('(رصيد دائن للعميل)', style: _style(baseSize: 6, settings: settings), textAlign: pw.TextAlign.right),
          ],

          if (pending > 0) ...[
            _miniDivider(),
            pw.Text(
              'دفعة الرصيد ${_money(pending, settings)} لسه مش متسجلة على حساب العميل — هتتبعت أول ما النت يرجع.',
              style: _style(baseSize: 7, settings: settings, forceBold: true)
                  .copyWith(color: PdfColors.red700),
              textAlign: pw.TextAlign.right,
            ),
          ],
        ],
      ),
    );
  }

  static pw.Widget _row(String label, String value, {required InvoiceSettings settings, bool bold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: _style(baseSize: bold ? 9 : 8, settings: settings, forceBold: bold)),
          pw.Text(value, style: _style(baseSize: bold ? 9 : 8, settings: settings, forceBold: bold)),
        ],
      ),
    );
  }

  static pw.Widget _miniDivider() => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2),
        child: pw.Container(height: 0.3, color: PdfColors.grey500),
      );

  static pw.Widget _divider() => pw.Container(height: 0.5, color: PdfColors.grey600);

  static pw.Widget _buildQrCode(SaleDetail sale) {
    final data = 'INV:${sale.invoiceNumber ?? ''}|TOTAL:${sale.total.toStringAsFixed(2)}';
    return pw.Center(
      child: pw.BarcodeWidget(
        barcode: pw.Barcode.qrCode(),
        data: data,
        width: 55,
        height: 55,
      ),
    );
  }

  /// Printed under the company's own footer line: which program made the
  /// paper.
  /// معامل عرض المسافة بين الكلمات. القيمة الافتراضية في المكتبة (1) بتطلع
  /// مسافة أضيق من الطبيعي بمرة ونص تقريبًا، فالكلام العربي بيبان ملزوق.
  static const double _wordSpacing = 2.5;

  static const String systemCredit = 'بواسطة شركة إتقان — نظام حسابي';

  static pw.Widget _buildFooter(InvoiceSettings settings) {
    final String message = settings.receiptFooter.trim();
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: <pw.Widget>[
        if (message.isNotEmpty) ...[
          pw.Text(message, style: _style(baseSize: 8, settings: settings, forceBold: true), textAlign: pw.TextAlign.center),
          pw.SizedBox(height: 3),
        ],
        pw.Text(
          systemCredit,
          style: _style(baseSize: 6, settings: settings).copyWith(color: PdfColors.grey600),
          textAlign: pw.TextAlign.center,
        ),
      ],
    );
  }

  static String _money(double value, InvoiceSettings settings) {
    final formatted = NumberFormat('#,##0.00', 'en').format(value);
    return settings.showCurrencySymbol ? '$formatted ج.م' : formatted;
  }

  static String _formatQty(double value) {
    if (value == value.roundToDouble()) return value.toStringAsFixed(0);
    return value.toStringAsFixed(2);
  }
}
