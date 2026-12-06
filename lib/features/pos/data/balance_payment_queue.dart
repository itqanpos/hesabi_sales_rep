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
  });

  final String companyId;
  final String clientUuid;
  final String customerId;
  final double amount;
  final String method;
  final String notes;
  final DateTime createdAt;
  final int attempts;

  PendingBalancePayment withAttempt() => PendingBalancePayment(
        companyId: companyId,
        clientUuid: clientUuid,
        customerId: customerId,
        amount: amount,
        method: method,
        notes: notes,
        createdAt: createdAt,
        attempts: attempts + 1,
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
/// nobody knew. Now the payment is written to disk before the cashier is told
/// anything, and it is retried until it lands.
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

  /// Records the payment, or keeps it for later. Returns true when the server
  /// accepted it right away.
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

    try {
      await _sender(payment);
      return true;
    } on Object {
      await _append(payment);
      return false;
    }
  }

  /// Tries every waiting payment once. Returns how many were accepted.
  Future<int> flush() async {
    final List<PendingBalancePayment> pending = await load();
    if (pending.isEmpty) return 0;

    final List<PendingBalancePayment> stillPending = <PendingBalancePayment>[];
    int delivered = 0;

    for (final PendingBalancePayment payment in pending) {
      try {
        await _sender(payment);
        delivered++;
      } on Object {
        stillPending.add(payment.withAttempt());
      }
    }

    await _write(stillPending);
    return delivered;
  }

  /// The payments still waiting, newest last.
  Future<List<PendingBalancePayment>> load() async {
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

  Future<void> _append(PendingBalancePayment payment) async {
    final List<PendingBalancePayment> pending = await load();
    final bool known = pending.any(
      (PendingBalancePayment p) => p.clientUuid == payment.clientUuid,
    );
    if (!known) pending.add(payment);
    await _write(pending);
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

  /// The real sender: the same idempotent RPC the rest of the app uses.
  static Future<void> _sendThroughSupabase(
    PendingBalancePayment payment,
  ) async {
    try {
      await Supabase.instance.client.rpc(
        'create_offline_customer_payment',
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
