import 'package:flutter/material.dart';
import 'package:hesabi_sales_rep/core/theme/app_colors.dart';
import 'package:hesabi_sales_rep/core/theme/app_font_size.dart';

import '../../../customers/presentation/widgets/customer_balance_label.dart';
import '../../domain/pos_models.dart';

class PosCustomerBar extends StatelessWidget {
  final PosCustomer? customer;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  const PosCustomerBar({
    super.key,
    required this.customer,
    required this.onTap,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final hasCustomer = customer != null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Material(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(Icons.person,
                    color: AppColors.primaryDark, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        hasCustomer ? customer!.name : 'عميل نقدي',
                        style: const TextStyle(
                          fontSize: AppFontSize.s15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryDark,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (hasCustomer)
                        CustomerBalanceLabel(
                          balance: customer!.balance,
                          fontSize: AppFontSize.s12,
                        ),
                    ],
                  ),
                ),
                Text(
                  'تغيير',
                  style: TextStyle(
                    fontSize: AppFontSize.s13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryDark.withOpacity(0.8),
                  ),
                ),
                const SizedBox(width: 2),
                Icon(Icons.chevron_left,
                    size: 18, color: AppColors.primaryDark.withOpacity(0.8)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

