import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bizledger/core/l10n/locale_controller.dart';
import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/barcode_scanner_sheet.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/categories/presentation/category_controller.dart';
import 'package:bizledger/features/products/presentation/product_controller.dart';

/// Screen 9: Searchable, filterable product catalog list.
class ProductListScreen extends ConsumerStatefulWidget {
  const ProductListScreen({super.key});

  @override
  ConsumerState<ProductListScreen> createState() => _ProductListScreenState();
}

class _ProductListScreenState extends ConsumerState<ProductListScreen> {
  final _searchController = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _searchController.text = ref.read(productFilterProvider).search;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) {
        ref.read(productFilterProvider.notifier).setSearch(value);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final activeBiz = ref.watch(activeBusinessProvider);
    final currency = activeBiz?.defaultCurrency ?? 'ETB';
    final canWrite = activeBiz?.hasPermission('product:write') ?? false;
    final filter = ref.watch(productFilterProvider);
    final productsAsync = ref.watch(productsProvider);
    final categoriesAsync = ref.watch(categoriesProvider(false));
    final s = ref.watch(appStringsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.tr('Products')),
        actions: [
          IconButton(
            tooltip: s.tr('Categories'),
            onPressed: () => context.push('/categories'),
            icon: const Icon(Icons.category_outlined),
          ),
        ],
      ),
      floatingActionButton: canWrite
          ? FloatingActionButton.extended(
              heroTag: 'fab_products',
              onPressed: () => context.push('/products/new'),
              icon: const Icon(Icons.add),
              label: Text(s.tr('Add Product')),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: s.tr('Search by name, SKU, or barcode...'),
                prefixIcon: const Icon(Icons.search),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Scan Barcode',
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                      onPressed: () async {
                        final code = await showBarcodeScannerSheet(
                          context,
                          title: 'Search by Barcode',
                        );
                        if (code != null && mounted) {
                          _searchController.text = code;
                          ref.read(productFilterProvider.notifier).setSearch(code);
                          setState(() {});
                        }
                      },
                    ),
                    if (_searchController.text.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          ref
                              .read(productFilterProvider.notifier)
                              .setSearch('');
                          setState(() {});
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                FilterChip(
                  label: const Text('Low Stock'),
                  selected: filter.lowStockOnly,
                  onSelected: (v) => ref
                      .read(productFilterProvider.notifier)
                      .setLowStockOnly(v),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('Archived'),
                  selected: filter.includeArchived,
                  onSelected: (v) => ref
                      .read(productFilterProvider.notifier)
                      .setIncludeArchived(v),
                ),
                const SizedBox(width: 8),
                categoriesAsync.maybeWhen(
                  data: (cats) => Row(
                    children: [
                      ChoiceChip(
                        label: const Text('All Categories'),
                        selected: filter.categoryId == null,
                        onSelected: (_) => ref
                            .read(productFilterProvider.notifier)
                            .setCategory(null),
                      ),
                      for (final cat in cats) ...[
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: Text(cat.name),
                          selected: filter.categoryId == cat.id,
                          onSelected: (_) => ref
                              .read(productFilterProvider.notifier)
                              .setCategory(
                                filter.categoryId == cat.id ? null : cat.id,
                              ),
                        ),
                      ],
                    ],
                  ),
                  orElse: () => const SizedBox.shrink(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: productsAsync.when(
              loading: () => const LoadingView(message: 'Loading products...'),
              error: (err, _) => ErrorStateView(
                message: err.toString(),
                onRetry: () => ref.invalidate(productsProvider),
              ),
              data: (page) {
                if (page.items.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.inventory_2_outlined,
                    title: 'No products found',
                    subtitle: filter.search.isNotEmpty ||
                            filter.categoryId != null ||
                            filter.lowStockOnly
                        ? 'Try clearing your search or filters.'
                        : 'Add your first product with unit, pricing, and opening stock.',
                    actionLabel: canWrite ? 'Add Product' : null,
                    onAction: canWrite ? () => context.push('/products/new') : null,
                  );
                }

                return RefreshIndicator(
                  onRefresh: () async => ref.invalidate(productsProvider),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    itemCount: page.items.length + (page.hasMore ? 1 : 0),
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      if (index == page.items.length) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: OutlinedButton(
                            onPressed: page.isLoadingMore
                                ? null
                                : () => ref
                                    .read(productsProvider.notifier)
                                    .loadMore(),
                            child: Text(
                              page.isLoadingMore
                                  ? 'Loading more...'
                                  : 'Load More (${page.items.length} of ${page.total})',
                            ),
                          ),
                        );
                      }
                      final product = page.items[index];
                      return Card(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => context.push('/products/${product.id}'),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: [
                                if (product.imageUrl != null &&
                                    product.imageUrl!.trim().isNotEmpty) ...[
                                  ProductImageThumbnail(
                                    imagePathOrUrl: product.imageUrl,
                                    size: 54,
                                    borderRadius: 12,
                                  ),
                                  const SizedBox(width: 12),
                                ],
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              product.name,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleMedium
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w700,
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
                                      const SizedBox(height: 4),
                                      Text(
                                        [
                                          'SKU: ${product.sku}',
                                          if (product.categoryName != null)
                                            product.categoryName!,
                                        ].join(' • '),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                      ),
                                      const SizedBox(height: 10),
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            Formatters.money(
                                              product.sellingPrice,
                                              currency: currency,
                                            ),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          Text(
                                            'Stock: ${Formatters.quantity(product.currentStock, product.unit)}',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w600,
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .primary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
