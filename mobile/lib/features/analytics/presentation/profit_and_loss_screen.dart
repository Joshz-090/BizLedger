import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/services/pdf_export_service.dart';
import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/biz_charts.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/analytics/presentation/analytics_controller.dart';
import 'package:bizledger/features/analytics/presentation/analytics_hub_screen.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';

class ProfitAndLossScreen extends ConsumerWidget {
  const ProfitAndLossScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pnlAsync = ref.watch(profitAndLossProvider);
    final biz = ref.watch(activeBusinessProvider);
    final theme = Theme.of(context);
    final pnlVal = pnlAsync.valueOrNull;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profit & Loss (P&L)'),
        actions: [
          if (pnlVal != null) ...[
            IconButton(
              tooltip: 'Export CSV',
              icon: const Icon(Icons.table_view_outlined),
              onPressed: () async {
                try {
                  final csv = PdfExportService.buildPnlCsv(pnlVal);
                  await PdfExportService.shareCsv(
                    filename: 'BizLedger_PnL_${pnlVal.window.preset}.csv',
                    csvContent: csv,
                    subject: 'Profit & Loss Statement',
                  );
                } catch (e) {
                  if (context.mounted) {
                    showAppSnackBar(context, e.toString(), isError: true);
                  }
                }
              },
            ),
            IconButton(
              tooltip: 'Share P&L PDF',
              icon: const Icon(Icons.picture_as_pdf_outlined),
              onPressed: () async {
                try {
                  final bytes = await PdfExportService.buildProfitAndLossPdf(
                    pnl: pnlVal,
                    business: biz,
                  );
                  await PdfExportService.sharePdf(
                    bytes,
                    'BizLedger_PnL_${pnlVal.window.preset}.pdf',
                  );
                } catch (e) {
                  if (context.mounted) {
                    showAppSnackBar(context, e.toString(), isError: true);
                  }
                }
              },
            ),
          ],
        ],
      ),
      body: Column(
        children: [
          const AnalyticsDateFilterBar(),
          Expanded(
            child: pnlAsync.when(
              loading: () => const LoadingView(message: 'Computing P&L...'),
              error: (err, _) => ErrorStateView(
                message: err.toString(),
                onRetry: () => ref.invalidate(profitAndLossProvider),
              ),
              data: (pnl) {
                if (pnl == null) return const LoadingView();
                return RefreshIndicator(
                  onRefresh: () async => ref.invalidate(profitAndLossProvider),
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (!pnl.hasCompleteCostData)
                        Card(
                          color: AppTheme.warningAmber.withValues(alpha: 0.14),
                          margin: const EdgeInsets.only(bottom: 12),
                          child: const ListTile(
                            leading: Icon(
                              Icons.warning_amber_rounded,
                              color: AppTheme.warningAmber,
                            ),
                            title: Text('Incomplete COGS Notice'),
                            subtitle: Text(
                              'One or more sold items had zero recorded cost.',
                            ),
                          ),
                        ),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Income Statement',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 12),
                              _PnlLine(
                                'Gross Sales (incl. tax)',
                                Formatters.money(
                                  pnl.grossSales,
                                  currency: pnl.currency,
                                ),
                              ),
                              _PnlLine(
                                'Less: Discounts',
                                Formatters.money(
                                  pnl.discounts,
                                  currency: pnl.currency,
                                ),
                              ),
                              _PnlLine(
                                'Less: Sales Tax Excluded',
                                Formatters.money(
                                  pnl.salesTaxExcluded,
                                  currency: pnl.currency,
                                ),
                              ),
                              const Divider(),
                              _PnlLine(
                                'Net Sales Revenue',
                                Formatters.money(
                                  pnl.netSalesRevenue,
                                  currency: pnl.currency,
                                ),
                                bold: true,
                              ),
                              _PnlLine(
                                'Less: Cost of Goods Sold (WAC)',
                                Formatters.money(
                                  pnl.costOfGoodsSold,
                                  currency: pnl.currency,
                                ),
                              ),
                              const Divider(),
                              _PnlLine(
                                'Gross Profit${pnl.grossProfitMarginPct != null ? ' (${pnl.grossProfitMarginPct!.toStringAsFixed(1)}%)' : ''}',
                                Formatters.money(
                                  pnl.grossProfit,
                                  currency: pnl.currency,
                                ),
                                bold: true,
                                valueColor: pnl.grossProfit >= Decimal.zero
                                    ? AppTheme.successGreen
                                    : AppTheme.errorRed,
                              ),
                              _PnlLine(
                                'Less: Operating Expenses',
                                Formatters.money(
                                  pnl.operatingExpensesTotal,
                                  currency: pnl.currency,
                                ),
                              ),
                              const Divider(),
                              _PnlLine(
                                'Operating Profit',
                                Formatters.money(
                                  pnl.operatingProfit,
                                  currency: pnl.currency,
                                ),
                                bold: true,
                              ),
                              _PnlLine(
                                'Add: Other Operating Income',
                                Formatters.money(
                                  pnl.otherIncome,
                                  currency: pnl.currency,
                                ),
                              ),
                              const Divider(thickness: 1.5),
                              _PnlLine(
                                'Net Profit${pnl.netProfitMarginPct != null ? ' (${pnl.netProfitMarginPct!.toStringAsFixed(1)}%)' : ''}',
                                Formatters.money(
                                  pnl.netProfit,
                                  currency: pnl.currency,
                                ),
                                bold: true,
                                valueColor: pnl.netProfit >= Decimal.zero
                                    ? AppTheme.successGreen
                                    : AppTheme.errorRed,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Revenue vs Operating Expenses Trend',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 12),
                              TrendBarChart(
                                items: [
                                  for (final t in pnl.periodicBreakdown)
                                    ChartTrendDatum(
                                      label: t.label,
                                      primaryValue: t.amount,
                                      secondaryValue: t.secondaryAmount,
                                    ),
                                ],
                                currency: pnl.currency,
                                primaryLabel: 'Revenue',
                                secondaryLabel: 'Expenses',
                                primaryColor: theme.colorScheme.primary,
                                secondaryColor: AppTheme.errorRed,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Operating Expenses by Category',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 8),
                              BreakdownBarList(
                                items: [
                                  for (final row
                                      in pnl.operatingExpensesByCategory)
                                    ChartBreakdownDatum(
                                      name: row.name,
                                      value: row.amount,
                                      percentage: row.percentage,
                                      subtitle: '${row.count} expense(s)',
                                    ),
                                ],
                                currency: pnl.currency,
                                barColor: AppTheme.errorRed,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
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

class CashFlowScreen extends ConsumerWidget {
  const CashFlowScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cfAsync = ref.watch(cashFlowProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Cash Flow Statement')),
      body: Column(
        children: [
          const AnalyticsDateFilterBar(),
          Expanded(
            child: cfAsync.when(
              loading: () =>
                  const LoadingView(message: 'Computing cash flow...'),
              error: (err, _) => ErrorStateView(
                message: err.toString(),
                onRetry: () => ref.invalidate(cashFlowProvider),
              ),
              data: (cf) {
                if (cf == null) return const LoadingView();
                return RefreshIndicator(
                  onRefresh: () async => ref.invalidate(cashFlowProvider),
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Cash Movement Reconciliation',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 12),
                              _PnlLine(
                                'Opening Cash & Bank Balance',
                                Formatters.money(
                                  cf.openingCashBalance,
                                  currency: cf.currency,
                                ),
                                bold: true,
                              ),
                              const Divider(),
                              _PnlLine(
                                'Cash from Sales & AR Repayments',
                                Formatters.money(
                                  cf.cashFromSalesAndReceivables,
                                  currency: cf.currency,
                                ),
                                valueColor: AppTheme.successGreen,
                              ),
                              _PnlLine(
                                'Other Income Received',
                                Formatters.money(
                                  cf.otherIncomeReceived,
                                  currency: cf.currency,
                                ),
                                valueColor: AppTheme.successGreen,
                              ),
                              _PnlLine(
                                'Total Cash Inflows',
                                Formatters.money(
                                  cf.totalCashInflows,
                                  currency: cf.currency,
                                ),
                                bold: true,
                                valueColor: AppTheme.successGreen,
                              ),
                              const Divider(),
                              _PnlLine(
                                'Payments to Suppliers',
                                Formatters.money(
                                  cf.paymentsToSuppliers,
                                  currency: cf.currency,
                                ),
                                valueColor: AppTheme.errorRed,
                              ),
                              _PnlLine(
                                'Operating Expenses Paid',
                                Formatters.money(
                                  cf.operatingExpensesPaid,
                                  currency: cf.currency,
                                ),
                                valueColor: AppTheme.errorRed,
                              ),
                              if (cf.otherCashOutflows > Decimal.zero)
                                _PnlLine(
                                  'Other Cash Outflows',
                                  Formatters.money(
                                    cf.otherCashOutflows,
                                    currency: cf.currency,
                                  ),
                                  valueColor: AppTheme.errorRed,
                                ),
                              _PnlLine(
                                'Total Cash Outflows',
                                Formatters.money(
                                  cf.totalCashOutflows,
                                  currency: cf.currency,
                                ),
                                bold: true,
                                valueColor: AppTheme.errorRed,
                              ),
                              const Divider(),
                              _PnlLine(
                                'Net Cash Flow',
                                Formatters.money(
                                  cf.netCashFlow,
                                  currency: cf.currency,
                                ),
                                bold: true,
                                valueColor: cf.netCashFlow >= Decimal.zero
                                    ? AppTheme.successGreen
                                    : AppTheme.errorRed,
                              ),
                              _PnlLine(
                                'Internal Transfers Volume (neutral)',
                                Formatters.money(
                                  cf.internalTransfersVolume,
                                  currency: cf.currency,
                                ),
                              ),
                              const Divider(thickness: 1.5),
                              _PnlLine(
                                'Closing Cash & Bank Balance',
                                Formatters.money(
                                  cf.closingCashBalance,
                                  currency: cf.currency,
                                ),
                                bold: true,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (cf.note.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Text(
                              cf.note,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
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

class _PnlLine extends StatelessWidget {
  const _PnlLine(
    this.label,
    this.value, {
    this.bold = false,
    this.valueColor,
  });

  final String label;
  final String value;
  final bool bold;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
      fontWeight: bold ? FontWeight.w800 : FontWeight.w400,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          const SizedBox(width: 12),
          Text(
            value,
            style: style?.copyWith(
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }
}
