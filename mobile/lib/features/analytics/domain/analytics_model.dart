import 'package:decimal/decimal.dart';

Decimal _dec(dynamic val) {
  if (val == null) return Decimal.zero;
  if (val is Decimal) return val;
  return Decimal.tryParse(val.toString()) ?? Decimal.zero;
}

Decimal? _decNullable(dynamic val) {
  if (val == null) return null;
  if (val is Decimal) return val;
  return Decimal.tryParse(val.toString());
}

class DateWindowInfoModel {
  const DateWindowInfoModel({
    required this.preset,
    required this.timezone,
    required this.startDate,
    required this.endDate,
  });

  final String preset;
  final String timezone;
  final DateTime startDate;
  final DateTime endDate;

  factory DateWindowInfoModel.fromJson(Map<String, dynamic> json) {
    return DateWindowInfoModel(
      preset: json['preset'] as String,
      timezone: json['timezone'] as String? ?? 'Africa/Addis_Ababa',
      startDate: DateTime.parse(json['start_date'] as String),
      endDate: DateTime.parse(json['end_date'] as String),
    );
  }
}

class TrendPointModel {
  const TrendPointModel({
    required this.label,
    required this.periodStart,
    required this.amount,
    required this.secondaryAmount,
    required this.count,
  });

  final String label;
  final DateTime periodStart;
  final Decimal amount;
  final Decimal secondaryAmount;
  final int count;

  factory TrendPointModel.fromJson(Map<String, dynamic> json) {
    return TrendPointModel(
      label: json['label'] as String,
      periodStart: DateTime.parse(json['period_start'] as String),
      amount: _dec(json['amount']),
      secondaryAmount: _dec(json['secondary_amount']),
      count: (json['count'] as num?)?.toInt() ?? 0,
    );
  }
}

class BreakdownRowModel {
  const BreakdownRowModel({
    this.id,
    required this.name,
    required this.amount,
    required this.quantity,
    required this.count,
    required this.secondaryAmount,
    required this.percentage,
  });

  final String? id;
  final String name;
  final Decimal amount;
  final Decimal quantity;
  final int count;
  final Decimal secondaryAmount;
  final Decimal percentage;

  factory BreakdownRowModel.fromJson(Map<String, dynamic> json) {
    return BreakdownRowModel(
      id: json['id']?.toString(),
      name: json['name'] as String,
      amount: _dec(json['amount']),
      quantity: _dec(json['quantity']),
      count: (json['count'] as num?)?.toInt() ?? 0,
      secondaryAmount: _dec(json['secondary_amount']),
      percentage: _dec(json['percentage']),
    );
  }
}

List<TrendPointModel> _parseTrends(dynamic list) {
  final raw = list as List<dynamic>? ?? const [];
  return raw
      .map((e) => TrendPointModel.fromJson(e as Map<String, dynamic>))
      .toList();
}

List<BreakdownRowModel> _parseRows(dynamic list) {
  final raw = list as List<dynamic>? ?? const [];
  return raw
      .map((e) => BreakdownRowModel.fromJson(e as Map<String, dynamic>))
      .toList();
}

class DashboardAnalyticsModel {
  const DashboardAnalyticsModel({
    required this.businessId,
    required this.currency,
    required this.window,
    required this.totalSalesGross,
    required this.totalRevenueNet,
    required this.totalCogs,
    required this.grossProfit,
    required this.otherIncome,
    required this.totalExpenses,
    required this.netProfit,
    required this.cashBalance,
    required this.bankBalance,
    required this.mobileMoneyBalance,
    required this.totalLiquidBalance,
    required this.customerReceivables,
    required this.supplierPayables,
    required this.unpaidExpenses,
    required this.inventoryValueWac,
    required this.salesCount,
    required this.averageTransactionValue,
    this.grossProfitMarginPct,
    this.netProfitMarginPct,
    this.salesGrowthPct,
    this.expenseGrowthPct,
    required this.hasCompleteCostData,
  });

