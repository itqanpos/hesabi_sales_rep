// معاينة بطاقة العميل من التطبيق نفسه (مش موك أب):
//   CUSTOMER_PROFILE_GOLDENS=1 flutter test test/manual/customer_profile_render_manual.dart --update-goldens
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:hesabi_sales_rep/core/theme/app_theme.dart';
import 'package:hesabi_sales_rep/features/customers/data/customers_repository.dart';
import 'package:hesabi_sales_rep/features/customers/domain/customer_models.dart';
import 'package:hesabi_sales_rep/features/customers/presentation/pages/customer_profile_page.dart';

class _FakeRepo extends CustomersRepository {
  final CustomerLocation location;
  _FakeRepo(this.location)
      : super(SupabaseClient(
          'http://localhost',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ));

  @override
  Future<CustomerLocation> getCustomerLocation({
    required String companyId,
    required String customerId,
  }) async =>
      location;
}

Position _pos(double lat, double lng) => Position(
      latitude: lat,
      longitude: lng,
      timestamp: DateTime(2026, 12, 22, 10, 12),
      accuracy: 8,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );

Future<void> _fonts() async {
  for (final String family in <String>['Cairo', 'Roboto']) {
    final FontLoader loader = FontLoader(family);
    for (final String p in <String>[
      'assets/fonts/Cairo-Regular.ttf',
      'assets/fonts/Cairo-Bold.ttf',
    ]) {
      final File f = File(p);
      if (!f.existsSync()) continue;
      loader.addFont(f.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)));
    }
    await loader.load();
  }
  final File icons = File(
      '/home/sandbox/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final FontLoader mi = FontLoader('MaterialIcons');
    mi.addFont(icons.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)));
    await mi.load();
  }
}

Future<void> _pump(
  WidgetTester tester, {
  required CustomerLocation location,
  Position? position,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      locale: const Locale('ar', 'EG'),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: CustomerProfilePage(
          companyId: 'co-1',
          customerId: 'c-1',
          customerName: 'سوبر ماركت الأمانة',
          customerPhone: '01001234567',
          customerBalance: 1240.5,
          repository: _FakeRepo(location),
          positionReader: () async => position,
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

void main() {
  final bool enabled = Platform.environment['CUSTOMER_PROFILE_GOLDENS'] == '1';

  setUpAll(() async {
    await initializeDateFormatting('ar_EG', null);
    await _fonts();
  });

  testWidgets('بعنوان وإحداثيات ومسافة', (WidgetTester tester) async {
    if (!enabled) return;
    await _pump(
      tester,
      location: const CustomerLocation(
        address: 'شارع الجيش، أمام مسجد النصر، المنصورة، الدقهلية',
        latitude: 31.0409,
        longitude: 31.3785,
      ),
      // موقع المندوب على بعد ~١٫٤ كم من العميل
      position: _pos(31.0539, 31.3767),
    );
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/customer_profile_390_map.png'));
  });

  testWidgets('بعنوان من غير إحداثيات — الزرار بيختفي', (WidgetTester tester) async {
    if (!enabled) return;
    await _pump(
      tester,
      location: const CustomerLocation(
        address: 'شارع الجيش، أمام مسجد النصر، المنصورة، الدقهلية',
      ),
      position: _pos(31.0539, 31.3767),
    );
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/customer_profile_390_no_coords.png'));
  });

  testWidgets('من غير عنوان ولا إحداثيات', (WidgetTester tester) async {
    if (!enabled) return;
    await _pump(tester, location: const CustomerLocation());
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/customer_profile_390_empty.png'));
  });
}
