// lib/core/errors/user_message.dart

import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../local/snapshot_cache.dart';
import '../network/operation_processor.dart';

/// رسالة عربي قصيرة للمستخدم بدل نص الاستثناء.
///
/// القاعدة: الشاشة ما بتعرضش اسم استثناء ولا host ولا URL ولا errno. المندوب
/// واقف في الشارع وعايز يعرف يعمل إيه، مش يقرا تفاصيل الشبكة. التفاصيل
/// بتتسجل في اللوج (AppLogger) وبس.
const String _offline = 'مفيش اتصال. البيانات المحفوظة على الجهاز شغالة، '
    'والجديد هيتزامن لما النت يرجع.';

/// رسالة محاولة الدخول.
///
/// 5xx من خدمة المصادقة معناها السيرفر نفسه وقع (زي فشل استعلام الـschema
/// وقت محاولة دخول حساب محظور)، مش إن بيانات المستخدم غلط. الرسالة دي عامة
/// عن قصد: مفيش حقل بيفرّق بين الحظر وأي فشل قاعدة تاني، فمش بنقول للمستخدم
/// «حسابك موقوف» من غير دليل.
String loginErrorMessage(AuthException error) {
  final int? status = int.tryParse(error.statusCode ?? '');
  if (status != null && status >= 500) {
    return 'مش قادرين ندخلك دلوقتي، جرّب تاني أو كلّم الإدارة.';
  }
  return error.message;
}

/// [productNamesById] بتحوّل معرّف الصنف اللي القاعدة بتبعته في رسالة رفض
/// العهدة لاسمه العربي اللي المندوب شايفه في السلة.
String userMessage(
  Object error, {
  Map<String, String>? productNamesById,
}) {
  if (error is SnapshotMissingException) {
    return 'مفيش اتصال، ومعندناش نسخة محفوظة من «${error.what}» على الجهاز. '
        'افتح النت مرة واحدة عشان البيانات تتحفظ.';
  }

  if (error is AuthException) return 'لازم تسجل دخول من جديد.';

  if (error is PostgrestException) {
    final String? code = error.code;

    // رفض قيد على القاعدة (غير التكرار) بيترجم قبل تمرير نص السيرفر، لأن
    // رسالة العهدة فيها اسم صنف عربي فكانت بتعدّي كأنها رسالة تجارية جاهزة
    // وتوصل للمندوب إنجليزي.
    if (code != null && code.startsWith('23') && code != '23505') {
      return _integrityMessage(error, productNamesById: productNamesById);
    }

    final String? business = _businessMessage(error);
    if (business != null) return business;

    if (code == '23505') return 'مسجل قبل كده.';
    if (code != null && code.startsWith('42501')) {
      return 'مالكش صلاحية للحركة دي.';
    }
    if (code == null || code.isEmpty || code.startsWith('5')) {
      return 'السيرفر مش رادّ دلوقتي. جرّب تاني بعد شوية.';
    }
    return 'السيرفر ما قدرش ينفذ الطلب. جرّب تاني، ولو اتكرر كلّم المسؤول.';
  }

  if (error is TimeoutException) return _offline;
  if (OperationProcessor.isTransientError(error)) return _offline;

  return 'حصل خطأ غير متوقع. جرّب تاني.';
}