  final String businessId;
  final String currency;
  final DateWindowInfoModel window;
  final Decimal totalSalesGross;
  final Decimal totalRevenueNet;
  final Decimal totalCogs;
  final Decimal grossProfit;
  final Decimal otherIncome;
  final Decimal totalExpenses;
  final Decimal netProfit;
  final Decimal cashBalance;
  final Decimal bankBalance;
  final Decimal mobileMoneyBalance;
  final Decimal totalLiquidBalance;
  final Decimal customerReceivables;
  final Decimal supplierPayables;
  final Decimal unpaidExpenses;
  final Decimal inventoryValueWac;
  final int salesCount;
  final Decimal averageTransactionValue;
  final Decimal? grossProfitMarginPct;
  final Decimal? netProfitMarginPct;
  final Decimal? salesGrowthPct;
  final Decimal? expenseGrowthPct;
  final bool hasCompleteCostData;

  factory DashboardAnalyticsModel.fromJson(Map<String, dynamic> json) {
    return DashboardAnalyticsModel(
      businessId: json['business_id'].toString(),
      currency: json['currency'] as String? ?? 'ETB',
      window: DateWindowInfoModel.fromJson(
        json['window'] as Map<String, dynamic>,
      ),
      totalSalesGross: _dec(json['total_sales_gross']),
      totalRevenueNet: _dec(json['total_revenue_net']),
      totalCogs: _dec(json['total_cogs']),
      grossProfit: _dec(json['gross_profit']),
      otherIncome: _dec(json['other_income']),
      totalExpenses: _dec(json['total_expenses']),
      netProfit: _dec(json['net_profit']),
      cashBalance: _dec(json['cash_balance']),
      bankBalance: _dec(json['bank_balance']),
      mobileMoneyBalance: _dec(json['mobile_money_balance']),
      totalLiquidBalance: _dec(json['total_liquid_balance']),
      customerReceivables: _dec(json['customer_receivables']),
      supplierPayables: _dec(json['supplier_payables']),
      unpaidExpenses: _dec(json['unpaid_expenses']),
      inventoryValueWac: _dec(json['inventory_value_wac']),
      salesCount: (json['sales_count'] as num?)?.toInt() ?? 0,
      averageTransactionValue: _dec(json['average_transaction_value']),
      grossProfitMarginPct: _decNullable(json['gross_profit_margin_pct']),
      netProfitMarginPct: _decNullable(json['net_profit_margin_pct']),
      salesGrowthPct: _decNullable(json['sales_growth_pct']),
      expenseGrowthPct: _decNullable(json['expense_growth_pct']),
      hasCompleteCostData: json['has_complete_cost_data'] as bool? ?? true,
    );
  }
}

class SalesAnalyticsModel {
  const SalesAnalyticsModel({
    required this.currency,
    required this.window,
    required this.totalSalesGross,
    required this.totalRevenueNet,
    required this.totalDiscounts,
    required this.totalTax,
    required this.refundsCancelledAmount,
    required this.transactionCount,
    required this.averageTransactionValue,
    required this.cashSalesAmount,
    required this.creditOutstandingAmount,
    required this.paymentMethods,
    required this.dailyTrend,
    required this.monthlyTrend,
    required this.topProducts,
    required this.byCategory,
    required this.byCustomer,
    required this.byEmployee,
  });

  final String currency;
  final DateWindowInfoModel window;
  final Decimal totalSalesGross;
  final Decimal totalRevenueNet;
  final Decimal totalDiscounts;
  final Decimal totalTax;
  final Decimal refundsCancelledAmount;
  final int transactionCount;
  final Decimal averageTransactionValue;
  final Decimal cashSalesAmount;
  final Decimal creditOutstandingAmount;
  final List<BreakdownRowModel> paymentMethods;
  final List<TrendPointModel> dailyTrend;
  final List<TrendPointModel> monthlyTrend;
  final List<BreakdownRowModel> topProducts;
  final List<BreakdownRowModel> byCategory;
  final List<BreakdownRowModel> byCustomer;
  final List<BreakdownRowModel> byEmployee;

