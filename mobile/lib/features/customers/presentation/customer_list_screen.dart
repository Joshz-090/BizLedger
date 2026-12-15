import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/customers/presentation/customer_controller.dart';

class CustomerListScreen extends ConsumerStatefulWidget {
  const CustomerListScreen({super.key});

  @override
  ConsumerState<CustomerListScreen> createState() => _CustomerListScreenState();
}

class _CustomerListScreenState extends ConsumerState<CustomerListScreen> {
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
        icon: Icons.people_outline_rounded,
        title: 'No business selected',
        subtitle: 'Select a business to view customers.',
      );
    }

    final filter = ref.watch(customerFilterProvider);
    final customersAsync = ref.watch(customersProvider);
    final canWrite = activeBiz.hasPermission('customer:write');
    final currency = activeBiz.defaultCurrency;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Customers'),
        actions: [
          FilterChip(
            label: const Text('Inactive'),
            selected: filter.includeInactive,
            onSelected: (v) =>
                ref.read(customerFilterProvider.notifier).setIncludeInactive(v),
          ),
          const SizedBox(width: 12),
        ],
      ),
      floatingActionButton: canWrite
          ? FloatingActionButton.extended(
              heroTag: 'fab_customers',
              onPressed: () => context.push('/customers/new'),
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('Add Customer'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              children: [
                TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'Search customers by name, phone, or email...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded),
                            onPressed: () {
                              _searchController.clear();
                              ref
                                  .read(customerFilterProvider.notifier)
                                  .setSearch('');
                            },
                          )
                        : null,
                  ),
                  onChanged: (value) => ref
                      .read(customerFilterProvider.notifier)
                      .setSearch(value),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('All'),
                        selected: filter.customerType == null,
                        onSelected: (_) => ref
                            .read(customerFilterProvider.notifier)
                            .setCustomerType(null),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Individual'),
                        selected: filter.customerType == 'individual',
                        onSelected: (_) => ref
                            .read(customerFilterProvider.notifier)
                            .setCustomerType('individual'),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Organization'),
                        selected: filter.customerType == 'organization',
                        onSelected: (_) => ref
                            .read(customerFilterProvider.notifier)
                            .setCustomerType('organization'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: customersAsync.when(
              loading: () => const LoadingView(message: 'Loading customers...'),
              error: (err, _) => ErrorStateView(
                message: err.toString(),
                onRetry: () => ref.invalidate(customersProvider),
              ),
              data: (page) {
                if (page.items.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.people_outline_rounded,
                    title: 'No customers found',
                    subtitle: filter.search.isNotEmpty
                        ? 'Try adjusting your search or filters.'
                        : 'Add repeat buyers and organization clients to track sales and balances.',
                    actionLabel: canWrite && filter.search.isEmpty
                        ? 'Add Customer'
                        : null,
                    onAction: canWrite && filter.search.isEmpty
                        ? () => context.push('/customers/new')
                        : null,
                  );
                }

                return RefreshIndicator(
                  onRefresh: () async => ref.invalidate(customersProvider),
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
                                    .read(customersProvider.notifier)
                                    .loadMore(),
                            child: Text(
                              page.isLoadingMore ? 'Loading...' : 'Load More',
                            ),
                          ),
                        );
                      }

                      final customer = page.items[index];
                      final hasBalance =
                          customer.outstandingBalance > Decimal.zero;

                      return Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          leading: CircleAvatar(
                            backgroundColor: customer.isActive
                                ? Theme.of(context)
                                    .colorScheme
                                    .primary
                                    .withValues(alpha: 0.12)
                                : Theme.of(context)
                                    .colorScheme
                                    .outline
                                    .withValues(alpha: 0.15),
                            child: Icon(
                              customer.customerType == 'organization'
                                  ? Icons.business_rounded
                                  : Icons.person_rounded,
                              color: customer.isActive
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context).colorScheme.outline,
                            ),
                          ),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  customer.name,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                              ),
                              if (!customer.isActive)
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
                                  if (customer.phone != null) customer.phone!,
                                  customer.customerType == 'organization'
                                      ? 'Organization'
                                      : 'Individual',
                                  '${customer.totalSalesCount} sales',
                                ].join(' • '),
                              ),
                              if (hasBalance) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Balance due: ${Formatters.money(customer.outstandingBalance, currency: currency)}',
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
                              context.push('/customers/${customer.id}'),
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
