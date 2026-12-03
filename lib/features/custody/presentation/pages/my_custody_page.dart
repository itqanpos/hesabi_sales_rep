import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/custody_repository.dart' show translateCustodyError;
import '../../domain/entities/custody_dashboard.dart';
import '../../domain/entities/custody_ledger_entry.dart';
import '../../domain/entities/stock_item.dart';
import '../../domain/entities/stock_request.dart';
import '../providers/custody_providers.dart';
import '../widgets/create_stock_request_dialog.dart';

class MyCustodyPage extends ConsumerWidget {
  final String companyId;
  const MyCustodyPage({super.key, required this.companyId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(ownCustodyDashboardProvider(companyId));
    return Scaffold(
      appBar: AppBar(
        title: const Text('عهدتي'),
        actions: [IconButton(
          icon: const Icon(Icons.refresh),
          onPressed: () {
            ref.invalidate(ownCustodyDashboardProvider(companyId));
            ref.invalidate(ownCustodyLedgerProvider(companyId));
            ref.invalidate(ownStockProvider(companyId));
            ref.invalidate(myStockRequestsProvider(companyId));
          },
        )],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _ErrorView(message: translateCustodyError(e), onRetry: () => ref.invalidate(ownCustodyDashboardProvider(companyId))),
        data: (d) {
          if (d == null) return const _EmptyState(icon: Icons.info_outline, title: 'للمندوبين فقط', message: 'حسابك ليس حساب مندوب نشط.');
          if (!d.isProvisioned) return _EmptyState(icon: Icons.inventory_2_outlined, title: 'لا توجد عهدة مفعّلة', message: 'لم تُفعَّل عهدتك. تواصل مع الإدارة.', onRetry: () => ref.invalidate(ownCustodyDashboardProvider(companyId)));
          return _View(dashboard: d, companyId: companyId);
        },
      ),
    );
  }
}

class _View extends ConsumerWidget {
  final CustodyDashboard dashboard;
  final String companyId;
  const _View({required this.dashboard, required this.companyId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(ownCustodyDashboardProvider(companyId));
        ref.invalidate(ownCustodyLedgerProvider(companyId));
        ref.invalidate(ownStockProvider(companyId));
        ref.invalidate(myStockRequestsProvider(companyId));
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(12),
        children: [
          _CashCard(balance: dashboard.cashBalance),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => showDialog(context: context, builder: (_) => CreateStockRequestDialog(companyId: companyId)),
            icon: const Icon(Icons.add_shopping_cart),
            label: const Text('طلب توريد بضاعة جديدة'),
          ),
          const SizedBox(height: 20),
          _SectionTitle(icon: Icons.inventory_2_outlined, title: 'منتجات في عهدتي'),
          const SizedBox(height: 8),
          _OwnProductsList(companyId: companyId),
          const SizedBox(height: 20),
          _SectionTitle(icon: Icons.request_page, title: 'سجل طلبات البضاعة'),
          const SizedBox(height: 8),
          _MyStockRequestsList(companyId: companyId),
          const SizedBox(height: 20),
          _SectionTitle(icon: Icons.history, title: 'آخر الحركات'),
          const SizedBox(height: 8),
          _OwnLedgerList(companyId: companyId),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final IconData icon; final String title;
  const _SectionTitle({required this.icon, required this.title});
  @override
  Widget build(BuildContext context) => Row(children: [Icon(icon, size: 20), const SizedBox(width: 8), Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))]);
}

class _CashCard extends StatelessWidget {
  final double balance;
  const _CashCard({required this.balance});
  @override
  Widget build(BuildContext context) {
    final positive = balance >= 0;
    final color = positive ? const Color(0xFF0F7B6C) : Theme.of(context).colorScheme.error;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [color.withValues(alpha: 0.18), color.withValues(alpha: 0.05)], begin: Alignment.topRight, end: Alignment.bottomLeft),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Icon(Icons.account_balance_wallet, color: color), const SizedBox(width: 8), Text('الرصيد النقدي', style: TextStyle(color: color, fontWeight: FontWeight.w700))]),
        const SizedBox(height: 12),
        Text(_formatMoney(balance), style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 32)),
        if (!positive) ...[const SizedBox(height: 8), Text('رصيد سالب — عليك توريد هذا المبلغ.', style: TextStyle(color: color, fontSize: 12))],
      ]),
    );
  }
}