  factory SalesAnalyticsModel.fromJson(Map<String, dynamic> json) {
    return SalesAnalyticsModel(
      currency: json['currency'] as String? ?? 'ETB',
      window: DateWindowInfoModel.fromJson(
        json['window'] as Map<String, dynamic>,
      ),
      totalSalesGross: _dec(json['total_sales_gross']),
      totalRevenueNet: _dec(json['total_revenue_net']),
      totalDiscounts: _dec(json['total_discounts']),
      totalTax: _dec(json['total_tax']),
      refundsCancelledAmount: _dec(json['refunds_cancelled_amount']),
      transactionCount: (json['transaction_count'] as num?)?.toInt() ?? 0,
      averageTransactionValue: _dec(json['average_transaction_value']),
      cashSalesAmount: _dec(json['cash_sales_amount']),
      creditOutstandingAmount: _dec(json['credit_outstanding_amount']),
      paymentMethods: _parseRows(json['payment_methods']),
      dailyTrend: _parseTrends(json['daily_trend']),
      monthlyTrend: _parseTrends(json['monthly_trend']),
      topProducts: _parseRows(json['top_products']),
      byCategory: _parseRows(json['by_category']),
      byCustomer: _parseRows(json['by_customer']),
      byEmployee: _parseRows(json['by_employee']),
    );
  }
}

class PurchaseAnalyticsModel {
  const PurchaseAnalyticsModel({
    required this.currency,
    required this.window,
    required this.totalPurchases,
    required this.amountPaid,
    required this.outstandingPayables,
    required this.purchaseCount,
    required this.totalQuantityReceived,
    required this.paymentMethods,
    required this.dailyTrend,
    required this.bySupplier,
    required this.byProduct,
    required this.byCategory,
    required this.policyNote,
  });

  final String currency;
  final DateWindowInfoModel window;
  final Decimal totalPurchases;
  final Decimal amountPaid;
  final Decimal outstandingPayables;
  final int purchaseCount;
  final Decimal totalQuantityReceived;
  final List<BreakdownRowModel> paymentMethods;
  final List<TrendPointModel> dailyTrend;
  final List<BreakdownRowModel> bySupplier;
  final List<BreakdownRowModel> byProduct;
  final List<BreakdownRowModel> byCategory;
  final String policyNote;

  factory PurchaseAnalyticsModel.fromJson(Map<String, dynamic> json) {
    return PurchaseAnalyticsModel(
      currency: json['currency'] as String? ?? 'ETB',
      window: DateWindowInfoModel.fromJson(
        json['window'] as Map<String, dynamic>,
      ),
      totalPurchases: _dec(json['total_purchases']),
      amountPaid: _dec(json['amount_paid']),
      outstandingPayables: _dec(json['outstanding_payables']),
      purchaseCount: (json['purchase_count'] as num?)?.toInt() ?? 0,
      totalQuantityReceived: _dec(json['total_quantity_received']),
      paymentMethods: _parseRows(json['payment_methods']),
      dailyTrend: _parseTrends(json['daily_trend']),
      bySupplier: _parseRows(json['by_supplier']),
      byProduct: _parseRows(json['by_product']),
      byCategory: _parseRows(json['by_category']),
      policyNote: json['policy_note'] as String? ?? '',
    );
  }
}

class ProfitAndLossModel {
  const ProfitAndLossModel({
    required this.currency,
    required this.window,
    required this.accountingPolicy,
    required this.grossSales,
    required this.discounts,
    required this.salesTaxExcluded,
    required this.netSalesRevenue,
    required this.costOfGoodsSold,
    required this.grossProfit,
    this.grossProfitMarginPct,
    required this.operatingExpensesTotal,
    required this.operatingExpensesByCategory,
    required this.operatingProfit,
    required this.otherIncome,
    required this.netProfit,
    this.netProfitMarginPct,
    required this.hasCompleteCostData,
    required this.periodicBreakdown,
  });

  final String currency;
  final DateWindowInfoModel window;
  final String accountingPolicy;
  final Decimal grossSales;
  final Decimal discounts;
  final Decimal salesTaxExcluded;
  final Decimal netSalesRevenue;
  final Decimal costOfGoodsSold;
  final Decimal grossProfit;
  final Decimal? grossProfitMarginPct;
  final Decimal operatingExpensesTotal;
  final List<BreakdownRowModel> operatingExpensesByCategory;
  final Decimal operatingProfit;
  final Decimal otherIncome;
  final Decimal netProfit;
  final Decimal? netProfitMarginPct;
  final bool hasCompleteCostData;
  final List<TrendPointModel> periodicBreakdown;

