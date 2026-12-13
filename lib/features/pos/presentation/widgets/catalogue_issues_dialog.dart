// lib/features/pos/presentation/widgets/catalogue_issues_dialog.dart

import 'package:flutter/material.dart';

import '../../domain/cart_catalogue_guard.dart';

/// بيعرض للمندوب السطور اللي مش هتتحوّل لفاتورة قبل ما يقبض.
///
/// الرسائل نفسها جاية من الفحص في [cartCatalogueIssues]، والشاشة دي بس بتعرضها.
class CatalogueIssuesDialog extends StatelessWidget {
  const CatalogueIssuesDialog({super.key, required this.issues});

  final List<CartCatalogueIssue> issues;

  static Future<void> show(
    BuildContext context,
    List<CartCatalogueIssue> issues,
  ) {
    return showDialog<void>(
      context: context,
      builder: (_) => CatalogueIssuesDialog(issues: issues),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return AlertDialog(
      icon: Icon(Icons.block, color: theme.colorScheme.error),
      title: const Text('مش هينفع نكمل الفاتورة'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (final CartCatalogueIssue issue in issues)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text('• '),
                  Expanded(
                    child: Text(
                      issue.message,
                      textAlign: TextAlign.start,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 4),
          Text(
            'شيل الأصناف دي من السلة أو عدّل الكمية، وحدّث الأصناف لو عهدتك اتغيّرت.',
            textAlign: TextAlign.start,
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
      actions: <Widget>[
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('تمام'),
        ),
      ],
    );
  }
}
