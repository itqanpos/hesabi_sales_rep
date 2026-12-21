import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';
import '../../../../core/push/push_service.dart';

import '../../core/local/master_data_warmup.dart';
import '../../core/time/company_time.dart';
import '../sales/domain/sales_revision.dart';
import 'domain/activity_time_label.dart';
import '../notifications/presentation/widgets/notifications_bell.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // ─── الهوية ───
  String? _userName;
  List<Map<String, dynamic>> _memberships = [];
  String? _selectedCompanyId;
  String? _selectedCompanyName;
  String? _selectedRole;
  String? _repId;
  String? _repBranchId;
  String? _repType;
  bool _isManager = false;
  bool _isRep = false;

  /// الحساب عضو في الشركة بس مش مربوط بمندوب نشط، ومش مدير. الشاشة كانت
  /// بتعرض أصفار كأنها بيانات (مبيعات 0، عملاء 0) وتخفي الأزرار، فالمستخدم
  /// مايعرفش إن المشكلة في ربط الحساب مش في الشغل نفسه.
  bool _notLinkedToRep = false;

  // ─── KPIs ───
  double _todaySales = 0;
  double _todayCollections = 0;
  int _todayInvoices = 0;
  int _customersCount = 0;
  double _monthlyTarget = 0;
  double _monthlySales = 0;
  List<Map<String, dynamic>> _recentActivity = [];

  bool _loading = true;
  bool _kpisLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _bootstrap();
    // أي بيعة أو مرتجع بيزيد العدّاد ده، فالرئيسية بتعيد قراءة أرقامها
    // بدل ما تفضل على أرقام ما قبل البيع.
    salesRevision.addListener(_onSalesChanged);
  }

  void _onSalesChanged() {
    if (mounted) _refresh();
  }

  @override
  void dispose() {
    salesRevision.removeListener(_onSalesChanged);
    super.dispose();
  }

  Future<void> _bootstrap() async {
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return;

      _userName =
          user.userMetadata?['full_name'] as String? ?? user.email ?? '';

      final memberships = await _fetchMemberships(client, user.id);

      if (memberships.isEmpty) {
        // جلسة محفوظة وتوكنها بايت: الطلب بيرجع صفر صفوف من غير أي خطأ
        // (RLS بتمنع الكل)، فالشاشة كانت بتقول «لا توجد شركة نشطة» غلط.
        // بنجدد التوكن ونحاول تاني مرة واحدة قبل ما نعلن المشكلة.
        await _refreshSessionQuietly(client);
        final List<dynamic> retry = await _fetchMemberships(client, user.id);
        if (retry.isEmpty) {
          if (client.auth.currentSession == null) {
            await client.auth.signOut();
            if (mounted) context.go('/login');
            return;
          }
          setState(() {
            _error = 'مش لاقيين شركة مرتبطة بالحساب. جرّب «إعادة المحاولة»، '
                'ولو فضلت المشكلة سجّل خروج وادخل تاني.';
            _loading = false;
          });
          return;
        }
        _memberships = retry.cast<Map<String, dynamic>>();
      } else {
        _memberships = memberships.cast<Map<String, dynamic>>();
      }
      final first = _memberships.first;
      _selectedCompanyId = first['company_id'] as String;
      _selectedRole = first['role'] as String?;
      _selectedCompanyName =
          (first['companies'] as Map?)?['name'] as String?;

      await _loadCompanyContext();
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<List<dynamic>> _fetchMemberships(
      SupabaseClient client, String userId) async {
    return await client
        .from('company_members')
        .select('company_id, role, companies(name)')
        .eq('user_id', userId)
        .eq('is_active', true);
  }

  Future<void> _refreshSessionQuietly(SupabaseClient client) async {
    try {
      await client.auth.refreshSession();
    } catch (_) {
      // فشل التجديد مش مشكلة هنا، اللي بعده هو اللي هيقول.
    }
  }

  Future<void> _loadCompanyContext() async {
    if (_selectedCompanyId == null) return;
    setState(() => _loading = true);

    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) return;

    try {
      _isManager = ['owner', 'manager', 'admin'].contains(_selectedRole);

      final reps = await client
          .from('sales_reps')
          .select('id, branch_id, rep_type')
          .eq('company_id', _selectedCompanyId!)
          .eq('user_id', user.id)
          .eq('is_active', true)
          .limit(1);

      if ((reps as List).isNotEmpty) {
        _isRep = true;
        _notLinkedToRep = false;
        _repId = reps.first['id'] as String;
        _repBranchId = reps.first['branch_id'] as String?;
        _repType = reps.first['rep_type'] as String?;

        if (mounted) setState(() => _loading = false);
        _loadKpis();
        _warmOfflineData();
      } else {
        _isRep = false;
        // أي حساب مش مربوط بمندوب يشوف الشرح — مدير أو غيره. قبل كده كان
        // المدير بيشوف شاشة فاضية تمامًا من غير أي تفسير.
        _notLinkedToRep = true;
        _repId = null;
        _repBranchId = null;
        _repType = null;
        _todaySales = 0;
        _todayCollections = 0;
        _todayInvoices = 0;
        _customersCount = 0;
        _monthlyTarget = 0;
        _monthlySales = 0;
        _recentActivity = [];
        if (mounted) setState(() => _loading = false);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _loadKpis() async {
    if (_repId == null || _selectedCompanyId == null) return;

    setState(() => _kpisLoading = true);
    try {
      final res = await Supabase.instance.client.rpc(
        'get_rep_dashboard',
        params: {
          'p_company_id': _selectedCompanyId,
          'p_sales_rep_id': _repId,
        },
      );

      final data = (res is Map) ? res as Map<String, dynamic> : {};

      double _n(dynamic v) => (v as num?)?.toDouble() ?? 0;
      int _i(dynamic v) => ((v as num?)?.toInt()) ?? 0;

      _todaySales       = _n(data['today_sales']);
      _todayInvoices    = _i(data['today_invoices']);
      _todayCollections = _n(data['today_collections']);
      _monthlySales     = _n(data['month_sales']);
      _customersCount   = _i(data['customers_count']);
      _monthlyTarget    = _n(data['monthly_target']);

      final sales = (data['recent_sales'] as List?) ?? const [];
      final payments = (data['recent_payments'] as List?) ?? const [];
      final merged = <Map<String, dynamic>>[];
      for (final s in sales) {
        final m = (s as Map).cast<String, dynamic>();
        merged.add({
          'type': 'sale',
          'title': 'فاتورة #${m['title'] ?? ''}',
          'amount': _n(m['amount']),
          'date': m['date'],
        });
      }
      for (final p in payments) {
        final m = (p as Map).cast<String, dynamic>();
        merged.add({
          'type': 'payment',
          'title': 'تحصيل من عميل',
          'amount': _n(m['amount']),
          'date': m['date'],
        });
      }
      merged.sort((a, b) {
        final da = DateTime.tryParse(a['date']?.toString() ?? '');
        final db = DateTime.tryParse(b['date']?.toString() ?? '');
        if (da == null && db == null) return 0;
        if (da == null) return 1;
        if (db == null) return -1;
        return db.compareTo(da);
      });
      _recentActivity = merged.take(4).toList();

      if (mounted) {
        setState(() => _kpisLoading = false);
      }
    } catch (e) {
      print('DEBUG: Error loading dashboard: $e');
      if (mounted) setState(() => _kpisLoading = false);
    }
  }

  Future<void> _onCompanyChanged(String? companyId) async {
    if (companyId == null || companyId == _selectedCompanyId) return;
    final m = _memberships.firstWhere(
        (e) => e['company_id'] == companyId,
        orElse: () => {});
    setState(() {
      _selectedCompanyId = companyId;
      _selectedRole = m['role'] as String?;
      _selectedCompanyName =
          (m['companies'] as Map?)?['name'] as String?;
    });
    await _loadCompanyContext();
  }

  Future<void> _refresh() async {
    await _loadKpis();
  }

  Future<void> _logout() async {
    // مسح التوكن قبل الخروج (الحذف محتاج الجلسة).
    await PushService(Supabase.instance.client).unregisterToken();
    await Supabase.instance.client.auth.signOut();
    if (mounted) context.go('/login');
  }

  void _showMessage(String msg) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(msg)));

  // ═════════════════════════════════════════════════════════════
  //    Greeting + helpers
  // ═════════════════════════════════════════════════════════════
  String _greeting() {
    final h = DateTime.now().hour;
    if (h >= 4 && h < 12) return 'صباح الخير';
    if (h >= 12 && h < 17) return 'طاب يومك';
    return 'مساء الخير';
  }

  String get _shortName {
    final n = _userName?.trim() ?? '';
    if (n.isEmpty) return '';
    return n.split(RegExp(r'\s+')).first;
  }

  // ═════════════════════════════════════════════════════════════
  //    Actions
  // ═════════════════════════════════════════════════════════════
  /// بيحمّل الأصناف والعملاء على الجهاز في الخلفية أول ما المندوب يدخل.
  /// من غير كده الكاش بيتملى أول ما يفتح نقطة البيع بس — ولو فتحها أول مرة
  /// وهو مش على النت، مش هيلاقي حاجة يبيعها.
  void _warmOfflineData() {
    final String? companyId = _selectedCompanyId;
    final String? branchId = _repBranchId;
    if (companyId == null || branchId == null) return;
    unawaited(
      MasterDataWarmup.warmSession(companyId: companyId, branchId: branchId),
    );
  }

  void _openPos() {
    if (_repBranchId == null) {
      _showMessage('لم يتم ربط حسابك بفرع. تواصل مع المدير.');
      return;
    }
    context.push('/pos', extra: {
      'companyId': _selectedCompanyId,
      'branchId': _repBranchId,
    });
  }

  void _openSalesHistory() {
    if (_repId == null) {
      _showMessage('حسابك غير مربوط كمندوب.');
      return;
    }
    context.push('/sales', extra: {
      'companyId': _selectedCompanyId,
      'salesRepId': _repId,
    });
  }

  void _openCollections() {
    if (_repId == null) {
      _showMessage('حسابك غير مربوط كمندوب.');
      return;
    }
    context.push('/collections', extra: {
      'companyId': _selectedCompanyId,
      'salesRepId': _repId,
    });
  }

  void _openCustomers() {
    if (_selectedCompanyId == null) return;
    context.push('/customers', extra: {
      'companyId': _selectedCompanyId,
    });
  }

  void _openReturns() {
    if (_repId == null) {
      _showMessage('حسابك غير مربوط كمندوب.');
      return;
    }
    context.push('/returns', extra: {
      'companyId': _selectedCompanyId,
      'salesRepId': _repId,
    });
  }

  void _openReports() {
    if (_repId == null) {
      _showMessage('حسابك غير مربوط كمندوب.');
      return;
    }
    context.push('/reports', extra: {
      'companyId': _selectedCompanyId,
      'salesRepId': _repId,
    });
  }

  void _openVisits() {
    if (_repId == null) {
      _showMessage('حسابك غير مربوط كمندوب.');
      return;
    }
    context.push('/visits', extra: {
      'companyId': _selectedCompanyId,
      'salesRepId': _repId,
    });
  }

  void _openTargets() {
    if (_repId == null) {
      _showMessage('حسابك غير مربوط كمندوب.');
      return;
    }
    context.push('/targets', extra: {
      'companyId': _selectedCompanyId,
      'salesRepId': _repId,
    });
  }

  // ⬇️ جديد: فتح شاشة عهدتي
  void _openCustody() {
    if (_selectedCompanyId == null) {
      _showMessage('لم يتم تحديد شركة.');
      return;
    }
    context.push('/custody', extra: {
      'companyId': _selectedCompanyId,
    });
  }

  // ⬇️ جديد: وردية المندوب وخزنته
  void _openShifts() {
    if (_selectedCompanyId == null) {
      _showMessage('لم يتم تحديد شركة.');
      return;
    }
    context.push('/shifts', extra: {
      'companyId': _selectedCompanyId,
    });
  }

  void _openSettings() {
    context.push('/settings');
  }

  void _openMoreSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _MoreSheet(
        isManager: _isManager,
        isRep: _isRep,
        repType: _repType,
        onAction: (key) {
          Navigator.pop(context);
          switch (key) {
            case 'invoices':
              _openSalesHistory();
            case 'returns':
              _openReturns();
            case 'custody':
              _openCustody(); // ⬅️ معدّل: كان _showMessage('شاشة العهدة - قريباً')
            case 'shift':
              _openShifts();
            case 'visits':
              _openVisits();
            case 'reports':
              _openReports();
            case 'targets':
              _openTargets();
            case 'settings':
              _openSettings();
            case 'admin_reps':
              context.push('/admin/reps', extra: _selectedCompanyId);
            case 'logout':
              _logout();
          }
        },
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════
  //    BUILD
  // ═════════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(
            child: CircularProgressIndicator(color: AppColors.primary)),
      );
    }

    if (_error != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error, color: AppColors.danger, size: 48),
                const SizedBox(height: 16),
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                ElevatedButton(
                    onPressed: _bootstrap,
                    child: const Text('إعادة المحاولة')),
                TextButton(
                    onPressed: _logout,
                    child: const Text('تسجيل الخروج')),
              ],
            ),
          ),
        ),
      );
    }

    if (_notLinkedToRep) {
      return Scaffold(
        backgroundColor: AppColors.bg,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.person_off_outlined, size: 56, color: AppColors.warning),
                const SizedBox(height: 16),
                const Text(
                  'الحساب ده مش مربوط بمندوب',
                  style: TextStyle(fontSize: AppFontSize.s18, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                const Text(
                  'تطبيق المندوب بيشتغل بحساب مندوب: مبيعات، تحصيلات، وعملاء بتوعه. '
                  'الحساب اللي فاتح بيه مش مربوط بمندوب في الشركة دي، فمفيش أرقام تخصه هنا.\n\n'
                  'لو أنت المدير: عيّن نفسك مندوب من «إدارة المندوبين» ثم اضغط تحديث. '
                  'ولو أنت مندوب: اطلب من مدير الشركة يربط حسابك.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: AppFontSize.s13, height: 1.6),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: _bootstrap,
                  child: const Text('تحديث'),
                ),
                TextButton(
                  onPressed: _logout,
                  child: const Text('تسجيل الخروج'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _refresh,
        child: CustomScrollView(
          slivers: [
            _buildAppBar(),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  if (_memberships.length > 1) ...[
                    _buildCompanySwitcher(),
                    const SizedBox(height: 16),
                  ],
                  _buildQuickActions(),
                  const SizedBox(height: 20),
                  if (_isRep) ...[
                    _buildSectionTitle('نظرة سريعة'),
                    const SizedBox(height: 10),
                    _buildKpiGrid(),
                  ],
                  if (_isRep && _monthlyTarget > 0) ...[
                    const SizedBox(height: 16),
                    _buildTargetCard(),
                  ],
                  if (_isRep) ...[
                    const SizedBox(height: 20),
                    _buildSectionTitle('آخر النشاطات'),
                    const SizedBox(height: 10),
                    _buildRecentActivity(),
                  ],
                  const SizedBox(height: 20),
                  _buildSectionTitle('حالة النظام'),
                  const SizedBox(height: 10),
                  _buildSyncStatus(),
                ]),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  // ═════════════════════════════════════════════════════════════
  //    Quick Actions
  // ═════════════════════════════════════════════════════════════
  Widget _buildQuickActions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle('إجراءات سريعة'),
        const SizedBox(height: 10),
        Row(
          children: [
            if (_isRep) ...[
              Expanded(
                child: _QuickAction(
                  icon: Icons.point_of_sale,
                  label: 'بيع جديد',
                  color: AppColors.success,
                  onTap: _openPos,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _QuickAction(
                  icon: Icons.payments,
                  label: 'تحصيل',
                  color: AppColors.warning,
                  onTap: _openCollections,
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: _QuickAction(
                icon: Icons.people_alt,
                label: 'عملاء',
                color: AppColors.purple,
                onTap: _openCustomers,
              ),
            ),
            if (_isRep) ...[
              const SizedBox(width: 10),
              Expanded(
                child: _QuickAction(
                  icon: Icons.receipt_long,
                  label: 'فواتير',
                  color: AppColors.info,
                  onTap: _openSalesHistory,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  // ═════════════════════════════════════════════════════════════
  //    Recent Activity
  // ═════════════════════════════════════════════════════════════
  Widget _buildRecentActivity() {
    if (_kpisLoading && _recentActivity.isEmpty) {
      return _buildSkeletonBox(height: 180);
    }
    if (_recentActivity.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            Icon(Icons.inbox_outlined,
                size: 40, color: AppColors.textSecondary.withOpacity(0.5)),
            const SizedBox(height: 10),
            const Text('لا توجد نشاطات بعد',
                style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: AppFontSize.s13,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            const Text('ابدأ بيعاً أو تحصيلاً جديداً',
                style: TextStyle(
                    color: AppColors.textSecondary, fontSize: AppFontSize.s11)),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          for (int i = 0; i < _recentActivity.length; i++) ...[
            _buildActivityItem(_recentActivity[i]),
            if (i < _recentActivity.length - 1)
              const Divider(height: 1, color: AppColors.border, indent: 60),
          ],
        ],
      ),
    );
  }

  Widget _buildActivityItem(Map<String, dynamic> a) {
    final isSale = a['type'] == 'sale';
    final color = isSale ? AppColors.success : AppColors.warning;
    final icon = isSale ? Icons.receipt_long : Icons.payments;
    final date = DateTime.tryParse(a['date']?.toString() ?? '');
    // السيرفر بيرجّع timestamptz (UTC)؛ العرض بتوقيت الشركة، وبالتاريخ لما
    // الحركة تكون مش من النهاردة — الساعة لوحدها كانت بتخلي حركة من 13
    // ديسمبر تبان كأنها النهاردة (QA 515).
    final timeStr = date != null ? activityWhenLabel(date) : '';
    final amount = (a['amount'] as num?)?.toDouble() ?? 0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a['title']?.toString() ?? '',
                  style: const TextStyle(
                      fontSize: AppFontSize.s13, fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(timeStr,
                    style: const TextStyle(
                        fontSize: AppFontSize.s11, color: AppColors.textSecondary)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${isSale ? '' : '- '}${amount.toStringAsFixed(0)} ج.م',
            style: TextStyle(
                fontSize: AppFontSize.s14,
                fontWeight: FontWeight.w800,
                color: color),
          ),
        ],
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════
  //    Bottom Navigation Bar
  // ═════════════════════════════════════════════════════════════
  Widget _buildBottomNav() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 68,
          child: Row(
            children: [
              _NavItem(
                icon: Icons.home,
                label: 'الرئيسية',
                active: true,
                onTap: () {},
              ),
              if (_isRep) ...[
                _NavItem(
                  icon: Icons.point_of_sale,
                  label: 'بيع',
                  active: false,
                  onTap: _openPos,
                ),
              ],
              // «القائمة» واخدة مكان «تحصيل» في الشريط، والتحصيل فضل في
              // الشريط جنبها (قرار محمد: التحصيل مايتنقلش جوّه القائمة).
              _NavItem(
                icon: Icons.menu,
                label: 'القائمة',
                active: false,
                onTap: _openMoreSheet,
              ),
              if (_isRep)
                _NavItem(
                  icon: Icons.payments,
                  label: 'تحصيل',
                  active: false,
                  onTap: _openCollections,
                ),
              _NavItem(
                icon: Icons.people_alt,
                label: 'العملاء',
                active: false,
                onTap: _openCustomers,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── رأس الصفحة ───
  Widget _buildAppBar() {
    return SliverAppBar(
      expandedHeight: 150,
      pinned: true,
      elevation: 0,
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      actions: [
        if (_selectedCompanyId != null)
          NotificationsBell(companyId: _selectedCompanyId!),
        IconButton(
            icon: const Icon(Icons.logout), onPressed: _logout),
      ],
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [AppColors.primary, AppColors.primaryDark],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 60, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    _shortName.isEmpty
                        ? _greeting()
                        : '${_greeting()}، $_shortName',
                    style: const TextStyle(
                      fontSize: AppFontSize.s22,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(Icons.business,
                          color: Colors.white.withOpacity(0.85),
                          size: 14),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          _selectedCompanyName ?? '',
                          style: TextStyle(
                            fontSize: AppFontSize.s13,
                            color: Colors.white.withOpacity(0.9),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCompanySwitcher() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _selectedCompanyId,
          isExpanded: true,
          icon: const Icon(Icons.business, color: AppColors.primary),
          items: _memberships.map((m) {
            final company = m['companies'] as Map?;
            final name = (company?['name'] ?? 'شركة').toString();
            return DropdownMenuItem<String>(
              value: m['company_id'] as String,
              child: Text(name,
                  style:
                      const TextStyle(fontWeight: FontWeight.w600)),
            );
          }).toList(),
          onChanged: _onCompanyChanged,
        ),
      ),
    );
  }

  // ─── KPIs ───
  Widget _buildKpiGrid() {
    if (_kpisLoading) return _buildSkeletonGrid();

    // Height is fixed, not a ratio of the width: on a wide screen (web or
    // Windows) a 2-column grid gave each card ~460px of height, so the value
    // sat below the fold and the card looked empty.
    return GridView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        mainAxisExtent: 132,
      ),
      children: [
        _buildKpiCard(
          title: 'مبيعات اليوم',
          value: _todaySales.toStringAsFixed(0),
          suffix: 'ج.م',
          icon: Icons.trending_up,
          color: AppColors.success,
          onTap: _openSalesHistory,
        ),
        _buildKpiCard(
          // دفعات العملاء (تحصيل ديون) مش نقدية البيع — التسمية كانت مضلّلة
          // جنب «مبيعات اليوم» (QA 515: بيع نقدي 64 و«تحصيلات اليوم» 0).
          title: 'تحصيل ديون اليوم',
          value: _todayCollections.toStringAsFixed(0),
          suffix: 'ج.م',
          icon: Icons.payments,
          color: AppColors.warning,
          onTap: _openCollections,
        ),
        _buildKpiCard(
          title: 'فواتير اليوم',
          value: _todayInvoices.toString(),
          suffix: 'فاتورة',
          icon: Icons.receipt_long,
          color: AppColors.primary,
          onTap: _openSalesHistory,
        ),
        _buildKpiCard(
          title: 'عدد العملاء',
          value: _customersCount.toString(),
          suffix: 'عميل',
          icon: Icons.people,
          color: AppColors.purple,
          onTap: _openCustomers,
        ),
      ],
    );
  }

  Widget _buildKpiCard({
    required String title,
    required String value,
    required String suffix,
    required IconData icon,
    required Color color,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: AppFontSize.s12,
                    color: Colors.grey.shade700,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ]),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontSize: AppFontSize.s22,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(suffix,
                    style: TextStyle(
                        fontSize: AppFontSize.s11, color: Colors.grey.shade500)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ─── Skeleton loaders ───
  Widget _buildSkeletonBox({required double height}) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: AppColors.surfaceGray,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(
              strokeWidth: 2, color: AppColors.primary.withOpacity(0.5)),
        ),
      ),
    );
  }

  Widget _buildSkeletonGrid() {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.35,
      children: List.generate(4, (_) => _buildSkeletonBox(height: 100)),
    );
  }

  // ─── بطاقة الهدف ───
  Widget _buildTargetCard() {
    final percent =
        (_monthlySales / _monthlyTarget * 100).clamp(0, 100);
    return InkWell(
      onTap: _openTargets,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              AppColors.primary.withOpacity(0.08),
              AppColors.primaryDark.withOpacity(0.15),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.primary.withOpacity(0.2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Icon(Icons.flag, color: AppColors.primary, size: 20),
              const SizedBox(width: 8),
              const Text('هدف الشهر',
                  style: TextStyle(
                      fontWeight: FontWeight.bold, fontSize: AppFontSize.s14)),
              const Spacer(),
              Text('${percent.toStringAsFixed(0)}%',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                      fontSize: AppFontSize.s16)),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_left,
                  color: AppColors.primary, size: 18),
            ]),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: percent / 100,
                minHeight: 10,
                backgroundColor: Colors.white.withOpacity(0.6),
                valueColor: const AlwaysStoppedAnimation(AppColors.primary),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('مبيعات: ${_monthlySales.toStringAsFixed(0)} ج.م',
                    style: TextStyle(
                        fontSize: AppFontSize.s12, color: Colors.grey.shade700)),
                Text('الهدف: ${_monthlyTarget.toStringAsFixed(0)} ج.م',
                    style: TextStyle(
                        fontSize: AppFontSize.s12, color: Colors.grey.shade700)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(title,
          style: const TextStyle(
              fontSize: AppFontSize.s16,
              fontWeight: FontWeight.bold,
              color: AppColors.text)),
    );
  }

  Widget _buildSyncStatus() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.success.withOpacity(0.3)),
      ),
      child: Row(children: [
        Container(
          width: 12,
          height: 12,
          decoration: const BoxDecoration(
              color: AppColors.success, shape: BoxShape.circle),
        ),
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('متصل بالإنترنت',
                  style: TextStyle(
                      fontWeight: FontWeight.bold, fontSize: AppFontSize.s14)),
              Text('جميع البيانات محدثة',
                  style: TextStyle(
                      fontSize: AppFontSize.s12, color: AppColors.textSecondary)),
            ],
          ),
        ),
        Icon(Icons.cloud_done, color: AppColors.success.withOpacity(0.8)),
      ]),
    );
  }
}

