import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/l10n/locale_controller.dart';
import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/dashboard/data/dashboard_repository.dart';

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

    final overviewAsync = ref.watch(dashboardOverviewProvider);
    final canReadFinance = activeBiz.hasPermission('finance:read');
    final canReadAnalytics = activeBiz.hasPermission('analytics:read');
    final theme = Theme.of(context);
    final s = ref.watch(appStringsProvider);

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
            tooltip: s.tr('Notifications'),
            onPressed: () => context.push('/notifications'),
            icon: const Icon(Icons.notifications_outlined),
          ),
          if (activeBiz.hasPermission('ai:read'))
            IconButton(
              tooltip: s.tr('AI Business Assistant'),
              onPressed: () => context.push('/ai'),
              icon: const Icon(Icons.auto_awesome_outlined),
            ),
          IconButton(
            tooltip: s.tr('Categories'),
            onPressed: () => context.push('/categories'),
            icon: const Icon(Icons.category_outlined),
          ),
          IconButton(
            tooltip: s.settings,
            onPressed: () => context.go('/settings'),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: overviewAsync.when(
        loading: () => const LoadingView(message: 'Loading business overview...'),
        error: (err, _) => ErrorStateView(
          message: err.toString(),
          onRetry: () => ref.invalidate(dashboardOverviewProvider),
        ),
        data: (overview) {
          if (overview == null) {
            return const LoadingView();
          }
          final summary = overview.inventorySummary;
          final salesSummary = overview.salesSummary;
          final purchasesSummary = overview.purchasesSummary;
          final financeSummary = overview.financeSummary;
          final dashAnalytics = overview.dashboardAnalytics;
          final smsBalances = overview.smsBalances;

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(dashboardOverviewProvider);
            },
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  '${activeBiz.businessType} • ${activeBiz.defaultCurrency} • ${s.roleSubtitle(activeBiz.roleCode)}',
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
                          label: s.tr('Active Products'),
                          value: '${summary.totalProducts}',
                          subtitle: s.archivedSubtitle(summary.archivedProducts),
                          icon: Icons.inventory_2_outlined,
                          onTap: () => context.go('/products'),
                        ),
                        MetricCard(
                          label: s.tr('Categories'),
                          value: '${summary.totalCategories}',
                          subtitle: s.tr('Active catalog groups'),
                          icon: Icons.category_outlined,
                          onTap: () => context.push('/categories'),
                        ),
                        MetricCard(
                          label: s.tr('Total Stock Units'),
                          value: Formatters.decimalPlain(
                            summary.totalStockQuantity,
                          ),
                          subtitle: s.tr('Combined unit count'),
                          icon: Icons.layers_outlined,
                          accentColor: AppTheme.secondaryAmber,
                          onTap: () => context.push('/inventory'),
                        ),
                        MetricCard(
                          label: s.tr('Low-Stock Items'),
                          value: '${summary.lowStockCount}',
                          subtitle: summary.lowStockCount > 0
                              ? s.tr('At or below threshold')
                              : s.tr('All levels healthy'),
                          icon: Icons.warning_amber_rounded,
                          accentColor: summary.lowStockCount > 0
                              ? AppTheme.warningAmber
                              : AppTheme.successGreen,
                          onTap: () => context.push('/inventory'),
                        ),
                        MetricCard(
                          label: s.tr('Out-of-Stock'),
                          value: '${summary.outOfStockCount}',
                          subtitle: summary.outOfStockCount > 0
                              ? s.tr('Zero available stock')
                              : s.tr('No stockouts'),
                          icon: Icons.remove_shopping_cart_outlined,
                          accentColor: summary.outOfStockCount > 0
                              ? AppTheme.errorRed
                              : AppTheme.successGreen,
                          onTap: () => context.push('/inventory'),
                        ),
                        MetricCard(
                          label: s.tr('Stock Cost Value'),
                          value: Formatters.money(
                            summary.totalInventoryCostValue,
                            currency: summary.currency,
                          ),
                          subtitle: s.tr('At purchase cost'),
                          icon: Icons.account_balance_wallet_outlined,
                        ),
                        if (salesSummary != null)
                          MetricCard(
                            label: s.tr('Sales Revenue'),
                            value: Formatters.money(
                              salesSummary.totalRevenue,
                              currency: salesSummary.currency,
                            ),
                            subtitle: s.receivableSubtitle(
                              Formatters.money(
                                salesSummary.totalOutstanding,
                                currency: salesSummary.currency,
                              ),
                            ),
                            icon: Icons.point_of_sale_rounded,
                            accentColor: AppTheme.successGreen,
                            onTap: () => context.go('/sales'),
                          ),
                        if (purchasesSummary != null)
                          MetricCard(
                            label: s.tr('Purchases Value'),
                            value: Formatters.money(
                              purchasesSummary.totalPurchasedValue,
                              currency: purchasesSummary.currency,
                            ),
                            subtitle: s.payableSubtitle(
                              Formatters.money(
                                purchasesSummary.totalOutstanding,
                                currency: purchasesSummary.currency,
                              ),
                            ),
                            icon: Icons.shopping_bag_rounded,
                            accentColor: AppTheme.secondaryAmber,
                            onTap: () => context.go('/purchases'),
                          ),
                        if (financeSummary != null)
                          MetricCard(
                            label: s.tr('Cash & Bank'),
                            value: Formatters.money(
                              financeSummary.totalCashAndBank,
                              currency: financeSummary.currency,
                            ),
                            subtitle: s.expensesSubtitle(
                              Formatters.money(
                                financeSummary.totalOperatingExpenses,
                                currency: financeSummary.currency,
                              ),
                            ),
                            icon: Icons.account_balance_outlined,
                            accentColor: AppTheme.successGreen,
                            onTap: () => context.push('/finance'),
                          ),
                        if (dashAnalytics != null)
                          MetricCard(
                            label: s.tr('Net Profit (Month)'),
                            value: Formatters.money(
                              dashAnalytics.netProfit,
                              currency: dashAnalytics.currency,
                            ),
                            subtitle: dashAnalytics.netProfitMarginPct != null
                                ? s.marginSubtitle(
                                    dashAnalytics.netProfitMarginPct!,
                                  )
                                : s.tr('Tap for reports'),
                            icon: Icons.analytics_outlined,
                            accentColor: dashAnalytics.netProfit >= Decimal.zero
                                ? AppTheme.successGreen
                                : AppTheme.errorRed,
                            onTap: () => context.push('/analytics'),
                          ),
                        if (smsBalances != null)
                          MetricCard(
                            label: s.tr('Telebirr + Bank (SMS)'),
                            value: Formatters.money(
                              smsBalances.totalBalance,
                              currency: smsBalances.currency,
                            ),
                            subtitle: smsBalances.accounts.isEmpty
                                ? s.tr('Tap to enable SMS sync')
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
                  s.tr('Quick Actions'),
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
                        label: Text(s.tr('New Sale')),
                        onPressed: () => context.push('/sales/new'),
                      ),
                    if (activeBiz.hasPermission('purchase:write'))
                      ActionChip(
                        avatar: const Icon(Icons.shopping_bag_outlined, size: 18),
                        label: Text(s.tr('New Purchase')),
                        onPressed: () => context.push('/purchases/new'),
                      ),
                    if (activeBiz.hasPermission('customer:read'))
                      ActionChip(
                        avatar: const Icon(Icons.people_outline_rounded, size: 18),
                        label: Text(s.tr('Customers')),
                        onPressed: () => context.push('/customers'),
                      ),
                    if (activeBiz.hasPermission('supplier:read'))
                      ActionChip(
                        avatar: const Icon(Icons.local_shipping_outlined, size: 18),
                        label: Text(s.tr('Suppliers')),
                        onPressed: () => context.push('/suppliers'),
                      ),
                    if (activeBiz.hasPermission('product:write'))
                      ActionChip(
                        avatar: const Icon(Icons.add_box_outlined, size: 18),
                        label: Text(s.tr('Add Product')),
                        onPressed: () => context.push('/products/new'),
                      ),
                    if (activeBiz.hasPermission('inventory:adjust'))
                      ActionChip(
                        avatar: const Icon(Icons.tune_rounded, size: 18),
                        label: Text(s.tr('Adjust Stock')),
                        onPressed: () => context.push('/inventory/adjust'),
                      ),
                    ActionChip(
                      avatar: const Icon(Icons.fact_check_outlined, size: 18),
                      label: Text(s.tr('Inventory')),
                      onPressed: () => context.push('/inventory'),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.category_outlined, size: 18),
                      label: Text(s.tr('Categories')),
                      onPressed: () => context.push('/categories'),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.list_alt_rounded, size: 18),
                      label: Text(s.tr('All Products')),
                      onPressed: () => context.go('/products'),
                    ),
                    if (activeBiz.hasPermission('membership:read'))
                      ActionChip(
                        avatar: const Icon(Icons.group_outlined, size: 18),
                        label: Text(s.tr('Team & Roles')),
                        onPressed: () => context.push('/team'),
                      ),
                    if (canReadFinance)
                      ActionChip(
                        avatar: const Icon(
                          Icons.account_balance_outlined,
                          size: 18,
                        ),
                        label: Text(s.tr('Finance Hub')),
                        onPressed: () => context.push('/finance'),
                      ),
                    if (canReadAnalytics)
                      ActionChip(
                        avatar: const Icon(Icons.analytics_outlined, size: 18),
                        label: Text(s.tr('Reports & P&L')),
                        onPressed: () => context.push('/analytics'),
                      ),
                    if (activeBiz.hasPermission('ai:read'))
                      ActionChip(
                        avatar: const Icon(Icons.auto_awesome_rounded, size: 18),
                        label: Text(s.tr('AI Assistant')),
                        onPressed: () => context.push('/ai'),
                      ),
                    if (activeBiz.hasPermission('sms:read'))
                      ActionChip(
                        avatar: const Icon(Icons.sms_outlined, size: 18),
                        label: Text(s.tr('SMS Intel')),
                        onPressed: () => context.push('/sms'),
                      ),
                    if (activeBiz.hasPermission('integrations:read'))
                      ActionChip(
                        avatar: const Icon(Icons.hub_outlined, size: 18),
                        label: Text(s.tr('Integrations')),
                        onPressed: () => context.push('/integrations'),
                      ),
                    ActionChip(
                      avatar: const Icon(Icons.cloud_sync_outlined, size: 18),
                      label: Text(s.tr('Offline Sync')),
                      onPressed: () => context.push('/offline'),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      s.tr('Recent Inventory Movements'),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    TextButton(
                      onPressed: () => context.push('/inventory'),
                      child: Text(s.tr('View Ledger')),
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
                          Text(
                            s.tr('No inventory movements recorded yet'),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            s.tr(
                              'Add a product with opening stock or record a manual stock adjustment.',
                            ),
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