  factory ProfitAndLossModel.fromJson(Map<String, dynamic> json) {
    return ProfitAndLossModel(
      currency: json['currency'] as String? ?? 'ETB',
      window: DateWindowInfoModel.fromJson(
        json['window'] as Map<String, dynamic>,
      ),
      accountingPolicy: json['accounting_policy'] as String? ?? '',
      grossSales: _dec(json['gross_sales']),
      discounts: _dec(json['discounts']),
      salesTaxExcluded: _dec(json['sales_tax_excluded']),
      netSalesRevenue: _dec(json['net_sales_revenue']),
      costOfGoodsSold: _dec(json['cost_of_goods_sold']),
      grossProfit: _dec(json['gross_profit']),
      grossProfitMarginPct: _decNullable(json['gross_profit_margin_pct']),
      operatingExpensesTotal: _dec(json['operating_expenses_total']),
      operatingExpensesByCategory: _parseRows(
        json['operating_expenses_by_category'],
      ),
      operatingProfit: _dec(json['operating_profit']),
      otherIncome: _dec(json['other_income']),
      netProfit: _dec(json['net_profit']),
      netProfitMarginPct: _decNullable(json['net_profit_margin_pct']),
      hasCompleteCostData: json['has_complete_cost_data'] as bool? ?? true,
      periodicBreakdown: _parseTrends(json['periodic_breakdown']),
    );
  }
}

class CashFlowModel {
  const CashFlowModel({
    required this.currency,
    required this.window,
    required this.openingCashBalance,
    required this.cashFromSalesAndReceivables,
    required this.otherIncomeReceived,
    required this.totalCashInflows,
    required this.paymentsToSuppliers,
    required this.operatingExpensesPaid,
    required this.otherCashOutflows,
    required this.totalCashOutflows,
    required this.netCashFlow,
    required this.internalTransfersVolume,
    required this.closingCashBalance,
    required this.note,
  });

  final String currency;
  final DateWindowInfoModel window;
  final Decimal openingCashBalance;
  final Decimal cashFromSalesAndReceivables;
  final Decimal otherIncomeReceived;
  final Decimal totalCashInflows;
  final Decimal paymentsToSuppliers;
  final Decimal operatingExpensesPaid;
  final Decimal otherCashOutflows;
  final Decimal totalCashOutflows;
  final Decimal netCashFlow;
  final Decimal internalTransfersVolume;
  final Decimal closingCashBalance;
  final String note;

  factory CashFlowModel.fromJson(Map<String, dynamic> json) {
    return CashFlowModel(
      currency: json['currency'] as String? ?? 'ETB',
      window: DateWindowInfoModel.fromJson(
        json['window'] as Map<String, dynamic>,
      ),
      openingCashBalance: _dec(json['opening_cash_balance']),
      cashFromSalesAndReceivables: _dec(
        json['cash_from_sales_and_receivables'],
      ),
      otherIncomeReceived: _dec(json['other_income_received']),
      totalCashInflows: _dec(json['total_cash_inflows']),
      paymentsToSuppliers: _dec(json['payments_to_suppliers']),
      operatingExpensesPaid: _dec(json['operating_expenses_paid']),
      otherCashOutflows: _dec(json['other_cash_outflows']),
      totalCashOutflows: _dec(json['total_cash_outflows']),
      netCashFlow: _dec(json['net_cash_flow']),
      internalTransfersVolume: _dec(json['internal_transfers_volume']),
      closingCashBalance: _dec(json['closing_cash_balance']),
      note: json['note'] as String? ?? '',
    );
  }
}

class InventoryProductValuationModel {
  const InventoryProductValuationModel({
    required this.productId,
    required this.name,
    required this.sku,
    required this.unit,
    this.categoryName,
    required this.currentStock,
    required this.weightedAvgCost,
    required this.sellingPrice,
    required this.stockValueWac,
    required this.estimatedRetailValue,
    required this.unitsSoldInPeriod,
    required this.salesRevenueInPeriod,
    required this.cogsInPeriod,
    required this.grossProfitInPeriod,
    required this.isLowStock,
    required this.isOutOfStock,
  });

  final String productId;
  final String name;
  final String sku;
  final String unit;
  final String? categoryName;
  final Decimal currentStock;
  final Decimal weightedAvgCost;
  final Decimal sellingPrice;
  final Decimal stockValueWac;
  final Decimal estimatedRetailValue;
  final Decimal unitsSoldInPeriod;
  final Decimal salesRevenueInPeriod;
  final Decimal cogsInPeriod;
  final Decimal grossProfitInPeriod;
  final bool isLowStock;
  final bool isOutOfStock;

