// lib/core/session/rep_context.dart

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../local/snapshot_cache.dart';
import '../telemetry/telemetry.dart';

/// الشركة والفرع اللي التطبيق شغال عليهم للمستخدم الحالي.
///
/// الشاشات كانت بتاخدهم من `state.extra` وقت التنقّل بس، فأي reload أو لينك
/// مباشر أو رجوع بـback كان بيفقدهم ويطلع «خطأ في البيانات». ده بيستنتجهم من
/// الجلسة نفسها (نفس مصدر شاشة الرئيسية)، فالراوت بيفضل شغال في كل الحالات.
class RepContext {
  const RepContext({
    required this.companyId,
    this.branchId,
    this.salesRepId,
    this.role,
  });

  final String companyId;
  final String? branchId;
  final String? salesRepId;
  final String? role;
}

/// الشركة والمندوب بيتحسبوا مرة واحدة ويفضلوا محفوظين. من غير اللي تحت،
/// الخروج والدخول بحساب تاني بيسيب نفس اللقطة: الشاشات تفضل تنادي
/// `sales_rep_id` بتاع الحساب اللي قبله، والقاعدة ترفضها («الوصول لمبيعات
/// المندوب ده مش مسموح لحسابك») — وقبل حراس 106 كانت بترجّع مبيعات مندوب
/// تاني من غير ما حد ياخد باله. `autoDispose` + إلغاء التخزين مع أي تغيير في
/// حالة الدخول بيضمنوا إن اللقطة بتتحسب للحساب اللي فاتح دلوقتي.
final repContextProvider = FutureProvider.autoDispose<RepContext?>((ref) async {
  final client = Supabase.instance.client;
  final user = client.auth.currentUser;
  final String? snapshotUserId = user?.id;

  // `onAuthStateChange` بيسلّم حالة الجلسة الحالية لكل مستمع جديد كأول حدث
  // (`initialSession`)، فالإلغاء على كل حدث كان بيولّع حلقة مقفولة: بناء ←
  // اشتراك ← initialSession ← invalidateSelf ← بناء… والشبكة بتكرر نفس الطلب
  // والشاشة تلف على الفاضي. بنلغي بس لما صاحب الجلسة نفسه يتغير: الخروج
  // (المستخدم بيبقى null) أو الدخول بحساب تاني. تجديد التوكن مش تغيير مستخدم.
  var disposed = false;
  final StreamSubscription<AuthState> authSub =
      client.auth.onAuthStateChange.listen((state) {
    if (disposed) return;
    if (state.session?.user.id != snapshotUserId) {
      ref.invalidateSelf();
    }
  });
  ref.onDispose(() {
    disposed = true;
    authSub.cancel();
  });

  if (user == null) return null;

  // العضوية وسجل المندوب بيتقرأوا من نسخة الجهاز لو الشبكة قطعت، عشان
  // الشاشات تفتح من غير نت بدل ما الوصول للسيرفر يبقى شرط للفتح.
  final SnapshotCache cache = await LocalSnapshots.instance();

  final CachedResult<Object?> memberships = await loadJsonCached(
    cache: cache,
    key: 'session.memberships.${user.id}',
    what: 'الشركات',
    fetch: () => client
        .from('company_members')
        .select('company_id, role')
        .eq('user_id', user.id)
        .eq('is_active', true)
        .limit(1),
  );

  final List<dynamic> memberRows = memberships.data as List<dynamic>;
  if (memberRows.isEmpty) return null;
  final Map<String, dynamic> first =
      Map<String, dynamic>.from(memberRows.first as Map);
  final String companyId = first['company_id'] as String;

  final CachedResult<Object?> reps = await loadJsonCached(
    cache: cache,
    key: 'session.rep.${user.id}.$companyId',
    what: 'سجل المندوب',
    fetch: () => client
        .from('sales_reps')
        .select('id, branch_id')
        .eq('company_id', companyId)
        .eq('user_id', user.id)
        .eq('is_active', true)
        .limit(1),
  );

  final List<dynamic> repRows = reps.data as List<dynamic>;
  final String? branchId =
      repRows.isEmpty ? null : repRows.first['branch_id'] as String?;
  final String? salesRepId =
      repRows.isEmpty ? null : repRows.first['id'] as String?;

  return RepContext(
    companyId: companyId,
    branchId: branchId,
    salesRepId: salesRepId,
    role: first['role'] as String?,
  );
});

/// يبني الشاشة بعد ما يجيب الشركة والفرع والمندوب من الجلسة.
///
/// [extra] بيفضل له الأولوية لو الشاشة اتبعتت من تاب أو كارت (فيه بيانات
/// إضافية زي عميل)، ولو مفيش extra (reload أو لينك مباشر) بيستخدم الجلسة.
class RepContextPage extends ConsumerWidget {
  const RepContextPage({super.key, required this.builder, this.extra});

  final Map<String, dynamic>? extra;
  final Widget Function(RepContext ctx, Map<String, dynamic>? extra) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(repContextProvider);
    return async.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
                'تعذّر تحميل بيانات الحساب. جرّب تسجيل الخروج والدخول تاني.\n$e',
                textAlign: TextAlign.center),
          ),
        ),
      ),
      data: (ctx) {
        // الشركة الحالية بتبعت مع أي خطأ أو قياس عشان اللوحة تجمّعهم.
        Telemetry.setCompanyId(ctx?.companyId);
        if (ctx == null) {
          return const Scaffold(
            body: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('الحساب مش مربوط بشركة نشطة.',
                    textAlign: TextAlign.center),
              ),
            ),
          );
        }
        return builder(ctx, extra);
      },
    );
  }
}
