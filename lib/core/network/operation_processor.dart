// lib/core/network/operation_processor.dart

import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/logger.dart';
import 'operation_queue.dart';
import 'pending_operation.dart';

// ============================================================================
// Sender interface
// ============================================================================

/// Abstraction over the "actual send" step of an operation.
///
/// Implementations translate a [PendingOperation] into concrete calls
/// against the backend (Supabase RPCs, REST inserts, …). They must:
///
/// 1. **Be idempotent.** Sending the same operation twice must not create
///    duplicate rows. The convention is to write the operation's
///    [PendingOperation.clientUuid] into the row's `client_uuid` column
///    and rely on the UNIQUE `(company_id, client_uuid)` index to reject
///    repeats. On a duplicate-key error the sender should treat it as
///    success and return normally.
///
/// 2. **Throw on real failures.** Any exception that reaches the processor
///    counts as an attempt — **unless** the processor classifies it as
///    transient (network / timeout / server 5xx), in which case the retry
///    budget is preserved.
///
/// 3. **Not swallow cancellation.** There is currently no cancellation
///    mechanism, but future implementations should respect it.
abstract interface class PendingOperationSender {
  Future<void> send(PendingOperation operation);
}

/// What the rep sees when the queue cannot tell whether a write landed.
const String uncertainDeliveryMessage =
    'مش متأكد إن العملية وصلت للسيرفر — راجعها قبل ما تبعتها تاني';

/// Thrown by a sender when the request left the device but the answer did not
/// come back, on a path the server cannot deduplicate.
///
/// A blind retry is how one visit becomes two: the customer, visit and stock
/// request RPCs take no `client_uuid`, so the server has nothing to reject the
/// repeat with. The processor parks the operation as failed instead, and the
/// rep decides from the pending screen whether to send it again.
class DeliveryUncertain implements Exception {
  const DeliveryUncertain({required this.type, required this.cause});

  final PendingOperationType type;
  final Object cause;

  @override
  String toString() => 'DeliveryUncertain(${type.name}): $cause';
}

// ============================================================================
// Processor
// ============================================================================

/// Drives the FIFO delivery of queued operations to the backend.
///
/// ## Retry policy
///
/// * **Transient errors** — network failures, timeouts, 5xx server
///   responses, "connection reset" — are **retried indefinitely** (until
///   the user discards the operation or the queue is cleared). They do
///   **not** consume the retry budget, because the failure is not caused
///   by the operation itself.
///
/// * **Permanent errors** — validation, authorization, 4xx, constraint
///   violations — count against `attemptCount`. After
///   [PendingOperation.maxAttempts] attempts, the operation is marked
///   [PendingOperationStatus.failed] and requires manual intervention.
///
/// * **Backoff within a run** — 2 s, then 8 s between attempts.
class OperationProcessor {
  OperationProcessor({
    required OperationQueue queue,
    required PendingOperationSender sender,
  })  : _queue = queue,
        _sender = sender;

  final OperationQueue _queue;
  final PendingOperationSender _sender;

  static const List<Duration> _backoff = <Duration>[
    Duration(seconds: 2),
    Duration(seconds: 8),
  ];

  bool _isRunning = false;

  bool get isRunning => _isRunning;

  // ---------------------------------------------------------------------------
  // Public API
  // ---------------------------------------------------------------------------

  Future<int> processAll({required String companyId}) async {
    if (_isRunning) return 0;
    _isRunning = true;

    int delivered = 0;
    try {
      await _recoverStuckOperations(companyId: companyId);

      const int safetyCap = 200;
      int iterations = 0;

      while (iterations < safetyCap) {
        iterations++;

        final PendingOperation? next = _nextPending(companyId);
        if (next == null) break;

        final bool ok = await _processOne(next);
        if (ok) {
          delivered++;
          continue;
        }

        // The operation failed and remains in the queue. Determine what
        // to do next.
        final PendingOperation? updated = _queue.byUuid(next.clientUuid);
        if (updated == null) {
          // Removed concurrently — move on.
          continue;
        }

        if (updated.isFailed) {
          // Budget spent — move to the next operation.
          continue;
        }

        // Still pending → wait the prescribed backoff and try again.
        final Duration wait = _backoffFor(updated.attemptCount);
        if (wait > Duration.zero) {
          await Future<void>.delayed(wait);
        }
      }

      if (delivered > 0) {
        AppLogger.info(
          'OperationProcessor: delivered $delivered operation(s) for '
          'company $companyId.',
        );
      }
    } on Object catch (error, stackTrace) {
      AppLogger.error(
        'OperationProcessor: unexpected error in processAll.',
        error,
        stackTrace,
      );
    } finally {
      _isRunning = false;
    }

    return delivered;
  }

