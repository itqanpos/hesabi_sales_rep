// lib/core/printing/company_logo.dart

import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// شعار الشركة زي ما هو متسجل في إعدادات حسابي.
///
/// الورق الحراري والـPDF بيرسموا الشعار فوق اسم الشركة زي حسابي بالظبط،
/// فالاتنين بياخدوا نفس البايتات من هنا.
///
/// الشعار ملف على الإنترنت، والطابعة لازم تشتغل من غير نت. فالبايتات بتتخزن
/// على الجهاز أول مرة تنزل: المرة الجاية الشعار بيطلع من الجهاز فورًا، ولو
/// مفيش نت خالص الفاتورة بتطلع بالشعار المحفوظ. ولو عمره ما نزل، الفاتورة
/// بتطلع من غيره وما بتتأخرش.
abstract final class CompanyLogo {
  static final Map<String, Uint8List> _memory = <String, Uint8List>{};
  static const Duration timeout = Duration(seconds: 4);
  static const String _storagePrefix = 'hesabi.rep.logo.v1.';

  static Future<Uint8List?> load(String? url) async {
    final String? clean = url?.trim();
    if (clean == null || clean.isEmpty) return null;

    final Uint8List? inMemory = _memory[clean];
    if (inMemory != null) return inMemory;

    final String storageKey = '$_storagePrefix${_fingerprint(clean)}';
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    try {
      final http.Response response =
          await http.get(Uri.parse(clean)).timeout(timeout);
      if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
        final Uint8List bytes = response.bodyBytes;
        _memory[clean] = bytes;
        // A logo that cannot be stored still prints this time; it just is not
        // kept for the next offline invoice.
        try {
          await prefs.setString(storageKey, base64Encode(bytes));
        } on Object {
          // Ignored on purpose: the download itself succeeded.
        }
        return bytes;
      }
    } on Object {
      // Falls through to the copy on the device.
    }

    final String? stored = prefs.getString(storageKey);
    if (stored == null || stored.isEmpty) return null;
    try {
      final Uint8List bytes = base64Decode(stored);
      _memory[clean] = bytes;
      return bytes;
    } on Object {
      return null;
    }
  }

  /// A stable, short key for a URL. Not [String.hashCode], which Dart does not
  /// promise to keep across versions: a changed hash would silently lose the
  /// stored logo.
  static String _fingerprint(String url) {
    int hash = 0x811c9dc5;
    for (final int byte in utf8.encode(url)) {
      hash ^= byte;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  /// For tests.
  static void clearMemory() => _memory.clear();
}
