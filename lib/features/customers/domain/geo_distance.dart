/// مسافة تقريبية بين نقطتين على سطح الأرض.
///
/// الغرض عرض «على بعد كام» في بطاقة العميل — مش ملاحة، فمعادلة الهافرساين
/// (كرة مثالية) كفاية ودقتها أقل من ٠٫٥٪، وده مش بيبان في رقم مقرّب لكيلومتر.
library;

import 'dart:math' as math;

const double _earthRadiusMeters = 6371000;

/// المسافة بالأمتار بين (`lat1`,`lng1`) و(`lat2`,`lng2`).
double distanceMeters(
  double lat1,
  double lng1,
  double lat2,
  double lng2,
) {
  final double dLat = _rad(lat2 - lat1);
  final double dLng = _rad(lng2 - lng1);
  final double a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(_rad(lat1)) *
          math.cos(_rad(lat2)) *
          math.sin(dLng / 2) *
          math.sin(dLng / 2);
  return _earthRadiusMeters * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
}

double _rad(double deg) => deg * math.pi / 180;

/// صياغة المسافة للعرض: أقل من كيلومتر بالأمتار، وفوقها بكيلومتر بمنزلة
/// عشرية واحدة. الأرقام لاتينية زي باقي التطبيق.
String formatDistance(double meters) {
  if (meters.isNaN || meters.isInfinite || meters < 0) return '—';
  if (meters < 1000) return '${meters.round()} م';
  final double km = meters / 1000;
  return '${km.toStringAsFixed(km < 10 ? 1 : 0)} كم';
}
