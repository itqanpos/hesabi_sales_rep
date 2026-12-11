// test/shift_open_offline_test.dart
//
// من غير وردية مفتوحة، مفيش بيع. فلازم الوردية تتفتح والنت قاطع: بتتكتب على
// الجهاز وبتروح للسيرفر في الطابور، والبيع بيمشي وراها. والوردية اللي لسه
// على الجهاز ما تتقفلش، لأن السيرفر ماشفهاش.

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hesabi_sales_rep/core/local/snapshot_cache.dart';
import 'package:hesabi_sales_rep/core/local/snapshot_keys.dart';
import 'package:hesabi_sales_rep/core/network/offline_queue.dart';
import 'package:hesabi_sales_rep/core/network/operation_queue.dart';
import 'package:hesabi_sales_rep/core/network/pending_operation.dart';
import 'package:hesabi_sales_rep/features/shifts/data/shifts_repository.dart';
import 'package:hesabi_sales_rep/features/shifts/domain/shift_models.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// عميل كل طلباته بتفشل فشل شبكة — زي ما بيحصل والنت قاطع بالظبط.
SupabaseClient _offlineClient() => SupabaseClient(
      'http://localhost',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((http.Request request) async {
        throw http.ClientException('offline', request.url);
      }),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late OperationQueue queue;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    LocalSnapshots.reset(SnapshotCache(prefs));
    queue = OperationQueue(prefs);
    await queue.load();
    OfflineQueue.reset(queue);
  });

  test('الوردية بتتفتح على الجهاز وبتتحفظ في الطابور', () async {
    final SnapshotCache cache = await LocalSnapshots.instance();
    // الجهاز عارف عضوية المندوب من آخر مرة كان فيها نت.
    await cache.write('shift.member.company-1.user-1', 'member-1');

    final Shift shift = await ShiftsRepository(_offlineClient()).openShift(
      companyId: 'company-1',
      userId: 'user-1',
      openingFloat: 500,
    );

    expect(shift.isOpen, isTrue);
    expect(shift.id.startsWith(ShiftsRepository.localShiftIdPrefix), isTrue);
    expect(shift.openingFloat, 500);
    expect(shift.cashierId, 'member-1');

    final List<PendingOperation> queued = queue.all();
    expect(queued, hasLength(1));
    expect(queued.single.type, PendingOperationType.shiftOpen);
    expect(queued.single.companyId, 'company-1');
    expect(queued.single.payload['user_id'], 'user-1');
    expect(queued.single.payload['cashier_id'], 'member-1');
    expect(queued.single.payload['opening_float'], 500);
    // مفتاح التكرار: السيرفر بيرفض نفس الطلب مرتين بدل ما يفتح وردية تانية.
    expect(queued.single.payload['client_uuid'], queued.single.clientUuid);

    final CachedResult<Shift?> read = await ShiftsRepository(_offlineClient())
        .currentOpenShift(companyId: 'company-1', userId: 'user-1');
    expect(read.data?.id, shift.id);
    expect(read.fromCache, isTrue);
    expect(
      await cache.savedAt(SnapshotKeys.openShift('company-1', 'user-1')),
      isNotNull,
    );
  });

  test('الوردية اللي لسه على الجهاز ما تتقفلش', () async {
    final SnapshotCache cache = await LocalSnapshots.instance();
    await cache.write('shift.member.company-1.user-1', 'member-1');

    final Shift shift = await ShiftsRepository(_offlineClient()).openShift(
      companyId: 'company-1',
      userId: 'user-1',
      openingFloat: 0,
    );

    expect(
      () => ShiftsRepository(_offlineClient()).closeShift(
        shiftId: shift.id,
        countedCash: 100,
      ),
      throwsA(isA<ShiftsException>()),
    );
  });

  test('من غير عضوية معروفة على الجهاز، الوردية ما بتتفتحش بالغلط', () async {
    expect(
      () => ShiftsRepository(_offlineClient()).openShift(
        companyId: 'company-1',
        userId: 'user-1',
        openingFloat: 100,
      ),
      throwsA(isA<ShiftsException>()),
    );
    expect(queue.all(), isEmpty);
  });
}
