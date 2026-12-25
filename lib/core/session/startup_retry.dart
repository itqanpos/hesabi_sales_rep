// lib/core/session/startup_retry.dart
//
// أول تحميل للتطبيق بيحصل على شبكة لسه بتفتح، فطلب تجديد التوكن بيرجع
// «Failed to fetch» والتطبيق يعرض شاشة خطأ — مع إن التحميل اللي بعده بنفس
// الجلسة بيفتح عادي. الدالة دي بتعيد تهيئة الجلسة (refresh حقيقي للتوكن) قبل
// كل محاولة، وبتحاول كام مرة بفاصل قصير قبل ما تسيب الخطأ يظهر للمستخدم.
typedef SessionRefresh = Future<void> Function();
typedef StartupAttempt = Future<bool> Function();

/// فواصل الانتظار بين المحاولات. عدد المحاولات = طول القايمة + ١.
const List<Duration> defaultStartupDelays = <Duration>[
  Duration(milliseconds: 400),
  Duration(milliseconds: 900),
];

/// بترجع `true` لو محاولة من المحاولات نجحت.
///
/// `refreshSession` بيتبعت قبل كل محاولة عشان التوكن يتجدد من جديد؛ فشلها
/// مش بيوقف المحاولة — اللي بعدها هو اللي بيقول إذا كانت الجلسة سليمة.
Future<bool> runStartupWithRetry({
  required SessionRefresh refreshSession,
  required StartupAttempt attempt,
  List<Duration> delays = defaultStartupDelays,
}) async {
  final int tries = delays.length + 1;
  for (int i = 0; i < tries; i++) {
    try {
      await refreshSession();
    } catch (_) {
      // فشل التجديد مش مشكلة هنا؛ المحاولة اللي بعده بتقول.
    }
    if (await attempt()) return true;
    if (i < tries - 1) {
      await Future<void>.delayed(delays[i]);
    }
  }
  return false;
}