// ============================================================
// Quick Action Card
// ============================================================
class _QuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withOpacity(0.25)),
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withOpacity(0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(height: 8),
            Text(label,
                style: TextStyle(
                    fontSize: AppFontSize.s12,
                    fontWeight: FontWeight.w700,
                    color: color),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// Bottom Navigation Item
// ============================================================
class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _NavItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.primary : AppColors.textSecondary;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: active ? AppColors.primaryLight : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(height: 2),
            Text(label,
                style: TextStyle(
                    fontSize: AppFontSize.s105,
                    fontWeight:
                        active ? FontWeight.bold : FontWeight.w600,
                    color: color)),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// More Sheet
// ============================================================
class _MoreSheet extends StatelessWidget {
  final bool isManager;
  final bool isRep;
  final String? repType;
  final ValueChanged<String> onAction;

  const _MoreSheet({
    required this.isManager,
    required this.isRep,
    required this.repType,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final items = <_MoreItem>[];

    if (isRep) {
      items.addAll([
        _MoreItem(
            'invoices', 'الفواتير', Icons.receipt_long, AppColors.info),
        _MoreItem('returns', 'المرتجعات', Icons.assignment_return,
            AppColors.danger),
        if (repType == 'custody')
          _MoreItem('custody', 'العهدة', Icons.inventory_2, AppColors.primary),
        _MoreItem('shift', 'الوردية والخزنة', Icons.lock_clock, AppColors.warning),
        _MoreItem('visits', 'الزيارات', Icons.location_on, AppColors.purple),
        _MoreItem('reports', 'التقارير', Icons.bar_chart, AppColors.info),
        _MoreItem('targets', 'الأهداف والعمولات', Icons.flag, AppColors.success),
        _MoreItem('settings', 'الإعدادات', Icons.settings, AppColors.textSecondary),
      ]);
    }

    if (isManager) {
      items.add(_MoreItem('admin_reps', 'إدارة المندوبين',
          Icons.manage_accounts, AppColors.info));
    }

    items.add(
        _MoreItem('logout', 'تسجيل الخروج', Icons.logout, AppColors.danger));

    return DraggableScrollableSheet(
      initialChildSize: 0.65,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scroll) => Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(children: [
          const SizedBox(height: 10),
          Center(
            child: Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                  color: Colors.grey.shade400,
                  borderRadius: BorderRadius.circular(2)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Row(children: [
              const Text('القائمة',
                  style: TextStyle(
                      fontSize: AppFontSize.s18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.text)),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ]),
          ),
          const Divider(height: 1, color: AppColors.border),
          Expanded(
            child: ListView(
              controller: scroll,
              padding: const EdgeInsets.all(16),
              children: [
                for (final item in items) ...[
                  _buildTile(context, item),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Widget _buildTile(BuildContext context, _MoreItem item) {
    return Material(
      color: AppColors.surfaceGray,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => onAction(item.key),
        child: Padding(
          padding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: item.color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(item.icon, color: item.color, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(item.label,
                  style: const TextStyle(
                      fontSize: AppFontSize.s145,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text)),
            ),
            const Icon(Icons.chevron_left,
                color: AppColors.textSecondary, size: 20),
          ]),
        ),
      ),
    );
  }
}

class _MoreItem {
  final String key;
  final String label;
  final IconData icon;
  final Color color;
  const _MoreItem(this.key, this.label, this.icon, this.color);
}
