import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';

import '../../../../core/errors/user_message.dart';
import '../../data/visits_repository.dart';
import '../../domain/visit_models.dart';
import 'visit_customer_picker.dart';

/// شيت «نتيجة الزيارة».
///
/// الفرق عن الشيت القديم: العميل جاي جاهز من خطة النهاردة (أو بيتختار مرة
/// واحدة)، الموقع بيتسجل تلقائي من غير زرار، والنتيجة أربعة اختيارات بدل
/// ستة أغراض. النتيجة هي اللي بتحدد الخطوة اللي بعدها: بيع يفتح الفاتورة على
/// نفس العميل، تحصيل يفتح التحصيل برصيده، ومش عايز/مغلق بيتحفظوا على طول.
class CheckInSheet extends StatefulWidget {
  final String companyId;
  final String salesRepId;
  final VisitsRepository repo;

  /// العميل لو الشيت اتفتح من صف في خطة النهاردة.
  final VisitPlanEntry? planEntry;

  const CheckInSheet({
    super.key,
    required this.companyId,
    required this.salesRepId,
    required this.repo,
    this.planEntry,
  });

  @override
  State<CheckInSheet> createState() => _CheckInSheetState();
}

class _CheckInSheetState extends State<CheckInSheet> {
  VisitCustomer? _customer;
  String? _outcome;
  final _notesCtrl = TextEditingController();

  bool _locating = true;
  double? _lat;
  double? _lng;
  String? _locationError;

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final VisitPlanEntry? plan = widget.planEntry;
    if (plan != null) {
      _customer = VisitCustomer(
        id: plan.customerId,
        name: plan.customerName,
        phone: plan.phone,
        balance: plan.balance,
      );
    }
    _captureLocation();
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  /// الموقع بيتسجل لوحده وقت فتح الشيت. فشل التسجيل مش بيمنع الزيارة —
  /// بنسجل الزيارة من غير إحداثيات وبنقول للمندوب.
  Future<void> _captureLocation() async {
    try {
      // سقف زمني كامل: لو النظام نفسه اتعلق (مش بس قراءة الموقع)، الشيت
      // مايفضلش يدور للأبد — بنسجل الزيارة من غير إحداثيات.
      final Position pos =
          await _readPosition().timeout(const Duration(seconds: 20));
      if (!mounted) return;
      setState(() {
        _lat = pos.latitude;
        _lng = pos.longitude;
        _locating = false;
        _locationError = null;
      });
    } catch (e) {
      if (!mounted) return;
      final String message = e is String ? e : 'الموقع مش متاح دلوقتي';
      setState(() {
        _locationError = message;
        _locating = false;
      });
      await _explainLocationFailure(message);
    }
  }

  /// الزرار «حدد موقعي» كان ميت: لما الإذن مرفوض، الخطأ بيتحط في نفس النص
  /// اللي الشيت بيقوله أصلًا، فالمستخدم بيدوس ومفيش أي رد فعل. هنا بنفرّق
  /// بين حالتين — إذن مرفوض (نفتح إعدادات التطبيق) وفشل تاني (رسالة).
  Future<void> _explainLocationFailure(String message) async {
    bool permissionBlocked = false;
    try {
      final LocationPermission perm = await Geolocator.checkPermission();
      permissionBlocked = perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever;
    } catch (_) {
      // مفيش وصول لخدمة الموقع أصلًا — بنكمل بالرسالة العادية.
    }
    if (!mounted) return;

    if (!permissionBlocked) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
      return;
    }

