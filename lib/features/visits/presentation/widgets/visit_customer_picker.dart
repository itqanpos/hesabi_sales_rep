import 'package:flutter/material.dart';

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
}) {
  return showModalBottomSheet<VisitCustomer?>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _VisitCustomerPicker(
      companyId: companyId,
      repo: repo,
      title: title,
    ),
  );
}

class _VisitCustomerPicker extends StatefulWidget {
  final String companyId;
  final VisitsRepository repo;
  final String title;

  const _VisitCustomerPicker({
    required this.companyId,
    required this.repo,
    required this.title,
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
                color: const Color(0xFFE0E0E0),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: Row(
                children: <Widget>[
                  Text(widget.title,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w800)),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, color: Color(0xFF757575)),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: Color(0xFFE0E0E0)),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                controller: _ctrl,
                onChanged: (_) => _load(),
                decoration: InputDecoration(
                  hintText: 'ابحث بالاسم أو الهاتف',
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: const Color(0xFFF5F5F5),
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
                      child: CircularProgressIndicator(color: Color(0xFF00897B)))
                  : _list.isEmpty
                      ? const Center(
                          child: Text('لا يوجد عملاء',
                              style: TextStyle(color: Color(0xFF757575))))
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                          itemCount: _list.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (_, int i) {
                            final VisitCustomer c = _list[i];
                            return ListTile(
                              onTap: () => Navigator.pop(context, c),
                              title: Text(c.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                              subtitle: c.phone != null
                                  ? Text(c.phone!)
                                  : null,
                              trailing: c.balance > 0
                                  ? Text(
                                      '${formatVisitMoney(c.balance)} ج',
                                      style: const TextStyle(
                                          color: Color(0xFFC62828),
                                          fontWeight: FontWeight.w700),
                                    )
                                  : null,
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
