// lib/features/custody/presentation/pages/stock_request_page.dart

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/local/snapshot_cache.dart';
import '../../../pos/presentation/pages/pos_barcode_scanner_page.dart';
import '../../../../core/utils/arabic_count.dart';
import '../../data/custody_repository.dart' show translateCustodyError;
import '../../domain/entities/stock_item.dart';
import '../providers/custody_providers.dart';

/// ألوان الشاشة زي التصميم المعتمد.
abstract final class _R {
  static const Color primary = AppTheme.primary;
  static const Color bg = Color(0xFFF7F8FA);
  static const Color border = Color(0xFFE3E6EC);
  static const Color text = Color(0xFF1A1D23);
  static const Color textSecondary = Color(0xFF6B7280);
  /// خلفية السطر اللي في الطلب: نفس تدرّج الهوية بتاع التطبيق.
  static const Color selectedBg = Color(0xFFF1F7F4);
}

/// صفحة «طلب بضاعة» للمندوب.
///
/// المندوب بيدور بالاسم أو الكود أو الباركود، بيزوّد الكمية بزرار + و−،
/// وبيشوف المتاح في المخزن الرئيسي قبل ما يطلب. الإرسال بيروح كطلب بانتظار
/// موافقة المدير — المندوب ما بيسحبش بضاعة بنفسه.
class StockRequestPage extends ConsumerStatefulWidget {
  const StockRequestPage({super.key, required this.companyId});

  final String companyId;

  @override
  ConsumerState<StockRequestPage> createState() => _StockRequestPageState();
}

class _StockRequestPageState extends ConsumerState<StockRequestPage> {
  final TextEditingController _searchCtrl = TextEditingController();
  final Map<String, double> _quantities = <String, double>{};

  /// «كل الأصناف» أو «في الطلب» — الفلتر اللي فوق الجدول.
  bool _onlySelected = false;
  final Map<String, WarehouseStockItem> _chosen = <String, WarehouseStockItem>{};

  String _query = '';
  bool _submitting = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  int get _lines => _quantities.length;

  double get _units =>
      _quantities.values.fold<double>(0, (double sum, double q) => sum + q);