  factory InventoryProductValuationModel.fromJson(Map<String, dynamic> json) {
    return InventoryProductValuationModel(
      productId: json['product_id'].toString(),
      name: json['name'] as String,
      sku: json['sku'] as String,
      unit: json['unit'] as String,
      categoryName: json['category_name'] as String?,
      currentStock: _dec(json['current_stock']),
      weightedAvgCost: _dec(json['weighted_avg_cost']),
      sellingPrice: _dec(json['selling_price']),
      stockValueWac: _dec(json['stock_value_wac']),
      estimatedRetailValue: _dec(json['estimated_retail_value']),
      unitsSoldInPeriod: _dec(json['units_sold_in_period']),
      salesRevenueInPeriod: _dec(json['sales_revenue_in_period']),
      cogsInPeriod: _dec(json['cogs_in_period']),
      grossProfitInPeriod: _dec(json['gross_profit_in_period']),
      isLowStock: json['is_low_stock'] as bool? ?? false,
      isOutOfStock: json['is_out_of_stock'] as bool? ?? false,
    );
  }
}

List<InventoryProductValuationModel> _parseInvRows(dynamic list) {
  final raw = list as List<dynamic>? ?? const [];
  return raw
      .map(
        (e) =>
            InventoryProductValuationModel.fromJson(e as Map<String, dynamic>),
      )
      .toList();
}

class InventoryAnalyticsModel {
  const InventoryAnalyticsModel({
    required this.currency,
    required this.window,
    required this.totalProducts,
    required this.totalStockUnits,
    required this.totalValuationWac,
    required this.estimatedRetailValue,
    required this.lowStockCount,
    required this.outOfStockCount,
    required this.stockInQty,
    required this.stockOutQty,
    required this.manualAdjustmentsNetQty,
    this.inventoryTurnoverRatio,
    required this.byCategory,
    required this.fastMovingProducts,
    required this.slowMovingProducts,
    required this.lowStockProducts,
  });

  final String currency;
  final DateWindowInfoModel window;
  final int totalProducts;
  final Decimal totalStockUnits;
  final Decimal totalValuationWac;
  final Decimal estimatedRetailValue;
  final int lowStockCount;
  final int outOfStockCount;
  final Decimal stockInQty;
  final Decimal stockOutQty;
  final Decimal manualAdjustmentsNetQty;
  final Decimal? inventoryTurnoverRatio;
  final List<BreakdownRowModel> byCategory;
  final List<InventoryProductValuationModel> fastMovingProducts;
  final List<InventoryProductValuationModel> slowMovingProducts;
  final List<InventoryProductValuationModel> lowStockProducts;

  factory InventoryAnalyticsModel.fromJson(Map<String, dynamic> json) {
    return InventoryAnalyticsModel(
      currency: json['currency'] as String? ?? 'ETB',
      window: DateWindowInfoModel.fromJson(
        json['window'] as Map<String, dynamic>,
      ),
      totalProducts: (json['total_products'] as num?)?.toInt() ?? 0,
      totalStockUnits: _dec(json['total_stock_units']),
      totalValuationWac: _dec(json['total_valuation_wac']),
      estimatedRetailValue: _dec(json['estimated_retail_value']),
      lowStockCount: (json['low_stock_count'] as num?)?.toInt() ?? 0,
      outOfStockCount: (json['out_of_stock_count'] as num?)?.toInt() ?? 0,
      stockInQty: _dec(json['stock_in_qty']),
      stockOutQty: _dec(json['stock_out_qty']),
      manualAdjustmentsNetQty: _dec(json['manual_adjustments_net_qty']),
      inventoryTurnoverRatio: _decNullable(json['inventory_turnover_ratio']),
      byCategory: _parseRows(json['by_category']),
      fastMovingProducts: _parseInvRows(json['fast_moving_products']),
      slowMovingProducts: _parseInvRows(json['slow_moving_products']),
      lowStockProducts: _parseInvRows(json['low_stock_products']),
    );
  }
}

class ExpenseAnalyticsModel {
  const ExpenseAnalyticsModel({
    required this.currency,
    required this.window,
    required this.totalExpenses,
    required this.paidExpenses,
    required this.unpaidExpenses,
    required this.expenseCount,
    required this.previousPeriodTotal,
    this.expenseGrowthPct,
    required this.byCategory,
    required this.dailyTrend,
    required this.monthlyTrend,
  });