/// رفض قيد على القاعدة.
///
/// أهم حالة عندنا: `apply_stock_movement` بترفض البيعة لما رصيد العهدة ما
/// يكفيش، ورسالتها إنجليزي فيها المتاح والمطلوب. قبل كده كانت بتوصل
/// «البيانات مش متوافقة مع اللي على السيرفر»، ودي مش بتقول للمندوب يعمل إيه.
/// دلوقتي بنحوّلها لجملة فيها الأرقام اللي القاعدة رجعتها.
///
/// مش كل قيد مخزون: قيد `sales_paid_amount_not_exceeding_total` (مدفوع أكبر
/// من إجمالي الفاتورة) كان بيطلع للمندوب كأنه نقص عهدة، فيقعد يحدّث الأصناف
/// والمشكلة في مبلغ الدفع. القيود المعروفة ليها رسالتها، والمجهول بيقول إنه
/// غير معروف بدل ما ينسب للمندوب سبب مش موجود.
String _integrityMessage(
  PostgrestException error, {
  Map<String, String>? productNamesById,
}) {
  final String serverText =
      '${error.message} ${error.details ?? ''} ${error.hint ?? ''}';
  final String serverLower = serverText.toLowerCase();

  // مدفوع أكبر من الإجمالي: قيد على الفاتورة نفسها، مالوش علاقة بالعهدة.
  if (serverLower.contains('sales_paid_amount_not_exceeding_total')) {
    return 'المبلغ المدفوع أكبر من إجمالي الفاتورة. راجع مبلغ الدفع وجرّب تاني.';
  }

  // مخزون الفرع (مسار الإدارة) مش عهدة المندوب.
  if (serverLower.contains('insufficient stock for branch')) {
    return 'مخزون الفرع مش كفاية للصنف ده. كلّم الإدارة.';
  }

  final String? available =
      _firstMatch(serverText, r'available\s+([0-9]+(?:\.[0-9]+)?)');

  // القاعدة بتبعت اسم الصنف بين علامات تنصيص في بعض النسخ، وفي الإنتاج
  // بتبعت معرّفه (UUID) — فبندوّر على الاتنين.
  String? product = _firstMatch(serverText, r'"([^"]{2,60})"');
  if (product == null) {
    final String? id = _firstMatch(
      serverText,
      r'([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
      r'[0-9a-fA-F]{4}-[0-9a-fA-F]{12})',
    );
    if (id != null) product = productNamesById?[id];
  }

  if (available != null) {
    if (product != null) {
      return 'الكمية المطلوبة أكبر من عهدتك من $product — المتاح $available.';
    }
    return 'الكمية المطلوبة أكبر من عهدتك — المتاح $available. '
        'قلّل الكمية أو كلّم الإدارة.';
  }

  // رفض عهدة من غير أرقام في النص: الرسالة اللي بتقول للمندوب يعمل إيه.
  if (serverLower.contains('custody')) {
    return 'الصنف مش متاح في عهدتك أو رصيده خلص. حدّث الأصناف وجرّب تاني.';
  }

  // قيد مجهول: منسوبش للمندوب سبب مش موجود.
  return 'الفاتورة اترفضت: البيانات مش متوافقة مع السيرفر. '
      'جرّب تاني، ولو اتكرر كلّم المسؤول.';
}

/// رفض عهدة متوقع (مش خطأ برمجي): القاعدة رفضت البيعة لأن رصيد العهدة ما
/// يكفيش. ده بيوصل للمندوب كرسالة، ومش بيتسجّل في التليمتري كـerror.
bool isCustodyShortfall(Object error) {
  if (error is! PostgrestException) return false;
  final String? code = error.code;
  if (code == null || !code.startsWith('23')) return false;
  final String text =
      '${error.message} ${error.details ?? ''} ${error.hint ?? ''}'
          .toLowerCase();
  return text.contains('custody');
}

String? _firstMatch(String text, String pattern) =>
    RegExp(pattern).firstMatch(text)?.group(1);

/// رسالة [action] اللي فشلت + السبب: «مقدرناش نحفظ — مفيش اتصال…».
String userMessageFor(
  Object error, {
  String? action,
  Map<String, String>? productNamesById,
}) {
  final String reason = userMessage(error, productNamesById: productNamesById);
  if (action == null || action.isEmpty) return reason;
  return '$action — $reason';
}

/// خرائط أكواد الأخطاء المعروفة لرسائل عربية واضحة.
///
/// الداتابيز بترمي أكواد إنجليزية (`shift_previous_day_open`،
/// `SALE_PAYMENT_LEGS_MISSING` ...) وكانت بتوصل للشاشة زي ما هي أو تتشال
/// وتتحول لرسالة عامة. الخرايط دي هي المكان الوحيد المشترك: البانر
/// (شيت المرتجع) والـsnack بيمروا كلهم على [userMessage].
///
/// المطابقة بالاحتواء وبحروف صغيرة، لأن نفس الكود بييجي أحياناً جوه رسالة
/// أطول (`P0001 shift_previous_day_open`).
const List<(String, String)> _knownErrorCodes = <(String, String)>[
  (
    'shift_previous_day_open',
    'عندك وردية مفتوحة من يوم فات — اقفلها الأول عشان تقدر تسجل حركة كاش.',
  ),
  (
    'sale_payment_legs_missing',
    'الفاتورة من غير طرق دفع — راجع شاشة الدفع.',
  ),
  (
    'standalone return without a customer must be a cash refund',
    'المرتجع من غير عميل لازم يكون استرداد نقدي.',
  ),
  (
    'cannot confirm a return without items',
    'المرتجع من غير أصناف.',
  ),
  // رسالة السيرفر كانت بتقول «فعّل العهدة من شاشة العهدة»، وشاشة «عهدتي»
  // مفيهاش أي تفعيل — بتقول «تحديث» بس. بنقول للمستخدم الحقيقة: الإدارة.
  (
    'custody_not_active',
    'عهدة المندوب لسه ماتفعلتش — كلّم الإدارة تفعّلها. مفيش تفعيل من التطبيق.',
  ),
];

