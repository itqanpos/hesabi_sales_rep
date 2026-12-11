// lib/features/sales/data/local_invoices_repository.dart

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/local_invoice.dart';

/// سجل الفواتير اللي اتعملت على الجهاز.
///
/// الفاتورة بتتسجل هنا لحظة البيع، قبل ما نعرف إذا كان السيرفر هيرد ولا لأ.
/// من هنا المندوب بيعيد طبع أي فاتورة والجهاز مش على النت، ومن هنا بنعرف
/// نستبدل المرجع المحلي بالرقم الرسمي بعد المزامنة.
class LocalInvoices {
  LocalInvoices(this._prefs);

  static const String _storeKey = 'hesabi.rep.local_invoices.v1';
  static const String _refKeyPrefix = 'hesabi.rep.local_ref.';

  /// السجل بيتمسح من الآخر لما يكبر. الرقم الرسمي بيتلاقى في سجل السيرفر
  /// على أي حال؛ اللي بنحافظ عليه هنا آخر [maxPerCompany] فاتورة.
  static const int maxPerCompany = 300;

  static LocalInvoices? _instance;

  static Future<LocalInvoices> instance() async {
    final LocalInvoices? loaded = _instance;
    if (loaded != null) return loaded;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return _instance = LocalInvoices(prefs);
  }

  /// للاختبارات.
  static void reset() => _instance = null;

  final SharedPreferences _prefs;

  /// المرجع المحلي اللي بيتطبع على الفاتورة قبل المزامنة (مثال: م-12).
  /// العدّاد لكل شركة ومش بيرجع لورا، فالمرجع ما يتكررش.
  Future<String> nextRef(String companyId) async {
    final String key = '$_refKeyPrefix$companyId';
    final int next = (_prefs.getInt(key) ?? 0) + 1;
    await _prefs.setInt(key, next);
    return 'م-$next';
  }

  /// فواتير الشركة، الأحدث الأول.
  List<LocalInvoice> list(String companyId) => _all()
      .where((LocalInvoice inv) => inv.companyId == companyId)
      .toList(growable: false);

  /// اللي لسه في الطابور.
  List<LocalInvoice> pending(String companyId) => list(companyId)
      .where((LocalInvoice inv) => inv.isPending)
      .toList(growable: false);

  LocalInvoice? byClientUuid(String clientUuid) {
    for (final LocalInvoice inv in _all()) {
      if (inv.clientUuid == clientUuid) return inv;
    }
    return null;
  }

  /// بيحفظ الفاتورة أو بيحدّثها لو موجودة بنفس الـclient_uuid.
  Future<void> save(LocalInvoice invoice) async {
    final List<LocalInvoice> all = _all()
      ..removeWhere((LocalInvoice inv) => inv.clientUuid == invoice.clientUuid)
      ..insert(0, invoice);
    await _write(_trim(all));
  }

  /// بعد ما البيعة توصل السيرفر: بتتحول لمتزامنة وبيتسجل معرّفها الرسمي.
  Future<LocalInvoice?> markSynced(
    String clientUuid, {
    String? saleId,
    String? invoiceNumber,
  }) async {
    final LocalInvoice? current = byClientUuid(clientUuid);
    if (current == null) return null;

    final LocalInvoice updated = current.copyWith(
      isPending: false,
      saleId: saleId,
      invoiceNumber: invoiceNumber,
      syncedAt: DateTime.now(),
    );
    await save(updated);
    return updated;
  }

  /// لما الرقم الرسمي يبقى معروف (مثلاً بعد قراءة الفاتورة من السيرفر).
  Future<LocalInvoice?> setInvoiceNumber(
    String clientUuid,
    String invoiceNumber,
  ) async {
    final LocalInvoice? current = byClientUuid(clientUuid);
    if (current == null) return null;
    final LocalInvoice updated =
        current.copyWith(invoiceNumber: invoiceNumber);
    await save(updated);
    return updated;
  }

  /// لما البيعة نفسها تترفض من السيرفر (مش مشكلة نت): الفاتورة اتشالت من
  /// الطابور، فلازم تتشال من الجهاز كمان عشان ما تفضلش «في الطابور» للأبد.
  Future<void> remove(String clientUuid) async {
    final List<LocalInvoice> all = _all()
      ..removeWhere((LocalInvoice inv) => inv.clientUuid == clientUuid);
    await _write(all);
  }

  Future<void> clear() async => _prefs.remove(_storeKey);

  // ---------------------------------------------------------------------------

  List<LocalInvoice> _all() {
    final String? raw = _prefs.getString(_storeKey);
    if (raw == null || raw.isEmpty) return <LocalInvoice>[];
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List) return <LocalInvoice>[];
      return <LocalInvoice>[
        for (final Object? item in decoded)
          if (item is Map) LocalInvoice.fromJson(item.cast<String, dynamic>()),
      ];
    } catch (_) {
      // سجل تالف ما يوقفش البيع: بنبدأ من جديد.
      return <LocalInvoice>[];
    }
  }

  /// كل شركة ليها حدها، والترتيب محفوظ (الأحدث الأول).
  List<LocalInvoice> _trim(List<LocalInvoice> all) {
    final Map<String, int> seen = <String, int>{};
    final List<LocalInvoice> kept = <LocalInvoice>[];
    for (final LocalInvoice inv in all) {
      final int count = (seen[inv.companyId] ?? 0) + 1;
      if (count > maxPerCompany) continue;
      seen[inv.companyId] = count;
      kept.add(inv);
    }
    return kept;
  }

  Future<void> _write(List<LocalInvoice> all) async {
    await _prefs.setString(
      _storeKey,
      jsonEncode(<Map<String, Object?>>[
        for (final LocalInvoice inv in all) inv.toJson(),
      ]),
    );
  }
}
