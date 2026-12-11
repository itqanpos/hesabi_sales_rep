// lib/features/sales/data/sale_sync_recorder.dart

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/network/pending_operation.dart';
import 'local_invoices_repository.dart';

/// بيربط الفاتورة اللي على الجهاز بالبيعة اللي السيرفر عملها.
///
/// البيعة بتتسجل على الجهاز وهي لسه في الطابور بمرجع محلي (م-12). لما
/// الطابور يوصّلها، السيرفر بيرجّع معرّف البيعة — وهنا بنسجله، فالسجل بيعرف
/// بعدها إن الفاتورة دي متزامنة ويقدر يجيب رقمها الرسمي.
abstract final class SaleSyncRecorder {
  /// بيتنادى من الطابور بعد كل عملية اتسلّمت بنجاح.
  static Future<void> record(
    PendingOperation operation,
    Object? result,
  ) async {
    if (operation.type != PendingOperationType.sale) return;

    String? saleId = result is String && result.isNotEmpty ? result : null;
    // الإرسال المتكرر بيرجّع «موجودة بالفعل» من غير معرّف؛ بنجيبه من صف
    // البيعة نفسه.
    saleId ??= await _saleIdByClientUuid(operation.clientUuid);

    final LocalInvoices invoices = await LocalInvoices.instance();
    await invoices.markSynced(operation.clientUuid, saleId: saleId);
  }

  /// قراءة بس، وما تفشلش المزامنة لو اترفضت — الفاتورة تفضل متزامنة من غير
  /// معرّف، ورقمها الرسمي بيتقرأ من سجل الفواتير بعدين.
  static Future<String?> _saleIdByClientUuid(String clientUuid) async {
    try {
      final Map<String, dynamic>? row = await Supabase.instance.client
          .from('sales')
          .select('id')
          .eq('client_uuid', clientUuid)
          .limit(1)
          .maybeSingle();
      return row?['id'] as String?;
    } on Object catch (_) {
      return null;
    }
  }
}
