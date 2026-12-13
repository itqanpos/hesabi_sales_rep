// lib/core/security/login_failure_log.dart

import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

/// يسجّل محاولة دخول فاشلة للمراجعة الأمنية على القاعدة.
///
/// Fire-and-forget عن قصد: مش بنستنى الرد، وأي فشل في النداء نفسه مش بيغيّر
/// رسالة الخطأ اللي المندوب شايفها. الدالة على القاعدة بتعمل التنضيف
/// والتحقق وحدود السبام (لكل بريد ولكل IP وسقف عام)، فالتطبيق مش بيعيدها.
///
/// الإيميل بيتبعت زي ما المستخدم كتبه، والسبب كود قصير زي invalid_credentials.
void logLoginFailure({required String email, String? reason}) {
  unawaited(_send(email, reason));
}

/// كود سبب الفشل اللي بيتسجل.
///
/// الفشل اللي مش محاولة تخمين كلمة سر بيتبعت بقيمته الحقيقية: `network` لما
/// الشبكة تقع، و`server_error` لأي 5xx. كده المراجعة الأمنية تقدر تستثنيهم
/// من عدّاد محاولات التخمين بدل ما يتسجلوا كبيانات دخول غلط.
String loginFailureReasonFor(AuthException error) {
  final int? status = int.tryParse(error.statusCode ?? '');
  if (status != null && status >= 500) return 'server_error';

  final String code = (error.code ?? '').toLowerCase();
  if (code == 'network_error' || code == 'request_failed') return 'network';

  if (error.code == null) {
    final String message = error.message.toLowerCase();
    const List<String> networkSignals = <String>[
      'socket',
      'connection',
      'timeout',
      'timed out',
      'network',
      'failed host lookup',
      'clientexception',
    ];
    for (final String signal in networkSignals) {
      if (message.contains(signal)) return 'network';
    }
  }

  return error.code ?? 'invalid_credentials';
}

Future<void> _send(String email, String? reason) async {
  try {
    await Supabase.instance.client
        .rpc<void>('log_login_failure', params: <String, dynamic>{
      'p_email': email,
      'p_reason': reason,
    })
        .timeout(const Duration(seconds: 5));
  } on Object {
    // مقصود: التسجيل للمراجعة، وفشله مش مشكلة المندوب.
  }
}
