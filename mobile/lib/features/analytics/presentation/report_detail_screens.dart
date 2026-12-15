import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/biz_charts.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/analytics/domain/analytics_model.dart';
import 'package:bizledger/features/analytics/presentation/analytics_controller.dart';
import 'package:bizledger/features/analytics/presentation/analytics_hub_screen.dart';

class SalesAnalyticsScreen extends ConsumerWidget {
  const SalesAnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(salesAnalyticsProvider);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Sales Analytics')),
      body: Column(
        children: [
          const AnalyticsDateFilterBar(),
          Expanded(
            child: async.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorStateView(
                message: e.toString(),
                onRetry: () => ref.invalidate(salesAnalyticsProvider),
              ),
              data: (data) {
                if (data == null) return const LoadingView();
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _TwoColMetrics(
                      children: [
                        MetricCard(
                          label: 'Net Sales Revenue',
                          value: Formatters.money(
                            data.totalRevenueNet,
                            currency: data.currency,
                          ),
                          subtitle: '${data.transactionCount} completed sales',
                          icon: Icons.point_of_sale_outlined,
                        ),
                        MetricCard(
                          label: 'Avg Sale Value',
                          value: Formatters.money(
                            data.averageTransactionValue,
                            currency: data.currency,
                          ),
                          subtitle:
                              'Collected: ${Formatters.money(data.cashSalesAmount, currency: data.currency)}',
                          icon: Icons.receipt_outlined,
                          accentColor: AppTheme.successGreen,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Daily Sales Trend',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 12),
                            TrendBarChart(
                              items: [
                                for (final t in data.dailyTrend)
                                  ChartTrendDatum(
                                    label: t.label,
                                    primaryValue: t.amount,
                                  ),
                              ],
                              currency: data.currency,
                              primaryLabel: 'Sales',
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    _BreakdownCard(
                      title: 'Top Selling Products',
                      rows: data.topProducts,
                      currency: data.currency,
                    ),
                    const SizedBox(height: 12),
                    _BreakdownCard(
                      title: 'Payment Methods',
                      rows: data.paymentMethods,
                      currency: data.currency,
                      color: AppTheme.successGreen,
                    ),
                    const SizedBox(height: 12),
                    _BreakdownCard(
                      title: 'Sales by Category',
                      rows: data.byCategory,
                      currency: data.currency,
                      color: AppTheme.secondaryAmber,
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class PurchaseAnalyticsScreen extends ConsumerWidget {
  const PurchaseAnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(purchaseAnalyticsProvider);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Purchase Analytics')),
      body: Column(
        children: [
          const AnalyticsDateFilterBar(),
          Expanded(
            child: async.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorStateView(
                message: e.toString(),
                onRetry: () => ref.invalidate(purchaseAnalyticsProvider),
              ),
              data: (data) {
                if (data == null) return const LoadingView();
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _TwoColMetrics(
                      children: [
                        MetricCard(
                          label: 'Total Purchased',
                          value: Formatters.money(
                            data.totalPurchases,
                            currency: data.currency,
                          ),
                          subtitle: '${data.purchaseCount} received orders',
                          icon: Icons.shopping_bag_outlined,
                          accentColor: AppTheme.secondaryAmber,
                        ),
                        MetricCard(
                          label: 'Payables Remaining',
                          value: Formatters.money(
                            data.outstandingPayables,
                            currency: data.currency,
                          ),
                          subtitle:
                              'Paid: ${Formatters.money(data.amountPaid, currency: data.currency)}',
                          icon: Icons.payments_outlined,
                          accentColor: AppTheme.warningAmber,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Daily Purchases',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 12),
                            TrendBarChart(
                              items: [
                                for (final t in data.dailyTrend)
                                  ChartTrendDatum(
                                    label: t.label,
                                    primaryValue: t.amount,
                                  ),
                              ],
                              currency: data.currency,
                              primaryLabel: 'Purchases',
                              primaryColor: AppTheme.secondaryAmber,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    _BreakdownCard(
                      title: 'By Supplier',
                      rows: data.bySupplier,
                      currency: data.currency,
                      color: AppTheme.secondaryAmber,
                    ),
                    const SizedBox(height: 12),
                    _BreakdownCard(
                      title: 'Most Purchased Products',
                      rows: data.byProduct,
                      currency: data.currency,
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class InventoryAnalyticsScreen extends ConsumerWidget {
  const InventoryAnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(inventoryAnalyticsProvider);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Inventory Analytics')),
      body: Column(
        children: [
          const AnalyticsDateFilterBar(),
          Expanded(
            child: async.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorStateView(
                message: e.toString(),
                onRetry: () => ref.invalidate(inventoryAnalyticsProvider),
              ),
              data: (data) {
                if (data == null) return const LoadingView();
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _TwoColMetrics(
                      children: [
                        MetricCard(
                          label: 'Stock Value (WAC)',
                          value: Formatters.money(
                            data.totalValuationWac,
                            currency: data.currency,
                          ),
                          subtitle:
                              '${Formatters.decimalPlain(data.totalStockUnits)} total units',
                          icon: Icons.inventory_2_outlined,
                          accentColor: AppTheme.secondaryAmber,
                        ),
                        MetricCard(
                          label: 'Est. Retail Value',
                          value: Formatters.money(
                            data.estimatedRetailValue,
                            currency: data.currency,
                          ),
                          subtitle: data.inventoryTurnoverRatio != null
                              ? 'Turnover ${data.inventoryTurnoverRatio!.toStringAsFixed(2)}x'
                              : '${data.lowStockCount} low • ${data.outOfStockCount} out',
                          icon: Icons.storefront_outlined,
                          accentColor: AppTheme.successGreen,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _BreakdownCard(
                      title: 'Valuation by Category',
                      rows: data.byCategory,
                      currency: data.currency,
                      color: AppTheme.secondaryAmber,
                    ),
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Fast Moving Products',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            if (data.fastMovingProducts.isEmpty)
                              const Text('No sales movement in this period.')
                            else
                              for (final p in data.fastMovingProducts)
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    p.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    'Sold ${Formatters.quantity(p.unitsSoldInPeriod, p.unit)} • Stock ${Formatters.quantity(p.currentStock, p.unit)}',
                                  ),
                                  trailing: Text(
                                    Formatters.money(
                                      p.grossProfitInPeriod,
                                      currency: data.currency,
                                    ),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.successGreen,
                                    ),
                                  ),
                                ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class ExpenseAnalyticsScreen extends ConsumerWidget {
  const ExpenseAnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(expenseAnalyticsProvider);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Expense Analytics')),
      body: Column(
        children: [
          const AnalyticsDateFilterBar(),
          Expanded(
            child: async.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorStateView(
                message: e.toString(),
                onRetry: () => ref.invalidate(expenseAnalyticsProvider),
              ),
              data: (data) {
                if (data == null) return const LoadingView();
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _TwoColMetrics(
                      children: [
                        MetricCard(
                          label: 'Total Operating Expenses',
                          value: Formatters.money(
                            data.totalExpenses,
                            currency: data.currency,
                          ),
                          subtitle: '${data.expenseCount} posted records',
                          icon: Icons.receipt_long_outlined,
                          accentColor: AppTheme.errorRed,
                        ),
                        MetricCard(
                          label: 'Unpaid Bills',
                          value: Formatters.money(
                            data.unpaidExpenses,
                            currency: data.currency,
                          ),
                          subtitle:
                              'Paid: ${Formatters.money(data.paidExpenses, currency: data.currency)}',
                          icon: Icons.pending_actions_outlined,
                          accentColor: AppTheme.warningAmber,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Daily Expenses Trend',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 12),
                            TrendBarChart(
                              items: [
                                for (final t in data.dailyTrend)
                                  ChartTrendDatum(
                                    label: t.label,
                                    primaryValue: t.amount,
                                  ),
                              ],
                              currency: data.currency,
                              primaryLabel: 'Expenses',
                              primaryColor: AppTheme.errorRed,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    _BreakdownCard(
                      title: 'By Expense Category',
                      rows: data.byCategory,
                      currency: data.currency,
                      color: AppTheme.errorRed,
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class PartnerAnalyticsScreen extends ConsumerWidget {
  const PartnerAnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final custAsync = ref.watch(customerAnalyticsProvider);
    final supAsync = ref.watch(supplierAnalyticsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Customers & Suppliers Analytics')),
      body: Column(
        children: [
          const AnalyticsDateFilterBar(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                custAsync.when(
                  loading: () => const LoadingView(),
                  error: (e, _) => ErrorStateView(message: e.toString()),
                  data: (c) {
                    if (c == null) return const SizedBox.shrink();
                    return Column(
                      children: [
                        _TwoColMetrics(
                          children: [
                            MetricCard(
                              label: 'Customer Sales',
                              value: Formatters.money(
                                c.totalCustomerSales,
                                currency: c.currency,
                              ),
                              subtitle: '${c.totalCustomers} active customers',
                              icon: Icons.people_outline_rounded,
                            ),
                            MetricCard(
                              label: 'Total Receivables',
                              value: Formatters.money(
                                c.totalReceivables,
                                currency: c.currency,
                              ),
                              subtitle:
                                  'Overdue: ${Formatters.money(c.overdueReceivables, currency: c.currency)}',
                              icon: Icons.assignment_late_outlined,
                              accentColor: AppTheme.warningAmber,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        _BreakdownCard(
                          title: 'Top Customers',
                          rows: c.topCustomers,
                          currency: c.currency,
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 18),
                supAsync.when(
                  loading: () => const LoadingView(),
                  error: (e, _) => ErrorStateView(message: e.toString()),
                  data: (s) {
                    if (s == null) return const SizedBox.shrink();
                    return Column(
                      children: [
                        _TwoColMetrics(
                          children: [
                            MetricCard(
                              label: 'Supplier Purchases',
                              value: Formatters.money(
                                s.totalSupplierPurchases,
                                currency: s.currency,
                              ),
                              subtitle: '${s.totalSuppliers} active suppliers',
                              icon: Icons.local_shipping_outlined,
                              accentColor: AppTheme.secondaryAmber,
                            ),
                            MetricCard(
                              label: 'Total Payables',
                              value: Formatters.money(
                                s.totalPayables,
                                currency: s.currency,
                              ),
                              subtitle:
                                  'Overdue: ${Formatters.money(s.overduePayables, currency: s.currency)}',
                              icon: Icons.account_balance_wallet_outlined,
                              accentColor: AppTheme.errorRed,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        _BreakdownCard(
                          title: 'Top Suppliers',
                          rows: s.topSuppliers,
                          currency: s.currency,
                          color: AppTheme.secondaryAmber,
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TwoColMetrics extends StatelessWidget {
  const _TwoColMetrics({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.05,
      children: children,
    );
  }
}

class _BreakdownCard extends StatelessWidget {
  const _BreakdownCard({
    required this.title,
    required this.rows,
    required this.currency,
    this.color,
  });

  final String title;
  final List<BreakdownRowModel> rows;
  final String currency;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            BreakdownBarList(
              items: [
                for (final r in rows)
                  ChartBreakdownDatum(
                    name: r.name,
                    value: r.amount,
                    percentage: r.percentage > .zero ? r.percentage : null,
                    subtitle: '${r.count} record(s)',
                  ),
              ],
              currency: currency,
              barColor: color,
            ),
          ],
        ),
      ),
    );
  }
}
