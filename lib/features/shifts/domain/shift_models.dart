// lib/features/shifts/domain/shift_models.dart

/// وردية واحدة: خزنة شخص في يوم عمل.
///
/// نفس جدول `shifts` اللي بيستخدمه الويب. المندوب بقى له وردية زي الكاشير،
/// والحركات النقدية بتتختم عليها في الداتابيز.
class Shift {
  const Shift({
    required this.id,
    required this.companyId,
    required this.status,
    required this.openedAt,
    this.userId,
    this.cashierId,
    this.branchId,
    this.closedAt,
    this.businessDate,
    this.openingFloat = 0,
    this.expectedClosingBalance,
    this.countedCash,
    this.variance,
    this.notes,
  });

  final String id;
  final String companyId;
  final String status;
  final DateTime openedAt;
  final String? userId;
  final String? cashierId;
  final String? branchId;
  final DateTime? closedAt;
  final DateTime? businessDate;
  final double openingFloat;
  final double? expectedClosingBalance;
  final double? countedCash;
  final double? variance;
  final String? notes;

  bool get isOpen => status == 'open';

  /// هل الوردية من يوم قبل النهاردة؟
  ///
  /// `business_date` عمود تاريخ (date) وبييجي من السيرفر كـ"2026-12-09"،
  /// فبنقراه زي ما هو من غير أي تحويل لتوقيت UTC — التحويل هو اللي كان بيخلي
  /// وردية النهاردة تتحسب «من يوم سابق» على الويب.
  bool get isFromPreviousDay {
    final DateTime? day = businessDate;
    if (day == null) return false;
    final DateTime now = DateTime.now();
    return DateTime(day.year, day.month, day.day)
        .isBefore(DateTime(now.year, now.month, now.day));
  }

  factory Shift.fromMap(Map<String, dynamic> m) => Shift(
        id: m['id'] as String,
        companyId: m['company_id'] as String,
        status: (m['status'] as String?) ?? 'open',
        openedAt: _date(m['opened_at']) ?? DateTime.now(),
        userId: m['user_id'] as String?,
        cashierId: m['cashier_id'] as String?,
        branchId: m['branch_id'] as String?,
        closedAt: _date(m['closed_at']),
        businessDate: _date(m['business_date']),
        openingFloat: _num(m['opening_float']) ??
            _num(m['opening_balance']) ??
            0,
        expectedClosingBalance: _num(m['expected_closing_balance']),
        countedCash: _num(m['counted_cash']) ?? _num(m['actual_closing_balance']),
        variance: _num(m['variance']),
        notes: m['notes'] as String?,
      );

  static DateTime? _date(Object? raw) {
    if (raw is! String || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  static double? _num(Object? raw) => raw is num ? raw.toDouble() : null;
}