    final bool? openSettings = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('إذن الموقع مقفول'),
        content: const Text(
          'الزيارة بتتسجل من غير موقع لحد ما تسمح للتطبيق بقراءة الموقع. '
          'افتح إعدادات التطبيق وفعّل «الموقع»، وبعدها اضغط «حدد موقعي» تاني.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('لاحقًا'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('فتح الإعدادات'),
          ),
        ],
      ),
    );

    if (openSettings ?? false) {
      try {
        await Geolocator.openAppSettings();
      } catch (_) {
        // الجهاز رفض فتح الإعدادات — الرسالة اللي فوق كفاية.
      }
    }
  }

  Future<Position> _readPosition() async {
    final bool enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) throw 'خدمة الموقع مقفولة على الجهاز';

    LocationPermission perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      throw 'صلاحية الموقع مرفوضة للتطبيق';
    }

    return Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.medium,
      timeLimit: const Duration(seconds: 12),
    );
  }

  Future<void> _pickCustomer() async {
    final VisitCustomer? picked = await showVisitCustomerPicker(
      context,
      companyId: widget.companyId,
      repo: widget.repo,
    );
    if (picked != null) setState(() => _customer = picked);
  }

  Future<void> _save() async {
    final String? outcome = _outcome;
    if (outcome == null) {
      _snack('اختار نتيجة الزيارة الأول', isError: true);
      return;
    }
    final VisitCustomer? customer = _customer;
    if (customer == null) {
      _snack('اختار العميل الأول', isError: true);
      return;
    }

    setState(() => _saving = true);
    try {
      final VisitCheckInResult result = await widget.repo.createVisit(
        companyId: widget.companyId,
        salesRepId: widget.salesRepId,
        customerId: customer.id,
        customerName: customer.name,
        customerBalance: customer.balance,
        outcome: outcome,
        notes: _notesCtrl.text,
        latitude: _lat,
        longitude: _lng,
        planId: widget.planEntry?.planId,
      );
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _snack('فشل حفظ الزيارة: ${userMessage(e)}', isError: true);
    }
  }

  void _snack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? AppColors.danger : AppColors.primary,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final double bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _handle(),
                _title(),
                const Divider(height: 1, color: AppColors.border),
                const SizedBox(height: 12),
                _customerCard(),
                const SizedBox(height: 8),
                _locationChip(),
                const SizedBox(height: 12),
                const Text('الزيارة نتيجتها إيه؟',
                    style: TextStyle(fontSize: AppFontSize.s12, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                _outcomeGrid(),
                const SizedBox(height: 10),
                TextField(
                  controller: _notesCtrl,
                  maxLines: 2,
                  decoration: _inputDec('ملاحظات (اختياري)'),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 50,
                  child: ElevatedButton(
                    onPressed: _saving ? null : _save,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28),
                      ),
                      elevation: 0,
                    ),
                    child: _saving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Text('حفظ الزيارة',
                            style: TextStyle(
                                fontSize: AppFontSize.s15, fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _handle() => Center(
        child: Container(
          margin: const EdgeInsets.only(top: 10, bottom: 4),
          width: 42,
          height: 4,
          decoration: BoxDecoration(
            color: AppColors.border,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      );

  Widget _title() => Padding(
        padding: const EdgeInsets.fromLTRB(0, 6, 0, 10),
        child: Row(
          children: <Widget>[
            const Expanded(
              child: Text('نتيجة الزيارة',
                  style: TextStyle(fontSize: AppFontSize.s18, fontWeight: FontWeight.w800)),
            ),
            IconButton(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.close, color: AppColors.textSecondary),
            ),
          ],
        ),
      );

  Widget _customerCard() {
    final VisitCustomer? customer = _customer;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primary.withOpacity(0.35)),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.person, color: AppColors.primaryDark),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  customer?.name ?? 'اختار العميل',
                  style: TextStyle(
                    fontSize: AppFontSize.s14,
                    fontWeight: FontWeight.w800,
                    color: customer == null ? AppColors.textSecondary : AppColors.primaryDark,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  customer == null
                      ? 'الزيارة لازم تكون على عميل عشان تتحسب في متابعته'
                      : 'عليه ${_money(customer.balance)}',
                  style: const TextStyle(fontSize: AppFontSize.s11, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: _pickCustomer,
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, 30),
            ),
            child: Text(
              customer == null ? 'اختار' : 'تغيير',
              style: const TextStyle(fontSize: AppFontSize.s11, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _locationChip() {
    if (_locating) {
      return Row(
        children: const <Widget>[
          SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
          ),
          SizedBox(width: 6),
          Text('بنسجل الموقع…',
              style: TextStyle(fontSize: AppFontSize.s11, color: AppColors.textSecondary)),
        ],
      );
    }
    if (_lat != null && _lng != null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.success.withOpacity(0.1),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: const <Widget>[
            Icon(Icons.check_circle, size: 14, color: AppColors.success),
            SizedBox(width: 5),
            Text('الموقع اتسجل تلقائيًا',
                style: TextStyle(
                    fontSize: AppFontSize.s11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.success)),
          ],
        ),
      );
    }
    // المسار الهادي: الزيارة بتتسجل عادي من غير إحداثيات، والرسالة بتقول
    // كده بوضوح بدل بانر تحذير مخيف.
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceGray,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.place_outlined, size: 15, color: AppColors.textSecondary),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'الزيارة هتتسجل من غير موقع',
                  style: TextStyle(
                      fontSize: AppFontSize.s11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textDark),
                ),
                if (_locationError != null)
                  Text(
                    _locationError!,
                    style: const TextStyle(
                        fontSize: AppFontSize.s10, color: AppColors.textSecondary, height: 1.4),
                  ),
              ],
            ),
          ),
          TextButton(
            onPressed: _locating
                ? null
                : () {
                    setState(() {
                      _locating = true;
                      _locationError = null;
                    });
                    _captureLocation();
                  },
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, 24),
            ),
            child: const Text('حدد موقعي',
                style: TextStyle(fontSize: AppFontSize.s11, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Widget _outcomeGrid() {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 2.35,
      children: <Widget>[
        _outcomeTile(
          value: kOutcomeSale,
          label: 'بيع',
          hint: 'تفتح الفاتورة على نفس العميل',
          icon: Icons.receipt_long,
          color: AppColors.primary,
          tint: AppColors.primaryLight,
        ),
        _outcomeTile(
          value: kOutcomeCollection,
          label: 'تحصيل',
          hint: 'تفتح التحصيل برصيده',
          icon: Icons.payments_outlined,
          color: AppColors.success,
          tint: AppColors.successLight,
        ),
        _outcomeTile(
          value: kOutcomeRefused,
          label: 'مش عايز',
          hint: 'تظهر في المتابعة',
          icon: Icons.block,
          color: AppColors.warning,
          tint: AppColors.warningLight,
        ),
        _outcomeTile(
          value: kOutcomeClosed,
          label: 'مغلق',
          hint: 'المحل مقفول',
          icon: Icons.lock_outline,
          color: AppColors.textSecondary,
          tint: AppColors.surfaceGray,
        ),
      ],
    );
  }

  Widget _outcomeTile({
    required String value,
    required String label,
    required String hint,
    required IconData icon,
    required Color color,
    required Color tint,
  }) {
    final bool selected = _outcome == value;
    return InkWell(
      onTap: () => setState(() => _outcome = value),
      borderRadius: BorderRadius.circular(13),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: tint,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: selected ? color : AppColors.border,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(icon, size: 17, color: color),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: AppFontSize.s145,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                const Spacer(),
                if (selected)
                  Icon(Icons.check_circle, size: 16, color: color),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              hint,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: AppFontSize.s10, color: color.withOpacity(0.85)),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDec(String hint) => InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: AppColors.surfaceGray,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      );

  static String _money(double v) => formatVisitMoney(v);
}

