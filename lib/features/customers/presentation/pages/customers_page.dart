import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';          // ⬅️ السطر المضاف
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_theme.dart';
import 'package:hesabi_sales_rep/core/ui/screen_header.dart';
import 'package:hesabi_sales_rep/core/ui/app_empty_view.dart';
import '../../../../core/time/company_time.dart';

import '../../data/customers_repository.dart';
import '../../domain/customer_models.dart';
import '../widgets/add_customer_sheet.dart';
import '../widgets/customer_balance_label.dart';
import '../../../../core/errors/user_message.dart';

class CustomersPage extends StatefulWidget {
  final String companyId;
  const CustomersPage({super.key, required this.companyId});

  @override
  State<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends State<CustomersPage> {
  late final CustomersRepository _repo;
  final _searchCtrl = TextEditingController();
  bool _loading = true;
  String? _error;
  List<CustomerSummary> _all = const [];
  List<CustomerSummary> _filtered = const [];

  RealtimeChannel? _customersChannel;
  Timer? _refreshTimer;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _repo = CustomersRepository(Supabase.instance.client);
    _load();
    _subscribeToBalances();
  }

  /// Follows `public.customers` for this company: a balance that moves
  /// anywhere (a sale, a return, a payment taken at the shop) lands here
  /// without the rep pulling to refresh.
  void _subscribeToBalances() {
    _customersChannel = Supabase.instance.client
        .channel('rep-customers:${widget.companyId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'customers',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'company_id',
            value: widget.companyId,
          ),
          callback: (_) {
            _refreshTimer?.cancel();
            _refreshTimer =
                Timer(const Duration(milliseconds: 600), _reloadQuietly);
          },
        )
        .subscribe();
  }

  Future<void> _reloadQuietly() async {
    if (_refreshing || !mounted) return;
    _refreshing = true;
    try {
      final list = await _repo.listCustomers(companyId: widget.companyId);
      if (!mounted) return;
      final q = _searchCtrl.text.trim().toLowerCase();
      setState(() {
        _all = list;
        _filtered = q.isEmpty
            ? list
            : list.where((c) {
                return c.name.toLowerCase().contains(q) ||
                    (c.phone ?? '').toLowerCase().contains(q);
              }).toList();
      });
    } catch (_) {
      // A failed background refresh leaves the last list on screen; the next
      // change or a manual pull retries.
    } finally {
      _refreshing = false;
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _customersChannel?.unsubscribe();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _repo.listCustomers(companyId: widget.companyId);
      if (!mounted) return;
      setState(() {
        _all = list;
        _filtered = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = userMessage(e);
        _loading = false;
      });
    }
  }

  void _onSearch(String q) {
    final s = q.trim().toLowerCase();
    setState(() {
      _filtered = s.isEmpty
          ? _all
          : _all.where((c) {
              return c.name.toLowerCase().contains(s) ||
                  (c.phone ?? '').toLowerCase().contains(s);
            }).toList();
    });
  }

  Future<void> _openAddCustomer() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddCustomerSheet(
        companyId: widget.companyId,
        repo: _repo,
      ),
    );
    if (saved == true) _load();
  }

  void _openStatement(CustomerSummary c) {
    context.push('/customer-statement', extra: {
      'companyId': widget.companyId,
      'customerId': c.id,
      'customerName': c.name,
      'customerPhone': c.phone,
      'customerBalance': c.balance,
    });
  }

  /// بطاقة العميل: العنوان وزرار الخرائط. كشف الحساب فاضل على الضغطة نفسها.
  void _openProfile(CustomerSummary c) {
    context.push('/customer-profile', extra: <String, dynamic>{
      'companyId': widget.companyId,
      'customerId': c.id,
      'customerName': c.name,
      'customerPhone': c.phone,
      'customerBalance': c.balance,
    });
  }

  double get _totalDebt =>
      _all.where((c) => c.hasDebt).fold(0.0, (s, c) => s + c.balance);

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: Column(
          children: [
            ScreenHeader(
              title: 'العملاء',
              flat: true,
              onBell: () => context.push('/notifications',
                  extra: <String, dynamic>{'companyId': widget.companyId}),
            ),
            _TotalsStrip(count: _all.length, debt: fmtMoney(_totalDebt)),
            _SearchBox(controller: _searchCtrl, onChanged: _onSearch),
            ActionRow(
              child: AddActionButton(
                label: 'عميل جديد',
                icon: Icons.person_add,
                onPressed: _openAddCustomer,
              ),
            ),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
          child: CircularProgressIndicator(color: AppColors.primary));
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline,
                  size: 48, color: AppColors.danger),
              const SizedBox(height: 12),
              Text(_error!,
                  textAlign: TextAlign.center,
                  style: AppType.body.copyWith(color: AppColors.textSecondary)),
              const SizedBox(height: 12),
              ElevatedButton(
                  onPressed: _load, child: const Text('إعادة المحاولة')),
            ],
          ),
        ),
      );
    }
    if (_filtered.isEmpty) {
      return AppEmptyView(
        icon: Icons.people_outline,
        title: _all.isEmpty ? 'لا يوجد عملاء' : 'لا توجد نتائج مطابقة',
      );
    }
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: _filtered.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, i) => CustomerTile(
          customer: _filtered[i],
          onTap: () => _openStatement(_filtered[i]),
          onProfile: () => _openProfile(_filtered[i]),
        ),
      ),
    );
  }
}
// ─── Search ─────────────────────────────────────────────────────────────────
/// صف أرقام العملاء تحت الهيدر — الهيدر نفسه رجوع + عنوان + جرس + ⋮ بس.
class _TotalsStrip extends StatelessWidget {
  const _TotalsStrip({required this.count, required this.debt});

