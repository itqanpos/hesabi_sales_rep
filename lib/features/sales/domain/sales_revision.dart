// lib/features/sales/domain/sales_revision.dart
import 'package:flutter/foundation.dart';

/// عدّاد بيزيد بعد كل بيعة أو مرتجع.
///
/// شاشة الرئيسية بتقرا أرقام اليوم من السيرفر مرة واحدة عند الفتح، فبعد ما
/// المندوب يبيع ويرجع للرئيسية كانت بتفضل بأرقام قديمة لحد ما يعمل reload.
/// أي شاشة بتغيّر المبيعات بتبّص على العدّاد ده، والرئيسية بتسمعه وتعيد
/// القراءة.
final ValueNotifier<int> salesRevision = ValueNotifier<int>(0);

/// بينادي بعد ما بيعة أو مرتجع يتسجل بنجاح.
void bumpSalesRevision() => salesRevision.value++;