/// كود معروف → الرسالة العربية بتاعته، أو `null` لو مش معروف.
String? knownErrorMessage(String raw) {
  final String lower = raw.toLowerCase();
  for (final (String code, String message) in _knownErrorCodes) {
    if (lower.contains(code)) return message;
  }
  return null;
}

/// هل دي رسالة مخزون عربية جاهزة للمستخدم؟ (زي «الكمية المتاحة 22»)
bool isArabicStockMessage(String raw) {
  if (!RegExp(r'[\u0600-\u06FF]').hasMatch(raw)) return false;
  final String lower = raw.toLowerCase();
  return lower.contains('insufficient') ||
      raw.contains('المتاح') ||
      raw.contains('المخزون') ||
      raw.contains('الكمية');
}

/// رفض السعر من السيرفر.
///
/// السيرفر بيرفض بالصيغة `PRICE_BELOW_FLOOR: السعر 10.00 أقل من الحد المسموح
/// 26.00 (التكلفة)`، وكانت بتوصل للمندوب بالتوكن الإنجليزي زي ما هي (تقرير
/// طارق على 576). هنا بنحوّلها لجملة عربية فيها الرقم، من غير التوكن.
String? _priceLimitMessage(String raw) {
  final String lower = raw.toLowerCase();
  final bool below = lower.contains('price_below_floor');
  final bool above = lower.contains('price_above_ceiling');
  if (!below && !above) return null;

  final RegExpMatch? match =
      RegExp(r'الحد المسموح\s*([0-9]+(?:\.[0-9]+)?)').firstMatch(raw);
  final String? limit = match?.group(1);
  if (limit == null) {
    return above
        ? 'السعر أعلى من الحد المسموح للصنف. عدّل السعر وجرّب تاني.'
        : 'السعر أقل من الحد المسموح للصنف. عدّل السعر وجرّب تاني.';
  }
  return above
      ? 'السعر أعلى من الحد المسموح $limit — عدّل السعر وجرّب تاني.'
      : 'السعر أقل من الحد المسموح $limit — عدّل السعر وجرّب تاني.';
}

/// رسائل السيرفر التجارية اللي الداتابيز بتطلعها عربي ومقصودة للمستخدم
/// (مثل «الوردية مطلوبة»)، بنمررها بس لو فعلاً عربي وقصيرة ومفهومة. أي حاجة
/// تانية بتبقى رسالة عامة، عشان ما يتسرّبش نص تقني للشاشة.
String? _businessMessage(PostgrestException error) {
  final String message = error.message.trim();
  if (message.isEmpty) return null;

  // رفض السعر من السيرفر (أرضية التكلفة / سقف الصنف) قبل أي حاجة.
  final String? price = _priceLimitMessage(message);
  if (price != null) return price;

  // كود معروف: رسالته العربية قبل أي فلترة تانية.
  final String? known = knownErrorMessage(message);
  if (known != null) return known;

  // خطأ مخزون عربي من السيرفر بيعدي زي ما هو: فيه الرقم المتاح.
  if (isArabicStockMessage(message)) return message;

  // كود مش معروف عندنا: بنوري النص الخام بدل رسالة عامة، عشان الفشل يبقى
  // قابل للتشخيص بدل ما يضيع. الشرط إنه يبقى شكله كود (`shift_required`)
  // مش نص تقني طويل.
  if (RegExp(r'^[A-Za-z0-9_.]+( [A-Za-z0-9_.]+)*$').hasMatch(message) &&
      message.contains('_')) {
    return message;
  }

  if (message.length > 140) return null;
  if (!RegExp(r'[\u0600-\u06FF]').hasMatch(message)) return null;
  final String lower = message.toLowerCase();
  if (lower.contains('http') ||
      lower.contains('errno') ||
      lower.contains('exception') ||
      lower.contains('select=') ||
      lower.contains('rest/v1')) {
    return null;
  }
  return message;
}
