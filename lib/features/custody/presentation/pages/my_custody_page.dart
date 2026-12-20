import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_text.dart';

import '../../../../core/local/snapshot_cache.dart';
import '../../../../core/network/offline_queue.dart';
import '../../../shifts/domain/shift_models.dart';
import '../../../shifts/presentation/shift_providers.dart';
import '../../../shifts/presentation/shift_sheets.dart';
import '../../data/custody_repository.dart' show translateCustodyError;
import '../../domain/entities/custody_dashboard.dart';
import '../../domain/entities/stock_request.dart';
import '../../domain/entities/custody_ledger_entry.dart';
import '../providers/custody_providers.dart';
import '../widgets/custody_snapshot_note.dart';
import 'my_products_tab.dart';
import '../../../../core/errors/user_message.dart';

/// تبويب العهدة: بضاعة المندوب، وخزنته وحركاته.
///
/// الصفحة جوه التبويب ده مش تبويب جديد في الشريط السفلي (طلب محمد): «منتجاتي»
/// أول تبويب جوّاه، و«الخزنة والحركات» التاني. قايمة المنتجات القديمة اللي كانت
/// مدفونة تحت الرصيد النقدي اتشالت — مكانها بقى صفحة كاملة بالبحث.
class MyCustodyPage extends ConsumerStatefulWidget {
  final String companyId;

  /// فرع المندوب — بضاعته بتتقرا بنفس الطريقة اللي نقطة البيع بتقرا بيها.
  final String branchId;

  const MyCustodyPage({
    super.key,
    required this.companyId,
    this.branchId = '',
  });

  @override
  ConsumerState<MyCustodyPage> createState() => _MyCustodyPageState();
}

