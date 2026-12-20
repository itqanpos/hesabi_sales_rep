// lib/core/ui/screen_header.dart
import 'package:flutter/material.dart';
import 'package:hesabi_sales_rep/core/theme/app_text.dart';

import '../theme/app_colors.dart';

/// إحصائية واحدة في الهيدر (تسمية + قيمة).
class ScreenStat {
  const ScreenStat(this.label, this.value);

  final String label;
  final String value;
}

/// إجراء في قائمة الـ⋮ بتاعة الهيدر.
class ScreenAction {
  const ScreenAction(this.label, this.onTap);

  final String label;
  final VoidCallback onTap;
}

/// الهيدر الموحّد لكل الشاشات: رجوع + العنوان + إجراءات (⋮) بس.
///
/// القاعدة المعتمدة (2026-12-20): مفيش زر إضافة جوّه الهيدر — الإضافة مكانها
/// فوق القايمة في صف الفلتر، عن طريق [AddActionButton].
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({
    super.key,
    required this.title,
    this.stats = const <ScreenStat>[],
    this.actions = const <ScreenAction>[],
    this.badge,
    this.gradient = const <Color>[AppColors.primary, AppColors.primaryDark],
  });

  final String title;
  final List<ScreenStat> stats;
  final List<ScreenAction> actions;

  /// شارة صغيرة جنب العنوان (زي «هذا الشهر» في التقارير).
  final Widget? badge;
  final List<Color> gradient;

  @override
  Widget build(BuildContext context) {
    final double top = MediaQuery.of(context).padding.top;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(6, top + 6, 6, stats.isEmpty ? 8 : 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradient,
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                tooltip: 'رجوع',
              ),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: AppText.s19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (badge != null) badge!,
              if (actions.isNotEmpty)
                PopupMenuButton<int>(
                  icon: const Icon(Icons.more_vert, color: Colors.white),
                  tooltip: 'إجراءات',
                  onSelected: (int i) => actions[i].onTap(),
                  itemBuilder: (BuildContext context) => <PopupMenuEntry<int>>[
                    for (int i = 0; i < actions.length; i++)
                      PopupMenuItem<int>(
                        value: i,
                        child: Text(actions[i].label),
                      ),
                  ],
                ),
            ],
          ),
          if (stats.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <Widget>[
                    for (final ScreenStat stat in stats)
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: _HeaderStat(stat: stat),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _HeaderStat extends StatelessWidget {
  const _HeaderStat({required this.stat});

  final ScreenStat stat;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.18),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            stat.label,
            style: TextStyle(
              fontSize: AppText.s11,
              color: Colors.white.withOpacity(0.8),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            stat.value,
            style: const TextStyle(
              fontSize: AppText.s16,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

/// زر الإضافة اللي بيقعد فوق القايمة في صف الفلتر.
class AddActionButton extends StatelessWidget {
  const AddActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon = Icons.add,
    this.color = AppColors.primary,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 18, color: Colors.white),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: AppText.s13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
