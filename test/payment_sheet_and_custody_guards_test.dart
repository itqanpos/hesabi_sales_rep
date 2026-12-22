// test/payment_sheet_and_custody_guards_test.dart
//
// تلات باجات من تيست طارق على build 597:
// ١) «حفظ الدفعة» مبيعملش أي حاجة — الـSnackBar كان بيتحط تحت المودال،
//    فالخطأ كان بيتقال ومحدش شايفه. التست بيتأكد إن الخطأ بيظهر جوه الشيت.
// ٢) رصيد بالسالب (العميل له فلوس) كان بيترفض بكل مبلغ برسالة مضلّلة.
// ٣) «عهدتي» كانت بتعرض مخزون الفرع كأنه عهدة المندوب.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi_sales_rep/core/errors/user_message.dart';
import 'package:hesabi_sales_rep/core/local/snapshot_cache.dart';
import 'package:hesabi_sales_rep/features/collections/data/collections_repository.dart';
import 'package:hesabi_sales_rep/features/collections/domain/collection_models.dart';
import 'package:hesabi_sales_rep/features/collections/presentation/widgets/new_payment_sheet.dart';
import 'package:hesabi_sales_rep/features/custody/domain/entities/custody_dashboard.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeRepo extends CollectionsRepository {
  _FakeRepo(this.customers) : super(_client());

  final List<CollectionCustomer> customers;
  int paymentCalls = 0;

  @override
  Future<List<CollectionCustomer>> searchCustomers({
    required String companyId,
    String query = '',
  }) async =>
      customers;

  @override
  Future<PaymentCreationResult> createPayment({
    required String companyId,
    required String customerId,
    required double amount,
    required String method,
    String? reference,
    String? notes,
    DateTime? paidAt,
    String? shiftId,
    String? clientUuid,
  }) async {
    paymentCalls++;
    return const PaymentCreationResult(isPending: false);
  }
}

SupabaseClient _client() => SupabaseClient(
      'http://localhost',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );

CustodyDashboard _dash({
  required String repType,
  String? treasuryId,
  String? warehouseId,
}) =>
    CustodyDashboard(
      salesRepId: 'r1',
      companyId: 'c1',
      repType: repType,
      treasuryId: treasuryId,
      warehouseId: warehouseId,
      cashBalance: 0,
      totalStockQty: 600850,
      distinctProducts: 334,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    LocalSnapshots.reset(SnapshotCache(prefs));
  });

  test('الرصيد بالسالب بيتقال بالكلام: «له» مش «-»', () {
    expect(balanceLabel(270), contains('270.00'));
    expect(balanceLabel(-270), 'له ${balanceLabel(270)}');
    expect(balanceLabel(-270), isNot(contains('-')));
    expect(balanceLabel(0), 'مسدد');
  });

  test('رسالة CUSTODY_NOT_ACTIVE مابتدلّش على شاشة مفيهاش تفعيل', () {
    final String msg = knownErrorMessage(
      'CUSTODY_NOT_ACTIVE: مخزن المندوب مش مخزن عهدة — فعّل العهدة من شاشة العهدة.',
    )!;
    expect(msg, contains('كلّم الإدارة'));
    expect(msg, isNot(contains('شاشة العهدة')));
  });

  test('العهدة ماتبقاش قابلة للقراءة إلا لو المندوب نوعه custody وله مخزن', () {
    expect(
      _dash(repType: 'custody', treasuryId: 't1', warehouseId: 'w1')
          .hasUsableCustody,
      isTrue,
    );
    // النوع مش custody: مفيش عهدة أصلًا.
    expect(
      _dash(repType: 'no_custody', treasuryId: 't1', warehouseId: 'w1')
          .hasUsableCustody,
      isFalse,
    );
    // مفيش مخزن عهدة: مفيش بضاعة تتقرا.
    expect(
      _dash(repType: 'custody', treasuryId: 't1').hasUsableCustody,
      isFalse,
    );
  });

  testWidgets('«حفظ الدفعة» على عميل له رصيد: رسالة ظاهرة جوه الشيت، ومفيش طلب',
      (WidgetTester tester) async {
    final _FakeRepo repo = _FakeRepo(<CollectionCustomer>[
      const CollectionCustomer(
        id: 'cu1',
        name: 'سوبر ماركت الأمانة',
        phone: '01000000000',
        balance: -270,
      ),
    ]);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NewPaymentSheet(companyId: 'c1', repo: repo),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // اختيار العميل
    await tester.tap(find.text('سوبر ماركت الأمانة'));
    await tester.pump();

    // كتابة مبلغ والضغط على الحفظ
    await tester.enterText(find.byType(TextField).first, '100');
    await tester.pump();
    await tester.tap(find.text('حفظ الدفعة'));
    await tester.pump();

    expect(
      find.textContaining('مفيش مديونية'),
      findsOneWidget,
      reason: 'الخطأ لازم يبان جوه الشيت، مش SnackBar تحت المودال',
    );
    expect(repo.paymentCalls, 0, reason: 'مفيش طلب يطلع لعميل له رصيد');
  });
}
