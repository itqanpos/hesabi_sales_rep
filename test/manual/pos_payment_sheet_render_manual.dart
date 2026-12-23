// Manual render harness — NOT *_test.dart, so CI never runs it.
//
//   flutter test --no-pub --update-goldens test/manual/pos_payment_sheet_render_manual.dart
//
// شيت الدفع بعد اعتماد محمد (٢٣ ديسمبر): خلفية بيضا، التركواز في مربع
// الإجماليات بس، والباقي رمادي محايد. البيانات مصنوعة، مفيش أي رقم من الإنتاج.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:hesabi_sales_rep/core/theme/app_theme.dart';
import 'package:hesabi_sales_rep/features/pos/data/pos_repository.dart';
import 'package:hesabi_sales_rep/features/pos/domain/pos_models.dart';
import 'package:hesabi_sales_rep/features/pos/presentation/state/pos_cart_state.dart';
import 'package:hesabi_sales_rep/features/pos/presentation/widgets/pos_payment_sheet.dart';

Future<void> _loadFonts() async {
  // Cairo تحت اسم العائلة الافتراضي كمان — وإلا العربي بيطلع مربعات.
  for (final String family in <String>['Cairo', 'Roboto']) {
    final FontLoader loader = FontLoader(family);
    for (final String path in <String>[
      'assets/fonts/Cairo-Regular.ttf',
      'assets/fonts/Cairo-Bold.ttf',
    ]) {
      final File file = File(path);
      if (!file.existsSync()) continue;
      loader.addFont(
        file.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
      );
    }
    await loader.load();
  }

  final String home = Platform.environment['HOME'] ?? '/home/sandbox';
  final File icons = File(
    '$home/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final FontLoader materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(
      icons.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
    await materialIcons.load();
  }
}

PosCartLine _line(String id, String name, double qty, double price) =>
    PosCartLine(
      productId: id,
      productName: name,
      unitId: 'u1',
      unitName: 'كرتونة',
      quantity: qty,
      unitPrice: price,
    );

final PosCartState _cart = PosCartState(
  lines: <PosCartLine>[
    _line('p1', 'أرز بسمتي ٥ كجم', 2, 85),
    _line('p2', 'سمنة بلدي ١ كجم', 1, 75),
  ],
  customer: const PosCustomer(
    id: 'cust-1',
    name: 'أحمد محمود السيد',
    balance: 120,
  ),
);

void main() {
  setUpAll(_loadFonts);

  testWidgets('شيت الدفع — ٣٩٠×٨٤٤', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light.copyWith(
          textTheme: AppTheme.light.textTheme.apply(fontFamily: 'Cairo'),
          primaryTextTheme:
              AppTheme.light.primaryTextTheme.apply(fontFamily: 'Cairo'),
        ),
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: const Color(0xFFF7F8FA),
          body: Column(
            children: <Widget>[
              const Spacer(),
              PosPaymentSheet(
                companyId: 'co-1',
                cart: _cart,
                repo: PosRepository(SupabaseClient(
                  'https://example.supabase.co',
                  'test-anon-key',
                  authOptions:
                      const AuthClientOptions(autoRefreshToken: false),
                )),
              ),
            ],
          ),
        ),
      ),
    );
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // دفع جزئي زي الصورة المعتمدة: ٣٠٠ من ٣٦٥.
    await tester.enterText(find.byType(TextField).first, '300.00');
    await tester.pump(const Duration(milliseconds: 100));
    while (tester.takeException() != null) {}

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pos_payment_sheet_390.png'),
    );
  });
}
