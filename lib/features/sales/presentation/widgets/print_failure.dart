// lib/features/sales/presentation/widgets/print_failure.dart

/// A printing failure whose message is written for the rep, not for a log.
class PrintFailure implements Exception {
  const PrintFailure(this.message);

  final String message;

  @override
  String toString() => message;
}
