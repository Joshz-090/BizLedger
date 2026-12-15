import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/suppliers/presentation/supplier_controller.dart';

class SupplierListScreen extends ConsumerStatefulWidget {
  const SupplierListScreen({super.key});

  @override
  ConsumerState<SupplierListScreen> createState() => _SupplierListScreenState();
}

class _SupplierListScreenState extends ConsumerState<SupplierListScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeBiz = ref.watch(activeBusinessProvider);
    if (activeBiz == null) {
      return const EmptyStateView(
        icon: Icons.local_shipping_outlined,
        title: 'No business selected',
        subtitle: 'Select a business to view suppliers.',
      );
    }

    final filter = ref.watch(supplierFilterProvider);
    final suppliersAsync = ref.watch(suppliersProvider);
    final canWrite = activeBiz.hasPermission('supplier:write');
    final currency = activeBiz.defaultCurrency;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Suppliers'),
        actions: [
          FilterChip(
            label: const Text('Inactive'),
            selected: filter.includeInactive,
            onSelected: (v) =>
                ref.read(supplierFilterProvider.notifier).setIncludeInactive(v),
          ),
          const SizedBox(width: 12),
        ],
      ),
      floatingActionButton: canWrite
          ? FloatingActionButton.extended(
              heroTag: 'fab_suppliers',
              onPressed: () => context.push('/suppliers/new'),
              icon: const Icon(Icons.add_business_rounded),
              label: const Text('Add Supplier'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search suppliers by name, contact, or phone...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () {
                          _searchController.clear();
                          ref
                              .read(supplierFilterProvider.notifier)
                              .setSearch('');
                        },
                      )
                    : null,
              ),
              onChanged: (value) =>
                  ref.read(supplierFilterProvider.notifier).setSearch(value),
            ),
          ),
          Expanded(
            child: suppliersAsync.when(
              loading: () => const LoadingView(message: 'Loading suppliers...'),
              error: (err, _) => ErrorStateView(
                message: err.toString(),
                onRetry: () => ref.invalidate(suppliersProvider),
              ),
              data: (page) {
                if (page.items.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.local_shipping_outlined,
                    title: 'No suppliers found',
                    subtitle: filter.search.isNotEmpty
                        ? 'Try a different search term.'
                        : 'Register wholesalers and vendors you purchase inventory from.',
                    actionLabel: canWrite && filter.search.isEmpty
                        ? 'Add Supplier'
                        : null,
                    onAction: canWrite && filter.search.isEmpty
                        ? () => context.push('/suppliers/new')
                        : null,
                  );
                }

                return RefreshIndicator(
                  onRefresh: () async => ref.invalidate(suppliersProvider),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                    itemCount: page.items.length + (page.hasMore ? 1 : 0),
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      if (index >= page.items.length) {
                        return Center(
                          child: OutlinedButton(
                            onPressed: page.isLoadingMore
                                ? null
                                : () => ref
                                    .read(suppliersProvider.notifier)
                                    .loadMore(),
                            child: Text(
                              page.isLoadingMore ? 'Loading...' : 'Load More',
                            ),
                          ),
                        );
                      }

                      final supplier = page.items[index];
                      final hasPayable =
                          supplier.outstandingBalance > Decimal.zero;

                      return Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          leading: CircleAvatar(
                            backgroundColor: supplier.isActive
                                ? Theme.of(context)
                                    .colorScheme
                                    .primary
                                    .withValues(alpha: 0.12)
                                : Theme.of(context)
                                    .colorScheme
                                    .outline
                                    .withValues(alpha: 0.15),
                            child: Icon(
                              Icons.local_shipping_outlined,
                              color: supplier.isActive
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context).colorScheme.outline,
                            ),
                          ),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  supplier.name,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                              ),
                              if (!supplier.isActive)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .outline
                                        .withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Text(
                                    'Inactive',
                                    style: TextStyle(fontSize: 11),
                                  ),
                                ),
                            ],
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 2),
                              Text(
                                [
                                  if (supplier.contactPerson != null)
                                    supplier.contactPerson!,
                                  if (supplier.phone != null) supplier.phone!,
                                  '${supplier.totalPurchasesCount} purchases',
                                ].join(' • '),
                              ),
                              if (hasPayable) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Payable due: ${Formatters.money(supplier.outstandingBalance, currency: currency)}',
                                  style: const TextStyle(
                                    color: AppTheme.warningAmber,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () =>
                              context.push('/suppliers/${supplier.id}'),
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
