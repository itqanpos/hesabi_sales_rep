// lib/features/pos/presentation/widgets/catalogue_notice_card.dart

import 'package:flutter/material.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';

/// الرسالة اللي بتقعد فوق قسم الأصناف في شاشة البيع.
///
/// تلات حالات مختلفة وكل واحدة ليها تصرّف:
/// - المندوب مالوش عهدة مفعّلة: تحذير أحمر، ومفيش أصناف تتعرض خالص.
/// - عهدته موجودة وفاضية: تحذير أحمر، «كلّم الإدارة».
/// - مفيش كتالوج اتحمّل أصلاً: معلومة رمادية، إعادة التحميل بتحلها.
///
/// اتنقلت من `pos_page.dart` عشان تترندر لوحدها في الـharness وتفضل نفس
/// الشكل اللي الشاشة بتعرضه بالظبط.
class CatalogueNoticeCard extends StatelessWidget {
  const CatalogueNoticeCard({
    super.key,
    required this.text,
    required this.isWarning,
  });

  final String text;

  /// true لما المشكلة في العهدة نفسها، false لما تكون مشكلة تحميل.
  final bool isWarning;

  @override
  Widget build(BuildContext context) {
    final Color color = isWarning ? AppColors.danger : AppColors.textSecondary;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: BoxDecoration(
        color: isWarning ? AppColors.danger.withAlpha(18) : AppColors.bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: isWarning ? AppColors.danger : AppColors.border),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            isWarning ? Icons.inventory_2_outlined : Icons.info_outline,
            color: color,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: AppFontSize.s13,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

