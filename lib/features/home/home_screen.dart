import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import '../../core/local/snapshot_cache.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';
import '../../../../core/push/push_service.dart';

import '../../core/local/connection_status.dart';
import '../../core/live/data_revision.dart';
import '../../core/live/live_updates.dart';
import '../../core/session/startup_retry.dart';
import '../../core/local/master_data_warmup.dart';
import '../../core/network/offline_queue.dart';
import '../sales/domain/sales_revision.dart';
import '../custody/presentation/providers/custody_providers.dart';
import 'domain/activity_time_label.dart';
import '../notifications/presentation/widgets/notifications_bell.dart';
import 'widgets/quick_actions_grid.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.client, this.currentUser});

  /// حقن للاختبارات والمعاينات بس: الشاشة في الإنتاج بتقرا الـsingleton
  /// والجلسة الحالية. المعاينات محتاجة بيانات ثابتة من غير تسجيل دخول.
  @visibleForTesting
  final SupabaseClient? client;

  /// المستخدم اللي الشاشة تبنى عليه بدل `client.auth.currentUser`.
  @visibleForTesting
  final User? currentUser;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

/// فلوس الرئيسية بفاصل آلاف زي التصميم: «12,450» مش «12450».
final NumberFormat _homeMoney = NumberFormat('#,##0', 'en');

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  SupabaseClient get _sb => widget.client ?? Supabase.instance.client;
  User? get _user => widget.currentUser ?? _sb.auth.currentUser;

  // ─── الهوية ───
  String? _userName;
  List<Map<String, dynamic>> _memberships = [];
  String? _selectedCompanyId;
  String? _selectedCompanyName;
  String? _selectedRole;
  String? _repId;
  String? _repBranchId;
  bool _isRep = false;
  bool _isManager = false;

  /// الحساب عضو في الشركة بس مش مربوط بمندوب نشط، ومش مدير. الشاشة كانت
  /// بتعرض أصفار كأنها بيانات (مبيعات 0، عملاء 0) وتخفي الأزرار، فالمستخدم
  /// مايعرفش إن المشكلة في ربط الحساب مش في الشغل نفسه.
  bool _notLinkedToRep = false;

  /// عدد العمليات المستنية في الطابور — بيظهر في سطر «حالة النظام».
  Future<void> _loadPendingOps() async {
    try {
      final queue = await OfflineQueue.instance();
      final int count = queue.all().length;
      if (mounted && count != _pendingOps) {
        setState(() => _pendingOps = count);
      }
    } on Object {
      // الطابور مش متاح (أول تشغيل مثلًا) — السطر بيفضل على «متصل».
    }
  }

  /// شريطين رفيعين تحت الكروت: الهدف وحالة النظام. جنب بعض لو المساحة
  /// تسمح، وتحت بعض على ٣٦٠. مبيزحموش الكروت التلاتة — دي أهم حاجة.
  Widget _buildStatusStrips() {
    final Widget? target = _monthlyTarget > 0 ? _buildTargetStrip() : null;
    final Widget system = _buildSystemStrip();

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        if (target == null) return system;
        if (constraints.maxWidth < 350) {
          return Column(
            children: <Widget>[target, const SizedBox(height: 8), system],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // ٢:١ — الهدف تلتين العرض وحالة النظام تلته، عشان سطر
              // «متصل» ما ياخدش نص الشاشة ويبان ناقص.
              Expanded(flex: 2, child: target),
              const SizedBox(width: 8),
              Expanded(flex: 1, child: system),
            ],
          ),
        );
      },
    );
  }

  /// بطاقة الهدف: شريط تقدّم رفيع + «اتحقق / الهدف» + النسبة.
  /// لو مفيش هدف متعرّف البطاقة مش بتظهر خالص — مش فاضية.
  Widget _buildTargetStrip() {
    final double percent =
        (_monthlySales / _monthlyTarget * 100).clamp(0, 100).toDouble();
    return InkWell(
      onTap: _openTargets,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Icon(Icons.flag, size: 14, color: AppColors.success),
                const SizedBox(width: 4),
                const Text(
                  'الهدف',
                  style: TextStyle(
                    fontSize: AppFontSize.s11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
                const Spacer(),
                Text(
                  '${percent.toStringAsFixed(0)}٪',
                  style: const TextStyle(
                    fontSize: AppFontSize.s11,
                    fontWeight: FontWeight.bold,
                    color: AppColors.success,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: percent / 100,
                minHeight: 5,
                backgroundColor: AppColors.border,
                valueColor:
                    const AlwaysStoppedAnimation<Color>(AppColors.success),
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${_homeMoney.format(_monthlySales)} / ${_homeMoney.format(_monthlyTarget)}',
                style: const TextStyle(
                  fontSize: AppFontSize.s10,
                  color: AppColors.textSecondary,
                ),
                maxLines: 1,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// تفاصيل الاتصال: المندوب بيدوس على شارة الهيدر فيعرف بياناته من إمتى.
  void _showConnectionDetails() {
    final bool offline = ConnectionStatus.instance.offline.value;
    final DateTime? syncedAt = ConnectionStatus.instance.lastSyncedAt.value;
    final String synced = syncedAt == null
        ? 'لسه مفيش قراءة ناجحة من السيرفر على الجهاز ده.'
        : 'آخر تحديث للبيانات: ${DateFormat('dd/MM HH:mm').format(syncedAt.toLocal())}';
    showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(offline ? 'بدون اتصال' : 'متصل'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(offline
                ? 'التطبيق شغال على نسخة محفوظة على الجهاز. البيع والتحصيل '
                    'بيتحفظوا هنا وهيتنفذوا أول ما الشبكة ترجع.'
                : 'البيانات بتتحدث من السيرفر كل ما تفتح التطبيق وفيه نت.'),
            const SizedBox(height: 8),
            Text(synced),
            if (_pendingOps > 0) ...<Widget>[
              const SizedBox(height: 8),
              Text('$_pendingOps عملية مستنية الإرسال.'),
            ],
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('تمام'),
          ),
        ],
      ),
    );
  }

  /// حالة النظام: سطر واحد رفيع — أونلاين/أوفلاين + عدد العمليات المستنية.
  Widget _buildSystemStrip() {
    return ValueListenableBuilder<bool>(
      valueListenable: ConnectionStatus.instance.offline,
      builder: (BuildContext context, bool offline, Widget? _) {
        final Color color = offline ? AppColors.warning : AppColors.success;
        final String label = offline ? 'غير متصل' : 'متصل';
        final String pending =
            _pendingOps > 0 ? ' · $_pendingOps في الانتظار' : '';
        return InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: _showConnectionDetails,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: <Widget>[
                Container(
                  width: 8,
                  height: 8,
                  decoration:
                      BoxDecoration(color: color, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      '$label$pending',
                      style: TextStyle(
                        fontSize: AppFontSize.s11,
                        fontWeight: FontWeight.w600,
                        color: color,
                      ),
                      maxLines: 1,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ─── KPIs ───
  Widget _buildQuickStats() {
    if (_kpisLoading) return _buildSkeletonStats();

    // تلات كروت بارتفاع واحد: `IntrinsicHeight` بيخلي أقصر كارت ياخد طول
    // أطول واحد، فالوصف اللي بيلف على سطرين مش بيكسر الصف.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: _buildStatCard(
              title: 'مبيعات اليوم',
              value: _homeMoney.format(_todaySales),
              suffix: 'ج.م',
              icon: Icons.trending_up,
              color: AppColors.success,
              onTap: _openSalesHistory,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _buildStatCard(
              // دفعات العملاء (تحصيل ديون) مش نقدية البيع — التسمية كانت
              // مضلّلة جنب «مبيعات اليوم» (QA 515).
              title: 'تحصيل ديون اليوم',
              value: _homeMoney.format(_todayCollections),
              suffix: 'ج.م',
              icon: Icons.payments,
              color: AppColors.warning,
              onTap: _openCollections,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _buildStatCard(
              title: 'فواتير اليوم',
              value: _todayInvoices.toString(),
              suffix: 'فاتورة',
              icon: Icons.receipt_long,
              color: AppColors.primary,
              onTap: _openSalesHistory,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard({
    required String title,
    required String value,
    required String suffix,
    required IconData icon,
    required Color color,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: color, size: 16),
            ),
            const SizedBox(height: 6),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: AppFontSize.s11,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            // لحد ٦ خانات: الرقم بيصغر بدل ما يتقصّ بـ«…».
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: TextStyle(
                  fontSize: AppFontSize.s18,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
                maxLines: 1,
              ),
            ),
            Text(
              suffix,
              style: const TextStyle(
                fontSize: AppFontSize.s10,
                color: AppColors.textSecondary,
              ),
              maxLines: 1,
            ),
          ],
        ),
      ),
    );
  }

  double _todaySales = 0;
  double _todayCollections = 0;
  int _todayInvoices = 0;
  double _monthlyTarget = 0;
  double _monthlySales = 0;
  int _pendingOps = 0;
  List<Map<String, dynamic>> _recentActivity = [];

  bool _loading = true;
  bool _kpisLoading = false;
  String? _error;

  /// اشتراك لحظي على حركة المخزون والعملاء — شغال طول ما الشاشة موجودة.
  LiveUpdates? _liveUpdates;
  String? _liveCompanyId;

  @override
  void initState() {
    super.initState();
    // أول تحميل بيمشي على شبكة لسه بتفتح، فبنجرّب كام مرة بتجديد توكن
    // حقيقي قبل ما نعرض شاشة الخطأ.
    _bootstrapWithRetry();
    // أي بيعة أو مرتجع بيزيد العدّاد ده، فالرئيسية بتعيد قراءة أرقامها
    // بدل ما تفضل على أرقام ما قبل البيع.
    salesRevision.addListener(_onSalesChanged);
    // والعدّاد ده بيزيد لما التغيير يجي من برّه التطبيق (فاتورة من جهاز
    // تاني، تسليم عهدة، تحصيل) أو لما التطبيق يرجع من الخلفية.
    dataRevision.addListener(_onDataChanged);
    WidgetsBinding.instance.addObserver(this);
  }

  void _onSalesChanged() {
    if (!mounted) return;
    _refresh();
    // البيعة حرّكت المخزون، فالعهدة والبضاعة كمان محتاجين قراءة جديدة.
    _invalidateRepData();
  }

  void _onDataChanged() {
    if (mounted) _refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // التطبيق كان في الخلفية: اللي على الشاشة من وقتها. القناة اللحظية
    // بتقطع مع الخلفية على أندرويد، فالرجوع بيعيد القراءة ويبطّل الشاشات
    // (والرئيسية بتسمع العدّاد فبتعيد القراءة كمان).
    _invalidateRepData();
    bumpDataRevision();
  }

  @override
  void dispose() {
    salesRevision.removeListener(_onSalesChanged);
    dataRevision.removeListener(_onDataChanged);
    WidgetsBinding.instance.removeObserver(this);
    _liveUpdates?.dispose();
    super.dispose();
  }

  /// الاشتراك اللحظي على حركة المخزون والعملاء للشركة المفتوحة.
  ///
  /// من غيره، كل أرقام المندوب (عهدة، بضاعة، أرصدة عملاء) كانت تتحدّث بس
  /// بالسحب للتحديث أو بإعادة فتح الشاشة.
  void _startLiveUpdates() {
    final String? companyId = _selectedCompanyId;
    if (companyId == null || companyId == _liveCompanyId) return;
    _liveUpdates?.dispose();
    _liveCompanyId = companyId;
    _liveUpdates = LiveUpdates(
      client: _sb,
      companyId: companyId,
      onFlush: _onLiveFlush,
    )..start();
  }

  void _onLiveFlush() {
    if (!mounted) return;
    _refresh();
    _invalidateRepData();
    bumpDataRevision();
  }

  /// مزوّدات العهدة والبضاعة بتقرا مرة واحدة وقت الفتح، فالإبطال ده هو اللي
  /// بيخليها تقرا تاني بدل ما تفضل بأرقام ما قبل الحركة.
  void _invalidateRepData() {
    final String? companyId = _selectedCompanyId;
    if (companyId == null || !mounted) return;
    invalidateCustodyData(
      ProviderScope.containerOf(context, listen: false).invalidate,
      companyId: companyId,
      branchId: _repBranchId ?? '',
    );
  }

  /// «إعادة المحاولة» الحقيقية: تجديد توكن الجلسة من جديد وبعدها التحميل،
  /// مع محاولات صامتة (٣ إجمالًا) قبل ما شاشة الخطأ تظهر تاني.
  Future<void> _bootstrapWithRetry() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    await runStartupWithRetry(
      refreshSession: () => _refreshSessionQuietly(_sb),
      attempt: () async {
        await _bootstrap();
        return _error == null;
      },
    );
  }

  Future<void> _bootstrap() async {
    try {
      final client = _sb;
      final user = _user;
      if (user == null) return;

      _userName =
          user.userMetadata?['full_name'] as String? ?? user.email ?? '';

      // العضوية بتتقرا من نسخة محفوظة الأول: بدون نت الشاشة تفتح بآخر
      // شركة معروفة بدل ما تعلّق أو تطرد المندوب برّه الحساب.
      final SnapshotCache cache = await LocalSnapshots.instance();
      final CachedResult<Object?> cached = await loadJsonCached(
        cache: cache,
        key: 'home.memberships.${user.id}',
        what: 'الشركات',
        fetch: () => _fetchMemberships(client, user.id),
      );
      List<dynamic> memberships = (cached.data as List<dynamic>);

      if (memberships.isEmpty && !cached.fromCache) {
        // جلسة محفوظة وتوكنها بايت: طلب بيرجع صفر صفوف من غير خطأ.
        await _refreshSessionQuietly(client);
        final List<dynamic> retry = await _fetchMemberships(client, user.id);
        if (retry.isEmpty) {
          setState(() {
            _error = 'مش لاقيين شركة مرتبطة بالحساب. جرّب «إعادة المحاولة»، '
                'ولو فضلت المشكلة سجّل خروج وادخل تاني.';
            _loading = false;
          });
          return;
        }
        memberships = retry;
      } else if (memberships.isEmpty) {
        setState(() {
          _error = 'مفيش نت ومفيش نسخة محفوظة من بيانات الشركة. '
              'جرّب «إعادة المحاولة» لما الشبكة ترجع.';
          _loading = false;
        });
        return;
      }
      _memberships = memberships.cast<Map<String, dynamic>>();
      final first = _memberships.first;
      _selectedCompanyId = first['company_id'] as String;
      _selectedRole = first['role'] as String?;
      _selectedCompanyName = (first['companies'] as Map?)?['name'] as String?;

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

    final client = _sb;
    final user = _user;
    if (user == null) return;

    try {
      _isManager = ['owner', 'manager', 'admin'].contains(_selectedRole);

      // سجل المندوب بيتقرأ من نسخة الجهاز لو الشبكة قطعت: من غيره التطبيق
      // كان بيفضل على شاشة خطأ ومحدش يوصل لشاشة البيع أصلًا.
      final SnapshotCache cache = await LocalSnapshots.instance();
      final CachedResult<Object?> reps = await loadJsonCached(
        cache: cache,
        key: 'home.rep.${user.id}.$_selectedCompanyId',
        what: 'سجل المندوب',
        fetch: () => client
            .from('sales_reps')
            .select('id, branch_id, rep_type')
            .eq('company_id', _selectedCompanyId!)
            .eq('user_id', user.id)
            .eq('is_active', true)
            .limit(1),
      );

      if ((reps.data as List<dynamic>).isNotEmpty) {
        _isRep = true;
        _notLinkedToRep = false;
        final Map<String, dynamic> repRow = Map<String, dynamic>.from(
            (reps.data as List<dynamic>).first as Map);
        _repId = repRow['id'] as String;
        _repBranchId = repRow['branch_id'] as String?;

        if (mounted) setState(() => _loading = false);
        _loadKpis();
        _loadPendingOps();
        _warmOfflineData();
        _startLiveUpdates();
      } else {
        _isRep = false;
        // أي حساب مش مربوط بمندوب يشوف الشرح — مدير أو غيره. قبل كده كان
        // المدير بيشوف شاشة فاضية تمامًا من غير أي تفسير.
        _notLinkedToRep = true;
        _repId = null;
        _repBranchId = null;
        _todaySales = 0;
        _todayCollections = 0;
        _todayInvoices = 0;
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
      final res = await _sb.rpc(
        'get_rep_dashboard',
        params: {
          'p_company_id': _selectedCompanyId,
          'p_sales_rep_id': _repId,
        },
      );

      final data = (res is Map) ? res as Map<String, dynamic> : {};

      double _n(dynamic v) => (v as num?)?.toDouble() ?? 0;
      int _i(dynamic v) => ((v as num?)?.toInt()) ?? 0;

      _todaySales = _n(data['today_sales']);
      _todayInvoices = _i(data['today_invoices']);
      _todayCollections = _n(data['today_collections']);
      _monthlyTarget = _n(data['monthly_target']);
      _monthlySales = _n(data['month_sales']);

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
    final m = _memberships.firstWhere((e) => e['company_id'] == companyId,
        orElse: () => {});
    setState(() {
      _selectedCompanyId = companyId;
      _selectedRole = m['role'] as String?;
      _selectedCompanyName = (m['companies'] as Map?)?['name'] as String?;
    });
    await _loadCompanyContext();
  }

  Future<void> _refresh() async {
    await _loadKpis();
  }

  Future<void> _logout() async {
    // مسح التوكن قبل الخروج (الحذف محتاج الجلسة).
    await PushService(_sb).unregisterToken();
    await _sb.auth.signOut();
    if (mounted) context.go('/login');
  }

  void _showMessage(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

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

  // ═════════════════════════════════════════════════════════════
  //    BUILD
  // ═════════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body:
            Center(child: CircularProgressIndicator(color: AppColors.primary)),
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
                    onPressed: _bootstrapWithRetry,
                    child: const Text('إعادة المحاولة')),
                TextButton(
                    onPressed: _logout, child: const Text('تسجيل الخروج')),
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
                const Icon(Icons.person_off_outlined,
                    size: 56, color: AppColors.warning),
                const SizedBox(height: 16),
                const Text(
                  'الحساب ده مش مربوط بمندوب',
                  style: TextStyle(
                      fontSize: AppFontSize.s18, fontWeight: FontWeight.bold),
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
                  // الترتيب من التصميم المعتمد: نظرة سريعة ← إجراءات سريعة ←
                  // آخر النشاطات. الأرقام الأول عشان المندوب يشوف يومه قبل
                  // ما يختار يعمل إيه.
                  if (_isRep) ...[
                    _buildSectionTitle('نظرة سريعة'),
                    const SizedBox(height: 10),
                    _buildQuickStats(),
                    const SizedBox(height: 10),
                    _buildStatusStrips(),
                    const SizedBox(height: 20),
                  ],
                  _buildSectionTitle('إجراءات سريعة'),
                  const SizedBox(height: 10),
                  _buildQuickActions(),
                  if (_isRep) ...[
                    const SizedBox(height: 20),
                    _buildSectionTitle('آخر النشاطات'),
                    const SizedBox(height: 10),
                    _buildRecentActivity(),
                  ],
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════
  //    Quick Actions
  // ═════════════════════════════════════════════════════════════
  Widget _buildQuickActions() {
    return QuickActionsGrid(actions: _quickActions());
  }

  /// ١١ زرار، وكلهم شاشات موجودة فعلًا في التطبيق. مفيش زرار لشاشة مش
  /// موجودة، ومفيش تنقّل غير من هنا — شريط التبويبات السفلي اتشال.
  List<QuickActionSpec> _quickActions() => homeQuickActionSpecs(
        HomeQuickActions(
          onSell: _openPos,
          onInvoices: _openSalesHistory,
          onCustomers: _openCustomers,
          onCollections: _openCollections,
          onCustody: _openCustody,
          onReturns: _openReturns,
          onShifts: _openShifts,
          onVisits: _openVisits,
          onReports: _openReports,
          onTargets: _openTargets,
          onSettings: _openSettings,
          // للمدير بس: «إدارة المندوبين» كانت بتتفتح من شيت «القائمة» اللي
          // اتشال مع شريط التبويبات، وكانت الطريق الوحيد لربط حساب مندوب.
          onAdminReps: _isManager
              ? () => context.push('/admin/reps', extra: _selectedCompanyId)
              : null,
        ),
      );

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
                        fontSize: AppFontSize.s11,
                        color: AppColors.textSecondary)),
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
        IconButton(icon: const Icon(Icons.logout), onPressed: _logout),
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
                          color: Colors.white.withOpacity(0.85), size: 14),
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
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            );
          }).toList(),
          onChanged: _onCompanyChanged,
        ),
      ),
    );
  }

  // ─── KPIs ───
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

  Widget _buildSkeletonStats() {
    return Row(
      children: <Widget>[
        for (int i = 0; i < 3; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: _buildSkeletonBox(height: 104)),
        ],
      ],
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
}

