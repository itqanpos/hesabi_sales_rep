// lib/features/custody/domain/entities/custody_dashboard.dart

/// لوحة العهدة الخاصة بالمندوب.
class CustodyDashboard {
  final String salesRepId;
  final String companyId;
  final String repType;
  final String? treasuryId;
  final String? warehouseId;
  final double cashBalance;
  final DateTime? cashLastMovement;
  final double totalStockQty;
  final int distinctProducts;
  final DateTime? stockLastMovement;

  const CustodyDashboard({
    required this.salesRepId,
    required this.companyId,
    required this.repType,
    this.treasuryId,
    this.warehouseId,
    required this.cashBalance,
    this.cashLastMovement,
    required this.totalStockQty,
    required this.distinctProducts,
    this.stockLastMovement,
  });

  bool get isCustody => repType == 'custody';
  bool get isProvisioned => treasuryId != null;

  factory CustodyDashboard.fromMap(Map<String, dynamic> m) {
    return CustodyDashboard(
      salesRepId: m['sales_rep_id'] as String,
      companyId: m['company_id'] as String,
      repType: (m['rep_type'] as String?) ?? 'no_custody',
      treasuryId: m['treasury_id'] as String?,
      warehouseId: m['warehouse_id'] as String?,
      cashBalance: (m['cash_balance'] as num?)?.toDouble() ?? 0,
      cashLastMovement: m['cash_last_movement'] is String
          ? DateTime.tryParse(m['cash_last_movement'] as String)
          : null,
      totalStockQty: (m['total_stock_qty'] as num?)?.toDouble() ?? 0,
      distinctProducts: (m['distinct_products'] as num?)?.toInt() ?? 0,
      stockLastMovement: m['stock_last_movement'] is String
          ? DateTime.tryParse(m['stock_last_movement'] as String)
          : null,
    );
  }
}
