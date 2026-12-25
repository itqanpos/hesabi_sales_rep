import '../../../core/time/company_time.dart';

/// «آخر زيارة …» — النهاردة / امبارح / قبل يومين / من X يوم.
///
/// الأيام بتتحسب **تقويميًا بتوقيت الشركة** ([CompanyTime.daysAgo])، مش
/// بساعات مقسومة على ٢٤: قبل كده `DateTime.now().difference(last).inDays`
/// كان بيقصّ الكسر، فزيارة ٢٣/١٢ ٢:٠٢ م اتكتب عليها «امبارح» يوم ٢٥/١٢
/// ٨:٥٦ ص — الفرق ٤٢ ساعة، يعني قبل يومين. و`toLocal()` كان بياخد توقيت
/// الجهاز مش توقيت الشركة.
String lastVisitLabelOf(DateTime? lastVisitAt, {DateTime? now}) {
  if (lastVisitAt == null) return 'ما اتزارش قبل كده';
  final int days = CompanyTime.daysAgo(lastVisitAt, now: now);
  if (days <= 0) return 'اتزار النهاردة';
  if (days == 1) return 'آخر زيارة امبارح';
  if (days == 2) return 'آخر زيارة من يومين';
  if (days <= 10) return 'آخر زيارة من $days أيام';
  return 'آخر زيارة من $days يوم';
}

class VisitEntry {
  final String id;
  final String? customerId;
  final String? customerName;
  final DateTime visitDate;
  final double? latitude;
  final double? longitude;
  final String purpose;
  final String? notes;

  /// نتيجة الزيارة: sale / collection / refused / closed، أو null للزيارات
  /// القديمة اللي اتسجلت قبل ما النتيجة تتضاف.
  final String? outcome;

  /// الفاتورة أو إيصال التحصيل اللي اتعملوا جوه الزيارة.
  final String? saleId;
  final String? paymentId;
  final String? invoiceNumber;
  final double? paymentAmount;

  const VisitEntry({
    required this.id,
    this.customerId,
    this.customerName,
    required this.visitDate,
    this.latitude,
    this.longitude,
    required this.purpose,
    this.notes,
    this.outcome,
    this.saleId,
    this.paymentId,
    this.invoiceNumber,
    this.paymentAmount,
  });

  factory VisitEntry.fromJson(Map<String, dynamic> j) => VisitEntry(
        id: j['id'] as String,
        customerId: j['customer_id'] as String?,
        customerName: j['customer_name'] as String?,
        visitDate: DateTime.parse(j['visit_date'] as String).toLocal(),
        latitude: (j['latitude'] as num?)?.toDouble(),
        longitude: (j['longitude'] as num?)?.toDouble(),
        purpose: (j['purpose'] as String?) ?? 'general',
        notes: j['notes'] as String?,
        outcome: j['outcome'] as String?,
        saleId: j['sale_id'] as String?,
        paymentId: j['payment_id'] as String?,
        invoiceNumber: j['invoice_number'] as String?,
        paymentAmount: (j['payment_amount'] as num?)?.toDouble(),
      );

  bool get hasLocation => latitude != null && longitude != null;
  String get purposeLabel => purposeLabelOf(purpose);
  String get outcomeLabel => visitOutcomeLabel(outcome);

  /// المبلغ اللي الزيارة جابته: تحصيل أو فاتورة.
  double? get linkedAmount => paymentAmount;
}

/// صف في خطة النهاردة.
class VisitPlanEntry {
  final String planId;
  final String customerId;
  final String customerName;
  final String? phone;
  final double balance;
  final DateTime? lastVisitAt;
  final double? distanceKm;

  /// auto (مولّدة بالقاعدة) · rep (المندوب ضافها) · manager (من «حسابي»).
  final String source;

  const VisitPlanEntry({
    required this.planId,
    required this.customerId,
    required this.customerName,
    this.phone,
    required this.balance,
    this.lastVisitAt,
    this.distanceKm,
    required this.source,
  });

  factory VisitPlanEntry.fromJson(Map<String, dynamic> j) => VisitPlanEntry(
        planId: j['plan_id'] as String,
        customerId: j['customer_id'] as String,
        customerName: (j['customer_name'] ?? '') as String,
        phone: j['phone'] as String?,
        balance: (j['balance'] as num?)?.toDouble() ?? 0,
        lastVisitAt: j['last_visit_at'] == null
            ? null
            : DateTime.parse(j['last_visit_at'] as String).toLocal(),
        distanceKm: (j['distance_km'] as num?)?.toDouble(),
        source: (j['source'] as String?) ?? 'auto',
      );