  /// كتابة الكمية يدويًا. نفس سقف المتاح اللي `_bump` بيفرضه.
  void _setQuantity(WarehouseStockItem item, double value) {
    if (value <= 0) {
      setState(() {
        _quantities.remove(item.productId);
        _chosen.remove(item.productId);
      });
      return;
    }
    if (value > item.quantityOnHand) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
          'المتاح من «${item.productName}» ${_fmt(item.quantityOnHand)} بس.',
        ),
      ));
      setState(() {
        _quantities[item.productId] = item.quantityOnHand;
        _chosen[item.productId] = item;
      });
      return;
    }
    setState(() {
      _quantities[item.productId] = value;
      _chosen[item.productId] = item;
    });
  }

  Future<void> _submit() async {
    if (_quantities.isEmpty || _submitting) return;
    // فحص أخير: السطر ممكن يكون اتضاف قبل ما أرصدة المخزن تتحدّث، أو المتاح
    // نقص من جهاز تاني. `create_stock_request` مش بيفحص المتاح بالتصميم.
    for (final MapEntry<String, double> line in _quantities.entries) {
      final WarehouseStockItem? item = _chosen[line.key];
      if (item == null) continue;
      if (line.value > item.quantityOnHand) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
            'المتاح من «${item.productName}» ${_fmt(item.quantityOnHand)} بس، '
            'وإنت طالب ${_fmt(line.value)}. عدّل الكمية قبل الإرسال.',
          ),
        ));
        return;
      }
    }
    setState(() => _submitting = true);
    try {
      final List<Map<String, Object?>> items = _quantities.entries
          .map((MapEntry<String, double> e) => <String, Object?>{
                'product_id': e.key,
                'quantity': e.value,
              })
          .toList();
      await ref
          .read(custodyRepositoryProvider)
          .createStockRequest(companyId: widget.companyId, items: items);
      if (!mounted) return;
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إرسال الطلب، بانتظار موافقة المدير')),
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(translateCustodyError(error))),
      );
    }
  }

  /// ماسح الباركود: النتيجة بتتحط في خانة البحث، والبحث بيطابق الباركود
  /// فالسطر بيظهر على طول.
  Future<void> _scanBarcode() async {
    final String? code = await Navigator.push<String>(
      context,
      MaterialPageRoute<String>(
        builder: (_) => const PosBarcodeScannerPage(),
      ),
    );
    if (code == null || code.trim().isEmpty) return;
    if (!mounted) return;
    setState(() {
      _searchCtrl.text = code.trim();
      _query = code.trim();
    });
  }

  List<WarehouseStockItem> _visible(List<WarehouseStockItem> all) {
    final List<WarehouseStockItem> scoped = _onlySelected
        ? all
            .where((WarehouseStockItem item) =>
                (_quantities[item.productId] ?? 0) > 0)
            .toList()
        : all;
    final String q = _query.trim().toLowerCase();
    if (q.isEmpty) return scoped;
    return scoped.where((WarehouseStockItem item) {
      // الباركود والكود تطابق تام: بادئة باركود مش باركود. الاسم احتواء،
      // لأن الاسم هو اللي بيتكتب بالكلمة.
      return item.productName.toLowerCase().contains(q) ||
          (item.barcode ?? '').trim().toLowerCase() == q ||
          (item.sku ?? '').trim().toLowerCase() == q;
    }).toList();
  }

  /// «الأكثر طلبًا عندك»: أعلى ثلاثة أصناف متاحة في المخزن الرئيسي.
  List<WarehouseStockItem> _suggestions(List<WarehouseStockItem> all) {
    final List<WarehouseStockItem> sorted = List<WarehouseStockItem>.of(all)
      ..sort((WarehouseStockItem a, WarehouseStockItem b) =>
          b.quantityOnHand.compareTo(a.quantityOnHand));
    return sorted.take(3).toList();
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<CachedResult<List<WarehouseStockItem>>> stock =
        ref.watch(mainWarehouseStockForRepProvider(widget.companyId));

    return Scaffold(
      backgroundColor: _R.bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        iconTheme: const IconThemeData(color: _R.text),
        title: const Text(
          'طلب بضاعة',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        centerTitle: true,
      ),
      body: stock.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object e, StackTrace _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              translateCustodyError(e),
              textAlign: TextAlign.center,
              style: const TextStyle(color: _R.textSecondary),
            ),
          ),
        ),
        data: (CachedResult<List<WarehouseStockItem>> result) {
          final List<WarehouseStockItem> all = result.data;
          final List<WarehouseStockItem> visible = _visible(all);
          final List<WarehouseStockItem> suggestions = _suggestions(all);

          return Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (String v) => setState(() => _query = v),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'ابحث بالاسم أو الكود أو امسح الباركود',
                    // الأيقونة دي زر فعلي: بتفتح نفس ماسح شاشة البيع.
                    prefixIcon: IconButton(
                      icon: const Icon(Icons.qr_code_scanner, size: 20),
                      tooltip: 'امسح الباركود',
                      onPressed: _scanBarcode,
                    ),
                    suffixIcon: const Icon(Icons.search, size: 20),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: _R.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: _R.border),
                    ),
                  ),
                ),
              ),
              if (_query.trim().isEmpty && suggestions.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Padding(
                        padding: EdgeInsets.only(bottom: 6),
                        child: Text(
                          'الأكثر طلبًا عندك',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: _R.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      SizedBox(
                        height: 34,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: suggestions.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: 8),
                          itemBuilder: (BuildContext _, int i) {
                            final WarehouseStockItem item = suggestions[i];
                            return ActionChip(
                              label: Text(item.productName,
                                  style: const TextStyle(fontSize: 12)),
                              onPressed: () {
                                _searchCtrl.text = item.productName;
                                setState(() => _query = item.productName);
                              },
                              backgroundColor: Colors.white,
                              side: const BorderSide(color: _R.border),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              // فلتر سريع + رأس جدول: المندوب بيشوف المطلوب بس أو الكل،
              // والجدول بيقول له إيه اللي هو بيكتبه فين.
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                child: Row(
                  children: <Widget>[
                    _FilterChip(
                      label: 'كل الأصناف',
                      selected: !_onlySelected,
                      onTap: () => setState(() => _onlySelected = false),
                    ),
                    const SizedBox(width: 8),
                    _FilterChip(
                      label: _lines == 0 ? 'في الطلب' : 'في الطلب $_lines',
                      selected: _onlySelected,
                      onTap: () => setState(() => _onlySelected = true),
                    ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(14, 12, 14, 6),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'الصنف · المتاح بالمخزن',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: _R.textSecondary,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 96,
                      child: Text(
                        'الكمية المطلوبة',
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _R.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: visible.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Text(
                            _query.trim().isEmpty
                                ? 'مفيش أصناف متاحة في المخزن الرئيسي دلوقتي.'
                                : 'الصنف مش موجود: ${_query.trim()}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: _R.textSecondary),
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(0, 0, 0, 12),
                        itemCount: visible.length,
                        separatorBuilder: (_, __) =>
                            const Divider(height: 1, color: _R.border),
                        itemBuilder: (BuildContext _, int i) => _StockRow(
                          item: visible[i],
                          quantity: _quantities[visible[i].productId] ?? 0,
                          onSetQuantity: (double value) =>
                              _setQuantity(visible[i], value),
                        ),
                      ),
              ),
              _BottomBar(
                lines: _lines,
                units: _units,
                busy: _submitting,
                onSubmit: _submit,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _StockRow extends StatelessWidget {
  const _StockRow({
    required this.item,
    required this.quantity,
    required this.onSetQuantity,
  });

  final WarehouseStockItem item;
  final double quantity;
  final ValueChanged<double> onSetQuantity;

  @override
  Widget build(BuildContext context) {
    final bool selected = quantity > 0;
    // سطر جدول: الاسم وتفاصيله على اليمين وخانة الكمية على الشمال، والسطر
    // اللي في الطلب بياخد خلفية فاتحة عشان يبان وسط القايمة.
    return Container(
      color: selected ? _R.selectedBg : Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  item.productName,
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _R.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  <String>[
                    'المتاح ${_fmt(item.quantityOnHand)}',
                    if (item.unitName != null) item.unitName!,
                    if ((item.sku ?? '').isNotEmpty) 'كود ${item.sku}',
                  ].join(' · '),
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: _R.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          _Stepper(
            quantity: quantity,
            onSet: onSetQuantity,
            highlighted: selected,
          ),
        ],
      ),
    );
  }
}

/// فلتر صغير فوق الجدول (كل الأصناف / في الطلب).
class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? _R.primary.withAlpha(18) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: selected ? _R.primary : _R.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: selected ? _R.primary : _R.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _Stepper extends StatefulWidget {
  const _Stepper({
    required this.quantity,
    required this.onSet,
    this.highlighted = false,
  });

  final double quantity;

  /// الكتابة اليدوية للرقم: «12» مرة واحدة بدل 12 دوسة على +.
  final ValueChanged<double> onSet;

  /// السطر اللي في الطلب: الخانة بتاخد إطار بلون التطبيق.
  final bool highlighted;

  @override
  State<_Stepper> createState() => _StepperState();
}

class _StepperState extends State<_Stepper> {
  static String _text(double value) => value <= 0 ? '' : _fmt(value);

  late final TextEditingController _ctrl =
      TextEditingController(text: _text(widget.quantity));
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (_focus.hasFocus) {
      // أول ما الخانة تتفتح النص كله بيتحدد، فكتابة رقم بتستبدل القديم.
      _ctrl.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _ctrl.text.length,
      );
      return;
    }
    // والخروج من الخانة: النص لازم يطابق الكمية الفعلية. لو المستخدم كتب أكتر
    // من المتاح، الأب قصّها (وطلّع رسالة بالمتاح) — من غير المزامنة دي الخانة
    // كانت تفضل مكتوب فيها الرقم الكبير والملخص بيقول حاجة تانية.
    _syncTextToQuantity();
  }

  void _syncTextToQuantity() {
    final String synced = _text(widget.quantity);
    if (_ctrl.text == synced) return;
    _ctrl.value = TextEditingValue(
      text: synced,
      selection: TextSelection.collapsed(offset: synced.length),
    );
  }

  @override
  void didUpdateWidget(covariant _Stepper oldWidget) {
    super.didUpdateWidget(oldWidget);
    // مزامنة الرقم لما يتغيّر من بره (+/− أو سقف المتاح) وإحنا مش بنكتب.
    if (!_focus.hasFocus && widget.quantity != oldWidget.quantity) {
      _syncTextToQuantity();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _commit(String raw) {
    final String clean = raw.trim().replaceAll(',', '.');
    if (clean.isEmpty) {
      // فاضي = شيل الصنف من الطلب.
      widget.onSet(0);
      return;
    }
    final double? value = double.tryParse(clean);
    if (value == null) {
      // إدخال مش رقم: نرجّع الرقم اللي كان بدل ما نسيب خانة فاضية.
      _ctrl.text = _text(widget.quantity);
      return;
    }
    widget.onSet(value <= 0 ? 0 : value);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 96,
      child: TextField(
        controller: _ctrl,
        focusNode: _focus,
        textAlign: TextAlign.center,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: TextInputAction.done,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w800,
          color: widget.highlighted ? _R.primary : _R.text,
        ),
        decoration: InputDecoration(
          isDense: true,
          hintText: '0',
          hintStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w400,
            color: _R.textSecondary,
          ),
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(
              color: widget.highlighted ? _R.primary : _R.border,
              width: widget.highlighted ? 1.6 : 1,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _R.primary, width: 1.6),
          ),
        ),
        onChanged: (String v) {
          final String clean = v.trim().replaceAll(',', '.');
          if (clean.isEmpty) {
            widget.onSet(0);
            return;
          }
          final double? value = double.tryParse(clean);
          if (value != null) widget.onSet(value <= 0 ? 0 : value);
        },
        onSubmitted: _commit,
        onEditingComplete: () => _commit(_ctrl.text),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.lines,
    required this.units,
    required this.busy,
    required this.onSubmit,
  });

  final int lines;
  final double units;
  final bool busy;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: _R.border)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            // سطر واحد فوق الزرار: المندوب يشوف عدد الأصناف قبل ما يرسل،
            // والزرار نفسه بعرض الشاشة.
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    '${arabicCount(lines, ArabicNoun.product)} في الطلب',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: _R.text,
                    ),
                  ),
                ),
                Text(
                  arabicQuantity(units, ArabicNoun.unit),
                  style: const TextStyle(
                    fontSize: 12,
                    color: _R.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: lines == 0 || busy ? null : onSubmit,
                icon: busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send, size: 18),
                label: const Text('إرسال الطلب'),
                style: FilledButton.styleFrom(
                  backgroundColor: _R.primary,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _fmt(double value) =>
    value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toString();
