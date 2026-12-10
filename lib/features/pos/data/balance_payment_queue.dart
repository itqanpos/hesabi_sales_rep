// lib/features/pos/data/balance_payment_queue.dart

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A customer-balance payment that belongs to a sale the cashier has already
/// completed, but that the server has not accepted yet.
///
/// The sale itself is never rolled back for one of these: the invoice exists,
/// and the money the customer handed over has to be recorded. When the call
/// fails the payment waits here, with the same `client_uuid` it was first sent
/// with, so a retry cannot record it twice.
class PendingBalancePayment {
  const PendingBalancePayment({
    required this.companyId,
    required this.clientUuid,
    required this.customerId,
    required this.amount,
    required this.method,
    required this.notes,
    required this.createdAt,
    this.attempts = 0,
    this.lastError,
  });

  final String companyId;
  final String clientUuid;
  final String customerId;
  final double amount;
  final String method;
  final String notes;
  final DateTime createdAt;
  final int attempts;

  /// What the server said the last time it refused this payment, in its own
  /// words. Kept so the screen can show a real reason instead of "will retry
  /// automatically" — that sentence hid this failure for three days.
  final String? lastError;

  PendingBalancePayment withAttempt(String? error) => PendingBalancePayment(
        companyId: companyId,
        clientUuid: clientUuid,
        customerId: customerId,
        amount: amount,
        method: method,
        notes: notes,
        createdAt: createdAt,
        attempts: attempts + 1,
        lastError: error,
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'company_id': companyId,
        'client_uuid': clientUuid,
        'customer_id': customerId,
        'amount': amount,
        'method': method,
        'notes': notes,
        'created_at': createdAt.toUtc().toIso8601String(),
        'attempts': attempts,
        'last_error': lastError,
      };

  /// Returns null for a row that cannot be read, so one damaged entry does not
  /// throw away the rest of the queue.
  static PendingBalancePayment? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final Object? companyId = raw['company_id'];
    final Object? clientUuid = raw['client_uuid'];
    final Object? customerId = raw['customer_id'];
    final Object? amount = raw['amount'];
    if (companyId is! String || clientUuid is! String || customerId is! String) {
      return null;
    }
    if (amount is! num) return null;
    return PendingBalancePayment(
      companyId: companyId,
      clientUuid: clientUuid,
      customerId: customerId,
      amount: amount.toDouble(),
      method: (raw['method'] as String?) ?? 'cash',
      notes: (raw['notes'] as String?) ?? '',
      createdAt:
          DateTime.tryParse((raw['created_at'] as String?) ?? '') ??
              DateTime.now(),
      attempts: (raw['attempts'] as num?)?.toInt() ?? 0,
      lastError: raw['last_error'] as String?,
    );
  }
}

/// Sends one balance payment to the server. Throws when the server did not
/// accept it.
typedef BalancePaymentSender = Future<void> Function(
  PendingBalancePayment payment,
);

/// Records the part of a payment that goes to the customer's balance, and
/// keeps it on the device until the server accepts it.
///
/// Why this exists: the sale RPC and the balance payment used to be two
/// separate calls, and the second one's failure was swallowed with a `print`.
/// The invoice said "paid", the customer's balance was never credited, and
/// nobody knew.
///
/// Two rules keep the money safe, and both are load-bearing:
///
/// 1. **Write ahead.** The payment is written to disk *before* the first send.
///    If the app dies while the RPC is in flight, the payment is still on
///    disk on the next open. Sending first and saving only on failure loses
///    the payment in the window between the server accepting it and the disk
///    write.
/// 2. **One lock around the store.** Every read-modify-write of the stored
///    list runs inside [_guard], and a delivered payment is removed **by its
///    own uuid** instead of writing a whole snapshot back. Writing a snapshot
///    back after a send erases anything recorded while that send was running.
class BalancePaymentQueue {
  BalancePaymentQueue({
    BalancePaymentSender? sender,
    Future<SharedPreferences> Function()? preferences,
  })  : _sender = sender ?? _sendThroughSupabase,
        _preferences = preferences ?? SharedPreferences.getInstance;

  /// The queue the app uses.
  static final BalancePaymentQueue instance = BalancePaymentQueue();

  static const String _storageKey = 'hesabi.balance_payments.v1';

  final BalancePaymentSender _sender;
  final Future<SharedPreferences> Function() _preferences;

  /// Serializes every access to the stored list. Chained, never awaited by a
  /// caller that is already inside it.
  Future<void> _lock = Future<void>.value();