// ============================================================
// Quick Actions — القايمة نفسها
// ============================================================

/// الأفعال اللي أزرار الرئيسية بتناديها. الشاشة بتملاها بدوال التنقّل
/// بتاعتها، والتست بيملاها بدوال بتسجّل اللي اتضغط.
class HomeQuickActions {
  const HomeQuickActions({
    required this.onSell,
    required this.onInvoices,
    required this.onCustomers,
    required this.onCollections,
    required this.onCustody,
    required this.onReturns,
    required this.onShifts,
    required this.onVisits,
    required this.onReports,
    required this.onTargets,
    required this.onSettings,
    this.onAdminReps,
  });

  final VoidCallback onSell;
  final VoidCallback onInvoices;
  final VoidCallback onCustomers;
  final VoidCallback onCollections;
  final VoidCallback onCustody;
  final VoidCallback onReturns;
  final VoidCallback onShifts;
  final VoidCallback onVisits;
  final VoidCallback onReports;
  final VoidCallback onTargets;
  final VoidCallback onSettings;

  /// للمدير بس — بيضيف زرار «المندوبين» كحادي عشر+واحد.
  final VoidCallback? onAdminReps;
}

/// ترتيب الأزرار وأسماؤها وأيقوناتها في مكان واحد.
@visibleForTesting
List<QuickActionSpec> homeQuickActionSpecs(HomeQuickActions a) {
  return <QuickActionSpec>[
    QuickActionSpec(
        'بيع جديد', Icons.point_of_sale, AppColors.success, a.onSell),
    QuickActionSpec('فواتير', Icons.receipt_long, AppColors.info, a.onInvoices),
    QuickActionSpec('عملاء', Icons.people_alt, AppColors.purple, a.onCustomers),
    QuickActionSpec(
        'تحصيل', Icons.payments, AppColors.warning, a.onCollections),
    QuickActionSpec(
        'العهدة', Icons.inventory_2, AppColors.primary, a.onCustody),
    QuickActionSpec(
        'مرتجعات', Icons.assignment_return, AppColors.danger, a.onReturns),
    QuickActionSpec(
        'الوردية', Icons.lock_clock, AppColors.warningStrong, a.onShifts),
    QuickActionSpec('الزيارات', Icons.place, AppColors.purpleDark, a.onVisits),
    QuickActionSpec(
        'التقارير', Icons.bar_chart, AppColors.infoStrong, a.onReports),
    QuickActionSpec('الأهداف', Icons.flag, AppColors.successDark, a.onTargets),
    QuickActionSpec(
        'الإعدادات', Icons.tune, AppColors.textSecondary, a.onSettings),
    if (a.onAdminReps != null)
      QuickActionSpec('المندوبين', Icons.admin_panel_settings, AppColors.grey,
          a.onAdminReps!),
  ];
}
