import 'package:intl/intl.dart';
import '../../../core/time/company_time.dart';

class CustomerSummary {
  final String id;
  final String name;
  final String? phone;
  final double balance;

  const CustomerSummary({
    required this.id,
    required this.name,
    this.phone,
    required this.balance,
  });

  factory CustomerSummary.fromJson(Map<String, dynamic> j) => CustomerSummary(
        id: j['id'] as String,
        name: (j['name'] ?? j['customer_name'] ?? '') as String,
        phone: j['phone'] as String?,
        balance:
            ((j['balance'] ?? j['current_balance'] ?? 0) as num).toDouble(),
      );

  bool get hasDebt => balance > 0.001;
  bool get hasCredit => balance < -0.001;
}

/// عنوان العميل وإحداثياته — بتتقري من صف العميل في جدول `customers`.
///
/// الإحداثيات اختيارية: العميل ممكن يكون مسجّل بعنوان نصي بس. ولو واحدة من
/// الاتنين ناقصة، مفيش موقع — مش بنكمّل الناقص بتخمين.
class CustomerLocation {
  final String? address;
  final double? latitude;
  final double? longitude;

  const CustomerLocation({this.address, this.latitude, this.longitude});

  factory CustomerLocation.fromJson(Map<String, dynamic> j) {
    final String? addr = (j['address'] as String?)?.trim();
    return CustomerLocation(
      address: (addr == null || addr.isEmpty) ? null : addr,
      latitude: (j['latitude'] as num?)?.toDouble(),
      longitude: (j['longitude'] as num?)?.toDouble(),
    );
  }

  /// الإحداثيات لازم تكون الاتنين موجودين — خط عرض لوحده مش موقع.
  bool get hasCoordinates => latitude != null && longitude != null;

  bool get hasAddress => address != null && address!.isNotEmpty;
}

class StatementEntry {
  final String type; // 'sale' | 'payment'
  final String id;
  final DateTime date;
  final String? refNumber;
  final String? method;
  final double amount;
  final double? paidAmount; // sale only
  final double? remaining; // sale only
  final String? notes;

  /// حالة المستند لما السيرفر يبعتها (`confirmed` / `cancelled`). الكشف ما
  /// كانش بيرجّعها، وبدونها التطبيق مكانش قادر يستبعد فاتورة ملغاة.
  final String? status;

  const StatementEntry({
    required this.type,
    required this.id,
    required this.date,
    this.refNumber,
    this.method,
    required this.amount,
    this.paidAmount,
    this.remaining,
    this.notes,
    this.status,
  });

  factory StatementEntry.fromJson(Map<String, dynamic> j) => StatementEntry(
        type: j['entry_type'] as String,
        id: j['entry_id'] as String,
        date: DateTime.parse(j['entry_date'] as String),
        refNumber: j['ref_number'] as String?,
        method: j['method'] as String?,
        amount: (j['amount'] as num).toDouble(),
        paidAmount: (j['paid_amount'] as num?)?.toDouble(),
        remaining: (j['remaining'] as num?)?.toDouble(),
        notes: j['notes'] as String?,
        status: j['status'] as String?,
      );

  bool get isSale => type == 'sale';
  bool get isPayment => type == 'payment';

  /// المرتجع ممكن ييجي من الكشف بنوع `return` أو `sale_return`.
  bool get isReturn => type == 'return' || type == 'sale_return';

  bool get isCancelled => status == 'cancelled';

  /// المرتجع اللي اتردّت فلوسه كاش مش بيلمس رصيد العميل: قاعدة البيانات نفسها
  /// بتنقص الرصيد بـ`balance - total` لما `refund_method = 'credit_note'` بس
  /// (شوف تريجر `apply_sale_return_status_change`)، فلو خصمناه هنا الرصيد
  /// هيقل مرتين.
  bool get isCashRefund => (method ?? '').toLowerCase() == 'cash';

  /// التأثير على رصيد العميل: موجب = يزيد المديونية، سالب = يقللها
  double get balanceEffect {
    // فاتورة ملغاة مش دَين، ومكانش فيه أي حاجة في السطر بتقول إنها ملغاة.
    if (isSale) return isCancelled ? 0 : _saleEffect;
    // المرتجع بينقص دايمًا، مهما كانت إشارة `amount` اللي الكشف رجّعها
    // (موجبة أو سالبة) — من غير abs كان السطر السالب بيزوّد الرصيد.
    if (isReturn) return isCashRefund ? 0 : -amount.abs();
    return -amount;
  }

  /// الباقي على الفاتورة. لو الكشف ما رجّعش `remaining`، بنحسبه من المدفوع
  /// بدل ما ناخد الإجمالي كأن الفاتورة كلها لسه على العميل — ده كان بيعدّ
  /// الفاتورة المدفوعة بالكامل دَين كامل في «الرصيد السابق».
  double get _saleEffect {
    final double? rest = remaining;
    if (rest != null) return rest;
    final double? paid = paidAmount;
    if (paid != null) return amount - paid;
    return amount;
  }

  String get methodLabel => switch (method) {
        'cash' => 'نقدي',
        'card' => 'بطاقة',
        'transfer' => 'تحويل',
        'instapay' => 'إنستاباي',
        'bank_transfer' => 'تحويل بنكي',
        'other' => 'أخرى',
        _ => method ?? '',
      };
}

String fmtMoney(double v) {
  final f = NumberFormat('#,##0.00', 'en');
  return '${f.format(v)} ج.م';
}

String fmtDate(DateTime d) => DateFormat('yyyy/MM/dd', 'en').format(CompanyTime.of(d));

/// الكشف بيرجّع التوقيت UTC، ولو عرضناه زي ما هو بيبان فرق ساعات عن ساعة
/// الجهاز (فاتورة الساعة 11:42 كانت بتتعرض 09:42). بنحوّله لتوقيت الجهاز.
String fmtDateTime(DateTime d) =>
    DateFormat('yyyy/MM/dd HH:mm', 'en').format(CompanyTime.of(d));

/// الرصيد اللي كان على العميل قبل [before] بالظبط: بنجمع تأثير كل سطر قبله،
/// وبنستبعد المستند نفسه بالـid عشان مايتحسبش في رصيده السابق.
double previousBalanceFrom(
  List<StatementEntry> entries, {
  required DateTime before,
  String? excludeId,
}) {
  final DateTime cutoff = before.toUtc();
  double balance = 0;
  for (final StatementEntry entry in entries) {
    if (excludeId != null && entry.id == excludeId) continue;
    if (!entry.date.toUtc().isBefore(cutoff)) continue;
    balance += entry.balanceEffect;
  }
  return balance;
}
