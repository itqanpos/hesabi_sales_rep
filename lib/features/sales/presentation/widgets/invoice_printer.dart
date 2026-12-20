import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';

import '../../../pos/domain/pos_models.dart'; // For PaymentEntry
import '../../data/invoice_settings_repository.dart';
import '../../domain/receipt_settlement.dart';
import '../../domain/sales_models.dart';
import 'direct_invoice_printer.dart';
import 'invoice_pdf_builder.dart';
import '../../../../core/errors/user_message.dart';
import '../../../../core/telemetry/telemetry.dart';

class InvoicePrinter {
  static const _C_primary = AppColors.primary;
  static const _C_danger = AppColors.danger;

  static Future<void> print({
    required BuildContext context,
    required SaleDetail sale,
    required String companyName,
    required String branchName,
    required String companyPhone,
    required InvoiceSettings settings,
    String? repName,
    double? previousBalance,
    double? newBalance,
    ReceiptSettlement? settlement,
    List<PaymentEntry>? payments,
    String? customerAddress,
    String? temporaryNote,
  }) async {
    if (!kIsWeb && Platform.isAndroid) {
      return DirectInvoicePrinter.print(
        context: context,
        sale: sale,
        companyName: companyName,
        branchName: branchName,
        companyPhone: companyPhone,
        settings: settings,
        repName: repName,
        settlement: settlement,
        payments: payments,
        temporaryNote: temporaryNote,
      );
    }
    return _printViaPdf(
      context: context,
      sale: sale,
      companyName: companyName,
      branchName: branchName,
      companyPhone: companyPhone,
      settings: settings,
      repName: repName,
      previousBalance: previousBalance,
      newBalance: newBalance,
      settlement: settlement,
      payments: payments,
      customerAddress: customerAddress,
      temporaryReferenceNote: temporaryNote,
    );
  }

  static Future<void> share({
    required BuildContext context,
    required SaleDetail sale,
    required String companyName,
    required String branchName,
    required String companyPhone,
    required InvoiceSettings settings,
    String? repName,
    double? previousBalance,
    double? newBalance,
    ReceiptSettlement? settlement,
    List<PaymentEntry>? payments,
    String? customerAddress,
    String? temporaryNote,
  }) async {
    return _shareViaPdf(
      context: context,
      sale: sale,
      companyName: companyName,
      branchName: branchName,
      companyPhone: companyPhone,
      settings: settings,
      repName: repName,
      previousBalance: previousBalance,
      newBalance: newBalance,
      settlement: settlement,
      payments: payments,
      customerAddress: customerAddress,
      temporaryReferenceNote: temporaryNote,
    );
  }

  static Future<void> _printViaPdf({
    required BuildContext context,
    required SaleDetail sale,
    required String companyName,
    required String branchName,
    required String companyPhone,
    required InvoiceSettings settings,
    String? repName,
    double? previousBalance,
    double? newBalance,
    ReceiptSettlement? settlement,
    List<PaymentEntry>? payments,
    String? customerAddress,
    String? temporaryReferenceNote,
  }) async {
    _showLoading(context);
    // الشاشة اللي فوق (سبينر التحميل) لازم تتقفل مهما حصل: سبينر عالق =
    // الشاشة متجمّدة والكاشير مش عارف إذا الطباعة شغالة ولا لأ.
    bool loadingOpen = true;
    void closeLoading() {
      if (!loadingOpen) return;
      loadingOpen = false;
      if (context.mounted) Navigator.of(context).pop();
    }

    try {
      final bytes = await PdfInvoiceBuilder.build(
        sale: sale,
        companyName: companyName,
        branchName: branchName,
        companyPhone: companyPhone,
        settings: settings,
        repName: repName,
        previousBalance: previousBalance,
        newBalance: newBalance,
        settlement: settlement,
        payments: payments,
        customerAddress: customerAddress,
        temporaryReferenceNote: temporaryReferenceNote,
      );
      closeLoading();
      if (!context.mounted) return;

      final bool printed = await Printing.layoutPdf(
        onLayout: (_) => bytes,
        name: 'Invoice_${sale.invoiceNumber}',
      );

      // على الويب الطباعة بتمر على المتصفح: لو نافذة الطباعة اتقفلت أو
      // المتصفح رفضها، بننزّل الملف بدل ما الكاشير يمشي من غير ورقة.
      if (!printed && context.mounted) {
        await Printing.sharePdf(
          bytes: bytes,
          filename: 'Invoice_${sale.invoiceNumber}.pdf',
        );
        if (context.mounted) {
          _snack(context, 'الطباعة ما تمّتش — نزّلنا الفاتورة PDF بدلها.');
        }
      }
    } catch (e, st) {
      closeLoading();
      // الخطأ بيتسجل عشان يبان في لوحة المتابعة لو تكرر على جهاز عميل.
      Telemetry.reportError(e, st, kind: 'print');
      if (!context.mounted) return;
      _snack(context, 'تعذر الطباعة: ${userMessage(e)}');
    }
  }

  static Future<void> _shareViaPdf({
    required BuildContext context,
    required SaleDetail sale,
    required String companyName,
    required String branchName,
    required String companyPhone,
    required InvoiceSettings settings,
    String? repName,
    double? previousBalance,
    double? newBalance,
    ReceiptSettlement? settlement,
    List<PaymentEntry>? payments,
    String? customerAddress,
    String? temporaryReferenceNote,
  }) async {
    _showLoading(context);
    try {
      final bytes = await PdfInvoiceBuilder.build(
        sale: sale,
        companyName: companyName,
        branchName: branchName,
        companyPhone: companyPhone,
        settings: settings,
        repName: repName,
        previousBalance: previousBalance,
        newBalance: newBalance,
        settlement: settlement,
        payments: payments,
        customerAddress: customerAddress,
        temporaryReferenceNote: temporaryReferenceNote,
      );
      if (!context.mounted) return;
      Navigator.of(context).pop();
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'فاتورة_${sale.invoiceNumber}.pdf',
        subject: 'فاتورة رقم ${sale.invoiceNumber}',
        body: 'مرحباً، هذه فاتورتكم من $companyName',
      );
    } catch (e) {
      if (!context.mounted) return;
      Navigator.of(context).pop();
      _snack(context, 'تعذر المشاركة: ${userMessage(e)}');
    }
  }

  static void _showLoading(BuildContext context) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: CircularProgressIndicator(color: _C_primary),
      ),
    );
  }

  static void _snack(BuildContext context, String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: _C_danger),
    );
  }
}
