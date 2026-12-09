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
            tooltip: 'Categories',
            onPressed: () => context.push('/categories'),
            icon: const Icon(Icons.category_outlined),
          ),
          IconButton(
            tooltip: 'Settings',
            onPressed: () => context.push('/settings'),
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
            onRefresh: () async => ref.invalidate(inventorySummaryProvider),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  '${activeBiz.businessType} • ${activeBiz.defaultCurrency}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final crossAxisCount = constraints.maxWidth >= 720 ? 4 : 2;
                    return GridView.count(
                      crossAxisCount: crossAxisCount,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: crossAxisCount == 4 ? 1.25 : 1.18,
                      children: [
                        MetricCard(
                          label: 'Total Products',
                          value: '${summary.totalProducts}',
                          subtitle: '${summary.archivedProducts} archived',
                          icon: Icons.inventory_2_outlined,
                          onTap: () => context.go('/products'),
                        ),
                        MetricCard(
                          label: 'Total Stock Units',
                          value: Formatters.decimalPlain(
                            summary.totalStockQuantity,
                          ),
                          subtitle: 'Combined across items',
                          icon: Icons.layers_outlined,
                          accentColor: AppTheme.secondaryAmber,
                          onTap: () => context.go('/inventory'),
                        ),
                        MetricCard(
                          label: 'Low-Stock Items',
                          value: '${summary.lowStockCount}',
                          subtitle: summary.lowStockCount > 0
                              ? 'Needs restock'
                              : 'All levels healthy',
                          icon: Icons.warning_amber_rounded,
                          accentColor: summary.lowStockCount > 0
                              ? AppTheme.warningAmber
                              : AppTheme.successGreen,
                          onTap: () => context.go('/inventory'),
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
                      avatar: const Icon(Icons.category_outlined, size: 18),
                      label: const Text('Categories'),
                      onPressed: () => context.push('/categories'),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.list_alt_rounded, size: 18),
                      label: const Text('All Products'),
                      onPressed: () => context.go('/products'),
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
                      onPressed: () => context.go('/inventory'),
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
