import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/purchases/presentation/purchase_controller.dart';
import 'package:bizledger/features/purchases/presentation/purchases_dashboard_screen.dart';
import 'package:bizledger/features/suppliers/presentation/supplier_controller.dart';

class SupplierDetailScreen extends ConsumerWidget {
  const SupplierDetailScreen({super.key, required this.supplierId});

  final String supplierId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeBiz = ref.watch(activeBusinessProvider);
    final detailAsync = ref.watch(supplierDetailProvider(supplierId));
    final currency = activeBiz?.defaultCurrency ?? 'ETB';
    final canWrite = activeBiz?.hasPermission('supplier:write') ?? false;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Supplier Details'),
        actions: [
          if (canWrite)
            IconButton(
              tooltip: 'Edit Supplier',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => context.push('/suppliers/$supplierId/edit'),
            ),
        ],
      ),
      body: detailAsync.when(
        loading: () => const LoadingView(),
        error: (err, _) => ErrorStateView(
          message: err.toString(),
          onRetry: () => ref.invalidate(supplierDetailProvider(supplierId)),
        ),
        data: (supplier) {
          if (supplier == null) {
            return const ErrorStateView(message: 'Supplier not found');
          }

          final purHistAsync =
              ref.watch(supplierPurchasesHistoryProvider(supplierId));
          final payHistAsync =
              ref.watch(supplierPaymentHistoryProvider(supplierId));

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(supplierDetailProvider(supplierId));
              ref.invalidate(supplierPurchasesHistoryProvider(supplierId));
              ref.invalidate(supplierPaymentHistoryProvider(supplierId));
            },
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                supplier.name,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            Chip(
                              label: Text(
                                supplier.isActive ? 'Active' : 'Inactive',
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 24),
                        if (supplier.contactPerson != null)
                          _InfoRow(
                            icon: Icons.person_outline_rounded,
                            label: 'Contact Person',
                            value: supplier.contactPerson!,
                          ),
                        if (supplier.phone != null)
                          _InfoRow(
                            icon: Icons.phone_outlined,
                            label: 'Phone',
                            value: supplier.phone!,
                          ),
                        if (supplier.email != null)
                          _InfoRow(
                            icon: Icons.email_outlined,
                            label: 'Email',
                            value: supplier.email!,
                          ),
                        if (supplier.taxId != null)
                          _InfoRow(
                            icon: Icons.assignment_ind_outlined,
                            label: 'TIN / Tax ID',
                            value: supplier.taxId!,
                          ),
                        if (supplier.address != null)
                          _InfoRow(
                            icon: Icons.location_on_outlined,
                            label: 'Address',
                            value: supplier.address!,
                          ),
                        if (supplier.notes != null)
                          _InfoRow(
                            icon: Icons.notes_rounded,
                            label: 'Notes',
                            value: supplier.notes!,
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: MetricCard(
                        label: 'Payable Balance',
                        value: Formatters.money(
                          supplier.outstandingBalance,
                          currency: currency,
                        ),
                        icon: Icons.payments_outlined,
                        accentColor: supplier.outstandingBalance > Decimal.zero
                            ? AppTheme.warningAmber
                            : AppTheme.successGreen,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: MetricCard(
                        label: 'Total Purchases (${supplier.totalPurchasesCount})',
                        value: Formatters.money(
                          supplier.totalPurchasesAmount,
                          currency: currency,
                        ),
                        icon: Icons.shopping_bag_outlined,
                        accentColor: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  'Purchase History',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                purHistAsync.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => Text('Failed to load purchases: $e'),
                  data: (purchases) {
                    if (purchases.isEmpty) {
                      return const Card(
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Text(
                            'No purchases recorded for this supplier yet.',
                          ),
                        ),
                      );
                    }
                    return Column(
                      children: purchases
                          .map(
                            (p) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: PurchaseListCard(purchase: p),
                            ),
                          )
                          .toList(growable: false),
                    );
                  },
                ),
                const SizedBox(height: 16),
                Text(
                  'Payment History',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                payHistAsync.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => Text('Failed to load payments: $e'),
                  data: (payments) {
                    if (payments.isEmpty) {
                      return const Card(
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('No supplier payments recorded yet.'),
                        ),
                      );
                    }
                    return Column(
                      children: payments
                          .map(
                            (p) => Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                title: Text(
                                  Formatters.money(
                                    p.amount,
                                    currency: currency,
                                  ),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                subtitle: Text(
                                  '${p.referenceNumberDoc ?? ''} • ${p.paymentMethod} • ${Formatters.dateTime(p.paymentDate)}',
                                ),
                                trailing: Text(p.status.toUpperCase()),
                              ),
                            ),
                          )
                          .toList(growable: false),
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

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
                Text(value),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
