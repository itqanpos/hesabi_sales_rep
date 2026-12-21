import 'package:flutter/material.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';

import '../../data/visits_repository.dart';
import '../../domain/visit_models.dart';

/// اختيار عميل للزيارة أو لإضافته لخطة النهاردة.
///
/// بيستخدم نفس نسخة العملاء المحفوظة على الجهاز اللي نقطة البيع بتستخدمها،
/// فالبحث شغال حتى لو النت قاطع.
Future<VisitCustomer?> showVisitCustomerPicker(
  BuildContext context, {
  required String companyId,
  required VisitsRepository repo,
  String title = 'اختيار عميل',
  Set<String> plannedCustomerIds = const <String>{},
}) {
  return showModalBottomSheet<VisitCustomer?>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _VisitCustomerPicker(
      companyId: companyId,
      repo: repo,
      title: title,
      plannedCustomerIds: plannedCustomerIds,
    ),
  );
}

class _VisitCustomerPicker extends StatefulWidget {
  final String companyId;
  final VisitsRepository repo;
  final String title;

  /// عملاء موجودين بالفعل في خطة النهاردة — بيتعلموا وبيتعطلوا
  /// بدل ما المندوب يضيفهم تاني وياخد خطأ من السيرفر.
  final Set<String> plannedCustomerIds;

  const _VisitCustomerPicker({
    required this.companyId,
    required this.repo,
    required this.title,
    this.plannedCustomerIds = const <String>{},
  });

  @override
  State<_VisitCustomerPicker> createState() => _VisitCustomerPickerState();
}

class _VisitCustomerPickerState extends State<_VisitCustomerPicker> {
  final TextEditingController _ctrl = TextEditingController();
  bool _loading = true;
  List<VisitCustomer> _list = const <VisitCustomer>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final List<VisitCustomer> list = await widget.repo.searchCustomers(
        companyId: widget.companyId,
        query: _ctrl.text,
      );
      if (!mounted) return;
      setState(() {
        _list = list;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.7,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: <Widget>[
            Container(
              margin: const EdgeInsets.only(top: 10, bottom: 4),
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: Row(
                children: <Widget>[
                  Text(widget.title,
                      style: const TextStyle(
                          fontSize: AppFontSize.s16, fontWeight: FontWeight.w800)),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.border),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                controller: _ctrl,
                onChanged: (_) => _load(),
                decoration: InputDecoration(
                  hintText: 'ابحث بالاسم أو الهاتف',
                  prefixIcon: const Icon(Icons.search),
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
            ),
            Expanded(
              child: _loading
                  ? const Center(
                      child:
                          CircularProgressIndicator(color: AppColors.primary))
                  : _list.isEmpty
                      ? const Center(
                          child: Text('لا يوجد عملاء',
                              style: TextStyle(color: AppColors.textSecondary)))
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                          itemCount: _list.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (_, int i) {
                            final VisitCustomer c = _list[i];
                            final bool planned =
                                widget.plannedCustomerIds.contains(c.id);
                            return Material(
                              color: Colors.transparent,
                              child: ListTile(
                                enabled: !planned,
                                onTap: planned
                                    ? null
                                    : () => Navigator.pop(context, c),
                                title: Row(
                                  children: <Widget>[
                                    Flexible(
                                      child: Text(c.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                              color: planned
                                                  ? AppColors.hint
                                                  : AppColors.textDark)),
                                    ),
                                    if (planned) ...<Widget>[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 1),
                                        decoration: BoxDecoration(
                                          color: AppColors.primaryLight,
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: const Text(
                                          'في الخطة',
                                          style: TextStyle(
                                              fontSize: AppFontSize.s95,
                                              fontWeight: FontWeight.w800,
                                              color: AppColors.primaryDark),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                subtitle:
                                    c.phone != null ? Text(c.phone!) : null,
                                trailing: planned
                                    ? const Icon(Icons.check_circle,
                                        size: 18, color: AppColors.primary)
                                    : c.balance > 0
                                        ? Text(
                                            '${formatVisitMoney(c.balance)} ج',
                                            style: const TextStyle(
                                                color: AppColors.danger,
                                                fontWeight: FontWeight.w700),
                                          )
                                        : null,
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

/// مبلغ من غير كسور لو المبلغ صحيح.
String formatVisitMoney(double v) =>
    v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2);
