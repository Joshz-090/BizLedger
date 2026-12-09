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

/// Screen 13: Inventory overview with low-stock watch list and full movement ledger.
class InventoryOverviewScreen extends ConsumerWidget {
  const InventoryOverviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeBiz = ref.watch(activeBusinessProvider);
    final canAdjust = activeBiz?.hasPermission('inventory:adjust') ?? false;
    final summaryAsync = ref.watch(inventorySummaryProvider);
    final movementsAsync = ref.watch(inventoryMovementsProvider(null));
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Inventory')),
      floatingActionButton: canAdjust
          ? FloatingActionButton.extended(
              onPressed: () => context.push('/inventory/adjust'),
              icon: const Icon(Icons.tune_rounded),
              label: const Text('Adjust Stock'),
            )
          : null,
      body: summaryAsync.when(
        loading: () => const LoadingView(message: 'Loading inventory...'),
        error: (err, _) => ErrorStateView(
          message: err.toString(),
          onRetry: () {
            ref.invalidate(inventorySummaryProvider);
            ref.invalidate(inventoryMovementsProvider(null));
          },
        ),
        data: (summary) {
          if (summary == null) return const LoadingView();

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(inventorySummaryProvider);
              ref.invalidate(inventoryMovementsProvider(null));
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: MetricCard(
                        label: 'Low-Stock Items',
                        value: '${summary.lowStockCount}',
                        icon: Icons.warning_amber_rounded,
                        accentColor: summary.lowStockCount > 0
                            ? AppTheme.warningAmber
                            : AppTheme.successGreen,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: MetricCard(
                        label: 'Stock Value',
                        value: Formatters.money(
                          summary.totalInventoryCostValue,
                          currency: summary.currency,
                        ),
                        subtitle: 'Cost valuation',
                        icon: Icons.inventory_outlined,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Text(
                  'Low-Stock Watchlist',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                if (summary.lowStockProducts.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(18),
                      child: Text(
                        'All active products are above their minimum stock thresholds.',
                      ),
                    ),
                  )
                else
                  Card(
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: summary.lowStockProducts.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final p = summary.lowStockProducts[index];
                        return ListTile(
                          title: Text(
                            p.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            'Available: ${Formatters.quantity(p.currentStock, p.unit)} • Min: ${Formatters.quantity(p.minStockThreshold, p.unit)}',
                          ),
                          trailing: StockStatusBadge(
                            currentStock: p.currentStock,
                            isLowStock: p.isLowStock,
                            isArchived: p.isArchived,
                          ),
                          onTap: () => context.push('/products/${p.id}'),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 22),
                Text(
                  'Movement History',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                movementsAsync.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.all(20),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (err, _) => ErrorStateView(
                    message: err.toString(),
                    onRetry: () =>
                        ref.invalidate(inventoryMovementsProvider(null)),
                  ),
                  data: (page) {
                    if (page.items.isEmpty) {
                      return const Card(
                        child: Padding(
                          padding: EdgeInsets.all(18),
                          child: Text('No inventory movements recorded yet.'),
                        ),
                      );
                    }
                    return Card(
                      child: ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: page.items.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final mov = page.items[index];
                          final isPositive = mov.quantityDelta >= Decimal.zero;
                          return ListTile(
                            title: Text(
                              '${mov.productName} (${mov.movementLabel})',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              '${mov.reason}\n${Formatters.decimalPlain(mov.quantityBefore)} → ${Formatters.decimalPlain(mov.quantityAfter)} ${Formatters.unitLabel(mov.productUnit)} • ${mov.performedByName} • ${Formatters.dateTime(mov.createdAt)}',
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
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
