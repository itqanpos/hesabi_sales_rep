// lib/features/pos/presentation/widgets/pos_section_label.dart

import 'package:flutter/material.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';

/// عنوان قسم في شاشة البيع: خط رفيع، نص، وأيقونة.
///
/// اتنقل من `pos_page.dart` عشان قسم «أصناف عهدتك» / «أصناف المخزن» يترندر
/// لوحده بنفس الشكل اللي الشاشة بتعرضه.
class PosSectionLabel extends StatelessWidget {
  const PosSectionLabel({
    super.key,
    required this.text,
    required this.icon,
    this.accent = false,
  });

  final String text;
  final IconData icon;

  /// true للأقسام اللي عليها التركيز (نتائج البحث / الأصناف).
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final Color color = accent ? AppColors.primary : AppColors.textSecondary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 2),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Container(
              height: 1.5,
              color: color.withOpacity(0.4),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            text,
            style: TextStyle(
              fontSize: AppFontSize.s11,
              fontWeight: FontWeight.w800,
              color: color,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(width: 6),
          Icon(icon, size: 14, color: color),
        ],
      ),
    );
  }
}

