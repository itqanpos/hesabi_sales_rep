// lib/features/pos/domain/amount_input.dart

import 'package:flutter/services.dart';


/// أقصى مبلغ تتقبله خانة الدفع: ٩٬٩٩٩٬٩٩٩٫٩٩.
///
/// الخانة كانت بتقبل أي عدد أرقام، فمسحة باركود أو كتابة سريعة بتتجمع وتطلّع
/// مبلغ مالوش معنى (1234567.0090123). الحد هنا مش سقف بيع — ده حد إدخال.
const int kMaxAmountIntegerDigits = 7;
const int kMaxAmountDecimals = 2;

/// رسالة المسحة: نفس اللي كانت في الـSnackBar، بس بتتعرض جوه الشيت.
const String kBarcodeAsAmountMessage =
    'دي مسحة باركود، مش مبلغ. اقفل الدفع وامسح في شاشة البيع.';

/// رسالة الحد. بتقول سبب الرفض الفعلي: شكل الرقم مش أكبر مبلغ مسموح.
const String kAmountLimitMessage =
    'الخانة بتاخد ٧ أرقام صحيح وعشريتين بالكتير. راجع الرقم.';

/// نتيجة قراءة تعديل واحد على خانة المبلغ.
class AmountInput {
  const AmountInput({
    required this.text,
    required this.amount,
    this.message,
  });

  /// النص اللي هيفضل في الخانة.
  final String text;

  /// المبلغ المفهوم من النص (صفر لو مش رقم).
  final double amount;

  /// رسالة تتعرض تحت الخانة، أو null لو الإدخال سليم.
  final String? message;

  bool get rejected => message != null;
}

final RegExp _shape = RegExp(r'^\d*\.?\d*$');

/// بتقرر مصير تعديل واحد: نقبله، ولا نرجّع النص القديم ونقول السبب.
///
/// دالة نقية عشان تتجرّب من غير ويدجت، والفورماتير تحت بيستخدمها هو نفسه،
/// فالرسالة واللي في الخانة ما يختلفوش أبدًا.
AmountInput readAmountInput({
  required String previous,
  required String next,
  String? restore,
}) {
  // النص اللي بنرجّع له لما نرفض: القيمة اللي كانت في الخانة قبل ما الكاشير
  // يبدأ يعدّل فيها. الرجوع لـ«previous» (التعديل الأخير) كان بيسيب البادئة
  // اللي اتكتبت (1234567) بدل 32.00 — يعني رقم غلط بيبان مقبول.
  final String fallback = restore ?? previous;
  final String trimmed = next.trim();
  if (trimmed.isEmpty) {
    return const AmountInput(text: '', amount: 0);
  }

  // مسحة قارئ باركود: تعديل واحد بيدخّل ٨ أرقام متصلة أو أكتر. الكتابة
  // حرف حرف مش بتوصل للعدد ده في تعديل واحد، فبتروح لقاعدة الحد.
  if (RegExp(r'\d{8,}').hasMatch(_insertedText(previous, next))) {
    return AmountInput(
      text: fallback,
      amount: _amountOf(fallback),
      message: kBarcodeAsAmountMessage,
    );
  }

  if (!_shape.hasMatch(trimmed)) {
    return AmountInput(text: fallback, amount: _amountOf(fallback));
  }

  final List<String> parts = trimmed.split('.');
  if (parts.first.length > kMaxAmountIntegerDigits ||
      (parts.length > 1 && parts[1].length > kMaxAmountDecimals)) {
    return AmountInput(
      text: fallback,
      amount: _amountOf(fallback),
      message: kAmountLimitMessage,
    );
  }

  return AmountInput(text: trimmed, amount: _amountOf(trimmed));
}

double _amountOf(String text) => double.tryParse(text) ?? 0;

/// الجزء اللي اتضاف فعلًا بين النص القديم والجديد.
String _insertedText(String previous, String next) {
  int prefix = 0;
  while (prefix < previous.length &&
      prefix < next.length &&
      previous[prefix] == next[prefix]) {
    prefix++;
  }
  int suffix = 0;
  while (suffix < previous.length - prefix &&
      suffix < next.length - prefix &&
      previous[previous.length - 1 - suffix] == next[next.length - 1 - suffix]) {
    suffix++;
  }
  return next.substring(prefix, next.length - suffix);
}

/// الفورماتير اللي بيتحط على خانة المبلغ.
class AmountInputFormatter extends TextInputFormatter {
  const AmountInputFormatter(this.onMessage, {this.snapshot});

  /// بتتنادى بالرسالة (أو null) مع كل تعديل، عشان الشيت يعرضها تحت الخانة.
  final void Function(String? message) onMessage;

  /// القيمة اللي كانت في الخانة قبل ما التعديل يبدأ — هي اللي بنرجّع لها
  /// لما نرفض.
  final String Function()? snapshot;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final AmountInput read = readAmountInput(
      previous: oldValue.text,
      next: newValue.text,
      restore: snapshot?.call(),
    );
    onMessage(read.message);
    if (read.text == newValue.text) return newValue;
    return TextEditingValue(
      text: read.text,
      selection: TextSelection.collapsed(offset: read.text.length),
    );
  }
}
