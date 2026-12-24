// lib/core/live/live_updates.dart

import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/logger.dart';

/// الاشتراك اللحظي على اللي بيغيّر أرقام المندوب وهو واقف على الشاشة.
///
/// المشكلة اللي بيحلها: كل شاشات المندوب بتقرا من السيرفر مرة واحدة وقت
/// الفتح (`loadJsonCached`)، فلو المخزون اتحرك من مكان تاني — فاتورة في
/// المحل، تسليم عهدة، مرتجع، تسوية جرد، أو تحصيل حرّك رصيد عميل — الشاشة
/// تفضل بأرقام ما قبل الحركة لحد ما المندوب يعمل سحب للتحديث بإيده.
///
/// الجدولين اللي بنشترك عليهم مضافين لـpublication بتاع Realtime:
/// `stock_movements` (ميجريشن 2026-12-20 في حسابي) و`customers`
/// (2026-12-09). الـviews زي `warehouse_balances` مش بتتبعت تغييراتها، عشان
/// كده الاشتراك على الجداول نفسها، والقراءة بعد الحدث بترجع الأرقام الصح.
///
/// مش محتاجين بيانات الصف: الحدث نفسه هو الإشارة، والقراءة اللي بعده هي اللي
/// بتحسب الأرقام. عشان كده مفيش أي اعتماد على شكل الـpayload.
class LiveUpdates {
  LiveUpdates({
    required this.client,
    required this.companyId,
    required this.onFlush,
  });

  /// الحدث بيوصل لكل صف على حدة؛ بنلم كل اللي بيحصل في نص ثانية في قراءة
  /// واحدة بدل عشر نداءات ورا بعض (فاتورة واحدة بتعمل حركة مخزون لكل سطر).
  static const Duration coalesceWindow = Duration(milliseconds: 600);

  /// `null` في التستات: الاشتراك ما بيفتحش، والتجميع بيتجرب لوحده.
  final SupabaseClient? client;

  final String companyId;

  /// اللي بيتنفّذ بعد ما الأحداث تتجمّع.
  final void Function() onFlush;

  RealtimeChannel? _channel;
  Timer? _pending;
  bool _disposed = false;

  /// بيفتح القناة. بيرجّع `false` لو مفيش قناة اتفتحت (مفيش كلاينت، أو
  /// الاشتراك رفض) — الشاشة بتكمل عادي بسحب التحديث اليدوي.
  bool start() {
    final SupabaseClient? client = this.client;
    if (client == null) return false;
    try {
      _channel = client
          .channel('rep-live:$companyId')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'stock_movements',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'company_id',
              value: companyId,
            ),
            callback: (PostgresChangePayload _) => handleChange(),
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'customers',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'company_id',
              value: companyId,
            ),
            callback: (PostgresChangePayload _) => handleChange(),
          )
          .subscribe();
      AppLogger.info('rep live updates channel opened for $companyId');
      return true;
    } on Object catch (error, stackTrace) {
      AppLogger.warning('تعذّر فتح اشتراك التحديث اللحظي: $error');
      AppLogger.error('rep-live-updates', error, stackTrace);
      return false;
    }
  }

  /// حدث وصل: بنأجّل التنفيذ لحد ما الهدوء يعود.
  void handleChange() {
    if (_disposed) return;
    _pending?.cancel();
    _pending = Timer(coalesceWindow, () {
      if (_disposed) return;
      onFlush();
    });
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _pending?.cancel();
    _pending = null;
    final RealtimeChannel? channel = _channel;
    _channel = null;
    final SupabaseClient? client = this.client;
    if (channel != null && client != null) {
      client.removeChannel(channel);
      AppLogger.info('rep live updates channel closed for $companyId');
    }
  }
}
