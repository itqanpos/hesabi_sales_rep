// بطاقة العميل في تطبيق المندوب: مين العميل، عنوانه، وزرار يفتح موقعه.
//
// الموقع هنا هو **العنوان المحفوظ للعميل** — مش تتبع لحظي ولا موقع المندوب.
// الزرار بيظهر بس لما العميل يكون له إحداثيات؛ عميل بعنوان نصي بس بياخد
// العنوان من غير أي زرار (ومفيش زرار معطّل).
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';

import '../../../../core/local/snapshot_cache.dart';
import '../../../visits/data/visits_repository.dart';
import '../../../visits/domain/visit_models.dart';
import '../../data/customers_repository.dart';
import '../../domain/customer_models.dart';
import '../../domain/geo_distance.dart';
import '../widgets/customer_balance_label.dart';

class CustomerProfilePage extends StatefulWidget {
  final String companyId;
  final String customerId;
  final String customerName;
  final String? customerPhone;
  final double customerBalance;

  /// حقن للاختبار والمعاينات بس — في التطبيق بيتبنوا من الـsingleton.
  final CustomersRepository? repository;
  final Future<Position?> Function()? positionReader;

  /// مندوب الجلسة — سجل الزيارات بيتبني منه. من غيره القسم بيقول
  /// «مفيش زيارات مسجلة» بدل ما يضرب.
  final String? salesRepId;

  /// حقن للاختبار والمعاينات بس — بترجّع سجل الزيارات جاهز.
  final Future<List<VisitEntry>> Function()? visitsLoader;

  const CustomerProfilePage({
    super.key,
    required this.companyId,
    required this.customerId,
    required this.customerName,
    this.customerPhone,
    required this.customerBalance,
    this.repository,
    this.positionReader,
    this.salesRepId,
    this.visitsLoader,
  });

  @override
  State<CustomerProfilePage> createState() => _CustomerProfilePageState();
}

class _CustomerProfilePageState extends State<CustomerProfilePage> {
  late final CustomersRepository _repo;
  bool _loading = true;
  bool _failed = false;
  CustomerLocation _loc = const CustomerLocation();
  double? _distanceMeters;

