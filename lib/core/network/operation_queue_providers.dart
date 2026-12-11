// lib/core/network/operation_queue_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'operation_processor.dart';
import 'operation_queue.dart';
import 'offline_queue.dart';

/// Overridden in main() once SharedPreferences has been loaded.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPreferencesProvider not overridden'),
);

/// The single queue instance for the app, already loaded from disk.
final operationQueueProvider = FutureProvider<OperationQueue>((ref) async {
  final prefs = ref.watch(sharedPreferencesProvider);
  final queue = OperationQueue(prefs);
  await queue.load();
  return queue;
});

final operationProcessorProvider =
    FutureProvider<OperationProcessor>((ref) async {
  final queue = await ref.watch(operationQueueProvider.future);
  return OfflineQueue.processor(queue: queue);
});
