import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../../pos/domain/pos_models.dart'; // For PaymentEntry
import '../../data/invoice_settings_repository.dart';
import '../../domain/receipt_settlement.dart';
import '../../domain/sales_models.dart';
import 'direct_invoice_printer.dart';
import 'invoice_pdf_builder.dart';
import '../../../../core/errors/user_message.dart';

class InvoicePrinter {
  static const _C_primary = Color(0xFF00897B);
  static const _C_danger = Color(0xFFC62828);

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
      );
      if (!context.mounted) return;
      Navigator.of(context).pop();
      await Printing.layoutPdf(
        onLayout: (_) => bytes,
        name: 'Invoice_${sale.invoiceNumber}',
      );
    } catch (e) {
      if (!context.mounted) return;
      Navigator.of(context).pop();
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
