import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/debt_reminder_sheet.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/finance/domain/finance_model.dart';
import 'package:bizledger/features/finance/presentation/finance_controller.dart';

class DebtReportsScreen extends ConsumerWidget {
  const DebtReportsScreen({super.key, this.initialTab = 'receivables'});

  final String initialTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final initialIndex = initialTab == 'payables' ? 1 : 0;
    return DefaultTabController(
      length: 2,
      initialIndex: initialIndex,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Debt Aging & Statements'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Receivables (AR)'),
              Tab(text: 'Payables (AP)'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _AgingTab(isReceivables: true),
            _AgingTab(isReceivables: false),
          ],
        ),
      ),
    );
  }
}

class _AgingTab extends ConsumerWidget {
  const _AgingTab({required this.isReceivables});

  final bool isReceivables;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reportAsync = isReceivables
        ? ref.watch(receivablesAgingProvider)
        : ref.watch(payablesAgingProvider);
    final theme = Theme.of(context);

    return reportAsync.when(
      loading: () => const LoadingView(message: 'Loading debt aging...'),
      error: (err, _) => ErrorStateView(
        message: err.toString(),
        onRetry: () => ref.invalidate(
          isReceivables ? receivablesAgingProvider : payablesAgingProvider,
        ),
      ),
      data: (report) {
        if (report == null) return const LoadingView();
        final t = report.totals;
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(
            isReceivables ? receivablesAgingProvider : payablesAgingProvider,
          ),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isReceivables
                            ? 'Total Customer Receivables'
                            : 'Total Supplier Payables',
                        style: theme.textTheme.labelLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        Formatters.money(t.total, currency: report.currency),
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 12,
                        runSpacing: 6,
                        children: [
                          _BucketPill('Current', t.current, report.currency),
                          _BucketPill('1-30d', t.days1To30, report.currency),
                          _BucketPill('31-60d', t.days31To60, report.currency),
                          _BucketPill('61-90d', t.days61To90, report.currency),
                          _BucketPill('90d+', t.daysOver90, report.currency),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (report.partners.isEmpty)
                EmptyStateView(
                  icon: Icons.check_circle_outline_rounded,
                  title: isReceivables
                      ? 'No outstanding customer receivables'
                      : 'No outstanding supplier payables',
                  subtitle: 'All balances are settled.',
                )
              else
                for (final p in report.partners)
                  Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      title: Text(
                        p.partnerName,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${p.phone ?? 'No phone'} • Current: ${Formatters.money(p.buckets.current, currency: report.currency)}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isReceivables && p.buckets.total > Decimal.zero)
                            IconButton(
                              tooltip: 'Send Payment Reminder',
                              icon: const Icon(
                                Icons.notifications_active_outlined,
                                size: 20,
                              ),
                              onPressed: () {
                                final biz = ref.read(activeBusinessProvider);
                                showDebtReminderSheet(
                                  context,
                                  customerName: p.partnerName,
                                  customerPhone: p.phone,
                                  amountOwed: p.buckets.total,
                                  currency: report.currency,
                                  businessName: biz?.name ?? 'BizLedger',
                                  businessPhone: biz?.phone,
                                );
                              },
                            ),
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                Formatters.money(
                                  p.buckets.total,
                                  currency: report.currency,
                                ),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const Text(
                                'View Statement',
                                style: TextStyle(fontSize: 11),
                              ),
                            ],
                          ),
                        ],
                      ),
                      onTap: () => _showStatementSheet(
                        context,
                        p.partnerId,
                        isReceivables,
                      ),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showStatementSheet(
    BuildContext context,
    String partnerId,
    bool isReceivables,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Consumer(
        builder: (ctx, ref, _) {
          final stmtAsync = isReceivables
              ? ref.watch(customerStatementProvider(partnerId))
              : ref.watch(supplierStatementProvider(partnerId));
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.72,
            maxChildSize: 0.92,
            builder: (_, scrollCtrl) => stmtAsync.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorStateView(message: e.toString()),
              data: (PartnerDebtStatementModel? stmt) {
                if (stmt == null) return const SizedBox.shrink();
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${stmt.partnerName} Statement',
                            style: Theme.of(ctx).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 16,
                            children: [
                              Text(
                                'Billed: ${Formatters.money(stmt.totalBilled, currency: stmt.currency)}',
                              ),
                              Text(
                                'Paid: ${Formatters.money(stmt.totalPaidOrCredited, currency: stmt.currency)}',
                              ),
                              Text(
                                'Closing: ${Formatters.money(stmt.closingBalance, currency: stmt.currency)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: ListView.separated(
                        controller: scrollCtrl,
                        itemCount: stmt.lines.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, idx) {
                          final line = stmt.lines[idx];
                          final isCharge = line.chargeAmount > Decimal.zero;
                          return ListTile(
                            title: Text(line.description),
                            subtitle: Text(
                              '${line.reference} • ${Formatters.dateOnly(line.date)}${line.isOverdue ? ' • OVERDUE' : ''}',
                            ),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  isCharge
                                      ? '+${Formatters.money(line.chargeAmount, currency: stmt.currency)}'
                                      : '-${Formatters.money(line.paymentCreditAmount, currency: stmt.currency)}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: isCharge
                                        ? AppTheme.warningAmber
                                        : AppTheme.successGreen,
                                  ),
                                ),
                                Text(
                                  'Bal ${Formatters.money(line.runningBalance, currency: stmt.currency)}',
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _BucketPill extends StatelessWidget {
  const _BucketPill(this.label, this.amount, this.currency);

  final String label;
  final Decimal amount;
  final String currency;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$label: ${Formatters.money(amount, currency: currency)}',
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}
