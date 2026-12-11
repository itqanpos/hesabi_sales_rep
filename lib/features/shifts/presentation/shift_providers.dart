// lib/features/shifts/presentation/shift_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/local/snapshot_cache.dart';
import '../data/shifts_repository.dart';
import '../domain/shift_models.dart';

final shiftsRepositoryProvider = Provider<ShiftsRepository>((ref) {
  return ShiftsRepository(Supabase.instance.client);
});

/// وردية المستخدم المفتوحة في الشركة دي، أو null لو مفيش.
/// بتتقرا من نفس جدول shifts اللي الويب بيستخدمه، ومن نسخة الجهاز لو النت
/// قاطع — مع العلم إنها من الكاش.
final currentShiftProvider = FutureProvider.autoDispose
    .family<CachedResult<Shift?>, String>((ref, String companyId) async {
  final User? user = Supabase.instance.client.auth.currentUser;
  if (user == null) {
    return const CachedResult<Shift?>(
      data: null,
      savedAt: null,
      fromCache: false,
    );
  }
  return ref
      .read(shiftsRepositoryProvider)
      .currentOpenShift(companyId: companyId, userId: user.id);
});
