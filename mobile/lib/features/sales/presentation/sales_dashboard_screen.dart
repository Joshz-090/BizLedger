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
import 'package:bizledger/features/sales/domain/sale_model.dart';
import 'package:bizledger/features/sales/presentation/sale_controller.dart';

class SalesDashboardScreen extends ConsumerWidget {
  const SalesDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeBiz = ref.watch(activeBusinessProvider);
    if (activeBiz == null) {
      return const EmptyStateView(
        icon: Icons.point_of_sale_outlined,
        title: 'No business selected',
        subtitle: 'Select a business to manage sales.',
      );
    }

    final summaryAsync = ref.watch(salesSummaryProvider);
    final canWrite = activeBiz.hasPermission('sale:write');
    final canReadCustomers = activeBiz.hasPermission('customer:read');
    final s = ref.watch(appStringsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.tr('Sales')),
        actions: [
          if (canReadCustomers)
            IconButton(
              tooltip: s.tr('Customers'),
              icon: const Icon(Icons.people_outline_rounded),
              onPressed: () => context.push('/customers'),
            ),
          IconButton(
            tooltip: s.tr('Sales History'),
            icon: const Icon(Icons.history_rounded),
            onPressed: () => context.push('/sales/history'),
          ),
        ],
      ),
      floatingActionButton: canWrite
          ? FloatingActionButton.extended(
              heroTag: 'fab_sales_dashboard',
              onPressed: () => context.push('/sales/new'),
              icon: const Icon(Icons.add_shopping_cart_rounded),
              label: Text(s.tr('New Sale')),
            )
          : null,
      body: summaryAsync.when(
        loading: () => const LoadingView(message: 'Loading sales summary...'),
        error: (err, _) => ErrorStateView(
          message: err.toString(),
          onRetry: () => ref.invalidate(salesSummaryProvider),
        ),
        data: (summary) {
          if (summary == null) return const LoadingView();
          final currency = summary.currency;

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(salesSummaryProvider),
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
                          label: s.tr('Total Sales Revenue'),
                          value: Formatters.money(
                            summary.totalRevenue,
                            currency: currency,
                          ),
                          subtitle:
                              '${summary.completedSalesCount} completed invoices',
                          icon: Icons.point_of_sale_rounded,
                          accentColor: AppTheme.successGreen,
                          onTap: () => context.push('/sales/history'),
                        ),
                        MetricCard(
                          label: s.tr('Collected Payments'),
                          value: Formatters.money(
                            summary.totalCollected,
                            currency: currency,
                          ),
                          subtitle: 'Drafts: ${summary.draftSalesCount}',
                          icon: Icons.payments_outlined,
                          accentColor: Theme.of(context).colorScheme.primary,
                        ),
                        MetricCard(
                          label: s.tr('Customer Receivables'),
                          value: Formatters.money(
                            summary.totalOutstanding,
                            currency: currency,
                          ),
                          subtitle: s.tr('Unpaid / partial balances'),
                          icon: Icons.account_balance_wallet_outlined,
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
                        onPressed: () => context.push('/sales/new'),
                        icon: const Icon(Icons.add_rounded),
                        label: Text(s.tr('Create Sale')),
                      ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                      ),
                      onPressed: () => context.push('/sales/history'),
                      icon: const Icon(Icons.receipt_long_outlined),
                      label: Text(s.tr('All Sales')),
                    ),
                    if (canReadCustomers)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: () => context.push('/customers'),
                        icon: const Icon(Icons.people_outline_rounded),
                        label: Text(s.tr('Customers')),
                      ),
                  ],
                ),
                const SizedBox(height: 22),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      s.tr('Recent Sales'),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    TextButton(
                      onPressed: () => context.push('/sales/history'),
                      child: Text(s.tr('See All')),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (summary.recentSales.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          Icon(
                            Icons.receipt_long_outlined,
                            size: 36,
                            color: Theme.of(context).colorScheme.outline,
                          ),
                          const SizedBox(height: 10),
                          const Text('No sales recorded yet'),
                          const SizedBox(height: 4),
                          Text(
                            'Create your first invoice to start tracking sales and stock.',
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
                  ...summary.recentSales.map(
                    (sale) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: SaleListCard(sale: sale),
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

class SaleListCard extends StatelessWidget {
  const SaleListCard({super.key, required this.sale});

  final SaleModel sale;

  Color _statusColor(BuildContext context) {
    return switch (sale.status) {
      'completed' => AppTheme.successGreen,
      'draft' => AppTheme.warningAmber,
      'cancelled' => AppTheme.errorRed,
      _ => Theme.of(context).colorScheme.outline,
    };
  }

  Color _paymentColor(BuildContext context) {
    return switch (sale.paymentStatus) {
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
                sale.invoiceNumber,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            Text(
              Formatters.money(sale.grandTotal, currency: sale.currency),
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
              '${sale.customerName ?? 'Walk-in Customer'} • ${Formatters.dateTime(sale.saleDate)}',
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                _MiniTag(label: sale.status.toUpperCase(), color: stColor),
                _MiniTag(
                  label: sale.paymentStatus.toUpperCase(),
                  color: payColor,
                ),
                if (sale.outstandingAmount > Decimal.zero &&
                    sale.status == 'completed')
                  Text(
                    'Due: ${Formatters.money(sale.outstandingAmount, currency: sale.currency)}',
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
        onTap: () => context.push('/sales/${sale.id}'),
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.label, required this.color});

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
