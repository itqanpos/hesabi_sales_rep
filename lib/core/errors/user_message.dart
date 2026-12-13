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

String userMessage(Object error) {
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
      return _integrityMessage(error);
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
String _integrityMessage(PostgrestException error) {
  final String serverText =
      '${error.message} ${error.details ?? ''} ${error.hint ?? ''}';

  final String? available =
      _firstMatch(serverText, r'available\s+([0-9]+(?:\.[0-9]+)?)');
  final String? attempted =
      _firstMatch(serverText, r'attempted\s+([0-9]+(?:\.[0-9]+)?)');
  final String? product = _firstMatch(serverText, r'"([^"]{2,60})"');

  if (available != null && attempted != null) {
    final String prefix = product == null ? '' : '«$product»: ';
    return '$prefixالرصيد في عهدتك مش كفاية: المتاح $available والمطلوب '
        '$attempted. قلّل الكمية أو كلّم الإدارة.';
  }

  return 'الصنف مش متاح في عهدتك أو رصيده خلص. حدّث الأصناف وجرّب تاني.';
}

String? _firstMatch(String text, String pattern) =>
    RegExp(pattern).firstMatch(text)?.group(1);

/// رسالة [action] اللي فشلت + السبب: «مقدرناش نحفظ — مفيش اتصال…».
String userMessageFor(Object error, {String? action}) {
  final String reason = userMessage(error);
  if (action == null || action.isEmpty) return reason;
  return '$action — $reason';
}

/// رسائل السيرفر التجارية اللي الداتابيز بتطلعها عربي ومقصودة للمستخدم
/// (مثل «الوردية مطلوبة»)، بنمررها بس لو فعلاً عربي وقصيرة ومفهومة. أي حاجة
/// تانية بتبقى رسالة عامة، عشان ما يتسرّبش نص تقني للشاشة.
String? _businessMessage(PostgrestException error) {
  final String message = error.message.trim();
  if (message.isEmpty || message.length > 140) return null;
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
