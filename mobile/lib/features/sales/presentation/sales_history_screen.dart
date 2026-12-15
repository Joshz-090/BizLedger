import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/sales/presentation/sale_controller.dart';
import 'package:bizledger/features/sales/presentation/sales_dashboard_screen.dart';

class SalesHistoryScreen extends ConsumerStatefulWidget {
  const SalesHistoryScreen({super.key});

  @override
  ConsumerState<SalesHistoryScreen> createState() => _SalesHistoryScreenState();
}

class _SalesHistoryScreenState extends ConsumerState<SalesHistoryScreen> {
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
        icon: Icons.receipt_long_outlined,
        title: 'No business selected',
        subtitle: 'Select a business to view sales history.',
      );
    }

    final filter = ref.watch(saleFilterProvider);
    final salesAsync = ref.watch(salesProvider);
    final canWrite = activeBiz.hasPermission('sale:write');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sales History'),
      ),
      floatingActionButton: canWrite
          ? FloatingActionButton.extended(
              heroTag: 'fab_sales_history',
              onPressed: () => context.push('/sales/new'),
              icon: const Icon(Icons.add_rounded),
              label: const Text('New Sale'),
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
                    hintText: 'Search by invoice # or notes...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded),
                            onPressed: () {
                              _searchCtrl.clear();
                              ref
                                  .read(saleFilterProvider.notifier)
                                  .setSearch('');
                            },
                          )
                        : null,
                  ),
                  onChanged: (v) =>
                      ref.read(saleFilterProvider.notifier).setSearch(v),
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
                            ref.read(saleFilterProvider.notifier).reset(),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Completed'),
                        selected: filter.status == 'completed',
                        onSelected: (sel) => ref
                            .read(saleFilterProvider.notifier)
                            .setStatus(sel ? 'completed' : null),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Draft'),
                        selected: filter.status == 'draft',
                        onSelected: (sel) => ref
                            .read(saleFilterProvider.notifier)
                            .setStatus(sel ? 'draft' : null),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Unpaid'),
                        selected: filter.paymentStatus == 'unpaid',
                        onSelected: (sel) => ref
                            .read(saleFilterProvider.notifier)
                            .setPaymentStatus(sel ? 'unpaid' : null),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Partial'),
                        selected: filter.paymentStatus == 'partial',
                        onSelected: (sel) => ref
                            .read(saleFilterProvider.notifier)
                            .setPaymentStatus(sel ? 'partial' : null),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: salesAsync.when(
              loading: () => const LoadingView(message: 'Loading sales...'),
              error: (err, _) => ErrorStateView(
                message: err.toString(),
                onRetry: () => ref.invalidate(salesProvider),
              ),
              data: (page) {
                if (page.items.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.receipt_long_outlined,
                    title: 'No matching sales',
                    subtitle: 'No invoices match the selected filters.',
                    actionLabel: canWrite ? 'Create Sale' : null,
                    onAction:
                        canWrite ? () => context.push('/sales/new') : null,
                  );
                }
                return RefreshIndicator(
                  onRefresh: () async => ref.invalidate(salesProvider),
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
                                : () =>
                                    ref.read(salesProvider.notifier).loadMore(),
                            child: Text(
                              page.isLoadingMore ? 'Loading...' : 'Load More',
                            ),
                          ),
                        );
                      }
                      return SaleListCard(sale: page.items[index]);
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
