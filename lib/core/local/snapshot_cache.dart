// lib/core/local/snapshot_cache.dart

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../network/operation_processor.dart';
import '../utils/logger.dart';
import 'connection_status.dart';

/// A value the screen can draw, and where it came from.
///
/// [fromCache] is true when the server could not be reached and this is the
/// copy the device kept from the last successful read. [savedAt] is when that
/// copy was written, so the screen can say how old it is.
class CachedResult<T> {
  const CachedResult({
    required this.data,
    required this.savedAt,
    required this.fromCache,
  });

  final T data;
  final DateTime? savedAt;
  final bool fromCache;
}

/// Thrown when the server could not be reached **and** the device has never
/// stored this data — a brand-new device that has never been online.
class SnapshotMissingException implements Exception {
  const SnapshotMissingException(this.what, this.cause);

  final String what;
  final Object cause;

  @override
  String toString() =>
      'مفيش نسخة محفوظة من «$what» على الجهاز، ومفيش اتصال بالسيرفر.';
}

/// The last successful response of each read, kept on the device.
///
/// The app reads through this so a screen opens with real data whether or not
/// the network is there. It stores the raw JSON the server returned, so the
/// screen decodes exactly what it decodes online — there is no second model
/// that could drift from the server's shape.
class SnapshotCache {
  SnapshotCache(this._prefs);

  final SharedPreferences _prefs;

  /// Bump when the stored shape changes in a way old entries cannot satisfy.
  static const int _schemaVersion = 1;
  static const String _prefix = 'hesabi.rep.snapshot.v$_schemaVersion.';

  String _storageKey(String key) => '$_prefix$key';

  /// The stored JSON for [key], or null when nothing was stored yet.
  Future<StoredSnapshot?> read(String key) async {
    final String storageKey = _storageKey(key);
    final String? raw = _prefs.getString(storageKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map<String, Object?>) return null;
      final Object? savedAt = decoded['saved_at'];
      if (savedAt is! String) return null;
      return StoredSnapshot(
        value: decoded['value'],
        // UTC زي ما اتخزن: العرض بيحوله لتوقيت الشركة بـCompanyTime،
        // مش لتوقيت الجهاز.
        savedAt: DateTime.tryParse(savedAt)?.toUtc(),
      );
    } on Object catch (error, stackTrace) {
      AppLogger.error(
        'SnapshotCache: could not read "$key" — dropping it.',
        error,
        stackTrace,
      );
      await _prefs.remove(storageKey);
      return null;
    }
  }

  /// Stores [value] as the current copy of [key].
  ///
  /// A value that cannot be encoded or written is not an error for the screen
  /// — it still gets its data, it just does not get an offline copy of it.
  /// The returned bool says whether the copy is really on the device, so a
  /// warm-up can tell the difference between «saved» and «looked saved».
  Future<bool> write(String key, Object? value) async {
    try {
      final String encoded = jsonEncode(<String, Object?>{
        'saved_at': DateTime.now().toUtc().toIso8601String(),
        'value': value,
      });
      final bool stored = await _prefs.setString(_storageKey(key), encoded);
      if (!stored) {
        AppLogger.error(
          'SnapshotCache: the device refused to store "$key" '
          '(${encoded.length} chars).',
          StateError('setString returned false'),
          StackTrace.current,
        );
      }
      return stored;
    } on Object catch (error, stackTrace) {
      AppLogger.error(
        'SnapshotCache: could not store "$key".',
        error,
        stackTrace,
      );
      return false;
    }
  }

  /// When [key] was last written, or null when it never was.
  Future<DateTime?> savedAt(String key) async => (await read(key))?.savedAt;

  Future<void> clear(String key) => _prefs.remove(_storageKey(key));
}

class StoredSnapshot {
  const StoredSnapshot({required this.value, required this.savedAt});

  final Object? value;
  final DateTime? savedAt;
}

/// Reads through the device's copy of [key].
///
/// Success is written back, so the next read has something to fall back on.
/// A network failure returns the stored copy instead of throwing. Only a
/// failure the server itself caused (a rejection, a permission error) is
/// rethrown: retrying that offline would never work, and hiding it would show
/// the rep stale data without saying so.
Future<CachedResult<Object?>> loadJsonCached({
  required SnapshotCache cache,
  required String key,
  required Future<Object?> Function() fetch,
  required String what,
}) async {
  try {
    final Object? raw = await fetch();
    await cache.write(key, raw);
    ConnectionStatus.instance.markReachable();
    return CachedResult<Object?>(
      data: raw,
      savedAt: DateTime.now().toUtc(),
      fromCache: false,
    );
  } on Object catch (error) {
    if (!OperationProcessor.isTransientError(error)) {
      rethrow;
    }
    ConnectionStatus.instance.markUnreachable();
    final StoredSnapshot? stored = await cache.read(key);
    if (stored == null) {
      throw SnapshotMissingException(what, error);
    }
    AppLogger.info('SnapshotCache: serving "$key" from the device.');
    return CachedResult<Object?>(
      data: stored.value,
      savedAt: stored.savedAt,
      fromCache: true,
    );
  }
}

/// The app-wide snapshot cache.
///
/// Deliberately not a Riverpod provider, for the same reason the offline queue is
/// not: repositories read through it from plain Dart, and a test can inject
/// its own instance with [reset].
abstract final class LocalSnapshots {
  static SnapshotCache? _cache;
  static Future<SnapshotCache>? _loading;

  static Future<SnapshotCache> instance() {
    final SnapshotCache? loaded = _cache;
    if (loaded != null) return Future<SnapshotCache>.value(loaded);
    return _loading ??= SharedPreferences.getInstance().then(
      (SharedPreferences prefs) {
        final SnapshotCache cache = SnapshotCache(prefs);
        _cache = cache;
        _loading = null;
        return cache;
      },
    );
  }

  /// For tests.
  static void reset(SnapshotCache cache) {
    _cache = cache;
    _loading = null;
  }
}