class _OwnProductsList extends ConsumerWidget {
  final String companyId;
  const _OwnProductsList({required this.companyId});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(ownStockProvider(companyId));
    return async.when(
      loading: () => const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator())),
      error: (e, _) => Text(translateCustodyError(e)),
      data: (items) {
        if (items.isEmpty) return const _EmptyState(icon: Icons.inventory_2_outlined, title: 'لا توجد منتجات', message: 'لم تُسلَّم لك أي بضاعة بعد.', compact: true);
        return Column(children: items.map((i) => Card(
          margin: const EdgeInsets.only(bottom: 6),
          child: ListTile(
            leading: const Icon(Icons.inventory_2_outlined),
            title: Text(i.productName),
            subtitle: i.sku != null ? Text(i.sku!) : null,
            trailing: Text('${i.quantityOnHand.toStringAsFixed(2)} ${i.unitName ?? ""}', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F7B6C))),
          ),
        )).toList());
      },
    );
  }
}

class _MyStockRequestsList extends ConsumerWidget {
  final String companyId;
  const _MyStockRequestsList({required this.companyId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myStockRequestsProvider(companyId));
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Text(translateCustodyError(e)),
      data: (reqs) {
        if (reqs.isEmpty) return const Text('لا توجد طلبات سابقة', style: TextStyle(color: Colors.grey));
        return Column(
          children: reqs.map((r) {
            final Color statusColor = r.status == 'approved' ? Colors.green : (r.status == 'rejected' ? Colors.red : Colors.orange);
            final String statusText = r.status == 'approved' ? 'تمت الموافقة' : (r.status == 'rejected' ? 'مرفوض' : 'قيد الانتظار');
            return Card(
              child: ListTile(
                title: Text('طلب #${r.id.substring(0, 4)}', style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('المنتجات: ${r.items.map((i) => i.productName).join(', ')}'),
                trailing: Chip(label: Text(statusText), backgroundColor: statusColor.withValues(alpha: 0.1), labelStyle: TextStyle(color: statusColor)),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}

class _OwnLedgerList extends ConsumerWidget {
  final String companyId;
  const _OwnLedgerList({required this.companyId});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(ownCustodyLedgerProvider(companyId));
    return async.when(
      loading: () => const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
      error: (e, _) => Text(translateCustodyError(e)),
      data: (entries) {
        if (entries.isEmpty) return const _EmptyState(icon: Icons.receipt_long_outlined, title: 'لا توجد حركات', message: 'لم تُسجَّل أي حركة بعد.', compact: true);
        return ListView.separated(
          physics: const NeverScrollableScrollPhysics(),
          shrinkWrap: true,
          itemCount: entries.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (_, i) => _LedgerTile(entry: entries[i]),
        );
      },
    );
  }
}

class _LedgerTile extends StatelessWidget {
  final CustodyLedgerEntry entry;
  const _LedgerTile({required this.entry});
  @override
  Widget build(BuildContext context) {
    final color = entry.isIncoming ? const Color(0xFF0F7B6C) : Theme.of(context).colorScheme.error;
    final sign = entry.isIncoming ? '+' : '-';
    return ListTile(
      leading: CircleAvatar(radius: 18, backgroundColor: color.withValues(alpha: 0.12), child: Icon(entry.isIncoming ? Icons.south_west : Icons.north_east, size: 18, color: color)),
      title: Text(entry.sourceLabel, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(DateFormat('yyyy/MM/dd HH:mm').format(entry.transactionDate), style: const TextStyle(fontSize: 11)),
      trailing: Text('$sign ${_formatMoney(entry.amount)}', style: TextStyle(color: color, fontWeight: FontWeight.w800)),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon; final String title, message; final VoidCallback? onRetry; final bool compact;
  const _EmptyState({required this.icon, required this.title, required this.message, this.onRetry, this.compact = false});
  @override
  Widget build(BuildContext context) {
    return Center(child: Padding(
      padding: EdgeInsets.all(compact ? 16 : 32),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: compact ? 40 : 64, color: Colors.grey.withValues(alpha: 0.6)),
        const SizedBox(height: 12),
        Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15), textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Text(message, style: const TextStyle(color: Colors.grey), textAlign: TextAlign.center),
        if (onRetry != null) ...[const SizedBox(height: 16), FilledButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: const Text('تحديث'))],
      ]),
    ));
  }
}

class _ErrorView extends StatelessWidget {
  final String message; final VoidCallback onRetry;
  const _ErrorView({required this.message, required this.onRetry});
  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.error_outline, size: 48, color: Theme.of(context).colorScheme.error), const SizedBox(height: 12), Text(message, textAlign: TextAlign.center), const SizedBox(height: 16), FilledButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: const Text('إعادة المحاولة'))])));
}

String _formatMoney(double amount) => NumberFormat.currency(locale: 'en_US', symbol: 'ج.م ', decimalDigits: 2).format(amount);