  bool get fromManager => source == 'manager';

  /// «آخر زيارة من 12 يوم» / «ما اتزارش قبل كده».
  String get lastVisitLabel => lastVisitLabelOf(lastVisitAt);
}

/// صف في شاشة المتابعة.
class VisitFollowup {
  /// due (محتاج زيارة) أو missed (خطة ما تمتش).
  final String kind;
  final String customerId;
  final String customerName;
  final String? phone;
  final double balance;
  final DateTime? lastVisitAt;
  final String? lastOutcome;
  final String? planId;
  final DateTime? planDate;

  const VisitFollowup({
    required this.kind,
    required this.customerId,
    required this.customerName,
    this.phone,
    required this.balance,
    this.lastVisitAt,
    this.lastOutcome,
    this.planId,
    this.planDate,
  });

  factory VisitFollowup.fromJson(Map<String, dynamic> j) => VisitFollowup(
        kind: (j['kind'] ?? 'due') as String,
        customerId: j['customer_id'] as String,
        customerName: (j['customer_name'] ?? '') as String,
        phone: j['phone'] as String?,
        balance: (j['balance'] as num?)?.toDouble() ?? 0,
        lastVisitAt: j['last_visit_at'] == null
            ? null
            : DateTime.parse(j['last_visit_at'] as String).toLocal(),
        lastOutcome: j['last_outcome'] as String?,
        planId: j['plan_id'] as String?,
        planDate: j['plan_date'] == null
            ? null
            : DateTime.parse(j['plan_date'] as String),
      );

  bool get isMissed => kind == 'missed';

  String get lastVisitLabel => lastVisitLabelOf(lastVisitAt);
}

class VisitCustomer {
  final String id;
  final String name;
  final String? phone;
  final double balance;

  const VisitCustomer({
    required this.id,
    required this.name,
    this.phone,
    this.balance = 0,
  });

  factory VisitCustomer.fromJson(Map<String, dynamic> j) => VisitCustomer(
        id: j['id'] as String,
        name: (j['name'] ?? j['customer_name'] ?? '') as String,
        phone: j['phone'] as String?,
        balance: (j['balance'] as num?)?.toDouble() ?? 0,
      );
}

const kVisitPurposes = <String>[
  'general',
  'collection',
  'followup',
  'complaint',
  'delivery',
  'other',
];

String purposeLabelOf(String p) => switch (p) {
      'general' => 'زيارة عامة',
      'collection' => 'تحصيل',
      'followup' => 'متابعة',
      'complaint' => 'شكوى',
      'delivery' => 'تسليم',
      'other' => 'أخرى',
      _ => p,
    };

/// نتائج الزيارة الأربعة. القيمة دي هي اللي بتتحفظ في `sales_rep_visits.outcome`.
const String kOutcomeSale = 'sale';
const String kOutcomeCollection = 'collection';
const String kOutcomeRefused = 'refused';
const String kOutcomeClosed = 'closed';

String visitOutcomeLabel(String? outcome) => switch (outcome) {
      kOutcomeSale => 'بيع',
      kOutcomeCollection => 'تحصيل',
      kOutcomeRefused => 'مش عايز',
      kOutcomeClosed => 'مغلق',
      _ => 'زيارة',
    };

/// الغرض اللي بيتخزن في `purpose` مقابل نتيجة الزيارة، عشان السجل والتقارير
/// القديمة تفضل مفهومة.
String purposeForOutcome(String outcome) => switch (outcome) {
      kOutcomeCollection => 'collection',
      kOutcomeSale => 'delivery',
      kOutcomeRefused => 'followup',
      kOutcomeClosed => 'other',
      _ => 'general',
    };

/// نتيجة شيت تسجيل الزيارة: هل اتحفظت، ولأي عميل، وبأي نتيجة.
class VisitCheckInResult {
  final String visitId;
  final String? customerId;
  final String? customerName;
  final double balance;
  final String outcome;
  final bool isPending;

  const VisitCheckInResult({
    required this.visitId,
    this.customerId,
    this.customerName,
    required this.balance,
    required this.outcome,
    required this.isPending,
  });

  bool get needsSale => outcome == kOutcomeSale;
  bool get needsCollection => outcome == kOutcomeCollection;
}