  /// Processes every company that has something queued.
  ///
  /// Used at cold start and on app resume, where the app does not necessarily
  /// know which company the waiting operations belong to.
  Future<int> processAllCompanies() async {
    final Set<String> companies = <String>{
      for (final PendingOperation op in _queue.all()) op.companyId,
    };
    int delivered = 0;
    for (final String companyId in companies) {
      delivered += await processAll(companyId: companyId);
    }
    return delivered;
  }

  Future<bool> retryOne(String clientUuid) async {
    final PendingOperation? op = _queue.byUuid(clientUuid);
    if (op == null) return false;

    await _queue.update(
      op.copyWith(
        status: PendingOperationStatus.pending,
        attemptCount: 0,
        lastError: null,
      ),
    );

    final PendingOperation? refreshed = _queue.byUuid(clientUuid);
    if (refreshed == null) return false;

    return _processOne(refreshed);
  }

  Future<void> discardOne(String clientUuid) async {
    await _queue.remove(clientUuid);
  }

  // ---------------------------------------------------------------------------
  // Internal
  // ---------------------------------------------------------------------------

  PendingOperation? _nextPending(String companyId) {
    final List<PendingOperation> all = _queue.forCompany(companyId);
    for (final PendingOperation op in all) {
      if (op.isPending) return op;
    }
    return null;
  }

  /// Sends a single operation and applies the retry policy based on
  /// whether the error is transient or permanent.
  Future<bool> _processOne(PendingOperation op) async {
    // Mark as processing **without** touching attemptCount — the count is
    // bumped only after we classify a failure as permanent.
    final PendingOperation processing = op.copyWith(
      status: PendingOperationStatus.processing,
      lastAttemptAt: DateTime.now(),
    );
    await _queue.update(processing);

    try {
      await _sender.send(processing);
      await _queue.remove(processing.clientUuid);
      return true;
    } on DeliveryUncertain catch (error, stackTrace) {
      AppLogger.error(
        'OperationProcessor: delivery of ${processing.clientUuid} is uncertain '
        '— parked for review instead of retried.',
        error,
        stackTrace,
      );
      await _queue.update(
        processing.copyWith(
          status: PendingOperationStatus.failed,
          lastError: uncertainDeliveryMessage,
        ),
      );
      return false;
    } on Object catch (error, stackTrace) {
      final String message = _shortError(error);
      final bool transient = isTransientError(error);

      final int newAttemptCount = transient
          ? processing.attemptCount
          : processing.attemptCount + 1;
      final int newTransientCount = transient
          ? processing.transientFailures + 1
          : processing.transientFailures;

      final bool hasRetries = !transient
          ? newAttemptCount < PendingOperation.maxAttempts
          : newTransientCount < PendingOperation.maxTransientAttempts;
      final PendingOperationStatus newStatus = hasRetries
          ? PendingOperationStatus.pending
          : PendingOperationStatus.failed;

      if (transient) {
        AppLogger.warning(
          'OperationProcessor: transient failure on '
          '${processing.clientUuid} '
          '($newTransientCount/${PendingOperation.maxTransientAttempts}) '
          '— will retry without consuming budget. $message',
        );
        if (!hasRetries) {
          AppLogger.error(
            'OperationProcessor: operation ${processing.clientUuid} '
            'parked after too many environment failures.',
            error,
            stackTrace,
          );
        }
      } else {
        AppLogger.warning(
          'OperationProcessor: operation ${processing.clientUuid} '
          'failed (attempt $newAttemptCount/${PendingOperation.maxAttempts}) '
          '— $message',
        );
        if (!hasRetries) {
          AppLogger.error(
            'OperationProcessor: operation ${processing.clientUuid} '
            'exhausted its retry budget.',
            error,
            stackTrace,
          );
        }
      }

      await _queue.update(
        processing.copyWith(
          status: newStatus,
          attemptCount: newAttemptCount,
          transientFailures: newTransientCount,
          lastError: message,
        ),
      );
      return false;
    }
  }

