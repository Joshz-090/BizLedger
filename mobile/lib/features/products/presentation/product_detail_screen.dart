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

/// Screen 11: Product detail view with stock status, pricing, and movement history.
class ProductDetailScreen extends ConsumerWidget {
  const ProductDetailScreen({super.key, required this.productId});

  final String productId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeBiz = ref.watch(activeBusinessProvider);
    final currency = activeBiz?.defaultCurrency ?? 'ETB';
    final canWrite = activeBiz?.hasPermission('product:write') ?? false;
    final canAdjust = activeBiz?.hasPermission('inventory:adjust') ?? false;

    final productAsync = ref.watch(productDetailProvider(productId));
    final movementsAsync = ref.watch(inventoryMovementsProvider(productId));
    final theme = Theme.of(context);

    return productAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Product Details')),
        body: const LoadingView(message: 'Loading product...'),
      ),
      error: (err, _) => Scaffold(
        appBar: AppBar(title: const Text('Product Details')),
        body: ErrorStateView(
          message: err.toString(),
          onRetry: () => ref.invalidate(productDetailProvider(productId)),
        ),
      ),
      data: (product) {
        return Scaffold(
          appBar: AppBar(
            title: Text(product.name),
            actions: [
              if (canWrite)
                IconButton(
                  tooltip: 'Edit Product',
                  onPressed: () =>
                      context.push('/products/${product.id}/edit'),
                  icon: const Icon(Icons.edit_outlined),
                ),
              if (canWrite)
                PopupMenuButton<String>(
                  onSelected: (value) async {
                    try {
                      final archived = value == 'archive';
                      await ref
                          .read(productActionsProvider)
                          .setArchived(product.id, archived: archived);
                      if (context.mounted) {
                        showAppSnackBar(
                          context,
                          archived ? 'Product archived' : 'Product restored',
                        );
                      }
                    } catch (exc) {
                      if (context.mounted) {
                        showAppSnackBar(context, exc.toString(), isError: true);
                      }
                    }
                  },
                  itemBuilder: (_) => [
                    if (!product.isArchived)
                      const PopupMenuItem(
                        value: 'archive',
                        child: Text('Archive Product'),
                      )
                    else
                      const PopupMenuItem(
                        value: 'restore',
                        child: Text('Restore Product'),
                      ),
                  ],
                ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(productDetailProvider(productId));
              ref.invalidate(inventoryMovementsProvider(productId));
            },
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (product.imageUrl != null &&
                                product.imageUrl!.trim().isNotEmpty) ...[
                              ProductImageThumbnail(
                                imagePathOrUrl: product.imageUrl,
                                size: 64,
                                borderRadius: 14,
                              ),
                              const SizedBox(width: 12),
                            ],
                            Expanded(
                              child: Text(
                                product.name,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            StockStatusBadge(
                              currentStock: product.currentStock,
                              isLowStock: product.isLowStock,
                              isArchived: product.isArchived,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          [
                            'SKU: ${product.sku}',
                            if (product.barcode != null)
                              'Barcode: ${product.barcode}',
                            if (product.categoryName != null)
                              product.categoryName!,
                          ].join(' • '),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (product.description != null) ...[
                          const SizedBox(height: 10),
                          Text(product.description!),
                        ],
                        const Divider(height: 24),
                        Row(
                          children: [
                            Expanded(
                              child: _DetailStat(
                                label: 'Available Stock',
                                value: Formatters.quantity(
                                  product.currentStock,
                                  product.unit,
                                ),
                              ),
                            ),
                            Expanded(
                              child: _DetailStat(
                                label: 'Min Threshold',
                                value: Formatters.quantity(
                                  product.minStockThreshold,
                                  product.unit,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: _DetailStat(
                                label: 'Purchase Cost',
                                value: Formatters.money(
                                  product.purchaseCost,
                                  currency: currency,
                                ),
                              ),
                            ),
                            Expanded(
                              child: _DetailStat(
                                label: 'Selling Price',
                                value: Formatters.money(
                                  product.sellingPrice,
                                  currency: currency,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (canAdjust && !product.isArchived) ...[
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () => context.push(
                      '/inventory/adjust?productId=${product.id}',
                    ),
                    icon: const Icon(Icons.tune_rounded),
                    label: const Text('Adjust Stock'),
                  ),
                ],
                const SizedBox(height: 22),
                Text(
                  'Inventory Movement Ledger',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                movementsAsync.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (err, _) => ErrorStateView(
                    message: err.toString(),
                    onRetry: () =>
                        ref.invalidate(inventoryMovementsProvider(productId)),
                  ),
                  data: (page) {
                    if (page.items.isEmpty) {
                      return const Card(
                        child: Padding(
                          padding: EdgeInsets.all(20),
                          child: Text('No stock movements recorded yet.'),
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
                              mov.movementLabel,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              '${mov.reason}\n${Formatters.decimalPlain(mov.quantityBefore)} → ${Formatters.decimalPlain(mov.quantityAfter)} ${Formatters.unitLabel(mov.productUnit)} • By ${mov.performedByName}\n${Formatters.dateTime(mov.createdAt)}',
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
                          );
                        },
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DetailStat extends StatelessWidget {
  const _DetailStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
