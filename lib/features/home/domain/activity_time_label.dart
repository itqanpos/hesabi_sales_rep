// lib/features/home/domain/activity_time_label.dart

import 'package:intl/intl.dart';

import '../../../core/time/company_time.dart';

/// نص وقت النشاط في «آخر النشاطات».
///
/// كان بيعرض الساعة بس («14:20»)، فحركة من 13 ديسمبر كانت بتتقري كأنها
/// النهاردة — QA شاف «فواتير اليوم 0» وفي نفس الشاشة 3 نشاطات، والاتنين
/// صح: النشاطات مش من النهاردة والشاشة مخبّية التاريخ.
///
/// القاعدة: النهاردة وامبارح باسمهم، وقبل كده التاريخ كامل. النهاردة وامبارح
/// محسوبين بتوقيت **الشركة** مش بتوقيت الجهاز ولا UTC.
String activityWhenLabel(DateTime value, {DateTime? now}) {
  final DateTime local = CompanyTime.of(value);
  final DateTime today = _dayOf(now == null ? CompanyTime.of(DateTime.now()) : CompanyTime.of(now));
  final int days = today.difference(_dayOf(local)).inDays;
  final String time = DateFormat('HH:mm', 'en').format(local);

  if (days <= 0) return time; // النهاردة: الساعة لوحدها كفاية
  if (days == 1) return 'امبارح $time';
  if (days == 2) return 'قبل يومين $time';
  return '${DateFormat('dd/MM/yyyy', 'en').format(local)} · $time';
}

DateTime _dayOf(DateTime value) => DateTime(value.year, value.month, value.day);
