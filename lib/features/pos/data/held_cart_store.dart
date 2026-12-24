// lib/features/pos/data/held_cart_store.dart

import '../../../core/local/snapshot_cache.dart';
import '../domain/pos_models.dart';
import '../presentation/state/pos_cart_state.dart';

/// السلة المعلّقة («تعليق الفاتورة») محفوظة على الجهاز.
///
/// كانت في ذاكرة شاشة البيع بس: أي تنقّل لتاب تانية، أو رجوع، أو قفل التطبيق،
/// بيمسحها. فالمندوب يعلّق فاتورة، يرجع بعد شوية، يلاقي «لا توجد سلة معلقة»
/// — يعني الزرارين اشتغلوا وشكلهم مش شغالين. السلة بتتحفظ هنا بنفس مفتاح
/// ونسخة نسخ الشاشات (SnapshotCache)، وبترجع تتقرا أول ما شاشة البيع تفتح.
class HeldCartStore {
  HeldCartStore(this._cache);

  /// مفتاح السلة المعلّقة. النسخة (v1) جزء من مفتاح الـcache نفسه.
  static const String key = 'pos.held_cart';

  final SnapshotCache _cache;

  /// المتجر الحقيقي: نفس نسخة الجهاز اللي الشاشات بتقرا منها.
  static Future<HeldCartStore> instance() async =>
      HeldCartStore(await LocalSnapshots.instance());

  Future<bool> save(PosCartState cart) => _cache.write(key, encode(cart));

  /// السلة المحفوظة، أو null لو مفيش، أو لو المحفوظ اتلف (شكل قديم/ناقص).
  Future<PosCartState?> load() async {
    final StoredSnapshot? stored = await _cache.read(key);
    final Object? value = stored?.value;
    if (value is! Map) return null;
    try {
      return decode(value.cast<String, dynamic>());
    } on Object {
      // محفوظ مش مفهوم: نسيب الشاشة تفتح فاضية بدل ما ترمي.
      await _cache.clear(key);
      return null;
    }
  }

  Future<void> clear() => _cache.clear(key);

  /// شكل الحفظ: نفس أسماء الحقول اللي الشاشة بتستخدمها، عشان اللي يتقرا
  /// يرجع زي ما كان بالحرف (سعر البند، الوحدة، المتاح، العميل، الخصم).
  ///
  /// DraftCartStore بيستخدم نفس encode/decode للسلة اللي لسه شغال
  /// عليها، فأي حقل بيتحفظ في التعليق بيتحفظ في الاستعادة التلقائية كمان.
  static Map<String, dynamic> encode(PosCartState cart) => <String, dynamic>{
        'lines': <Map<String, dynamic>>[
          for (final PosCartLine line in cart.lines)
            <String, dynamic>{
              'product_id': line.productId,
              'product_name': line.productName,
              'unit_id': line.unitId,
              'unit_name': line.unitName,
              'quantity': line.quantity,
              'unit_price': line.unitPrice,
              'min_price': line.minPrice,
              'max_price': line.maxPrice,
              // الأرضية بتتحفظ مع السلة المعلّقة، وإلا استعادتها ترجّع
              // سطور بلا تكلفة والمنع يسقط.
              'unit_cost': line.unitCost,
              'catalogue_price': line.cataloguePrice,
              'available_stock': line.availableStock,
              'conversion_factor': line.conversionFactor,
            },
        ],
        'customer': cart.customer == null
            ? null
            : <String, dynamic>{
                'id': cart.customer!.id,
                'name': cart.customer!.name,
                'phone': cart.customer!.phone,
                'balance': cart.customer!.balance,
              },
        'discount': cart.discount,
      };

  static PosCartState decode(Map<String, dynamic> j) {
    final List<PosCartLine> lines = <PosCartLine>[
      for (final Object? raw in (j['lines'] as List<dynamic>? ?? const <Object?>[]))
        if (raw is Map)
          PosCartLine(
            productId: raw['product_id'] as String,
            productName: raw['product_name'] as String,
            unitId: raw['unit_id'] as String,
            unitName: raw['unit_name'] as String? ?? 'قطعة',
            quantity: (raw['quantity'] as num).toDouble(),
            unitPrice: (raw['unit_price'] as num).toDouble(),
            minPrice: (raw['min_price'] as num?)?.toDouble(),
            maxPrice: (raw['max_price'] as num?)?.toDouble(),
            unitCost: (raw['unit_cost'] as num?)?.toDouble(),
            cataloguePrice: (raw['catalogue_price'] as num?)?.toDouble(),
            availableStock: (raw['available_stock'] as num?)?.toDouble(),
            conversionFactor:
                (raw['conversion_factor'] as num?)?.toDouble() ?? 1,
          ),
    ];

    final Object? customer = j['customer'];
    return PosCartState(
      lines: lines,
      customer: customer is Map
          ? PosCustomer.fromJson(customer.cast<String, dynamic>())
          : null,
      discount: (j['discount'] as num?)?.toDouble() ?? 0,
    );
  }
}
