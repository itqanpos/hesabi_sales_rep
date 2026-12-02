// lib/features/custody/presentation/providers/custody_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show Supabase, SupabaseClient;

import '../../data/custody_repository.dart';
import '../../domain/entities/custody_dashboard.dart';
import '../../domain/entities/custody_ledger_entry.dart';

final Provider<CustodyRepository> custodyRepositoryProvider =
    Provider<CustodyRepository>((ref) {
  SupabaseClient? client;
  try {
    client = Supabase.instance.client;
  } on Object {
    client = null;
  }
  return CustodyRepository(client);
});

/// لوحة العهدة للمندوب — family by companyId.
final AutoDisposeFutureProviderFamily<CustodyDashboard?, String>
    ownCustodyDashboardProvider = FutureProvider.autoDispose
        .family<CustodyDashboard?, String>((ref, String companyId) {
  return ref.read(custodyRepositoryProvider).getOwnDashboard(companyId);
});

/// سجل حركات المندوب — family by companyId.
final AutoDisposeFutureProviderFamily<List<CustodyLedgerEntry>, String>
    ownCustodyLedgerProvider = FutureProvider.autoDispose
        .family<List<CustodyLedgerEntry>, String>((ref, String companyId) {
  return ref.read(custodyRepositoryProvider).getOwnLedger(companyId: companyId);
});
