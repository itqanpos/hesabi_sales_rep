import 'dart:async';

import 'package:flutter/services.dart';

import '../../domain/barcode_input.dart' show kMinBarcodeDigits;

/// بيمسك مسحة الباركود من فوق الشاشة كلها، مهما كان التركيز فين.
///
/// ليه محتاجينه: التركيز بعد إضافة صنف بيروح لخانة الكمية (طلب محمد)، فالقارئ
/// بيبعت الأرقام للخانة المركزة — أي خانة. حماية جوه الخانة لوحدها بترجّع
/// القيمة بعد ما الأرقام دخلت، وباقي المسحة بيتسرّب (QA على بناء 544: كمية 41
/// وإجمالي 1312 من مسحة واحدة).
///
/// الالتقاط من فوق بيعرف إن مسحة شغالة من سرعة الحروف: الماسح بيبعت الحرف في
/// أقل من ~45ms من اللي قبله، والإنسان مستحيل يكتب بالسرعة دي. أول ما يتعرف
/// مسحة، [onBurstChanged] بتتنادى بـ`true` فالخانات ترفض أي إدخال، والأرقام
/// بتتلمّ هنا. Enter أو سكون ~140ms بينهي المسحة، وبعدها [onBarcode] بتتنادى
/// بالكود كامل.
class ScannerBurstCapture {
  ScannerBurstCapture({
    required this.onBarcode,
    this.onBurstChanged,
    this.isPaused,
    this.minDigits = kMinBarcodeDigits,
    this.gap = const Duration(milliseconds: 45),
    this.idle = const Duration(milliseconds: 140),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  /// المسحة كاملة (أرقام بس) لما تخلص.
  final ValueChanged<String> onBarcode;

  /// مسحة شغالة دلوقتي (`true`) أو خلصت (`false`).
  final ValueChanged<bool>? onBurstChanged;

  /// `true` معناها إن فيه شاشة فوق (شيت الدفع) بتاخد المسحة لوحدها.
  final bool Function()? isPaused;

  final int minDigits;

  /// أقصى فرق بين حرفين يبقوا مسحة واحدة.
  final Duration gap;

  /// سكون بعد آخر حرف يعتبر المسحة خلصت.
  final Duration idle;

  /// الساعة: بتتستبدل في الاختبارات عشان نتحكم في سرعة الحروف.
  final DateTime Function() _clock;

  final StringBuffer _digits = StringBuffer();
  DateTime? _lastAt;
  Timer? _idleTimer;
  bool _burst = false;
  bool _attached = false;

  bool get isBursting => _burst;

  void attach() {
    if (_attached) return;
    _attached = true;
    HardwareKeyboard.instance.addHandler(_handleKey);
  }

  void detach() {
    if (!_attached) return;
    _attached = false;
    _idleTimer?.cancel();
    _reset();
    HardwareKeyboard.instance.removeHandler(_handleKey);
  }

  void _reset() {
    _digits.clear();
    _lastAt = null;
    if (_burst) {
      _burst = false;
      onBurstChanged?.call(false);
    }
  }

  /// `true` معناها الحدث اتحسب جزء من مسحة، فمش لازم يوصل للخانة المركزة.
  bool _handleKey(KeyEvent event) {
    if (isPaused?.call() ?? false) return false;
    if (event is KeyUpEvent || event is KeyRepeatEvent) return _burst;
    if (event is! KeyDownEvent) return false;

    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      if (!_burst) return false;
      // Enter آخر المسحة: بنسلّم على طول بدل ما نستنى السكون.
      _finish();
      return true;
    }

    final String? character = event.character;
    if (character == null || character.length != 1) return _burst;
    final int rune = character.runes.first;
    if (rune < 0x30 || rune > 0x39) return _burst;

    final DateTime now = _clock();
    final DateTime? last = _lastAt;
    final bool fast = last != null && now.difference(last) <= gap;

    if (!fast && !_burst) {
      // حرف لوحده أو بعد سكون: مش مسحة، بنبدأ العدّ من جديد.
      _digits.clear();
    }
    _digits.write(character);
    _lastAt = now;

    if (!_burst && fast) {
      _burst = true;
      onBurstChanged?.call(true);
    }

    _idleTimer?.cancel();
    _idleTimer = Timer(idle, _finish);

    return _burst;
  }

  void _finish() {
    _idleTimer?.cancel();
    final String code = _digits.toString();
    final bool wasBurst = _burst;
    _digits.clear();
    _lastAt = null;
    _burst = false;
    if (wasBurst) onBurstChanged?.call(false);
    if (code.length >= minDigits) onBarcode(code);
  }
}