  /// Runs [action] after every previously queued action finished, and keeps
  /// the chain alive when [action] throws.
  Future<T> _guard<T>(Future<T> Function() action) {
    final Future<T> result = _lock.then((_) => action());
    _lock = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// Records the payment, or keeps it for later. Returns true when the server
  /// accepted it right away.
  ///
  /// The payment is on disk before this returns either way, so a crash in the
  /// middle of the send cannot lose it.
  Future<bool> record({
    required String companyId,
    required String clientUuid,
    required String customerId,
    required double amount,
    required String method,
    required String notes,
  }) async {
    if (amount <= 0) return true;

    final PendingBalancePayment payment = PendingBalancePayment(
      companyId: companyId,
      clientUuid: clientUuid,
      customerId: customerId,
      amount: amount,
      method: method,
      notes: notes,
      createdAt: DateTime.now(),
    );

    // Write ahead: on disk first, then try the server.
    await _guard(() => _upsert(payment));

    try {
      await _sender(payment);
    } on Object catch (error) {
      await _guard(() => _bumpAttempt(payment.clientUuid, _describe(error)));
      return false;
    }

    await _guard(() => _removeByUuid(payment.clientUuid));
    return true;
  }

  /// Tries every waiting payment once. Returns how many were accepted.
  ///
  /// Each delivered payment is removed by its own uuid, so a payment recorded
  /// while this is running stays in the queue.
  Future<int> flush() async {
    final List<PendingBalancePayment> pending = await load();
    if (pending.isEmpty) return 0;

    int delivered = 0;
    for (final PendingBalancePayment payment in pending) {
      try {
        await _sender(payment);
      } on Object catch (error) {
        await _guard(() => _bumpAttempt(payment.clientUuid, _describe(error)));
        continue;
      }
      await _guard(() => _removeByUuid(payment.clientUuid));
      delivered++;
    }
    return delivered;
  }

  /// The payments still waiting, newest last.
  Future<List<PendingBalancePayment>> load() => _guard(_read);

  // ---------------------------------------------------------------------------
  // Internals. Everything below runs inside [_guard] — never call it directly
  // from outside.
  // ---------------------------------------------------------------------------

  Future<List<PendingBalancePayment>> _read() async {
    final SharedPreferences prefs = await _preferences();
    final String? raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return <PendingBalancePayment>[];

    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List) return <PendingBalancePayment>[];
      final List<PendingBalancePayment> payments = <PendingBalancePayment>[];
      for (final Object? entry in decoded) {
        final PendingBalancePayment? payment =
            PendingBalancePayment.fromJson(entry);
        if (payment != null) payments.add(payment);
      }
      return payments;
    } on FormatException {
      return <PendingBalancePayment>[];
    }
  }

  Future<void> _upsert(PendingBalancePayment payment) async {
    final List<PendingBalancePayment> pending = await _read();
    final int index = pending.indexWhere(
      (PendingBalancePayment p) => p.clientUuid == payment.clientUuid,
    );
    if (index >= 0) {
      pending[index] = payment;
    } else {
      pending.add(payment);
    }
    await _write(pending);
  }

  Future<void> _removeByUuid(String clientUuid) async {
    final List<PendingBalancePayment> pending = await _read();
    final int before = pending.length;
    pending.removeWhere((PendingBalancePayment p) => p.clientUuid == clientUuid);
    if (pending.length == before) return;
    await _write(pending);
  }

  Future<void> _bumpAttempt(String clientUuid, String? error) async {
    final List<PendingBalancePayment> pending = await _read();
    final int index = pending.indexWhere(
      (PendingBalancePayment p) => p.clientUuid == clientUuid,
    );
    if (index < 0) return;
    pending[index] = pending[index].withAttempt(error);
    await _write(pending);
  }

  /// The server's own words, so the cashier and the log see the real reason.
  static String _describe(Object error) {
    if (error is PostgrestException) {
      final Object? code = error.code;
      return code == null ? error.message : '${error.message} ($code)';
    }
    return error.toString();
  }

  Future<void> _write(List<PendingBalancePayment> pending) async {
    final SharedPreferences prefs = await _preferences();
    await prefs.setString(
      _storageKey,
      jsonEncode(<Object?>[
        for (final PendingBalancePayment payment in pending) payment.toJson(),
      ]),
    );
  }

  /// The real sender.
  ///
  /// This is the rep app's own payment RPC, the same one the collections
  /// screen uses, not the web app's `create_offline_customer_payment`. The
  /// web RPC refuses a rep's write every time (it is built for a browser
  /// session in the shop, and the drawer rules do not accept a rep's overpay
  /// there), so the payment stayed on the phone and the customer's balance
  /// never moved. Both calls take the same `p_company_id` / `p_client_uuid` /
  /// `p_payload` shape, so the idempotency key still travels with the money.
  static Future<void> _sendThroughSupabase(
    PendingBalancePayment payment,
  ) async {
    try {
      await Supabase.instance.client.rpc(
        'create_rep_customer_payment',
        params: <String, Object?>{
          'p_company_id': payment.companyId,
          'p_client_uuid': payment.clientUuid,
          'p_payload': <String, Object?>{
            'customer_id': payment.customerId,
            'amount': payment.amount,
            'method': payment.method,
            'notes': payment.notes,
          },
        },
      );
    } on PostgrestException catch (error) {
      // Duplicate client_uuid: an earlier attempt did reach the server.
      if (error.code == '23505') return;
      rethrow;
    }
  }
}
