// lib/features/pos/presentation/widgets/pos_shift_bar.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_font_size.dart';
import '../../../shifts/domain/shift_models.dart';
import '../../../shifts/presentation/shift_providers.dart';
import '../../../shifts/presentation/shift_sheets.dart';

/// شريط حالة الوردية في شاشة البيع.
///
/// قبل كده المندوب كان بيكتشف إن الوردية مقفولة في آخر خطوة: يدوس «دفع» ويختار
/// كاش، وبعدين الشاشة تقوله افتح وردية. الشريط ده بيقول الحالة **قبل** ما
/// يبدأ، وزرار الدفع نفسه بيتقفل لو مفيش وردية مفتوحة.
///
/// المبلغ اللي بيتعرض هو اللي الوردية فاتحة بيه (أو المتوقع في الدرج لو
/// السيرفر رجّعه) — مش رقم محسوب هنا.
class PosShiftBar extends ConsumerWidget {
  const PosShiftBar({super.key, required this.companyId});

  final String companyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<dynamic> async =
        ref.watch(currentShiftProvider(companyId));

    return async.when(
      loading: () => const SizedBox.shrink(),
      error: (Object e, StackTrace _) => const SizedBox.shrink(),
      data: (dynamic result) {
        final Shift? shift = result?.data as Shift?;
        if (shift != null) {
          final double amount =
              shift.expectedClosingBalance ?? shift.openingFloat;
          return Container(
            width: double.infinity,
            color: AppColors.brandTint,
            padding: const EdgeInsets.fromLTRB(14, 7, 14, 7),
            child: Row(
              children: <Widget>[
                const Icon(Icons.lock_open,
                    size: 16, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'وردية مفتوحة · ${_money(amount)} ج.م',
                    style: const TextStyle(
                        fontSize: AppFontSize.s12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary),
                  ),
                ),
                TextButton(
                  onPressed: () => _open(context, ref),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 30),
                  ),
                  child: const Text('التفاصيل',
                      style: TextStyle(fontSize: AppFontSize.s12)),
                ),
              ],
            ),
          );
        }
        return Container(
          width: double.infinity,
          color: AppColors.warningSurface,
          padding: const EdgeInsets.fromLTRB(14, 7, 10, 7),
          child: Row(
            children: <Widget>[
              const Icon(Icons.lock_outline,
                  size: 16, color: AppColors.warningStrong),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'مفيش وردية مفتوحة — الدفع النقدي مقفول',
                  style: TextStyle(
                      fontSize: AppFontSize.s12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.warningStrong),
                ),
              ),
              TextButton(
                onPressed: () => _open(context, ref),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 30),
                ),
                child: const Text('افتح وردية',
                    style: TextStyle(
                        fontSize: AppFontSize.s12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.warningStrong)),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    await ensureShiftOpen(context, companyId: companyId);
    ref.invalidate(currentShiftProvider(companyId));
  }

  static String _money(double v) =>
      v.toStringAsFixed(2).replaceAllMapped(
          RegExp(r'(\d)(?=(\d{3})+\.)'), (Match m) => '${m[1]},');
}
