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
import 'package:bizledger/features/products/presentation/product_controller.dart';

enum _StockStatusFilter { all, low, outOfStock, normal }

/// Screen 13: Inventory overview, current stock levels with filters, and movement ledger.
class InventoryOverviewScreen extends ConsumerStatefulWidget {
  const InventoryOverviewScreen({super.key});

  @override
  ConsumerState<InventoryOverviewScreen> createState() =>
      _InventoryOverviewScreenState();
}

class _InventoryOverviewScreenState
    extends ConsumerState<InventoryOverviewScreen> {
  _StockStatusFilter _statusFilter = _StockStatusFilter.all;
  String _stockQuery = '';

  @override
  Widget build(BuildContext context) {
    final activeBiz = ref.watch(activeBusinessProvider);
    final canAdjust = activeBiz?.hasPermission('inventory:adjust') ?? false;
    final summaryAsync = ref.watch(inventorySummaryProvider);
    final movementsAsync = ref.watch(inventoryMovementsProvider(null));
    final productsAsync = ref.watch(productsProvider);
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
            ref.invalidate(productsProvider);
          },
        ),
        data: (summary) {
          if (summary == null) return const LoadingView();

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(inventorySummaryProvider);
              ref.invalidate(inventoryMovementsProvider(null));
              ref.invalidate(productsProvider);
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
                        subtitle: '${summary.outOfStockCount} out of stock',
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
                  'Current Stock Levels',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  onChanged: (v) => setState(() => _stockQuery = v.trim().toLowerCase()),
                  decoration: const InputDecoration(
                    hintText: 'Filter stock list by product name or SKU...',
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('All'),
                        selected: _statusFilter == _StockStatusFilter.all,
                        onSelected: (_) =>
                            setState(() => _statusFilter = _StockStatusFilter.all),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Low Stock'),
                        selected: _statusFilter == _StockStatusFilter.low,
                        onSelected: (_) =>
                            setState(() => _statusFilter = _StockStatusFilter.low),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Out of Stock'),
                        selected: _statusFilter == _StockStatusFilter.outOfStock,
                        onSelected: (_) => setState(
                          () => _statusFilter = _StockStatusFilter.outOfStock,
                        ),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Normal'),
                        selected: _statusFilter == _StockStatusFilter.normal,
                        onSelected: (_) => setState(
                          () => _statusFilter = _StockStatusFilter.normal,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                productsAsync.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => Text(e.toString()),
                  data: (page) {
                    final filtered = page.items.where((p) {
                      if (p.isArchived) return false;
                      if (_stockQuery.isNotEmpty &&
                          !p.name.toLowerCase().contains(_stockQuery) &&
                          !p.sku.toLowerCase().contains(_stockQuery)) {
                        return false;
                      }
                      return switch (_statusFilter) {
                        _StockStatusFilter.all => true,
                        _StockStatusFilter.low =>
                          p.isLowStock && p.currentStock > Decimal.zero,
                        _StockStatusFilter.outOfStock =>
                          p.currentStock <= Decimal.zero,
                        _StockStatusFilter.normal => !p.isLowStock,
                      };
                    }).toList(growable: false);

                    if (filtered.isEmpty) {
                      return const Card(
                        child: Padding(
                          padding: EdgeInsets.all(18),
                          child: Text('No products match the selected stock filter.'),
                        ),
                      );
                    }

                    return Card(
                      child: ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final p = filtered[index];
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
                    );
                  },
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
                              '${mov.reason}${mov.notes != null ? ' • ${mov.notes}' : ''}\n${Formatters.decimalPlain(mov.quantityBefore)} → ${Formatters.decimalPlain(mov.quantityAfter)} ${Formatters.unitLabel(mov.productUnit)} • ${mov.performedByName} • ${Formatters.dateTime(mov.createdAt)}',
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
