import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/inventory/presentation/inventory_controller.dart';
import 'package:bizledger/features/purchases/presentation/purchase_controller.dart';
import 'package:bizledger/features/sales/presentation/sale_controller.dart';
import 'package:bizledger/features/analytics/presentation/analytics_controller.dart';
import 'package:bizledger/features/finance/presentation/finance_controller.dart';
import 'package:bizledger/features/integrations/presentation/integration_controller.dart';

/// Screen 8: Main business dashboard showing live Phase 1 metrics, movements, and quick actions.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeBiz = ref.watch(activeBusinessProvider);
    if (activeBiz == null) {
      return EmptyStateView(
        icon: Icons.storefront_outlined,
        title: 'No business selected',
        subtitle: 'Select or create a business to view your dashboard.',
        actionLabel: 'Select Business',
        onAction: () => context.go('/businesses/select'),
      );
    }

    final summaryAsync = ref.watch(inventorySummaryProvider);
    final canReadSales = activeBiz.hasPermission('sale:read');
    final canReadPurchases = activeBiz.hasPermission('purchase:read');
    final canReadFinance = activeBiz.hasPermission('finance:read');
    final canReadAnalytics = activeBiz.hasPermission('analytics:read');
    final canReadSms = activeBiz.hasPermission('sms:read');
    final salesSummary =
        canReadSales ? ref.watch(salesSummaryProvider).valueOrNull : null;
    final purchasesSummary = canReadPurchases
        ? ref.watch(purchasesSummaryProvider).valueOrNull
        : null;
    final financeSummary =
        canReadFinance ? ref.watch(financeSummaryProvider).valueOrNull : null;
    final dashAnalytics = canReadAnalytics
        ? ref.watch(dashboardAnalyticsProvider).valueOrNull
        : null;
    final smsBalances =
        canReadSms ? ref.watch(smsBalancesProvider).valueOrNull : null;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => context.push('/businesses/select'),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  activeBiz.name,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.keyboard_arrow_down_rounded, size: 22),
            ],
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            onPressed: () => context.push('/notifications'),
            icon: const Icon(Icons.notifications_outlined),
          ),
          if (activeBiz.hasPermission('ai:read'))
            IconButton(
              tooltip: 'AI Business Assistant',
              onPressed: () => context.push('/ai'),
              icon: const Icon(Icons.auto_awesome_outlined),
            ),
          IconButton(
            tooltip: 'Categories',
            onPressed: () => context.push('/categories'),
            icon: const Icon(Icons.category_outlined),
          ),
          IconButton(
            tooltip: 'Settings',
            onPressed: () => context.go('/settings'),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: summaryAsync.when(
        loading: () => const LoadingView(message: 'Loading business overview...'),
        error: (err, _) => ErrorStateView(
          message: err.toString(),
          onRetry: () => ref.invalidate(inventorySummaryProvider),
        ),
        data: (summary) {
          if (summary == null) {
            return const LoadingView();
          }

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(inventorySummaryProvider);
              if (canReadSales) ref.invalidate(salesSummaryProvider);
              if (canReadPurchases) ref.invalidate(purchasesSummaryProvider);
              if (canReadFinance) ref.invalidate(financeSummaryProvider);
              if (canReadAnalytics) ref.invalidate(dashboardAnalyticsProvider);
              if (canReadSms) ref.invalidate(smsBalancesProvider);
            },
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  '${activeBiz.businessType} • ${activeBiz.defaultCurrency} • Role: ${activeBiz.roleCode}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final crossAxisCount = constraints.maxWidth >= 720 ? 3 : 2;
                    return GridView.count(
                      crossAxisCount: crossAxisCount,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: crossAxisCount == 3 ? 1.45 : 1.15,
                      children: [
                        MetricCard(
                          label: 'Active Products',
                          value: '${summary.totalProducts}',
                          subtitle: '${summary.archivedProducts} archived',
                          icon: Icons.inventory_2_outlined,
                          onTap: () => context.go('/products'),
                        ),
                        MetricCard(
                          label: 'Categories',
                          value: '${summary.totalCategories}',
                          subtitle: 'Active catalog groups',
                          icon: Icons.category_outlined,
                          onTap: () => context.push('/categories'),
                        ),
                        MetricCard(
                          label: 'Total Stock Units',
                          value: Formatters.decimalPlain(
                            summary.totalStockQuantity,
                          ),
                          subtitle: 'Combined unit count',
                          icon: Icons.layers_outlined,
                          accentColor: AppTheme.secondaryAmber,
                          onTap: () => context.push('/inventory'),
                        ),
                        MetricCard(
                          label: 'Low-Stock Items',
                          value: '${summary.lowStockCount}',
                          subtitle: summary.lowStockCount > 0
                              ? 'At or below threshold'
                              : 'All levels healthy',
                          icon: Icons.warning_amber_rounded,
                          accentColor: summary.lowStockCount > 0
                              ? AppTheme.warningAmber
                              : AppTheme.successGreen,
                          onTap: () => context.push('/inventory'),
                        ),
                        MetricCard(
                          label: 'Out-of-Stock',
                          value: '${summary.outOfStockCount}',
                          subtitle: summary.outOfStockCount > 0
                              ? 'Zero available stock'
                              : 'No stockouts',
                          icon: Icons.remove_shopping_cart_outlined,
                          accentColor: summary.outOfStockCount > 0
                              ? AppTheme.errorRed
                              : AppTheme.successGreen,
                          onTap: () => context.push('/inventory'),
                        ),
                        MetricCard(
                          label: 'Stock Cost Value',
                          value: Formatters.money(
                            summary.totalInventoryCostValue,
                            currency: summary.currency,
                          ),
                          subtitle: 'At purchase cost',
                          icon: Icons.account_balance_wallet_outlined,
                        ),
                        if (salesSummary != null)
                          MetricCard(
                            label: 'Sales Revenue',
                            value: Formatters.money(
                              salesSummary.totalRevenue,
                              currency: salesSummary.currency,
                            ),
                            subtitle:
                                'Receivable: ${Formatters.money(salesSummary.totalOutstanding, currency: salesSummary.currency)}',
                            icon: Icons.point_of_sale_rounded,
                            accentColor: AppTheme.successGreen,
                            onTap: () => context.go('/sales'),
                          ),
                        if (purchasesSummary != null)
                          MetricCard(
                            label: 'Purchases Value',
                            value: Formatters.money(
                              purchasesSummary.totalPurchasedValue,
                              currency: purchasesSummary.currency,
                            ),
                            subtitle:
                                'Payable: ${Formatters.money(purchasesSummary.totalOutstanding, currency: purchasesSummary.currency)}',
                            icon: Icons.shopping_bag_rounded,
                            accentColor: AppTheme.secondaryAmber,
                            onTap: () => context.go('/purchases'),
                          ),
                        if (financeSummary != null)
                          MetricCard(
                            label: 'Cash & Bank',
                            value: Formatters.money(
                              financeSummary.totalCashAndBank,
                              currency: financeSummary.currency,
                            ),
                            subtitle:
                                'Expenses: ${Formatters.money(financeSummary.totalOperatingExpenses, currency: financeSummary.currency)}',
                            icon: Icons.account_balance_outlined,
                            accentColor: AppTheme.successGreen,
                            onTap: () => context.push('/finance'),
                          ),
                        if (dashAnalytics != null)
                          MetricCard(
                            label: 'Net Profit (Month)',
                            value: Formatters.money(
                              dashAnalytics.netProfit,
                              currency: dashAnalytics.currency,
                            ),
                            subtitle: dashAnalytics.netProfitMarginPct != null
                                ? 'Margin ${dashAnalytics.netProfitMarginPct!.toStringAsFixed(1)}%'
                                : 'Tap for reports',
                            icon: Icons.analytics_outlined,
                            accentColor: dashAnalytics.netProfit >= Decimal.zero
                                ? AppTheme.successGreen
                                : AppTheme.errorRed,
                            onTap: () => context.push('/analytics'),
                          ),
                        if (smsBalances != null)
                          MetricCard(
                            label: 'Telebirr + Bank (SMS)',
                            value: Formatters.money(
                              smsBalances.totalBalance,
                              currency: smsBalances.currency,
                            ),
                            subtitle: smsBalances.accounts.isEmpty
                                ? 'Tap to enable SMS sync'
                                : smsBalances.accounts
                                      .take(2)
                                      .map(
                                        (a) =>
                                            '${a.providerCode.toUpperCase()}: ${Formatters.decimalPlain(a.balance)}',
                                      )
                                      .join(' • '),
                            icon: Icons.account_balance_wallet_rounded,
                            accentColor: AppTheme.primaryEmerald,
                            onTap: () => context.push('/sms'),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 22),
                Text(
                  'Quick Actions',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    if (activeBiz.hasPermission('sale:write'))
                      ActionChip(
                        avatar: const Icon(Icons.point_of_sale_outlined, size: 18),
                        label: const Text('New Sale'),
                        onPressed: () => context.push('/sales/new'),
                      ),
                    if (activeBiz.hasPermission('purchase:write'))
                      ActionChip(
                        avatar: const Icon(Icons.shopping_bag_outlined, size: 18),
                        label: const Text('New Purchase'),
                        onPressed: () => context.push('/purchases/new'),
                      ),
                    if (activeBiz.hasPermission('customer:read'))
                      ActionChip(
                        avatar: const Icon(Icons.people_outline_rounded, size: 18),
                        label: const Text('Customers'),
                        onPressed: () => context.push('/customers'),
                      ),
                    if (activeBiz.hasPermission('supplier:read'))
                      ActionChip(
                        avatar: const Icon(Icons.local_shipping_outlined, size: 18),
                        label: const Text('Suppliers'),
                        onPressed: () => context.push('/suppliers'),
                      ),
                    if (activeBiz.hasPermission('product:write'))
                      ActionChip(
                        avatar: const Icon(Icons.add_box_outlined, size: 18),
                        label: const Text('Add Product'),
                        onPressed: () => context.push('/products/new'),
                      ),
                    if (activeBiz.hasPermission('inventory:adjust'))
                      ActionChip(
                        avatar: const Icon(Icons.tune_rounded, size: 18),
                        label: const Text('Adjust Stock'),
                        onPressed: () => context.push('/inventory/adjust'),
                      ),
                    ActionChip(
                      avatar: const Icon(Icons.fact_check_outlined, size: 18),
                      label: const Text('Inventory'),
                      onPressed: () => context.push('/inventory'),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.category_outlined, size: 18),
                      label: const Text('Categories'),
                      onPressed: () => context.push('/categories'),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.list_alt_rounded, size: 18),
                      label: const Text('All Products'),
                      onPressed: () => context.go('/products'),
                    ),
                    if (activeBiz.hasPermission('membership:read'))
                      ActionChip(
                        avatar: const Icon(Icons.group_outlined, size: 18),
                        label: const Text('Team & Roles'),
                        onPressed: () => context.push('/team'),
                      ),
                    if (canReadFinance)
                      ActionChip(
                        avatar: const Icon(
                          Icons.account_balance_outlined,
                          size: 18,
                        ),
                        label: const Text('Finance Hub'),
                        onPressed: () => context.push('/finance'),
                      ),
                    if (canReadAnalytics)
                      ActionChip(
                        avatar: const Icon(Icons.analytics_outlined, size: 18),
                        label: const Text('Reports & P&L'),
                        onPressed: () => context.push('/analytics'),
                      ),
                    if (activeBiz.hasPermission('ai:read'))
                      ActionChip(
                        avatar: const Icon(Icons.auto_awesome_rounded, size: 18),
                        label: const Text('AI Assistant'),
                        onPressed: () => context.push('/ai'),
                      ),
                    if (activeBiz.hasPermission('sms:read'))
                      ActionChip(
                        avatar: const Icon(Icons.sms_outlined, size: 18),
                        label: const Text('SMS Intel'),
                        onPressed: () => context.push('/sms'),
                      ),
                    if (activeBiz.hasPermission('integrations:read'))
                      ActionChip(
                        avatar: const Icon(Icons.hub_outlined, size: 18),
                        label: const Text('Integrations'),
                        onPressed: () => context.push('/integrations'),
                      ),
                    ActionChip(
                      avatar: const Icon(Icons.cloud_sync_outlined, size: 18),
                      label: const Text('Offline Sync'),
                      onPressed: () => context.push('/offline'),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Recent Inventory Movements',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    TextButton(
                      onPressed: () => context.push('/inventory'),
                      child: const Text('View Ledger'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (summary.recentMovements.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          Icon(
                            Icons.history_toggle_off_rounded,
                            size: 32,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'No inventory movements recorded yet',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Add a product with opening stock or record a manual stock adjustment.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Card(
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: summary.recentMovements.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final mov = summary.recentMovements[index];
                        final isPositive = mov.quantityDelta >= Decimal.zero;
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: (isPositive
                                    ? AppTheme.successGreen
                                    : AppTheme.warningAmber)
                                .withValues(alpha: 0.12),
                            child: Icon(
                              isPositive
                                  ? Icons.arrow_downward_rounded
                                  : Icons.arrow_upward_rounded,
                              color: isPositive
                                  ? AppTheme.successGreen
                                  : AppTheme.warningAmber,
                              size: 20,
                            ),
                          ),
                          title: Text(
                            mov.productName,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            '${mov.movementLabel} • ${mov.reason}\nBy ${mov.performedByName} • ${Formatters.dateTime(mov.createdAt)}',
                          ),
                          isThreeLine: true,
                          trailing: Text(
                            '${isPositive ? '+' : ''}${Formatters.quantity(mov.quantityDelta, mov.productUnit)}',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: isPositive
                                  ? AppTheme.successGreen
                                  : AppTheme.warningAmber,
                            ),
                          ),
                          onTap: () =>
                              context.push('/products/${mov.productId}'),
                        );
                      },
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