  List<VisitEntry> _visits = const <VisitEntry>[];
  bool _visitsLoading = true;
  bool _visitsFailed = false;

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? CustomersRepository(Supabase.instance.client);
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final CustomerLocation loc = await _repo.getCustomerLocation(
        companyId: widget.companyId,
        customerId: widget.customerId,
      );
      if (!mounted) return;
      setState(() {
        _loc = loc;
        _loading = false;
      });
      if (loc.hasCoordinates) await _loadDistance(loc);
      await _loadVisits();
    } catch (_) {
      if (!mounted) return;
      // فشل قراءة ≠ «مفيش عنوان». الاتنين بيظهروا بنص مختلف.
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  /// المسافة اختيارية بالكامل: أي عقبة (خدمة مقفولة، إذن مرفوض، مهلة) بتشيل
  /// السطر من غير رسالة خطأ — العميل مش محتاج يعرف إن الإذن مش متاح.
  Future<void> _loadDistance(CustomerLocation loc) async {
    final Future<Position?> Function()? reader = widget.positionReader;
    if (reader != null) {
      try {
        final Position? pos = await reader();
        if (pos == null || !mounted) return;
        setState(() {
          _distanceMeters = distanceMeters(
            pos.latitude,
            pos.longitude,
            loc.latitude!,
            loc.longitude!,
          );
        });
      } catch (_) {
        return;
      }
      return;
    }
    try {
      final bool serviceOn = await Geolocator.isLocationServiceEnabled();
      if (!serviceOn) return;
      final LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return;
      }
      final Position pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium,
        timeLimit: const Duration(seconds: 6),
      );
      if (!mounted) return;
      setState(() {
        _distanceMeters = distanceMeters(
          pos.latitude,
          pos.longitude,
          loc.latitude!,
          loc.longitude!,
        );
      });
    } catch (_) {
      return;
    }
  }

  Future<void> _openMaps() async {
    final Uri uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1'
      '&query=${_loc.latitude},${_loc.longitude}',
    );
    bool opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      opened = false;
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('مفيش تطبيق خرائط على الجهاز يفتح الموقع')),
      );
    }
  }

  /// آخر ١٠ زيارات للعميل. أي فشل هنا مش بيكسر البطاقة: العنوان والكشف
  /// أهم، والقسم بيقول «مفيش زيارات مسجلة» بدل ما يعلّق الشاشة.
  Future<void> _loadVisits() async {
    final String? repId = widget.salesRepId;
    final Future<List<VisitEntry>> Function()? loader = widget.visitsLoader;
    if (loader == null && (repId == null || repId.isEmpty)) {
      if (!mounted) return;
      setState(() => _visitsLoading = false);
      return;
    }
    try {
      final List<VisitEntry> rows;
      if (loader != null) {
        rows = await loader();
      } else {
        final CachedResult<List<VisitEntry>> result =
            await VisitsRepository(Supabase.instance.client).listCustomerVisits(
          companyId: widget.companyId,
          salesRepId: repId!,
          customerId: widget.customerId,
        );
        rows = result.data;
      }
      if (!mounted) return;
      setState(() {
        _visits = rows;
        _visitsLoading = false;
        _visitsFailed = false;
      });
    } catch (_) {
      if (!mounted) return;
      // فشل ≠ «مفيش زيارات». لو مفيش نسخة محفوظة على الجهاز والنت قاطع،
      // السطر بيقول إننا مش قادرين نجيبها بدل ما يدّعي إن العميل مالوش
      // زيارات.
      setState(() {
        _visitsLoading = false;
        _visitsFailed = true;
      });
    }
  }

  /// اسم المندوب اللي سجّل الزيارة. التطبيق ده مندوب واحد شغّال على الجهاز،
  /// فالاسم من الجلسة نفسها زي شاشة سجل المبيعات.
  String get _repName {
    try {
      final User? user = Supabase.instance.client.auth.currentUser;
      final String? name = user?.userMetadata?['full_name'] as String?;
      if (name != null && name.trim().isNotEmpty) return name.trim();
      // الاسم مش دايماً في الميتاداتا: بعض الحسابات عندها الإيميل بس.
      final String email = user?.email ?? '';
      final int at = email.indexOf('@');
      if (at > 0) return email.substring(0, at);
    } catch (_) {
      // جلسة مش متاحة (اختبار/معاينة) — بنكمل بالنص الافتراضي.
    }
    return 'المندوب';
  }

  void _openStatement() {
    context.push('/customer-statement', extra: <String, dynamic>{
      'companyId': widget.companyId,
      'customerId': widget.customerId,
      'customerName': widget.customerName,
      'customerPhone': widget.customerPhone,
      'customerBalance': widget.customerBalance,
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        title: const Text('بطاقة العميل'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: <Widget>[
          _header(),
          const SizedBox(height: 12),
          _addressCard(),
          const SizedBox(height: 12),
          _visitsCard(),
          const SizedBox(height: 12),
          _note(),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _openStatement,
            icon: const Icon(Icons.receipt_long_outlined),
            label: const Text('كشف الحساب'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primaryDark,
              side: const BorderSide(color: AppColors.border),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header() {
    return _card(
      child: Row(
        children: <Widget>[
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Text(
              widget.customerName.isNotEmpty
                  ? widget.customerName.substring(0, 1)
                  : '؟',
              style: const TextStyle(
                color: AppColors.primaryDark,
                fontSize: AppFontSize.s18,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  widget.customerName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: AppFontSize.s16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (widget.customerPhone != null &&
                    widget.customerPhone!.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    widget.customerPhone!,
                    style: const TextStyle(
                      fontSize: AppFontSize.s12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                CustomerBalanceLabel(balance: widget.customerBalance),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _addressCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: const <Widget>[
              Icon(Icons.place_outlined,
                  size: 18, color: AppColors.textSecondary),
              SizedBox(width: 6),
              Text(
                'العنوان',
                style: TextStyle(
                  fontSize: AppFontSize.s13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'بنجيب العنوان…',
                style: TextStyle(
                  fontSize: AppFontSize.s13,
                  color: AppColors.textSecondary,
                ),
              ),
            )
          else if (_failed)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'تعذّر تحميل العنوان',
                  style: TextStyle(
                    fontSize: AppFontSize.s13,
                    color: AppColors.danger,
                  ),
                ),
                const SizedBox(height: 4),
                TextButton(
                  onPressed: _load,
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('إعادة المحاولة'),
                ),
              ],
            )
          else
            Text(
              // «العنوان مش مسجّل» كانت بتتقال كأن مفيش موقع خالص، حتى لو
              // الإحداثيات موجودة والزرار شغال. العنوان نص اختياري؛
              // الإحداثيات هي اللي بتحدد المكان.
              _loc.hasAddress
                  ? _loc.address!
                  : (_loc.hasCoordinates
                      ? 'الموقع متسجّل على الخريطة — العنوان مش مكتوب'
                      : 'العنوان مش مسجّل'),
              style: TextStyle(
                fontSize: AppFontSize.s14,
                height: 1.5,
                color: _loc.hasAddress
                    ? AppColors.text
                    : AppColors.textSecondary,
              ),
            ),
          if (!_loading && !_failed && _loc.hasCoordinates) ...<Widget>[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _openMaps,
              icon: const Icon(Icons.map_outlined, size: 20),
              label: const Text('افتح على الخرائط'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            if (_distanceMeters != null) ...<Widget>[
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  const Icon(Icons.near_me_outlined,
                      size: 14, color: AppColors.textSecondary),
                  const SizedBox(width: 4),
                  Text(
                    'على بعد ${formatDistance(_distanceMeters!)} من موقعك',
                    style: const TextStyle(
                      fontSize: AppFontSize.s12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }

  /// سجل الزيارات: آخر ١٠ زيارات، سطر لكل زيارة (التاريخ + المندوب + الحالة).
  Widget _visitsCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            'سجل الزيارات',
            style: TextStyle(
              fontSize: AppFontSize.s13,
              fontWeight: FontWeight.w800,
              color: AppColors.text,
            ),
          ),
          const SizedBox(height: 8),
          if (_visitsLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else if (_visitsFailed)
            const Text(
              'تعذّر تحميل سجل الزيارات',
              style: TextStyle(
                fontSize: AppFontSize.s12,
                color: AppColors.textSecondary,
              ),
            )
          else if (_visits.isEmpty)
            const Text(
              'مفيش زيارات مسجلة',
              style: TextStyle(
                fontSize: AppFontSize.s12,
                color: AppColors.textSecondary,
              ),
            )
          else
            for (int i = 0; i < _visits.length; i++) ...<Widget>[
              if (i > 0) const Divider(height: 14, color: AppColors.border),
              _visitRow(_visits[i]),
            ],
        ],
      ),
    );
  }

  Widget _visitRow(VisitEntry visit) {
    // أي زيارة مسجّلة = «تمت». المندوب راح فعلًا وسمع «مش عايز» أو قفل
    // الزيارة — دي زيارة حصلت، مش زيارة فشلت. «لم تتم» محفوظة للحالة اللي
    // الزيارة اتخططلها ومااتعملتش، ودي مش بتيجي في القايمة دي أصلًا.
    return Row(
      children: <Widget>[
        SizedBox(
          width: 78,
          child: Text(
            _dateLabel(visit.visitDate),
            style: const TextStyle(
              fontSize: AppFontSize.s11,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        Expanded(
          child: Text(
            _repName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: AppFontSize.s12,
              color: AppColors.text,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: AppColors.successLight,
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Text(
            'تمت',
            style: TextStyle(
              fontSize: AppFontSize.s11,
              fontWeight: FontWeight.w700,
              color: AppColors.success,
            ),
          ),
        ),
      ],
    );
  }

  static String _dateLabel(DateTime date) {
    final String d = date.day.toString().padLeft(2, '0');
    final String m = date.month.toString().padLeft(2, '0');
    return '$d/$m/${date.year}';
  }

  Widget _note() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: const <Widget>[
        Icon(Icons.info_outline, size: 15, color: AppColors.textSecondary),
        SizedBox(width: 6),
        Expanded(
          child: Text(
            'الموقع المسجّل هو عنوان العميل المحفوظ، مش تتبع لحظي.',
            style: TextStyle(
              fontSize: AppFontSize.s11,
              height: 1.5,
              color: AppColors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }
}
