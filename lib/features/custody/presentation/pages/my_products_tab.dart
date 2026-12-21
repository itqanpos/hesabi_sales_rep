// lib/features/custody/presentation/pages/my_products_tab.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';

import '../../../../core/errors/user_message.dart';
import '../../../../core/local/snapshot_cache.dart';
import '../../../../core/utils/arabic_count.dart';
import '../../../pos/domain/pos_models.dart';
import '../../../pos/presentation/pages/pos_barcode_scanner_page.dart';
import '../providers/custody_providers.dart';
import '../widgets/custody_snapshot_note.dart';
import 'stock_request_page.dart';
/// «منتجاتي» جوّه تبويب العهدة: البضاعة اللي مع المندوب دلوقتي فعلًا.
///
/// الأرقام بتيجي من نفس كتالوج نقطة البيع (`get_rep_pos_catalogue`)، اللي
/// بيرجّع رصيد عهدة المندوب هو نفسه اللي بيبيع منه — فالصفحة وشاشة البيع
/// ما يتناقضوش، والصنف اللي رصيده صفر مش ظاهر في الاتنين.
///
/// مش مخزون المخزن: المندوب مايشوفش كمية الفرع من هنا (قرار محمد).
class MyProductsTab extends ConsumerStatefulWidget {
  const MyProductsTab({
    super.key,
    required this.companyId,
    required this.branchId,
    this.hasCustodyWarehouse = true,
  });

  final String companyId;

  /// فرع المندوب — نفس اللي نقطة البيع بتقرا بيه الكتالوج.
  final String branchId;

  /// مندوب من غير مخزن عهدة: الدالة بترجّع كتالوج الفرع، وده مش بضاعته،
  /// فالصفحة بتقول إن العهدة مش مفعّلة بدل ما تعرض مخزون الفرع باسمه.
  final bool hasCustodyWarehouse;

  @override
  ConsumerState<MyProductsTab> createState() => _MyProductsTabState();
}

class _MyProductsTabState extends ConsumerState<MyProductsTab> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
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

  List<PosProduct> _visible(List<PosProduct> all) {
    final String q = _query.trim().toLowerCase();
    if (q.isEmpty) return all;
    return all.where((PosProduct p) {
      // الباركود والكود تطابق تام: بادئة باركود مش باركود. الاسم احتواء،
      // لأن الاسم هو اللي بيتكتب بالكلمة.
      return p.name.toLowerCase().contains(q) ||
          (p.barcode ?? '').trim().toLowerCase() == q ||
          (p.sku ?? '').trim().toLowerCase() == q;
    }).toList();
  }

  Future<void> _openStockRequest() async {
    final bool? sent = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => StockRequestPage(companyId: widget.companyId),
      ),
    );
    if (sent != true) return;
    // القايمة بتتقرا من نسخة الجهاز لما الشبكة تقطع، فلازم النسخة القديمة
    // تتشال بعد طلب جديد.
    final SnapshotCache cache = await LocalSnapshots.instance();
    await cache.clear('custody.requests.${widget.companyId}');
    ref.invalidate(myStockRequestsProvider(widget.companyId));
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.hasCustodyWarehouse) {
      return const _EmptyState(
        icon: Icons.inventory_2_outlined,
        title: 'مفيش مخزن عهدة على حسابك',
        message: 'المنتجات اللي معاك بتتسجل في مخزن عهدتك. كلّم الإدارة تفعّله.',
      );
    }
    if (widget.branchId.isEmpty) {
      return const _EmptyState(
        icon: Icons.info_outline,
        title: 'الفرع مش متسجل',
        message: 'حسابك كمندوب مش مربوط بفرع، فمش بنقدر نقرا بضاعتك.',
      );
    }

    final AsyncValue<CachedResult<List<PosProduct>>> async =
        ref.watch(ownProductsProvider((
      companyId: widget.companyId,
      branchId: widget.branchId,
    )));

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (Object e, StackTrace _) => _ErrorState(
        message: userMessage(e),
        onRetry: () => ref.invalidate(ownProductsProvider((
          companyId: widget.companyId,
          branchId: widget.branchId,
        ))),
      ),
      data: (CachedResult<List<PosProduct>> result) {
        final List<PosProduct> all = result.data;
        final List<PosProduct> visible = _visible(all);

        if (all.isEmpty) {
          return _EmptyState(
            icon: Icons.inventory_2_outlined,
            title: 'مفيش بضاعة في عهدتك',
            message: 'مفيش أي صنف مسلَّم لك دلوقتي. اطلب توريد من الإدارة.',
            action: _StockRequestButton(onPressed: _openStockRequest),
          );
        }

        return Column(
          children: <Widget>[
            if (result.fromCache)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                child: CustodySnapshotNote(
                  savedAt: result.savedAt,
                  what: 'بضاعتك',
                ),
              ),
            _SummaryCard(products: all),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: _SearchField(
                controller: _searchCtrl,
                onChanged: (String v) => setState(() => _query = v),
                onScan: _scanBarcode,
              ),
            ),
            Expanded(
              child: visible.isEmpty
                  ? _NoMatchState(query: _query.trim())
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                      itemCount: visible.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (BuildContext _, int i) =>
                          _ProductRow(product: visible[i]),
                    ),
            ),
            _StockRequestButton(onPressed: _openStockRequest),
          ],
        );
      },
    );
  }
}

