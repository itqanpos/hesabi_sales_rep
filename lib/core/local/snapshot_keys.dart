// lib/core/local/snapshot_keys.dart

/// مفاتيح نسخ الجهاز اللي أكتر من مكان بيقراها أو بيكتبها.
///
/// المفتاح لازم يبقى واحد في الكتابة والقراءة، وإلا الشاشة تقرا حاجة تانية
/// غير اللي اتخزنت.
abstract final class SnapshotKeys {
  /// الوردية المفتوحة للمستخدم في الشركة.
  static String openShift(String companyId, String userId) =>
      'shift.open.$companyId.$userId';

  /// آخر الورديات.
  static String recentShifts(String companyId, String userId, int limit) =>
      'shift.recent.$companyId.$userId.$limit';
}
