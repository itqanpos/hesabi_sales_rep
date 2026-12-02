// lib/features/custody/presentation/pages/my_custody_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/custody_repository.dart' show translateCustodyError;
import '../../domain/entities/custody_dashboard.dart';
import '../../domain/entities/custody_ledger_entry.dart';
import '../providers/custody_providers.dart';

class MyCustodyPage extends ConsumerWidget {
  final String companyId;

  const MyCustodyPage({super.key, required this.companyId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<CustodyDashboard?> async =
        ref.watch(ownCustodyDashboardProvider(companyId));

    return Scaffold(
      appBar: AppBar(
        title: const Text('عهدتي'),
        actions: <Widget>[
          IconButton(
            tooltip: 'تحديث',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              ref.invalidate(ownCustodyDashboardProvider(companyId));
              ref.invalidate(ownCustodyLedgerProvider(companyId));
            },
          ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object e, StackTrace _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(Icons.error_outline,
                    size: 48, color: Theme.of(context).colorScheme.error),
                const SizedBox(height: 12),
                Text(
                  translateCustodyError(e),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.error),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => ref
                      .invalidate(ownCustodyDashboardProvider(companyId)),
                  icon: const Icon(Icons.refresh),
                  label: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          ),
        ),
        data: (CustodyDashboard? d) {
          if (d == null) {
            return const _EmptyState(
              icon: Icons.info_outline,
              title: 'هذه الصفحة للمندوبين',
              message: 'حسابك الحالي ليس حساب مندوب نشط في هذه الشركة.',
            );
          }
          if (!d.isProvisioned) {
            return _EmptyState(
              icon: Icons.inventory_2_outlined,
              title: 'لا توجد عهدة مفعّلة',
              message:
                  'لم تُفعَّل لك عهدة بعد. تواصل مع الإدارة لتفعيلها من شاشة الفريق.',
              onRetry: () =>
                  ref.invalidate(ownCustodyDashboardProvider(companyId)),
            );
          }
          return _MyCustodyView(dashboard: d, companyId: companyId);
        },
      ),
    );
  }
}

class _MyCustodyView extends ConsumerWidget {
  final CustodyDashboard dashboard;
  final String companyId;

  const _MyCustodyView({
    required this.dashboard,
    required this.companyId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(ownCustodyDashboardProvider(companyId));
        ref.invalidate(ownCustodyLedgerProvider(companyId));
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(12),
        children: <Widget>[
          _CashBalanceCard(balance: dashboard.cashBalance),
          const SizedBox(height: 12),
          _StockSummaryCard(
            distinctProducts: dashboard.distinctProducts,
            totalQty: dashboard.totalStockQty,
          ),
          const SizedBox(height: 20),
          Row(
            children: <Widget>[
              const Icon(Icons.history, size: 20),
              const SizedBox(width: 8),
              Text(
                'آخر الحركات',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _OwnLedgerList(companyId: companyId),
        ],
      ),
    );
  }
}

class _CashBalanceCard extends StatelessWidget {
  final double balance;
  const _CashBalanceCard({required this.balance});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool positive = balance >= 0;
    final Color color =
        positive ? const Color(0xFF0F7B6C) : theme.colorScheme.error;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: <Color>[
            color.withValues(alpha: 0.18),
            color.withValues(alpha: 0.05),
          ],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.account_balance_wallet, color: color),
                const SizedBox(width: 8),
                Text(
                  'الرصيد النقدي',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              _formatMoney(balance),
              style: theme.textTheme.displaySmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w900,
              ),
            ),
            if (!positive) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                'رصيد سالب — عليك توريد هذا المبلغ للخزينة.',
                style: theme.textTheme.bodySmall?.copyWith(color: color),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StockSummaryCard extends StatelessWidget {
  final int distinctProducts;
  final double totalQty;
  const _StockSummaryCard({
    required this.distinctProducts,
    required this.totalQty,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: <Widget>[
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.inventory_2_outlined,
                  color: scheme.onPrimaryContainer),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'البضاعة في عهدتك',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    distinctProducts == 0
                        ? 'لا توجد بضاعة مسجّلة'
                        : '$distinctProducts منتج / ${totalQty.toStringAsFixed(2)} وحدة',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OwnLedgerList extends ConsumerWidget {
  final String companyId;
  const _OwnLedgerList({required this.companyId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<CustodyLedgerEntry>> async =
        ref.watch(ownCustodyLedgerProvider(companyId));

    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (Object e, StackTrace _) => Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          translateCustodyError(e),
          textAlign: TextAlign.center,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ),
      data: (List<CustodyLedgerEntry> entries) {
        if (entries.isEmpty) {
          return const _EmptyState(
            icon: Icons.receipt_long_outlined,
            title: 'لا توجد حركات',
            message: 'لم تُسجَّل أي حركة على عهدتك بعد.',
            compact: true,
          );
        }
        return ListView.separated(
          physics: const NeverScrollableScrollPhysics(),
          shrinkWrap: true,
          itemCount: entries.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (BuildContext _, int i) =>
              _OwnLedgerTile(entry: entries[i]),
        );
      },
    );
  }
}

class _OwnLedgerTile extends StatelessWidget {
  final CustodyLedgerEntry entry;
  const _OwnLedgerTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color color =
        entry.isIncoming ? const Color(0xFF0F7B6C) : scheme.error;
    final String sign = entry.isIncoming ? '+' : '-';
    final String dateStr =
        DateFormat('yyyy/MM/dd HH:mm').format(entry.transactionDate);

    return ListTile(
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      leading: CircleAvatar(
        radius: 18,
        backgroundColor: color.withValues(alpha: 0.12),
        child: Icon(
          entry.isIncoming ? Icons.south_west : Icons.north_east,
          size: 18,
          color: color,
        ),
      ),
      title: Text(
        entry.sourceLabel,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Text(
        dateStr,
        style: theme.textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      trailing: Text(
        '$sign ${_formatMoney(entry.amount)}',
        style: theme.textTheme.titleSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final VoidCallback? onRetry;
  final bool compact;

  const _EmptyState({
    required this.icon,
    required this.title,
    required this.message,
    this.onRetry,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(compact ? 16 : 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon,
                size: compact ? 40 : 64,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.6)),
            const SizedBox(height: 12),
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            if (onRetry != null) ...<Widget>[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('تحديث'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

String _formatMoney(double amount) {
  final NumberFormat f = NumberFormat.currency(
    locale: 'en_US',
    symbol: 'ج.م ',
    decimalDigits: 2,
  );
  return f.format(amount);
}
