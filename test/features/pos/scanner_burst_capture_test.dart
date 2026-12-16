// test/features/pos/scanner_burst_capture_test.dart
//
// QA على بناء 544: المسحة كانت بتقع في الخانة المركزة (كمية، سعر، مبلغ)،
// وحماية جوه الخانة بترجّع القيمة بعد ما الأرقام دخلت — فباقي المسحة بيتسرّب.
// الحل: التقاط من فوق الشاشة كلها بيعرف المسحة من سرعة الحروف.
//
// الاختبارات دي بتثبت الاتنين: مسحة سريعة بتتلمّ ككود كامل، والكتابة العادية
// (بسرعة إنسان) ما بتتحسبش مسحة.

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/features/pos/presentation/widgets/scanner_burst_capture.dart';

const String _code = '6221000100001';

/// ساعة بتتقدم يدويًا، عشان سرعة الحروف تبقى تحت السيطرة.
class _Clock {
  DateTime now = DateTime(2026, 12, 16, 21);
  void tick(int ms) => now = now.add(Duration(milliseconds: ms));
}

LogicalKeyboardKey _keyFor(String digit) => switch (digit) {
      '0' => LogicalKeyboardKey.digit0,
      '1' => LogicalKeyboardKey.digit1,
      '2' => LogicalKeyboardKey.digit2,
      '3' => LogicalKeyboardKey.digit3,
      '4' => LogicalKeyboardKey.digit4,
      '5' => LogicalKeyboardKey.digit5,
      '6' => LogicalKeyboardKey.digit6,
      '7' => LogicalKeyboardKey.digit7,
      '8' => LogicalKeyboardKey.digit8,
      _ => LogicalKeyboardKey.digit9,
    };

Future<void> _type(
  WidgetTester tester,
  _Clock clock, {
  required String text,
  required int gapMs,
}) async {
  for (final String ch in text.split('')) {
    clock.tick(gapMs);
    await tester.sendKeyEvent(_keyFor(ch));
  }
}

void main() {
  testWidgets('مسحة سريعة بتتلم وتتسلّم ككود كامل', (WidgetTester tester) async {
    final _Clock clock = _Clock();
    final List<String> codes = <String>[];
    final List<bool> bursts = <bool>[];

    final ScannerBurstCapture capture = ScannerBurstCapture(
      onBarcode: codes.add,
      onBurstChanged: bursts.add,
      idle: const Duration(milliseconds: 40),
      clock: () => clock.now,
    );
    capture.attach();
    addTearDown(capture.detach);

    await _type(tester, clock, text: _code, gapMs: 8);
    expect(bursts, <bool>[true], reason: 'المسحة اتقريت من سرعة الحروف');

    await tester.pump(const Duration(milliseconds: 60));
    expect(codes, <String>[_code], reason: 'الكود كامل، مش جزء منه');
    expect(bursts, <bool>[true, false]);
  });

  testWidgets('الكتابة العادية ما بتتحسبش مسحة', (WidgetTester tester) async {
    final _Clock clock = _Clock();
    final List<String> codes = <String>[];
    final List<bool> bursts = <bool>[];

    final ScannerBurstCapture capture = ScannerBurstCapture(
      onBarcode: codes.add,
      onBurstChanged: bursts.add,
      idle: const Duration(milliseconds: 40),
      clock: () => clock.now,
    );
    capture.attach();
    addTearDown(capture.detach);

    // الكاشير بيكتب 44 في خانة الكمية: 200ms بين الحرفين.
    await _type(tester, clock, text: '44', gapMs: 200);
    await tester.pump(const Duration(milliseconds: 60));

    expect(bursts, isEmpty);
    expect(codes, isEmpty, reason: 'كتابة إنسان مش مسحة');
  });

  testWidgets('Enter بينهي المسحة على طول', (WidgetTester tester) async {
    final _Clock clock = _Clock();
    final List<String> codes = <String>[];

    final ScannerBurstCapture capture = ScannerBurstCapture(
      onBarcode: codes.add,
      idle: const Duration(seconds: 5),
      clock: () => clock.now,
    );
    capture.attach();
    addTearDown(capture.detach);

    await _type(tester, clock, text: _code, gapMs: 5);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);

    expect(codes, <String>[_code], reason: 'مش مستنيين السكون لما Enter تيجي');
  });

  testWidgets('وهو موقوف (شيت الدفع مفتوح) ما بيمسكش حاجة',
      (WidgetTester tester) async {
    final _Clock clock = _Clock();
    final List<String> codes = <String>[];

    final ScannerBurstCapture capture = ScannerBurstCapture(
      onBarcode: codes.add,
      isPaused: () => true,
      idle: const Duration(milliseconds: 40),
      clock: () => clock.now,
    );
    capture.attach();
    addTearDown(capture.detach);

    await _type(tester, clock, text: _code, gapMs: 5);
    await tester.pump(const Duration(milliseconds: 60));

    expect(codes, isEmpty);
  });
}