/// «٣ أصناف · ٤٠ وحدة» — ملخص البضاعة اللي معاه فوق القايمة.
class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.products});

  final List<PosProduct> products;

  @override
  Widget build(BuildContext context) {
    final double totalUnits = products.fold<double>(
      0,
      (double sum, PosProduct p) => sum + p.stockQty,
    );

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _Stat(
              icon: Icons.inventory_2_outlined,
              label: 'معاك',
              value: arabicCount(products.length, ArabicNoun.product),
            ),
          ),
          Container(width: 1, height: 34, color: AppColors.border),
          Expanded(
            child: _Stat(
              icon: Icons.straighten,
              label: 'إجمالي الكميات',
              value: arabicQuantity(totalUnits, ArabicNoun.unit),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(icon, size: 14, color: AppColors.textSecondary),
            const SizedBox(width: 5),
            Text(
              label,
              style: const TextStyle(fontSize: AppFontSize.s11, color: AppColors.textSecondary),
            ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: const TextStyle(
            fontSize: AppFontSize.s14,
            fontWeight: FontWeight.w800,
            color: AppColors.text,
          ),
        ),
      ],
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.onChanged,
    required this.onScan,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'ابحث بالاسم أو الكود أو امسح الباركود',
        // الأيقونة دي زر فعلي: بتفتح نفس ماسح شاشة البيع.
        prefixIcon: IconButton(
          icon: const Icon(Icons.qr_code_scanner, size: 20),
          tooltip: 'امسح الباركود',
          onPressed: onScan,
        ),
        suffixIcon: const Icon(Icons.search, size: 20),
        filled: true,
        fillColor: AppColors.surfaceGray,
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border),
        ),
      ),
    );
  }
}

class _ProductRow extends StatelessWidget {
  const _ProductRow({required this.product});

  final PosProduct product;

  /// الكود اللي بيتكتب في البحث — الباركود أولًا لأن ده اللي بيتلقط بالماسح.
  String get _code {
    final String barcode = (product.barcode ?? '').trim();
    if (barcode.isNotEmpty) return barcode;
    return (product.sku ?? '').trim();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  product.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: AppFontSize.s14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: <Widget>[
                    Text(
                      _money(product.defaultPrice),
                      style: const TextStyle(
                        fontSize: AppFontSize.s12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                    if (product.hasMultipleUnits)
                      Text(
                        ' · ${arabicCount(product.allUnits.length, ArabicNoun.unit)}',
                        style: const TextStyle(
                          fontSize: AppFontSize.s11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                  ],
                ),
                if (_code.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    _code,
                    style: const TextStyle(
                      fontSize: AppFontSize.s105,
                      color: AppColors.textSecondary,
                      letterSpacing: 0.3,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          _QuantityBadge(
            quantity: product.stockQty,
            unitName: product.defaultUnitName,
          ),
        ],
      ),
    );
  }
}

/// الكمية اللي معاه بالوحدة الأساسية — أوضح رقم في السطر.
class _QuantityBadge extends StatelessWidget {
  const _QuantityBadge({required this.quantity, required this.unitName});

  final double quantity;
  final String unitName;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 58),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.brandAccent,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            _fmt(quantity),
            style: const TextStyle(
              fontSize: AppFontSize.s15,
              fontWeight: FontWeight.w900,
              color: AppColors.primary,
            ),
          ),
          Text(
            unitName,
            style: const TextStyle(
              fontSize: AppFontSize.s95,
              fontWeight: FontWeight.w600,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _StockRequestButton extends StatelessWidget {
  const _StockRequestButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      child: SizedBox(
        width: double.infinity,
        height: 46,
        child: OutlinedButton.icon(
          onPressed: onPressed,
          icon: const Icon(Icons.add_shopping_cart, size: 18),
          label: const Text('طلب توريد بضاعة جديدة'),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.primary,
            side: const BorderSide(color: AppColors.primary),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ),
    );
  }
}

class _NoMatchState extends StatelessWidget {
  const _NoMatchState({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Text(
          'مفيش صنف بالكود أو الاسم ده: $query',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textSecondary),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 56, color: Colors.grey.withValues(alpha: 0.6)),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: AppFontSize.s15),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              message,
              style: const TextStyle(color: AppColors.textSecondary),
              textAlign: TextAlign.center,
            ),
            if (action != null) ...<Widget>[
              const SizedBox(height: 16),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.error_outline,
                size: 48, color: Theme.of(context).colorScheme.error),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      ),
    );
  }
}

String _fmt(double value) =>
    value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toString();

String _money(double amount) =>
    NumberFormat.currency(locale: 'en_US', symbol: 'ج.م ', decimalDigits: 2)
        .format(amount);
