// lib/core/ui/screen_header.dart
import 'package:flutter/material.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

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
    this.flat = false,
    this.onBell,
    this.trailing,
  });

  final String title;
  final List<ScreenStat> stats;
  final List<ScreenAction> actions;

  /// شارة صغيرة جنب العنوان (زي «هذا الشهر» في التقارير).
  final Widget? badge;
  final List<Color> gradient;

  /// الهيدر الأبيض المسطّح (56 بكسل، من غير تدرّج) — ستايل شاشات
  /// التقارير/الزيارات/سجل الفواتير. فيه جرس إشعارات و⋮ بس.
  final bool flat;

  /// زر الجرس في الهيدر المسطّح. لو null الزر مش بيظهر.
  final VoidCallback? onBell;

  /// إجراء إضافي بيظهر على يمين ⋮ (زي «طباعة» في كشف الحساب). الشاشات
  /// العادية مش بتستخدمه — القاعدة إن الهيدر رجوع + عنوان + جرس + ⋮.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final double top = MediaQuery.of(context).padding.top;
    final Color fg = flat ? AppColors.text : Colors.white;
    return Container(
      width: double.infinity,
      padding: flat
          ? EdgeInsets.only(top: top)
          : EdgeInsets.fromLTRB(6, top + 6, 6, stats.isEmpty ? 8 : 12),
      decoration: BoxDecoration(
        color: flat ? AppColors.surface : null,
        gradient: flat
            ? null
            : LinearGradient(
                colors: gradient,
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
        border: flat
            ? const Border(
                bottom: BorderSide(color: AppColors.border, width: 0.5))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: Icon(Icons.arrow_back, color: fg),
                tooltip: 'رجوع',
              ),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: flat
                      ? AppType.screen
                      : const TextStyle(
                          color: Colors.white,
                          fontSize: AppFontSize.s19,
                          fontWeight: FontWeight.w700,
                        ),
                ),
              ),
              if (badge != null) badge!,
              if (trailing != null) trailing!,
              if (flat && onBell != null)
                IconButton(
                  onPressed: onBell,
                  icon: Icon(Icons.notifications_none, color: fg),
                  tooltip: 'الإشعارات',
                ),
              if (actions.isNotEmpty)
                PopupMenuButton<int>(
                  icon: Icon(Icons.more_vert, color: fg),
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
              fontSize: AppFontSize.s11,
              color: Colors.white.withOpacity(0.8),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            stat.value,
            style: const TextStyle(
              fontSize: AppFontSize.s16,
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
                  fontSize: AppFontSize.s13,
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

/// صف الإجراء الأساسي: صف لوحده فوق القايمة مباشرة.
///
/// القاعدة (2026-12-21): زر «جديد / تسجيل / إضافة» **مش** جوه صف البحث،
/// ومش جوه شيبس الفلتر، ومش زر عايم فوق المحتوى — عشان المستخدم مايغلطش بين
/// الفلتر اللي بيغيّر اللي شايفه والزر اللي بيعمل حاجة جديدة.
class ActionRow extends StatelessWidget {
  const ActionRow({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding ?? const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Align(alignment: AlignmentDirectional.centerStart, child: child),
    );
  }
}

/// نفس [ScreenHeader] بس كـ`appBar` جاهز.
///
/// الشاشات القديمة بتفتح بـ`Scaffold(appBar: AppBar(...))`، وده بيخلي تحويلها
/// للهيدر الموحّد سطر واحد بدل ما نعيد بناء جسم الشاشة كله.
PreferredSizeWidget screenHeaderBar(
  BuildContext context, {
  required String title,
  List<ScreenStat> stats = const <ScreenStat>[],
  List<ScreenAction> actions = const <ScreenAction>[],
  Widget? badge,
  List<Color> gradient = const <Color>[AppColors.primary, AppColors.primaryDark],
  bool flat = false,
  Widget? trailing,
  VoidCallback? onBell,
}) {
  const double rowHeight = 48;
  const double statsHeight = 46;
  final double content = flat
      ? 56
      : 6 + rowHeight + (stats.isEmpty ? 8 : 4 + statsHeight + 12);
  return PreferredSize(
    preferredSize: Size.fromHeight(content + MediaQuery.of(context).padding.top),
    child: ScreenHeader(
      title: title,
      stats: stats,
      actions: actions,
      badge: badge,
      gradient: gradient,
      flat: flat,
      trailing: trailing,
      onBell: onBell,
    ),
  );
}
