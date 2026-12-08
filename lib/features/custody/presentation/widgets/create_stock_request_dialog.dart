import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/queued_write.dart';
import '../../data/custody_repository.dart' show translateCustodyError;
import '../../domain/entities/stock_item.dart';
import '../providers/custody_providers.dart';

class CreateStockRequestDialog extends ConsumerStatefulWidget {
  final String companyId;
  const CreateStockRequestDialog({super.key, required this.companyId});

  @override
  ConsumerState<CreateStockRequestDialog> createState() => _CreateStockRequestDialogState();
}

class _CreateStockRequestDialogState extends ConsumerState<CreateStockRequestDialog> {
  final List<Map<String, dynamic>> _cart = [];
  bool _loading = false;

  void _addToCart(WarehouseStockItem item, double qty) {
    if (qty <= 0) return;
    setState(() {
      final idx = _cart.indexWhere((e) => e['product_id'] == item.productId);
      if (idx >= 0) { _cart[idx]['quantity'] += qty; }
      else { _cart.add({'product_id': item.productId, 'product_name': item.productName, 'quantity': qty}); }
    });
  }

  void _remove(int index) => setState(() => _cart.removeAt(index));

  Future<void> _submit() async {
    if (_cart.isEmpty) return;
    setState(() => _loading = true);
    try {
      final itemsPayload = _cart.map((e) => {'product_id': e['product_id'], 'quantity': e['quantity']}).toList();
      final QueuedWriteOutcome outcome = await ref.read(custodyRepositoryProvider).createStockRequest(companyId: widget.companyId, items: itemsPayload);
      if (!mounted) return;
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(!outcome.isPending
            ? 'تم إرسال الطلب بنجاح، بانتظار الموافقة'
            : outcome.needsReview
                ? 'الطلب اتحفظ على الجهاز، بس مش متأكد إنه وصل للمخزن — راجعه في «العمليات المعلقة»'
                : 'الطلب اتحفظ على الجهاز وهيتصدّر أول ما النت يرجع'),
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(translateCustodyError(e))));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(mainWarehouseStockForRepProvider(widget.companyId));

    return AlertDialog(
      title: const Text('طلب بضاعة جديدة'),
      content: SizedBox(
        width: 500,
        height: 400,
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Text(translateCustodyError(e)),
          data: (items) {
            if (items.isEmpty) return const Center(child: Text('لا توجد بضاعة متاحة حالياً'));
            return Column(
              children: [
                _AddProductForm(items: items, onAdd: _addToCart),
                const SizedBox(height: 12),
                const Divider(),
                Expanded(
                  child: _cart.isEmpty
                      ? const Center(child: Text('لم يتم اختيار منتجات بعد'))
                      : ListView.builder(
                          itemCount: _cart.length,
                          itemBuilder: (_, i) => ListTile(
                            title: Text(_cart[i]['product_name']),
                            subtitle: Text('الكمية: ${_cart[i]['quantity']}'),
                            trailing: IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () => _remove(i)),
                          ),
                        ),
                ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(onPressed: _loading ? null : () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton.icon(
          onPressed: _loading ? null : _submit,
          icon: _loading ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send),
          label: const Text('إرسال الطلب'),
        ),
      ],
    );
  }
}

class _AddProductForm extends StatefulWidget {
  final List<WarehouseStockItem> items;
  final Function(WarehouseStockItem, double) onAdd;
  const _AddProductForm({required this.items, required this.onAdd});

  @override
  State<_AddProductForm> createState() => _AddProductFormState();
}

class _AddProductFormState extends State<_AddProductForm> {
  WarehouseStockItem? _selected;
  final _qtyCtrl = TextEditingController();

  @override
  void dispose() { _qtyCtrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          flex: 3,
          child: Autocomplete<WarehouseStockItem>(
            displayStringForOption: (option) => option.productName,
            optionsBuilder: (val) => val.text.isEmpty ? widget.items : widget.items.where((e) => e.productName.contains(val.text)),
            onSelected: (v) => setState(() => _selected = v),
            fieldViewBuilder: (ctx, ctrl, fns, onSubmit) => TextField(
              controller: ctrl, focusNode: fns,
              decoration: const InputDecoration(labelText: 'ابحث عن منتج...', border: OutlineInputBorder(), isDense: true),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 1,
          child: TextField(
            controller: _qtyCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'الكمية', border: OutlineInputBorder(), isDense: true),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.filled(
          onPressed: () {
            if (_selected == null) return;
            final qty = double.tryParse(_qtyCtrl.text.trim());
            if (qty != null) { widget.onAdd(_selected!, qty); _qtyCtrl.clear(); }
          },
          icon: const Icon(Icons.add),
        ),
      ],
    );
  }
}