  final String currency;
  final DateWindowInfoModel window;
  final Decimal totalExpenses;
  final Decimal paidExpenses;
  final Decimal unpaidExpenses;
  final int expenseCount;
  final Decimal previousPeriodTotal;
  final Decimal? expenseGrowthPct;
  final List<BreakdownRowModel> byCategory;
  final List<TrendPointModel> dailyTrend;
  final List<TrendPointModel> monthlyTrend;

  factory ExpenseAnalyticsModel.fromJson(Map<String, dynamic> json) {
    return ExpenseAnalyticsModel(
      currency: json['currency'] as String? ?? 'ETB',
      window: DateWindowInfoModel.fromJson(
        json['window'] as Map<String, dynamic>,
      ),
      totalExpenses: _dec(json['total_expenses']),
      paidExpenses: _dec(json['paid_expenses']),
      unpaidExpenses: _dec(json['unpaid_expenses']),
      expenseCount: (json['expense_count'] as num?)?.toInt() ?? 0,
      previousPeriodTotal: _dec(json['previous_period_total']),
      expenseGrowthPct: _decNullable(json['expense_growth_pct']),
      byCategory: _parseRows(json['by_category']),
      dailyTrend: _parseTrends(json['daily_trend']),
      monthlyTrend: _parseTrends(json['monthly_trend']),
    );
  }
}

class CustomerAnalyticsModel {
  const CustomerAnalyticsModel({
    required this.currency,
    required this.window,
    required this.totalCustomers,
    required this.activeCreditCustomers,
    required this.totalCustomerSales,
    required this.totalReceivables,
    required this.overdueReceivables,
    this.collectionRatePct,
    required this.topCustomers,
  });

  final String currency;
  final DateWindowInfoModel window;
  final int totalCustomers;
  final int activeCreditCustomers;
  final Decimal totalCustomerSales;
  final Decimal totalReceivables;
  final Decimal overdueReceivables;
  final Decimal? collectionRatePct;
  final List<BreakdownRowModel> topCustomers;

  factory CustomerAnalyticsModel.fromJson(Map<String, dynamic> json) {
    return CustomerAnalyticsModel(
      currency: json['currency'] as String? ?? 'ETB',
      window: DateWindowInfoModel.fromJson(
        json['window'] as Map<String, dynamic>,
      ),
      totalCustomers: (json['total_customers'] as num?)?.toInt() ?? 0,
      activeCreditCustomers:
          (json['active_credit_customers'] as num?)?.toInt() ?? 0,
      totalCustomerSales: _dec(json['total_customer_sales']),
      totalReceivables: _dec(json['total_receivables']),
      overdueReceivables: _dec(json['overdue_receivables']),
      collectionRatePct: _decNullable(json['collection_rate_pct']),
      topCustomers: _parseRows(json['top_customers']),
    );
  }
}

class SupplierAnalyticsModel {
  const SupplierAnalyticsModel({
    required this.currency,
    required this.window,
    required this.totalSuppliers,
    required this.activePayableSuppliers,
    required this.totalSupplierPurchases,
    required this.totalPayables,
    required this.overduePayables,
    required this.topSuppliers,
  });

  final String currency;
  final DateWindowInfoModel window;
  final int totalSuppliers;
  final int activePayableSuppliers;
  final Decimal totalSupplierPurchases;
  final Decimal totalPayables;
  final Decimal overduePayables;
  final List<BreakdownRowModel> topSuppliers;

  factory SupplierAnalyticsModel.fromJson(Map<String, dynamic> json) {
    return SupplierAnalyticsModel(
      currency: json['currency'] as String? ?? 'ETB',
      window: DateWindowInfoModel.fromJson(
        json['window'] as Map<String, dynamic>,
      ),
      totalSuppliers: (json['total_suppliers'] as num?)?.toInt() ?? 0,
      activePayableSuppliers:
          (json['active_payable_suppliers'] as num?)?.toInt() ?? 0,
      totalSupplierPurchases: _dec(json['total_supplier_purchases']),
      totalPayables: _dec(json['total_payables']),
      overduePayables: _dec(json['overdue_payables']),
      topSuppliers: _parseRows(json['top_suppliers']),
    );
  }
}