class _MyCustodyPageState extends ConsumerState<MyCustodyPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 2, vsync: this);

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  ({String companyId, String branchId}) get _productsKey =>
      (companyId: widget.companyId, branchId: widget.branchId);

  void _refreshAll() {
    ref.invalidate(ownCustodyDashboardProvider(widget.companyId));
    ref.invalidate(ownCustodyLedgerProvider(widget.companyId));
    ref.invalidate(ownProductsProvider(_productsKey));
    ref.invalidate(myStockRequestsProvider(widget.companyId));
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(ownCustodyDashboardProvider(widget.companyId));
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
        title: const Text(
          'عهدتي',
          style: TextStyle(fontSize: AppText.s17, fontWeight: FontWeight.w700),
        ),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _refreshAll,
          ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object e, StackTrace _) => _ErrorView(
          message: translateCustodyError(e),
          onRetry: () =>
              ref.invalidate(ownCustodyDashboardProvider(widget.companyId)),
        ),
        data: (CachedResult<CustodyDashboard?> result) {
          final CustodyDashboard? d = result.data;
          if (d == null) {
            return const _EmptyState(
              icon: Icons.info_outline,
              title: 'للمندوبين فقط',
              message: 'حسابك ليس حساب مندوب نشط.',
            );
          }
          if (!d.isProvisioned) {
            return _EmptyState(
              icon: Icons.inventory_2_outlined,
              title: 'لا توجد عهدة مفعّلة',
              message: 'لم تُفعَّل عهدتك. تواصل مع الإدارة.',
              onRetry: () =>
                  ref.invalidate(ownCustodyDashboardProvider(widget.companyId)),
            );
          }
          return Column(
            children: <Widget>[
              _TabHeader(controller: _tab),
              Expanded(
                child: TabBarView(
                  controller: _tab,
                  children: <Widget>[
                    MyProductsTab(
                      companyId: widget.companyId,
                      branchId: widget.branchId,
                      hasCustodyWarehouse: d.warehouseId != null,
                    ),
                    _CustodyTab(
                      dashboard: d,
                      companyId: widget.companyId,
                      savedAt: result.savedAt,
                      fromCache: result.fromCache,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TabHeader extends StatelessWidget {
  const _TabHeader({required this.controller});

  final TabController controller;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      child: TabBar(
        controller: controller,
        labelColor: AppColors.primary,
        unselectedLabelColor: AppColors.textSecondary,
        indicatorColor: AppColors.primary,
        indicatorWeight: 3,
        labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.s13),
        unselectedLabelStyle:
            const TextStyle(fontWeight: FontWeight.w500, fontSize: AppText.s13),
        tabs: const <Widget>[
          Tab(text: 'منتجاتي'),
          Tab(text: 'الخزنة والحركات'),
        ],
      ),
    );
  }
}

/// التبويب التاني: الرصيد النقدي، وردية الخزنة، سجل طلبات البضاعة، وآخر الحركات.
class _CustodyTab extends ConsumerWidget {
  const _CustodyTab({
    required this.dashboard,
    required this.companyId,
    this.savedAt,
    this.fromCache = false,
  });

  final CustodyDashboard dashboard;
  final String companyId;

  /// آخر تحديث، ولو البيانات جاية من نسخة الجهاز الشاشة بتقول كده.
  final DateTime? savedAt;
  final bool fromCache;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(ownCustodyDashboardProvider(companyId));
        ref.invalidate(ownCustodyLedgerProvider(companyId));
        ref.invalidate(myStockRequestsProvider(companyId));
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(12),
        children: <Widget>[
          if (fromCache) ...<Widget>[
            CustodySnapshotNote(savedAt: savedAt),
            const SizedBox(height: 8),
          ],
          _CashCard(balance: dashboard.cashBalance),
          const SizedBox(height: 12),
          _DrawerSection(companyId: companyId),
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
    final color = positive ? AppColors.primary : Theme.of(context).colorScheme.error;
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
        Text(_formatMoney(balance), style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: AppText.s32)),
        if (!positive) ...[const SizedBox(height: 8), Text('رصيد سالب — عليك توريد هذا المبلغ.', style: TextStyle(color: color, fontSize: AppText.s12))],
      ]),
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
      data: (CachedResult<List<StockRequest>> result) {
        final reqs = result.data;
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
      data: (CachedResult<List<CustodyLedgerEntry>> result) {
        final entries = result.data;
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
    final color = entry.isIncoming ? AppColors.primary : Theme.of(context).colorScheme.error;
    final sign = entry.isIncoming ? '+' : '-';
    return ListTile(
      leading: CircleAvatar(radius: 18, backgroundColor: color.withValues(alpha: 0.12), child: Icon(entry.isIncoming ? Icons.south_west : Icons.north_east, size: 18, color: color)),
      title: Text(entry.sourceLabel, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(DateFormat('yyyy/MM/dd HH:mm').format(entry.transactionDate), style: const TextStyle(fontSize: AppText.s11)),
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
        Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: AppText.s15), textAlign: TextAlign.center),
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

/// «الخزنة» جوّه العهدة: وردية المندوب — فتح وقفل بمعدود وفرق.
/// الكاش اللي في إيده هو نفسه اللي في العهدة، فمكانها الطبيعي هنا.
class _DrawerSection extends ConsumerWidget {
  const _DrawerSection({required this.companyId});

  final String companyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<CachedResult<Shift?>> async =
        ref.watch(currentShiftProvider(companyId));

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.account_balance_wallet_outlined,
                size: 20, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 8),
            const Text('الخزنة',
                style: TextStyle(fontSize: AppText.s15, fontWeight: FontWeight.w800)),
            const Spacer(),
            TextButton(
              onPressed: () =>
                  context.push('/shifts', extra: {'companyId': companyId}),
              child: const Text('كل الورديات'),
            ),
          ]),
          const SizedBox(height: 4),
          async.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: SizedBox(
                  height: 16,
                  width: 16,
                  child: CircularProgressIndicator(strokeWidth: 2)),
            ),
            error: (Object e, StackTrace _) => Text(
              'تعذّر قراءة الوردية: ${userMessage(e)}',
              style: TextStyle(
                  fontSize: AppText.s12, color: Theme.of(context).colorScheme.error),
            ),
            data: (CachedResult<Shift?> result) => result.data == null
                ? _closedState(context, ref)
                : _openState(context, ref, result.data!),
          ),
        ],
      ),
    );
  }

  Widget _closedState(BuildContext context, WidgetRef ref) {
    // عمودي بزر بعرض كامل (زي حالة الوردية المفتوحة): الزر الممتد جوّه Row
    // بيدّي عرض لا نهائي لو الثيم بيحط له minimumSize بعرض infinity.
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text(
        'مفيش وردية مفتوحة — افتحها قبل أي بيع أو تحصيل نقدي.',
        style: TextStyle(fontSize: AppText.s125),
      ),
      const SizedBox(height: 10),
      SizedBox(
        width: double.infinity,
        height: 42,
        child: FilledButton.icon(
          onPressed: () => _openShift(context, ref),
          icon: const Icon(Icons.lock_open, size: 18),
          label: const Text('افتح وردية'),
        ),
      ),
    ]);
  }

  Widget _openState(BuildContext context, WidgetRef ref, Shift shift) {
    final String openedAt = '${shift.openedAt.hour.toString().padLeft(2, '0')}:'
        '${shift.openedAt.minute.toString().padLeft(2, '0')}';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(
        'مفتوحة من $openedAt • افتتاحي ${_formatMoney(shift.openingFloat)}',
        style: const TextStyle(fontSize: AppText.s125),
      ),
      if (shift.isFromPreviousDay) ...[
        const SizedBox(height: 6),
        Text(
          'الوردية دي من يوم سابق — لازم تتقفل بمعدود وفرق الأول.',
          style: TextStyle(
              fontSize: AppText.s12,
              fontWeight: FontWeight.w600,
              color: Colors.orange.shade800),
        ),
      ],
      const SizedBox(height: 10),
      SizedBox(
        width: double.infinity,
        height: 42,
        child: FilledButton.icon(
          onPressed: () => _closeShift(context, ref, shift),
          icon: const Icon(Icons.lock, size: 18),
          label: const Text('اقفل الوردية'),
        ),
      ),
    ]);
  }

  Future<void> _openShift(BuildContext context, WidgetRef ref) async {
    final Shift? opened =
        await showOpenShiftSheet(context, companyId: companyId);
    if (opened == null || !context.mounted) return;
    unawaited(OfflineQueue.flush());
    ref.invalidate(currentShiftProvider(companyId));
    ref.invalidate(ownCustodyDashboardProvider(companyId));
  }

  Future<void> _closeShift(
      BuildContext context, WidgetRef ref, Shift shift) async {
    final Shift? closed = await showCloseShiftSheet(context, shift: shift);
    if (closed == null || !context.mounted) return;
    await showShiftResultDialog(context, closed);
    unawaited(OfflineQueue.flush());
    ref.invalidate(currentShiftProvider(companyId));
    ref.invalidate(ownCustodyDashboardProvider(companyId));
    ref.invalidate(ownCustodyLedgerProvider(companyId));
  }
}
