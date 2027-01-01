import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/debt_reminder_sheet.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/customers/presentation/customer_controller.dart';
import 'package:bizledger/features/sales/presentation/sale_controller.dart';
import 'package:bizledger/features/sales/presentation/sales_dashboard_screen.dart';

class CustomerDetailScreen extends ConsumerWidget {
  const CustomerDetailScreen({super.key, required this.customerId});

  final String customerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeBiz = ref.watch(activeBusinessProvider);
    final detailAsync = ref.watch(customerDetailProvider(customerId));
    final currency = activeBiz?.defaultCurrency ?? 'ETB';
    final canWrite = activeBiz?.hasPermission('customer:write') ?? false;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Customer Details'),
        actions: [
          if (canWrite)
            IconButton(
              tooltip: 'Edit Customer',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => context.push('/customers/$customerId/edit'),
            ),
        ],
      ),
      body: detailAsync.when(
        loading: () => const LoadingView(),
        error: (err, _) => ErrorStateView(
          message: err.toString(),
          onRetry: () => ref.invalidate(customerDetailProvider(customerId)),
        ),
        data: (customer) {
          if (customer == null) {
            return const ErrorStateView(message: 'Customer not found');
          }

          final salesHistAsync =
              ref.watch(customerSalesHistoryProvider(customerId));
          final payHistAsync =
              ref.watch(customerPaymentHistoryProvider(customerId));

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(customerDetailProvider(customerId));
              ref.invalidate(customerSalesHistoryProvider(customerId));
              ref.invalidate(customerPaymentHistoryProvider(customerId));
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
                                customer.name,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            Chip(
                              label: Text(
                                customer.isActive ? 'Active' : 'Inactive',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          customer.customerType == 'organization'
                              ? 'Organization Account'
                              : 'Individual Customer',
                          style: TextStyle(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const Divider(height: 24),
                        if (customer.phone != null)
                          _InfoRow(
                            icon: Icons.phone_outlined,
                            label: 'Phone',
                            value: customer.phone!,
                          ),
                        if (customer.email != null)
                          _InfoRow(
                            icon: Icons.email_outlined,
                            label: 'Email',
                            value: customer.email!,
                          ),
                        if (customer.address != null)
                          _InfoRow(
                            icon: Icons.location_on_outlined,
                            label: 'Address',
                            value: customer.address!,
                          ),
                        if (customer.notes != null)
                          _InfoRow(
                            icon: Icons.notes_rounded,
                            label: 'Notes',
                            value: customer.notes!,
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
                        label: 'Outstanding Balance',
                        value: Formatters.money(
                          customer.outstandingBalance,
                          currency: currency,
                        ),
                        icon: Icons.account_balance_wallet_outlined,
                        accentColor: customer.outstandingBalance > Decimal.zero
                            ? AppTheme.warningAmber
                            : AppTheme.successGreen,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: MetricCard(
                        label: 'Total Sales (${customer.totalSalesCount})',
                        value: Formatters.money(
                          customer.totalSalesAmount,
                          currency: currency,
                        ),
                        icon: Icons.receipt_long_outlined,
                        accentColor: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ],
                ),
                if (customer.creditLimit != null) ...[
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Credit Limit Utilization',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              Text(
                                '${Formatters.money(customer.outstandingBalance, currency: currency)} / ${Formatters.money(customer.creditLimit!, currency: currency)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              minHeight: 8,
                              value: customer.creditLimit! > Decimal.zero
                                  ? (double.tryParse(customer
                                              .outstandingBalance
                                              .toString()) ??
                                          0.0) /
                                      (double.tryParse(
                                              customer.creditLimit!.toString()) ??
                                          1.0)
                                  : 0.0,
                              color: customer.outstandingBalance >
                                      customer.creditLimit!
                                  ? AppTheme.errorRed
                                  : Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (customer.outstandingBalance > Decimal.zero) ...[
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    onPressed: () => showDebtReminderSheet(
                      context,
                      customerName: customer.name,
                      customerPhone: customer.phone,
                      amountOwed: customer.outstandingBalance,
                      currency: currency,
                      businessName: activeBiz?.name ?? 'BizLedger',
                      businessPhone: activeBiz?.phone,
                    ),
                    icon: const Icon(Icons.notifications_active_outlined),
                    label: const Text('Send Payment Reminder (WhatsApp / SMS)'),
                  ),
                ],
                const SizedBox(height: 18),
                Text(
                  'Sales History',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                salesHistAsync.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => Text('Failed to load sales: $e'),
                  data: (sales) {
                    if (sales.isEmpty) {
                      return const Card(
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('No sales recorded for this customer yet.'),
                        ),
                      );
                    }
                    return Column(
                      children: sales
                          .map(
                            (s) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: SaleListCard(sale: s),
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
                          child: Text('No payments recorded yet.'),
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
                                  '${p.invoiceNumber ?? ''} • ${p.paymentMethod} • ${Formatters.dateTime(p.paymentDate)}',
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
