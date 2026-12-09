// lib/features/shifts/presentation/shift_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/shifts_repository.dart';
import '../domain/shift_models.dart';

final shiftsRepositoryProvider = Provider<ShiftsRepository>((ref) {
  return ShiftsRepository(Supabase.instance.client);
});

/// وردية المستخدم المفتوحة في الشركة دي، أو null لو مفيش.
/// بتتقرا من نفس جدول shifts اللي الويب بيستخدمه.
final currentShiftProvider =
    FutureProvider.autoDispose.family<Shift?, String>((ref, String companyId) {
  final User? user = Supabase.instance.client.auth.currentUser;
  if (user == null) return Future<Shift?>.value(null);
  return ref
      .read(shiftsRepositoryProvider)
      .currentOpenShift(companyId: companyId, userId: user.id);
});
