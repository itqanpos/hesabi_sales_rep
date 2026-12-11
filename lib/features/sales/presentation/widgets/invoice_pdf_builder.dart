// lib/features/sales/presentation/widgets/invoice_pdf_builder.dart

import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../../core/printing/company_logo.dart';
import '../../../pos/domain/pos_models.dart' show PaymentEntry;
import '../../data/invoice_settings_repository.dart';
import '../../domain/receipt_settlement.dart';
import '../../domain/sales_models.dart';
import 'receipt_raster.dart';

/// فاتورة المبيعات كـPDF — نفس ورقة الطباعة الحراري بالحرف.
///
/// الورق الحراري والـPDF لازم يطلعوا نفس الفاتورة بنفس الترتيب والفواصل
/// والأسماء، لأن المندوب بيطبع على الطابعة وبعت الفاتورة PDF لنفس العميل.
/// عشان كده الـPDF مش بيبني شكل تاني: بياخد نفس الصورة اللي بتتبعت للطابعة
/// (بمقاس أكبر بكتير للطباعة) ويحطها في صفحة بعرض الورق. ده كمان بيخلي
/// العربي يتشكّل بمحرك فلاتر زي الورق بالظبط — مكتبة الـPDF بتشكّل العربي
/// بجدول بديل وبتطلع بعض الحروف مرسومة غلط، والورق الحراري سليم.
class PdfInvoiceBuilder {
  /// دقة رسم الـPDF: 5 أضعاف عرض الطابعة (576 نقطة)، يعني حوالي 900 نقطة
  /// في البوصة على ورق 80 مم — كفاية إن الورقة تتطبع على A4 من غير تكسير.
  static const double _renderScale = 5;

  static Future<Uint8List> build({
    required SaleDetail sale,
    required String companyName,
    required String branchName,
    required String companyPhone,
    required InvoiceSettings settings,
    String? repName,
    // الأرقام دي بقت جوه [settlement] (المجمّدة على الفاتورة وقت تأكيدها)،
    // فبنستقبلها للتوافق مع نداءات الشاشات القديمة وبنسيبها.
    double? previousBalance,
    double? newBalance,
    ReceiptSettlement? settlement,
    List<PaymentEntry>? payments,
    // عنوان العميل مش على الورق الحراري، فمش بيتطبع في الـPDF كمان: الورقة
    // والملف لازم يطلعوا نفس الحاجة. بنستقبل الباراميتر للتوافق بس.
    String? customerAddress,
  }) async {
    final Uint8List? logoBytes = await CompanyLogo.load(settings.logoUrl);

    final img.Image paper = await ReceiptRaster.invoice(
      settings: settings,
      sale: sale,
      companyName: companyName,
      branchName: branchName,
      companyPhone: companyPhone,
      repName: repName,
      settlement: settlement,
      payments: payments,
      logoBytes: logoBytes,
      pixelRatio: _renderScale,
    );

    // PNG للطباعة: النص بيطلع حاد من غير أي تشويش ضغط.
    final Uint8List png = Uint8List.fromList(img.encodePng(paper, level: 6));

    final double widthMm = settings.paperWidthMm;
    final double heightMm = widthMm * paper.height / paper.width;
    final PdfPageFormat pageFormat = PdfPageFormat(
      widthMm * PdfPageFormat.mm,
      heightMm * PdfPageFormat.mm,
    );

    final pw.Document document = pw.Document(
      title: sale.invoiceNumber ?? sale.id,
      author: companyName,
      creator: 'Hesabi',
    );

    document.addPage(
      pw.Page(
        pageFormat: pageFormat,
        margin: pw.EdgeInsets.zero,
        build: (pw.Context context) => pw.Image(
          pw.MemoryImage(png),
          width: pageFormat.width,
          height: pageFormat.height,
          fit: pw.BoxFit.fill,
        ),
      ),
    );

    return document.save();
  }
}