  final int count;
  final String debt;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.border, width: 0.5),
      ),
      child: Row(
        children: <Widget>[
          _cell('عدد العملاء', '$count'),
          Container(width: 0.5, height: 28, color: AppColors.border),
          _cell('إجمالي المديونية', debt),
        ],
      ),
    );
  }

  Widget _cell(String label, String value) => Expanded(
        child: Column(
          children: <Widget>[
            Text(label, style: AppType.metaS),
            const SizedBox(height: 2),
            Text(value, style: AppType.kpi),
          ],
        ),
      );
}

class _SearchBox extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  const _SearchBox({required this.controller, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        decoration: InputDecoration(
          hintText: 'ابحث باسم العميل أو الهاتف',
          prefixIcon: const Icon(Icons.search, color: AppColors.textSecondary),
          filled: true,
          fillColor: AppColors.surfaceGray,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}

// ─── Tile ───────────────────────────────────────────────────────────────────
class CustomerTile extends StatelessWidget {
  final CustomerSummary customer;
  final VoidCallback onTap;

  /// فتح بطاقة العميل (العنوان والموقع). اختياري عشان الشاشات اللي بتعرض
  /// نفس البلاطة من غير بطاقة تفضل زي ما هي.
  final VoidCallback? onProfile;
  const CustomerTile({
    required this.customer,
    required this.onTap,
    this.onProfile,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Text(
                  customer.name.isNotEmpty ? customer.name.substring(0, 1) : '؟',
                  style: AppType.screen.copyWith(color: AppColors.primaryDark, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      customer.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.card.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (customer.phone != null &&
                        customer.phone!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        customer.phone!,
                        style: AppType.label.copyWith(color: AppColors.textSecondary),
                      ),
                    ],
                  ],
                ),
              ),
              if (onProfile != null)
                IconButton(
                  onPressed: onProfile,
                  tooltip: 'بطاقة العميل',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.place_outlined,
                      size: 20, color: AppColors.textSecondary),
                ),
              const SizedBox(width: 4),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  CustomerBalanceLabel(balance: customer.balance),
                  const SizedBox(height: 2),
                  Text(
                    'الرصيد',
                    style:
                        AppType.metaS.copyWith(color: AppColors.textSecondary),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String fmtMoney(double v) {
  final f = NumberFormat('#,##0.00', 'en');
  return '${f.format(v)} ج.م';
}

String fmtDate(DateTime d) => DateFormat('yyyy/MM/dd', 'en').format(CompanyTime.of(d));
String fmtDateTime(DateTime d) => DateFormat('yyyy/MM/dd HH:mm', 'en').format(CompanyTime.of(d));
