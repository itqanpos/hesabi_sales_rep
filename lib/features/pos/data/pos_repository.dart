import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../domain/pos_models.dart';
import 'balance_payment_queue.dart';

/// What a completed sale left behind.
class SaleCreationResult {
  const SaleCreationResult({
    required this.saleId,
    required this.balancePendingAmount,
  });

  final String saleId;

  /// The part of the payment that goes to the customer's balance and that the
  /// server has NOT accepted yet. Zero when everything was recorded.
  final double balancePendingAmount;

  bool get hasPendingBalance => balancePendingAmount > 0;
}

class PosRepository {
  final SupabaseClient _client;
  PosRepository(this._client);

  Future<List<PosProduct>> loadProducts(
      String companyId, String branchId) async {
    final res = await _client.rpc('get_pos_catalogue', params: {
      'p_company_id': companyId,
      'p_branch_id': branchId,
    });
    return (res as List)
        .cast<Map<String, dynamic>>()
        .map(PosProduct.fromJson)
        .toList();
  }

  Future<List<PosCustomer>> loadCustomers(String companyId) async {
    final res = await _client.rpc('get_pos_customers', params: {
      'p_company_id': companyId,
    });
    return (res as List)
        .cast<Map<String, dynamic>>()
        .map(PosCustomer.fromJson)
        .toList();
  }

  Future<SaleCreationResult> createSale({
    required String companyId,
    required String? customerId,
    required List<PosCartLine> lines,
    required List<PaymentEntry> payments,
    required double discount,
    String? notes,
  }) async {
    if (lines.isEmpty) throw Exception('السلة فارغة');

    final isCredit = payments.isEmpty;
    final totalPaid =
        isCredit ? 0.0 : payments.fold<double>(0, (s, p) => s + p.amount);
    final primaryMethod = isCredit ? null : payments.first.method;

    // ─── حساب الفاتورة ───
    final subtotal = lines.fold(0.0, (s, l) => s + l.lineTotal);
    final saleTotal = subtotal - discount;

    // ═══════════════════════════════════════════════════════════════════
    // 🔴 الحماية الحرجة: paid_amount لا يتجاوز total أبداً
    // (يمنع CHECK constraint: sales_paid_amount_not_exceeding_total)
    // ═══════════════════════════════════════════════════════════════════
    final double appliedToSale =
        (totalPaid > saleTotal) ? saleTotal : totalPaid;
    final double appliedToBalance =
        (totalPaid > saleTotal) ? (totalPaid - saleTotal) : 0.0;

    // One id for the whole operation: the sale RPC and the balance payment
    // share it, so a retry of either one cannot duplicate anything.
    final String clientUuid = const Uuid().v4();

    // ─── إنشاء الفاتورة ───
    final result = await _client.rpc('create_rep_sale', params: {
      'p_company_id': companyId,
      'p_client_uuid': clientUuid,
      'p_payload': {
        'customer_id': customerId,
        'items': lines.map((l) => l.toSaleItem()).toList(),
        'payment_method': primaryMethod,
        'paid_amount': appliedToSale, // لا يتجاوز saleTotal
        'discount': discount,
        'notes': notes,
      },
    });

    final saleId = result as String;

    // ─── تسجيل الزيادة على رصيد العميل ───
    // لو الخادم رفضها، بتتحفظ على الجهاز وبتتحاول تاني — مش بتضيع ومش
    // بنقول للكاشير إن كل حاجة اتسجلت.
    double pendingBalance = 0;
    if (appliedToBalance > 0 && customerId != null) {
      final bool recorded = await BalancePaymentQueue.instance.record(
        companyId: companyId,
        clientUuid: clientUuid,
        customerId: customerId,
        amount: appliedToBalance,
        method: primaryMethod ?? 'cash',
        notes: 'دفعة زيادة من فاتورة رقم: ${saleId.substring(0, 6)}',
      );
      if (!recorded) pendingBalance = appliedToBalance;
    }

    return SaleCreationResult(
      saleId: saleId,
      balancePendingAmount: pendingBalance,
    );
  }
}
