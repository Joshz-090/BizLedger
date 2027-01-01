import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/l10n/locale_controller.dart';
import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/purchases/domain/purchase_model.dart';
import 'package:bizledger/features/purchases/presentation/purchase_controller.dart';

class PurchasesDashboardScreen extends ConsumerWidget {
  const PurchasesDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeBiz = ref.watch(activeBusinessProvider);
    if (activeBiz == null) {
      return const EmptyStateView(
        icon: Icons.shopping_bag_outlined,
        title: 'No business selected',
        subtitle: 'Select a business to manage inventory purchases.',
      );
    }

    final summaryAsync = ref.watch(purchasesSummaryProvider);
    final canWrite = activeBiz.hasPermission('purchase:write');
    final canReadSuppliers = activeBiz.hasPermission('supplier:read');
    final s = ref.watch(appStringsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.tr('Purchases')),
        actions: [
          if (canReadSuppliers)
            IconButton(
              tooltip: s.tr('Suppliers'),
              icon: const Icon(Icons.local_shipping_outlined),
              onPressed: () => context.push('/suppliers'),
            ),
          IconButton(
            tooltip: s.tr('Purchase History'),
            icon: const Icon(Icons.history_rounded),
            onPressed: () => context.push('/purchases/history'),
          ),
        ],
      ),
      floatingActionButton: canWrite
          ? FloatingActionButton.extended(
              heroTag: 'fab_purchases_dashboard',
              onPressed: () => context.push('/purchases/new'),
              icon: const Icon(Icons.add_box_outlined),
              label: Text(s.tr('New Purchase')),
            )
          : null,
      body: summaryAsync.when(
        loading: () =>
            const LoadingView(message: 'Loading purchases summary...'),
        error: (err, _) => ErrorStateView(
          message: err.toString(),
          onRetry: () => ref.invalidate(purchasesSummaryProvider),
        ),
        data: (summary) {
          if (summary == null) return const LoadingView();
          final currency = summary.currency;

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(purchasesSummaryProvider),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final cols = constraints.maxWidth >= 720 ? 3 : 2;
                    return GridView.count(
                      crossAxisCount: cols,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: cols == 3 ? 1.45 : 1.15,
                      children: [
                        MetricCard(
                          label: s.tr('Purchased Inventory'),
                          value: Formatters.money(
                            summary.totalPurchasedValue,
                            currency: currency,
                          ),
                          subtitle:
                              '${summary.receivedPurchasesCount} received • ${summary.orderedPurchasesCount} ordered',
                          icon: Icons.shopping_bag_rounded,
                          accentColor: Theme.of(context).colorScheme.primary,
                          onTap: () => context.push('/purchases/history'),
                        ),
                        MetricCard(
                          label: s.tr('Paid to Suppliers'),
                          value: Formatters.money(
                            summary.totalPaid,
                            currency: currency,
                          ),
                          subtitle: 'Drafts: ${summary.draftPurchasesCount}',
                          icon: Icons.payments_outlined,
                          accentColor: AppTheme.successGreen,
                        ),
                        MetricCard(
                          label: s.tr('Supplier Payables'),
                          value: Formatters.money(
                            summary.totalOutstanding,
                            currency: currency,
                          ),
                          subtitle: s.tr('Outstanding balances'),
                          icon: Icons.account_balance_outlined,
                          accentColor: summary.totalOutstanding > Decimal.zero
                              ? AppTheme.warningAmber
                              : AppTheme.successGreen,
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    if (canWrite)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: () => context.push('/purchases/new'),
                        icon: const Icon(Icons.add_rounded),
                        label: Text(s.tr('Record Purchase')),
                      ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                      ),
                      onPressed: () => context.push('/purchases/history'),
                      icon: const Icon(Icons.receipt_long_outlined),
                      label: Text(s.tr('All Purchases')),
                    ),
                    if (canReadSuppliers)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: () => context.push('/suppliers'),
                        icon: const Icon(Icons.local_shipping_outlined),
                        label: Text(s.tr('Suppliers')),
                      ),
                  ],
                ),
                const SizedBox(height: 22),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      s.tr('Recent Purchases'),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    TextButton(
                      onPressed: () => context.push('/purchases/history'),
                      child: Text(s.tr('See All')),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (summary.recentPurchases.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          Icon(
                            Icons.shopping_bag_outlined,
                            size: 36,
                            color: Theme.of(context).colorScheme.outline,
                          ),
                          const SizedBox(height: 10),
                          const Text('No purchases recorded yet'),
                          const SizedBox(height: 4),
                          Text(
                            'Record supplier restocks to update inventory and track payables.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ...summary.recentPurchases.map(
                    (pur) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: PurchaseListCard(purchase: pur),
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

class PurchaseListCard extends StatelessWidget {
  const PurchaseListCard({super.key, required this.purchase});

  final PurchaseModel purchase;

  Color _statusColor(BuildContext context) {
    return switch (purchase.status) {
      'received' => AppTheme.successGreen,
      'ordered' => Theme.of(context).colorScheme.primary,
      'draft' => AppTheme.warningAmber,
      'cancelled' => AppTheme.errorRed,
      _ => Theme.of(context).colorScheme.outline,
    };
  }

  Color _paymentColor(BuildContext context) {
    return switch (purchase.paymentStatus) {
      'paid' => AppTheme.successGreen,
      'partial' => AppTheme.warningAmber,
      'unpaid' => AppTheme.errorRed,
      _ => Theme.of(context).colorScheme.outline,
    };
  }

  @override
  Widget build(BuildContext context) {
    final stColor = _statusColor(context);
    final payColor = _paymentColor(context);
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        title: Row(
          children: [
            Expanded(
              child: Text(
                purchase.referenceNumber,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            Text(
              Formatters.money(
                purchase.grandTotal,
                currency: purchase.currency,
              ),
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(
              '${purchase.supplierName ?? 'Guest Supplier'} • ${Formatters.dateTime(purchase.purchaseDate)}',
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                _Tag(label: purchase.status.toUpperCase(), color: stColor),
                _Tag(
                  label: purchase.paymentStatus.toUpperCase(),
                  color: payColor,
                ),
                if (purchase.outstandingAmount > Decimal.zero &&
                    purchase.status != 'cancelled')
                  Text(
                    'Due: ${Formatters.money(purchase.outstandingAmount, currency: purchase.currency)}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.warningAmber,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ],
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => context.push('/purchases/${purchase.id}'),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
