// lib/core/network/presentation/pending_operations_page.dart

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../time/company_time.dart';

import '../offline_queue.dart';
import '../operation_processor.dart';
import '../operation_queue.dart';
import '../pending_operation.dart';
import '../../../features/pos/data/balance_payment_queue.dart';

/// Everything the device is still holding for the server.
///
/// Without this screen a queued sale or payment is invisible: the cashier is
/// told it was saved locally and then has no way to see whether it ever
/// reached the server, or why it did not.
class PendingOperationsPage extends StatefulWidget {
  const PendingOperationsPage({super.key});

  @override
  State<PendingOperationsPage> createState() => _PendingOperationsPageState();
}

class _PendingOperationsPageState extends State<PendingOperationsPage> {
  OperationQueue? _queue;
  StreamSubscription<void>? _sub;
  List<PendingOperation> _operations = <PendingOperation>[];
  List<PendingBalancePayment> _balancePayments = <PendingBalancePayment>[];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final OperationQueue queue = await OfflineQueue.instance();
    if (!mounted) return;
    _queue = queue;
    _sub ??= queue.onChanged.listen((_) => _refresh());
    _refresh();
  }

  void _refresh() {
    if (!mounted) return;
    setState(() => _operations = _queue?.all() ?? <PendingOperation>[]);
    unawaited(_refreshBalance());
  }

  /// دفعات الرصيد المعلّقة بتتحفظ في مكان تاني خالص عن طابور العمليات،
  /// فمن غير السطور دي المستخدم مش شايفها ومش عارف إنها مستنية.
  Future<void> _refreshBalance() async {
    try {
      final List<PendingBalancePayment> pending =
          await BalancePaymentQueue.instance.load();
      if (!mounted) return;
      setState(() => _balancePayments = pending);
    } on Object {
      // الشاشة تعرض باقي اللي عندها.
    }
  }

  Future<void> _flush() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await OfflineQueue.flush();
      await BalancePaymentQueue.instance.flush();
      await _refreshBalance();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _retryOne(PendingOperation operation) async {
    final OperationQueue? queue = _queue;
    if (queue == null) return;
    setState(() => _busy = true);
    try {
      final OperationProcessor processor =
          OfflineQueue.processor(queue: queue);
      await processor.retryOne(operation.clientUuid);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _discard(PendingOperation operation) async {
    final String what = _describe(operation);
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('حذف العملية؟'),
        content: Text(
          'هتحذف: $what\n\n'
          'العملية هتتشال من الجهاز نهائيًا. لو كانت لسه موصلتش للسيرفر، '
          'يعني مش هتتنفذ خالص ومش هينفع ترجعها.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('رجوع'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _queue?.remove(operation.clientUuid);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('عمليات معلّقة'),
          actions: <Widget>[
            IconButton(
              tooltip: 'إعادة المحاولة',
              onPressed: _busy ? null : _flush,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.sync),
            ),
          ],
        ),
        body: (_operations.isEmpty && _balancePayments.isEmpty)
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(Icons.cloud_done_outlined, size: 48),
                      SizedBox(height: 12),
                      Text('مفيش حاجة مستنية — كل حاجة وصلت للسيرفر.'),
                    ],
                  ),
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: _balancePayments.length + _operations.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (BuildContext context, int i) {
                  if (i < _balancePayments.length) {
                    return _balanceTile(_balancePayments[i]);
                  }
                  return _tile(_operations[i - _balancePayments.length]);
                },
              ),
      ),
    );
  }

  Widget _balanceTile(PendingBalancePayment payment) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: Icon(
          Icons.account_balance_wallet_outlined,
          color: scheme.error,
        ),
        title: Text(
          'دفعة رصيد معلّقة: ${payment.amount.toStringAsFixed(2)}',
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const SizedBox(height: 4),
            Text(
              DateFormat('yyyy-MM-dd HH:mm').format(CompanyTime.of(payment.createdAt)),
              style: theme.textTheme.bodySmall,
            ),
            if (payment.lastError != null) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                'آخر خطأ: ${payment.lastError}',
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ] else if (payment.attempts > 0) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                'محاولات: ${payment.attempts}',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
        trailing: IconButton(
          tooltip: 'إعادة المحاولة',
          onPressed: _busy ? null : _flush,
          icon: const Icon(Icons.refresh),
        ),
      ),
    );
  }

  Widget _tile(PendingOperation operation) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool failed = operation.isFailed;
    final Color color = failed ? scheme.error : scheme.onSurfaceVariant;

    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: Icon(
          failed ? Icons.error_outline : Icons.schedule,
          color: color,
        ),
        title: Text(_rowTitle(operation)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const SizedBox(height: 4),
            Text(
              DateFormat('yyyy-MM-dd HH:mm').format(CompanyTime.of(operation.createdAt)),
              style: theme.textTheme.bodySmall,
            ),
            if (failed && operation.lastError != null) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                'آخر خطأ: ${operation.lastError}',
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ] else if (operation.attemptCount > 0) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                'محاولات: ${operation.attemptCount}',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            IconButton(
              tooltip: 'إعادة المحاولة',
              onPressed: _busy ? null : () => _retryOne(operation),
              icon: const Icon(Icons.refresh),
            ),
            IconButton(
              tooltip: 'حذف',
              onPressed: _busy ? null : () => _discard(operation),
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
      ),
    );
  }

  /// A description specific enough that nobody deletes the wrong sale: the
  /// type, the amount when the payload has one, and a short reference.
  static String _describe(PendingOperation operation) {
    final String type = _typeLabel(operation.type);
    final double? amount = _amountOf(operation);
    final String reference = operation.clientUuid.length >= 8
        ? operation.clientUuid.substring(0, 8)
        : operation.clientUuid;
    final String money =
        amount == null ? '' : ' — ${amount.toStringAsFixed(2)} ج.م';
    return '$type$money — مرجع $reference';
  }

  /// The amount a queued operation is worth, read from its payload. Null when
  /// the payload has no single amount (a visit, a stock request).
  static double? _amountOf(PendingOperation operation) {
    final Object? payload = operation.payload['p_payload'];
    if (payload is! Map) return null;

    final Object? direct = payload['amount'];
    if (direct is num) return direct.toDouble();

    final Object? items = payload['items'];
    if (items is List && items.isNotEmpty) {
      double sum = 0;
      for (final Object? item in items) {
        if (item is! Map) continue;
        final Object? qty = item['quantity'];
        final Object? price = item['unit_price'] ?? item['unitPrice'];
        if (qty is num && price is num) sum += qty.toDouble() * price.toDouble();
      }
      final Object? discount = payload['discount'];
      if (discount is num) sum -= discount.toDouble();
      if (sum > 0) return sum;
    }
    return null;
  }

  /// A failed queued sale must name the invoice it belongs to: the rep sees
  /// the error on this screen hours after the fact, and "فاتورة بيع" alone
  /// does not tell him which one to fix.
  String _rowTitle(PendingOperation operation) {
    final Object? invoice = operation.payload['invoice_number'];
    final String label = _typeLabel(operation.type);
    if (invoice is String && invoice.trim().isNotEmpty) {
      return '$label · $invoice';
    }
    final String short = operation.clientUuid.length > 8
        ? operation.clientUuid.substring(0, 8)
        : operation.clientUuid;
    return '$label · $short';
  }

  static String _typeLabel(PendingOperationType type) {
    switch (type) {
      case PendingOperationType.sale:
        return 'فاتورة بيع';
      case PendingOperationType.customerPayment:
        return 'دفعة عميل';
      case PendingOperationType.saleReturn:
        return 'مرتجع بيع';
      case PendingOperationType.customer:
        return 'عميل جديد';
      case PendingOperationType.visit:
        return 'زيارة';
      case PendingOperationType.stockRequest:
        return 'طلب بضاعة';
      case PendingOperationType.offlineCustomerPayment:
        return 'دفعة رصيد عميل';
      case PendingOperationType.shiftOpen:
        return 'فتح وردية';
    }
  }
}