  /// Returns `true` when the error is caused by the environment rather
  /// than by the operation payload — i.e. it is worth retrying.
  ///
  /// Classification is by **exception type and server code**, never by
  /// matching the message text. Text matching misclassifies in both
  /// directions: a `PostgrestException` whose message happens to lack the
  /// words "timeout" or "5xx" is treated as permanent and burns the retry
  /// budget on a payload that was fine, and a dead operation whose message
  /// looks transient loops until the run cap.
  /// True when the failure proves the request never reached the server, so a
  /// retry cannot duplicate anything.
  ///
  /// A socket that cannot be opened, a DNS answer that never comes and a TLS
  /// handshake that never completes all fail before any HTTP request is
  /// written. Everything else — a timeout, a connection closed mid-response, a
  /// gateway 5xx — may have been applied before the answer was lost.
  ///
  /// Matched by type name so the same code runs on web, where `dart:io`
  /// exceptions do not exist.
  static bool isPreDispatchFailure(Object error) {
    final String type = error.runtimeType.toString();
    return type.contains('SocketException') ||
        type.contains('HandshakeException') ||
        type.contains('TlsException');
  }

  static bool isTransientError(Object error) {
    if (error is PostgrestException) {
      final String? code = error.code;
      // No SQLSTATE means the request did not get a database answer at all
      // (transport, gateway, JWT refresh) — worth retrying.
      if (code == null || code.isEmpty) return true;
      // 5xxxx: the server failed, not the payload.
      if (code.startsWith('5')) return true;
      // 57014 query_cancelled / statement timeout.
      if (code == '57014') return true;
      // 08xxx: connection exception.
      if (code.startsWith('08')) return true;
      // Everything else (22xxx data, 23xxx constraint, 42xxx permissions,
      // P0001 raise from a function) is the payload's own fault.
      return false;
    }

    // Transport-level failures. The rep app also builds for web, so these
    // types are matched by name instead of importing dart:io.
    if (error is TimeoutException) return true;
    final String type = error.runtimeType.toString();
    if (type.contains('SocketException') ||
        type.contains('ClientException') ||
        type.contains('HandshakeException') ||
        type.contains('HttpException') ||
        type.contains('WebSocketException') ||
        type.contains('TlsException') ||
        type.contains('TimeoutException')) {
      return true;
    }

    // Auth failures are not retryable by the queue: the user has to sign in.
    if (error is AuthException) return false;

    // Unknown error: treat as permanent so a broken operation is surfaced to
    // the user instead of being retried forever.
    return false;
  }

  /// Resets any operation that was left in `processing` (e.g. because the
  /// app was killed mid-send) back to `pending`.
  Future<void> _recoverStuckOperations({required String companyId}) async {
    final List<PendingOperation> stuck = _queue
        .forCompany(companyId)
        .where((PendingOperation op) => op.isProcessing)
        .toList(growable: false);

    for (final PendingOperation op in stuck) {
      // The app died mid-send: the server may already have the row. Only the
      // paths that carry a `client_uuid` can be resent safely; the rest are
      // parked so a restart cannot create a second customer or visit.
      if (!op.type.isServerIdempotent) {
        await _queue.update(
          op.copyWith(
            status: PendingOperationStatus.failed,
            lastError: uncertainDeliveryMessage,
          ),
        );
        continue;
      }
      await _queue.update(
        op.copyWith(
          status: PendingOperationStatus.pending,
          lastError: 'Recovered after app restart.',
        ),
      );
    }

    if (stuck.isNotEmpty) {
      AppLogger.info(
        'OperationProcessor: recovered ${stuck.length} stuck '
        'operation(s).',
      );
    }
  }

  static Duration _backoffFor(int attemptCount) {
    if (attemptCount <= 0) return Duration.zero;
    final int index = attemptCount - 1;
    if (index < 0 || index >= _backoff.length) return Duration.zero;
    return _backoff[index];
  }

  static String _shortError(Object error) {
    final String s = error.toString().trim();
    if (s.length <= 200) return s;
    return '${s.substring(0, 197)}...';
  }
}
