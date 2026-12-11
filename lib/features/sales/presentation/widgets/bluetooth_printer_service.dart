import 'dart:async';

import 'package:flutter_pos_printer_platform_image_3/flutter_pos_printer_platform_image_3.dart';
import 'package:shared_preferences/shared_preferences.dart';

class BluetoothPrinterService {
  static const _prefKeyAddress = 'printer_address';
  static const _prefKeyName = 'printer_name';
  static const _prefKeyFontSize = 'printer_font_size';
  static const _prefKeyFontBold = 'printer_font_bold';

  static Future<List<PrinterDevice>> discoverPrinters() async {
    final printers = <PrinterDevice>[];
    try {
      final stream = PrinterManager.instance.discovery(
        type: PrinterType.bluetooth,
      );
      await for (final device in stream.timeout(
        const Duration(seconds: 6),
        onTimeout: (sink) => sink.close(),
      )) {
        printers.add(device);
      }
    } catch (_) {}
    return printers;
  }

  static Future<String?> getSavedPrinterAddress() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_prefKeyAddress);
  }

  static Future<String?> getSavedPrinterName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_prefKeyName);
  }

  static Future<void> savePrinter({
    required String address,
    required String name,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKeyAddress, address);
    await prefs.setString(_prefKeyName, name);
  }

  /// The printer the rep printed to last time, ready to connect to.
  ///
  /// Null when nothing is saved yet. The saved address is enough to connect:
  /// the printer does not have to be discovered first, which is what made
  /// every print wait six seconds and then ask again.
  static Future<PrinterDevice?> savedDevice() async {
    final String? address = await getSavedPrinterAddress();
    if (address == null || address.trim().isEmpty) return null;
    final String? name = await getSavedPrinterName();
    final String cleanName = (name ?? '').trim();
    return PrinterDevice(
      name: cleanName.isEmpty ? 'Printer' : cleanName,
      address: address,
    );
  }

  // ⬇️⬇️ إعدادات حجم الخط والوزن
  static Future<double> getFontSize() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble(_prefKeyFontSize) ?? 1.0; // Default: 1.0
  }

  static Future<void> saveFontSize(double size) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_prefKeyFontSize, size);
  }

  static Future<bool> getFontBold() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_prefKeyFontBold) ?? false; // Default: false
  }

  static Future<void> saveFontBold(bool bold) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefKeyFontBold, bold);
  }

  static Future<bool> connect(PrinterDevice device) async {
    try {
      final address = device.address;
      if (address == null || address.isEmpty) return false;

      final connected = await PrinterManager.instance
          .connect(
            type: PrinterType.bluetooth,
            model: BluetoothPrinterInput(
              name: device.name ?? 'Printer',
              address: address,
            ),
          )
          // طابعة محفوظة بس مطفية أو بعيدة ما تسيبش المندوب مستني للأبد.
          .timeout(const Duration(seconds: 12), onTimeout: () => false);
      return connected;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> writeBytes(List<int> bytes) async {
    try {
      await PrinterManager.instance.send(
        type: PrinterType.bluetooth,
        bytes: bytes,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> disconnect() async {
    try {
      await PrinterManager.instance.disconnect(type: PrinterType.bluetooth);
    } catch (_) {}
  }
}
