import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/purchases/presentation/purchase_controller.dart';
import 'package:bizledger/features/purchases/presentation/purchases_dashboard_screen.dart';

class PurchasesHistoryScreen extends ConsumerStatefulWidget {
  const PurchasesHistoryScreen({super.key});

  @override
  ConsumerState<PurchasesHistoryScreen> createState() =>
      _PurchasesHistoryScreenState();
}

class _PurchasesHistoryScreenState
    extends ConsumerState<PurchasesHistoryScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeBiz = ref.watch(activeBusinessProvider);
    if (activeBiz == null) {
      return const EmptyStateView(
        icon: Icons.shopping_bag_outlined,
        title: 'No business selected',
        subtitle: 'Select a business to view purchase history.',
      );
    }

    final filter = ref.watch(purchaseFilterProvider);
    final purchasesAsync = ref.watch(purchasesProvider);
    final canWrite = activeBiz.hasPermission('purchase:write');

    return Scaffold(
      appBar: AppBar(title: const Text('Purchase History')),
      floatingActionButton: canWrite
          ? FloatingActionButton.extended(
              heroTag: 'fab_purchases_history',
              onPressed: () => context.push('/purchases/new'),
              icon: const Icon(Icons.add_rounded),
              label: const Text('New Purchase'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              children: [
                TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    hintText: 'Search by reference # or notes...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded),
                            onPressed: () {
                              _searchCtrl.clear();
                              ref
                                  .read(purchaseFilterProvider.notifier)
                                  .setSearch('');
                            },
                          )
                        : null,
                  ),
                  onChanged: (v) =>
                      ref.read(purchaseFilterProvider.notifier).setSearch(v),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('All'),
                        selected: filter.status == null &&
                            filter.paymentStatus == null,
                        onSelected: (_) =>
                            ref.read(purchaseFilterProvider.notifier).reset(),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Received'),
                        selected: filter.status == 'received',
                        onSelected: (sel) => ref
                            .read(purchaseFilterProvider.notifier)
                            .setStatus(sel ? 'received' : null),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Ordered'),
                        selected: filter.status == 'ordered',
                        onSelected: (sel) => ref
                            .read(purchaseFilterProvider.notifier)
                            .setStatus(sel ? 'ordered' : null),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Unpaid'),
                        selected: filter.paymentStatus == 'unpaid',
                        onSelected: (sel) => ref
                            .read(purchaseFilterProvider.notifier)
                            .setPaymentStatus(sel ? 'unpaid' : null),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: purchasesAsync.when(
              loading: () =>
                  const LoadingView(message: 'Loading purchases...'),
              error: (err, _) => ErrorStateView(
                message: err.toString(),
                onRetry: () => ref.invalidate(purchasesProvider),
              ),
              data: (page) {
                if (page.items.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.shopping_bag_outlined,
                    title: 'No matching purchases',
                    subtitle: 'No purchases match the selected filters.',
                    actionLabel: canWrite ? 'Record Purchase' : null,
                    onAction:
                        canWrite ? () => context.push('/purchases/new') : null,
                  );
                }
                return RefreshIndicator(
                  onRefresh: () async => ref.invalidate(purchasesProvider),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                    itemCount: page.items.length + (page.hasMore ? 1 : 0),
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, index) {
                      if (index >= page.items.length) {
                        return Center(
                          child: OutlinedButton(
                            onPressed: page.isLoadingMore
                                ? null
                                : () => ref
                                    .read(purchasesProvider.notifier)
                                    .loadMore(),
                            child: Text(
                              page.isLoadingMore ? 'Loading...' : 'Load More',
                            ),
                          ),
                        );
                      }
                      return PurchaseListCard(purchase: page.items[index]);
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
