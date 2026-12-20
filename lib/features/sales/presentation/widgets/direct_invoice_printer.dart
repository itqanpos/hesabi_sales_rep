import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_pos_printer_platform_image_3/flutter_pos_printer_platform_image_3.dart';
import 'package:image/image.dart' as img;
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';

import '../../../../core/printing/company_logo.dart';
import '../../../pos/domain/pos_models.dart' show PaymentEntry;
import '../../data/invoice_settings_repository.dart';
import '../../domain/receipt_settlement.dart';
import '../../domain/sales_models.dart';
import 'bluetooth_printer_service.dart';
import 'print_failure.dart';
import 'receipt_raster.dart';

class DirectInvoicePrinter {
  static const _C_primary = AppColors.primary;
  static const _C_danger = AppColors.danger;
  static const _C_success = AppColors.success;

  /// Print invoice via the rep's bluetooth thermal printer.
  /// Uses `settings.paperWidth` to choose 58mm or 80mm.
  ///
  /// The rep picks a printer once. It is saved, and every print after that
  /// goes straight to it: no picker, no six-second discovery. The picker only
  /// comes back when nothing is saved yet or the saved printer is off or out
  /// of range — and then the printer picked becomes the saved one. Changing it
  /// is in الإعدادات → طابعة البلوتوث.
  static Future<void> print({
    required BuildContext context,
    required SaleDetail sale,
    required String companyName,
    required String branchName,
    required String companyPhone,
    required InvoiceSettings settings,
    String? repName,
    ReceiptSettlement? settlement,
    List<PaymentEntry>? payments,
    String? temporaryNote,
  }) async {
    _showLoading(context);

    try {
      // الطابعة المحفوظة: اتصال مباشر، من غير بحث ومن غير سؤال.
      final PrinterDevice? saved = await BluetoothPrinterService.savedDevice();
      PrinterDevice? printer;
      if (saved != null && await BluetoothPrinterService.connect(saved)) {
        printer = saved;
      }

      if (printer == null) {
        // أول طباعة، أو الطابعة المحفوظة مش متاحة دلوقتي.
        final List<PrinterDevice> printers =
            await BluetoothPrinterService.discoverPrinters();

        if (printers.isEmpty) {
          throw PrintFailure(
            saved == null
                ? 'لا توجد طابعات بلوتوث مقترنة. اذهب لإعدادات البلوتوث واقترن بالطابعة أولاً.'
                : 'الطابعة المحفوظة (${saved.name}) مش متاحة، ومفيش طابعات مقترنة تانية. اتأكد إنها مشغّلة وقريبة.',
          );
        }

        if (!context.mounted) return;
        Navigator.of(context).pop();

        final PrinterDevice? selected =
            await showModalBottomSheet<PrinterDevice>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (_) => _PrinterSelectSheet(
            printers: printers,
            savedAddress: saved?.address,
          ),
        );
        if (selected == null) return;

        if (!context.mounted) return;
        _showLoading(context);

        final bool connected = await BluetoothPrinterService.connect(selected);
        if (!connected) {
          throw const PrintFailure(
            'تعذّر الاتصال بالطابعة. اتأكد إنها مشغّلة وقريبة.',
          );
        }
        printer = selected;
      }

      final List<int> bytes = await _buildRasterBytes(
        image: await ReceiptRaster.invoice(
          settings: settings,
          sale: sale,
          companyName: companyName,
          branchName: branchName,
          companyPhone: companyPhone,
          repName: repName,
          settlement: settlement,
          payments: payments,
          temporaryNote: temporaryNote,
          // نفس الشعار اللي في الـPDF، فوق اسم الشركة زي حسابي.
          logoBytes: await CompanyLogo.load(settings.logoUrl),
        ),
        is58mm: settings.is58mm,
      );

      final sent = await BluetoothPrinterService.writeBytes(bytes);
      if (!sent) {
        throw const PrintFailure(
          'الطابعة لم تستقبل البيانات. اتأكد إنها متصلة ومشغّلة.',
        );
      }

      await BluetoothPrinterService.disconnect();

      if (!context.mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('✅ تمت الطباعة على ${printer.name}'),
          backgroundColor: _C_success,
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (error, stackTrace) {
      debugPrint('Invoice print failed: $error\n$stackTrace');
      if (!context.mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('فشلت الطباعة: ${_message(error)}'),
          backgroundColor: _C_danger,
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  /// Test print — used from settings page.
  static Future<void> printTest(
    BuildContext context, {
    InvoiceSettings? settings,
  }) async {
    _showLoading(context);
    final InvoiceSettings effective = settings ?? InvoiceSettings.defaults();

    try {
      final String? address =
          await BluetoothPrinterService.getSavedPrinterAddress();
      if (address == null) {
        throw const PrintFailure(
          'مفيش طابعة محفوظة. اقترن بالطابعة من الإعدادات أولاً.',
        );
      }

      final List<PrinterDevice> printers =
          await BluetoothPrinterService.discoverPrinters();
      PrinterDevice? device;
      for (final PrinterDevice candidate in printers) {
        if (candidate.address == address) device = candidate;
      }
      if (device == null) {
        throw const PrintFailure(
          'الطابعة المحفوظة مش ظاهرة دلوقتي. اتأكد إنها مشغّلة ومقترنة.',
        );
      }

      final bool connected = await BluetoothPrinterService.connect(device);
      if (!connected) {
        throw const PrintFailure(
          'تعذّر الاتصال بالطابعة. اتأكد إنها مشغّلة وقريبة.',
        );
      }

      final List<int> bytes = await _buildRasterBytes(
        image: await ReceiptRaster.testPage(settings: effective),
        is58mm: effective.is58mm,
      );

      final bool sent = await BluetoothPrinterService.writeBytes(bytes);
      if (!sent) {
        throw const PrintFailure(
          'الطابعة لم تستقبل البيانات. اتأكد إنها متصلة ومشغّلة.',
        );
      }

      await BluetoothPrinterService.disconnect();

      if (!context.mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✅ تم إرسال ورقة الاختبار'),
          backgroundColor: _C_success,
        ),
      );
    } catch (error, stackTrace) {
      debugPrint('Print test failed: $error\n$stackTrace');
      if (!context.mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('فشل الاختبار: ${_message(error)}'),
          backgroundColor: _C_danger,
        ),
      );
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

  /// Wraps the drawn receipt in the printer commands around it.
  ///
  /// The receipt itself is an image: `esc_pos_utils_plus` encodes text with
  /// Latin-1, so Arabic throws `Invalid argument (string): Contains invalid
  /// characters.` before anything reaches the printer, and these printers have
  /// no Arabic code page to switch to.
  static Future<List<int>> _buildRasterBytes({
    required img.Image image,
    required bool is58mm,
  }) async {
    final CapabilityProfile profile = await CapabilityProfile.load();
    final Generator generator = Generator(
      is58mm ? PaperSize.mm58 : PaperSize.mm80,
      profile,
    );
    return <int>[
      0x1B, 0x40, // initialise
      ...generator.image(image, align: PosAlign.center),
      ...generator.feed(2),
      ...generator.cut(),
    ];
  }

  /// The text a rep sees when something goes wrong.
  static String _message(Object error) {
    if (error is PrintFailure) return error.message;
    return 'خطأ غير متوقع. جرّب تاني، ولو تكرر ابعتلنا التفاصيل.';
  }
}

class _PrinterSelectSheet extends StatefulWidget {
  final List<PrinterDevice> printers;

  /// The printer saved from last time, so the sheet can mark it even when it
  /// did not answer.
  final String? savedAddress;

  const _PrinterSelectSheet({
    required this.printers,
    this.savedAddress,
  });

  @override
  State<_PrinterSelectSheet> createState() => _PrinterSelectSheetState();
}

class _PrinterSelectSheetState extends State<_PrinterSelectSheet> {
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 10, bottom: 4),
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: Row(
                children: [
                  const Icon(Icons.print, color: AppColors.primary),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'اختر الطابعة',
                      style: TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.border),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                itemCount: widget.printers.length,
                separatorBuilder: (_, __) =>
                    const Divider(height: 1, color: AppColors.border),
                itemBuilder: (_, i) {
                  final d = widget.printers[i];
                  final displayName = d.name ?? 'طابعة غير معروفة';
                  final displayAddress = d.address ?? 'بدون عنوان';
                  final bool isSaved =
                      d.address != null && d.address == widget.savedAddress;
                  return ListTile(
                    leading: const Icon(Icons.print_outlined,
                        color: AppColors.primary),
                    title: Text(
                      displayName,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      isSaved
                          ? '$displayAddress — الطابعة المحفوظة'
                          : displayAddress,
                    ),
                    trailing: isSaved
                        ? const Icon(Icons.check_circle,
                            color: AppColors.success)
                        : null,
                    onTap: () async {
                      if (d.address == null) return;
                      await BluetoothPrinterService.savePrinter(
                        address: d.address!,
                        name: d.name ?? '',
                      );
                      if (!context.mounted) return;
                      Navigator.pop(context, d);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
