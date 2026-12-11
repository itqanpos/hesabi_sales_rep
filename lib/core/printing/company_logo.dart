// lib/core/printing/company_logo.dart

import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// شعار الشركة زي ما هو متسجل في إعدادات حسابي.
///
/// الورق الحراري والـPDF بيرسموا الشعار فوق اسم الشركة زي حسابي بالظبط،
/// فالاتنين بياخدوا نفس البايتات من هنا. التحميل بيحصل مرة واحدة في الجلسة
/// وبيتخزن في الذاكرة، والمهلة قصيرة وبدون أي استثناء: لو الشعار مش راضي
/// ينزل، الفاتورة بتطلع من غيره وما بتتأخرش.
abstract final class CompanyLogo {
  static final Map<String, Uint8List> _cache = <String, Uint8List>{};
  static const Duration timeout = Duration(seconds: 4);

  static Future<Uint8List?> load(String? url) async {
    final String? clean = url?.trim();
    if (clean == null || clean.isEmpty) return null;

    final Uint8List? cached = _cache[clean];
    if (cached != null) return cached;

    try {
      final http.Response response =
          await http.get(Uri.parse(clean)).timeout(timeout);
      if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
        final Uint8List bytes = response.bodyBytes;
        _cache[clean] = bytes;
        return bytes;
      }
    } on Object {
      // الشعار مش أساسي: الفاتورة بتطلع من غيره.
    }
    return null;
  }
}
