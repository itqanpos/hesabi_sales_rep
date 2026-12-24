// lib/core/boot/supabase_boot.dart
//
// إقلاع Supabase من غير ما يعلّق التطبيق لما النت مقطوع.
//
// `Supabase.initialize` بيستعيد الجلسة المحفوظة وبيحاول يجدّد التوكن على
// الشبكة. قبل كده كان بيتنادى بـ`await` قبل `runApp` من غير `try/catch`،
// فبدون نت التطبيق ما كانش بيفتح خالص (محمد: «التطبيق مش بيفتح بدون نت»).

import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';
import '../utils/logger.dart';

/// أقصى وقت نستنى فيه التهيئة قبل ما نفتح التطبيق ونقول للمستخدم مفيش نت.
const Duration kSupabaseInitTimeout = Duration(seconds: 8);

/// بيرجّع `true` لو Supabase جاهز للاستخدام.
///
/// آمن للنداء أكتر من مرة: لو المثيل اتعمل قبل كده (إعادة محاولة) بيرجّع
/// `true` بدل ما يرمي «already initialized».
Future<bool> initSupabaseOfflineSafe() async {
  try {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      anonKey: AppConfig.supabaseAnonKey,
    ).timeout(kSupabaseInitTimeout);
    return true;
  } on Object catch (error) {
    AppLogger.warning('Supabase.initialize failed (offline?): $error');
    try {
      // المثيل موجود بالفعل: يعني التهيئة نجحت في محاولة سابقة.
      Supabase.instance;
      return true;
    } on Object {
      return false;
    }
  }
}
