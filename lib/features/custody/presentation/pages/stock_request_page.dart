// lib/features/custody/presentation/pages/stock_request_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/local/snapshot_cache.dart';
import '../../../pos/presentation/pages/pos_barcode_scanner_page.dart';
import '../../../../core/utils/arabic_count.dart';
import '../../data/custody_repository.dart' show translateCustodyError;
import '../../domain/entities/stock_item.dart';
import '../providers/custody_providers.dart';

/// ألوان الشاشة زي التصميم المعتمد.
abstract final class _R {
  static const Color primary = Color(0xFF2F5BEA);
  static const Color bg = Color(0xFFF7F8FA);
  static const Color border = Color(0xFFE3E6EC);
  static const Color text = Color(0xFF1A1D23);
  static const Color textSecondary = Color(0xFF6B7280);
  static const Color available = Color(0xFF0F8A4C);
  static const Color availableBg = Color(0xFFE6F5EC);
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

  void _bump(WarehouseStockItem item, double delta) {
    final double current = _quantities[item.productId] ?? 0;
    final double next = current + delta;
    // الطلب مش بيخصم من المخزن، بس طلب كمية أكبر من المتاح مستحيل يوافق
    // عليه المدير بعدين (`custody_transfer_stock` هيفشل)، فبنمنعه هنا.
    if (delta > 0 && next > item.quantityOnHand) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
          'المتاح من «${item.productName}» ${_fmt(item.quantityOnHand)} بس.',
        ),
      ));
      return;
    }
    setState(() {
      if (next <= 0) {
        _quantities.remove(item.productId);
        _chosen.remove(item.productId);
        return;
      }
      _quantities[item.productId] = next;
      _chosen[item.productId] = item;
    });
  }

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
    final String q = _query.trim().toLowerCase();
    if (q.isEmpty) return all;
    return all.where((WarehouseStockItem item) {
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
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                        itemCount: visible.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (BuildContext _, int i) => _StockRow(
                          item: visible[i],
                          quantity: _quantities[visible[i].productId] ?? 0,
                          onBump: (double delta) => _bump(visible[i], delta),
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
    required this.onBump,
    required this.onSetQuantity,
  });

  final WarehouseStockItem item;
  final double quantity;
  final ValueChanged<double> onBump;
  final ValueChanged<double> onSetQuantity;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _R.border),
      ),
      child: Row(
        children: <Widget>[
          // الكمية بتتكتب في الخانة على طول: مفيش زرار «+ أضف».
          // صفر أو خانة فاضية = الصنف مش في الطلب، و−/+ لسه موجودين للتعديل.
          _Stepper(
            quantity: quantity,
            onMinus: () => onBump(-1),
            onPlus: quantity >= item.quantityOnHand ? null : () => onBump(1),
            onSet: onSetQuantity,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Text(
                  item.productName,
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _R.text,
                  ),
                ),
                if (item.unitName != null)
                  Text(
                    item.unitName!,
                    style: const TextStyle(
                      fontSize: 11,
                      color: _R.textSecondary,
                    ),
                  ),
                // الباركود تحت الاسم: المندوب يتأكد إنه بيطلب الصنف الصح
                // لما يمسح أو يكتب رقم.
                if ((item.barcode ?? '').isNotEmpty)
                  Text(
                    item.barcode!,
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: _R.textSecondary,
                      letterSpacing: 0.3,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: _R.availableBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'المتاح ${_fmt(item.quantityOnHand)}',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: _R.available,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stepper extends StatefulWidget {
  const _Stepper({
    required this.quantity,
    required this.onMinus,
    required this.onPlus,
    required this.onSet,
  });

  final double quantity;
  final VoidCallback onMinus;

  /// `null` لما الكمية توصل للمتاح: الزرار بيتقفل بدل ما يرفض بصوت.
  final VoidCallback? onPlus;

  /// الكتابة اليدوية للرقم: «12» مرة واحدة بدل 12 دوسة على +.
  final ValueChanged<double> onSet;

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
    return Container(
      decoration: BoxDecoration(
        color: _R.primary.withAlpha(14),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          IconButton(
            onPressed: widget.onMinus,
            icon: const Icon(Icons.remove, size: 16),
            color: _R.primary,
            visualDensity: VisualDensity.compact,
            tooltip: 'قلّل الكمية',
          ),
          SizedBox(
            width: 44,
            child: TextField(
              controller: _ctrl,
              focusNode: _focus,
              textAlign: TextAlign.center,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              textInputAction: TextInputAction.done,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: _R.primary,
              ),
              decoration: const InputDecoration(
                isDense: true,
                hintText: '0',
                hintStyle: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w400,
                  color: _R.textSecondary,
                ),
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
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
          ),
          IconButton(
            onPressed: widget.onPlus,
            icon: const Icon(Icons.add, size: 16),
            color: widget.onPlus == null ? _R.textSecondary : _R.primary,
            visualDensity: VisualDensity.compact,
            tooltip: 'زوّد الكمية',
          ),
        ],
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
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    '${arabicCount(lines, ArabicNoun.product)} · '
                    '${arabicQuantity(units, ArabicNoun.unit)}',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: _R.text,
                    ),
                  ),
                  const Text(
                    'آخر طلب: النهاردة',
                    style: TextStyle(fontSize: 11, color: _R.textSecondary),
                  ),
                ],
              ),
            ),
            FilledButton.icon(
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
                minimumSize: const Size(150, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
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
