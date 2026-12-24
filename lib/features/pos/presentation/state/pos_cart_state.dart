import 'package:flutter/foundation.dart';

import '../../domain/pos_models.dart';

/// لقطة ثابتة من حالة السلة.
@immutable
class PosCartState {
  final List<PosCartLine> lines;
  final PosCustomer? customer;
  final double discount;

  const PosCartState({
    this.lines = const <PosCartLine>[],
    this.customer,
    this.discount = 0,
  });

  bool get isEmpty => lines.isEmpty;
  bool get isNotEmpty => lines.isNotEmpty;
  int get lineCount => lines.length;
  bool get hasCustomer => customer != null;
  double get customerBalance => customer?.balance ?? 0;

  double get subtotal =>
      lines.fold(0.0, (s, l) => s + l.lineTotal);

  double get total {
    final t = subtotal - discount;
    return t < 0 ? 0 : t;
  }

  PosCartState copyWith({
    List<PosCartLine>? lines,
    PosCustomer? customer,
    bool clearCustomer = false,
    double? discount,
  }) {
    return PosCartState(
      lines: lines ?? this.lines,
      customer: clearCustomer ? null : (customer ?? this.customer),
      discount: discount ?? this.discount,
    );
  }
}

/// متحكم السلة — يعتمد على ValueNotifier (بدون Riverpod).
class PosCartController extends ValueNotifier<PosCartState> {
  PosCartController({double maxDiscountPercent = _defaultMaxDiscountPercent})
      : _maxDiscountPercent = maxDiscountPercent,
        super(const PosCartState());

  /// السقف الاحتياطي لو إعدادات الشركة ماوصلتش.
  static const double _defaultMaxDiscountPercent = 50;

  double _maxDiscountPercent;

  PosCartState get state => value;

  /// يضيف خط. يعيد `true` إذا كان دمجاً (المنتج موجود بنفس الوحدة).
  bool addLine({
    required String productId,
    required String productName,
    required String unitId,
    required String unitName,
    required double quantity,
    required double unitPrice,
    double? minPrice,
    double? maxPrice,
    double? unitCost,
    double? cataloguePrice,
    double? availableStock,
    double conversionFactor = 1,
  }) {
    if (quantity <= 0) return false;
    // المقارنة بالوحدة الأساسية: الكمية بالوحدة المختارة، والمتاح بالقطعة.
    if (availableStock != null &&
        (quantity * (conversionFactor <= 0 ? 1 : conversionFactor)) >
            availableStock) {
      return false;
    }

    final key = '$productId::$unitId';
    final next = <PosCartLine>[];
    bool merged = false;

    for (final line in value.lines) {
      if (line.key != key) {
        next.add(line);
        continue;
      }
      final double mergedQty = line.quantity + quantity;
      if (availableStock != null &&
          line.baseQuantityOf(mergedQty) > availableStock) {
        return false;
      }
      next.add(line.copyWith(quantity: mergedQty));
      merged = true;
    }

    if (!merged) {
      next.add(PosCartLine(
        productId: productId,
        productName: productName,
        unitId: unitId,
        unitName: unitName,
        quantity: quantity,
        unitPrice: unitPrice,
        minPrice: minPrice,
        maxPrice: maxPrice,
        unitCost: unitCost,
        cataloguePrice: cataloguePrice,
        availableStock: availableStock,
        conversionFactor: conversionFactor,
      ));
    }

    value = value.copyWith(lines: next);
    return merged;
  }

  /// بيرجّع `false` لما الكمية تعدّي المتاح، عشان الخانة ترجّع الرقم القديم
  /// وتقول للمستخدم المتاح كام.
  bool updateQuantity(int index, double quantity) {
    if (index < 0 || index >= value.lines.length) return false;
    final next = List<PosCartLine>.from(value.lines);
    if (quantity <= 0) {
      next.removeAt(index);
      value = value.copyWith(lines: next);
      return true;
    }
    final PosCartLine line = next[index];
    final double? max = line.maxQuantity;
    if (max != null && quantity > max) return false;
    next[index] = line.copyWith(quantity: quantity);
    value = value.copyWith(lines: next);
    return true;
  }

  void updatePrice(int index, double price) {
    if (index < 0 || index >= value.lines.length || price < 0) return;
    final next = List<PosCartLine>.from(value.lines);
    next[index] = next[index].copyWith(unitPrice: price);
    value = value.copyWith(lines: next);
  }

  void removeLine(int index) {
    if (index < 0 || index >= value.lines.length) return;
    final next = List<PosCartLine>.from(value.lines)..removeAt(index);
    value = value.copyWith(lines: next);
  }

  void setCustomer(PosCustomer? customer) {
    value = customer == null
        ? value.copyWith(clearCustomer: true)
        : value.copyWith(customer: customer);
  }

  /// بيحدّث «المتاح» على سطور السلة من كتالوج جديد من غير ما يلمس الكميات
  /// والأسعار.
  ///
  /// الكتالوج بيتقرا تاني لما حركة مخزون تحصل (فاتورة من جهاز تاني، تسليم
  /// عهدة، مرتجع)، والسطور اللي في السلة لازم تاخد الرقم الجديد — وإلا المندوب
  /// يفضل شايف المتاح القديم ويقدر يبيع أكتر من اللي في عهدته فعلاً.
  ///
  /// السطر اللي صنفه مابقاش في الكتالوج بياخد صفر، مش يسيب الرقم القديم.
  void refreshAvailability(Map<String, double> stockByProductId) {
    bool changed = false;
    final List<PosCartLine> next = <PosCartLine>[];
    for (final PosCartLine line in value.lines) {
      final double nextStock = stockByProductId[line.productId] ?? 0;
      if (nextStock == line.availableStock) {
        next.add(line);
        continue;
      }
      changed = true;
      next.add(line.copyWith(availableStock: nextStock));
    }
    if (changed) value = value.copyWith(lines: next);
  }

  /// أقصى نسبة خصم مسموحة — بتيجي من `company_settings.max_discount_percent`.
  double get maxDiscountPercent => _maxDiscountPercent;

  /// بيتنادى بعد ما إعدادات الشركة تتحمّل. القيمة محصورة 0..100.
  set maxDiscountPercent(double percent) {
    final double safe =
        percent.isNaN || percent.isInfinite ? _defaultMaxDiscountPercent : percent;
    _maxDiscountPercent = safe.clamp(0.0, 100.0);
  }

  /// أقصى خصم مسموح على السلة الحالية.
  double get discountCap => value.subtotal * (_maxDiscountPercent / 100);

  /// بيحط الخصم ويرجّع اللي اتطبّق فعلاً.
  ///
  /// لو المطلوب أكبر من السقف بيرجع السقف — والواجهة لازم تقول للكاشير إن
  /// الخصم اتقص، مش تبهبدل الرقم في الخانة بصمت.
  double setDiscount(double discount) {
    final double max = discountCap;
    final double applied =
        discount < 0 ? 0 : (discount > max ? max : discount);
    value = value.copyWith(discount: applied);
    return applied;
  }

  void clear() => value = const PosCartState();

  void restore(PosCartState snapshot) => value = snapshot;
}
