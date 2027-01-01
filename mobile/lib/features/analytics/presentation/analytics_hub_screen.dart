import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/l10n/locale_controller.dart';
import 'package:bizledger/core/services/pdf_export_service.dart';
import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/biz_charts.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/analytics/presentation/analytics_controller.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';

class AnalyticsDateFilterBar extends ConsumerWidget {
  const AnalyticsDateFilterBar({super.key});

  static const presets = <(String, String)>[
    ('today', 'Today'),
    ('yesterday', 'Yesterday'),
    ('this_week', 'This Week'),
    ('last_week', 'Last Week'),
    ('this_month', 'This Month'),
    ('last_month', 'Last Month'),
    ('this_year', 'This Year'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final win = ref.watch(analyticsWindowProvider);
    final s = ref.watch(appStringsProvider);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Row(
        children: [
          for (final item in presets)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(s.tr(item.$2)),
                selected: win.preset == item.$1,
                onSelected: (_) => ref
                    .read(analyticsWindowProvider.notifier)
                    .setPreset(item.$1),
              ),
            ),
          ActionChip(
            avatar: const Icon(Icons.date_range_outlined, size: 18),
            label: Text(
              win.preset == 'custom' &&
                      win.startDate != null &&
                      win.endDate != null
                  ? '${Formatters.dateOnly(win.startDate!)} - ${Formatters.dateOnly(win.endDate!)}'
                  : s.tr('Custom'),
            ),
            onPressed: () async {
              final now = DateTime.now();
              final range = await showDateRangePicker(
                context: context,
                firstDate: DateTime(2020),
                lastDate: now.add(const Duration(days: 1)),
                initialDateRange: win.startDate != null && win.endDate != null
                    ? DateTimeRange(start: win.startDate!, end: win.endDate!)
                    : DateTimeRange(
                        start: now.subtract(const Duration(days: 7)),
                        end: now,
                      ),
              );
              if (range != null) {
                ref
                    .read(analyticsWindowProvider.notifier)
                    .setCustomRange(range.start, range.end);
              }
            },
          ),
        ],
      ),
    );
  }
}

class AnalyticsHubScreen extends ConsumerWidget {
  const AnalyticsHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final biz = ref.watch(activeBusinessProvider);
    if (biz == null) {
      return const Scaffold(
        body: EmptyStateView(
          icon: Icons.storefront_outlined,
          title: 'No business selected',
          subtitle: 'Select a business to view analytics.',
        ),
      );
    }

    final dashAsync = ref.watch(dashboardAnalyticsProvider);
    final pnlAsync = ref.watch(profitAndLossProvider);
    final useEc = ref.watch(ethiopianCalendarProvider);
    final theme = Theme.of(context);
    final s = ref.watch(appStringsProvider);
    final dashVal = dashAsync.valueOrNull;

    return Scaffold(
      appBar: AppBar(
        title: Text(s.tr('Reports & Analytics')),
        actions: [
          IconButton(
            tooltip: useEc
                ? 'Switch to Gregorian Calendar'
                : 'Switch to Ethiopian Calendar (E.C.)',
            icon: Icon(
              useEc ? Icons.calendar_month_rounded : Icons.event_outlined,
              color: useEc ? theme.colorScheme.primary : null,
            ),
            onPressed: () =>
                ref.read(ethiopianCalendarProvider.notifier).toggle(),
          ),
          if (dashVal != null)
            IconButton(
              tooltip: 'Export KPI Summary CSV',
              icon: const Icon(Icons.download_outlined),
              onPressed: () async {
                try {
                  final csv = PdfExportService.buildDashboardCsv(
                    dashVal,
                    business: biz,
                  );
                  await PdfExportService.shareCsv(
                    filename: 'BizLedger_Analytics_${dashVal.window.preset}.csv',
                    csvContent: csv,
                    subject: '${biz.name} Analytics Summary',
                  );
                } catch (e) {
                  if (context.mounted) {
                    showAppSnackBar(context, e.toString(), isError: true);
                  }
                }
              },
            ),
        ],
      ),
      body: Column(
        children: [
          const AnalyticsDateFilterBar(),
          Expanded(
            child: dashAsync.when(
              loading: () =>
                  const LoadingView(message: 'Calculating business KPIs...'),
              error: (err, _) => ErrorStateView(
                message: err.toString(),
                onRetry: () => ref.invalidate(dashboardAnalyticsProvider),
              ),
              data: (dash) {
                if (dash == null) return const LoadingView();
                return RefreshIndicator(
                  onRefresh: () async =>
                      ref.invalidate(dashboardAnalyticsProvider),
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (!dash.hasCompleteCostData)
                        Card(
                          color: AppTheme.warningAmber.withValues(alpha: 0.14),
                          margin: const EdgeInsets.only(bottom: 12),
                          child: const ListTile(
                            leading: Icon(
                              Icons.warning_amber_rounded,
                              color: AppTheme.warningAmber,
                            ),
                            title: Text('Incomplete product cost data'),
                            subtitle: Text(
                              'Some sold items have zero recorded cost; profit may be overstated.',
                            ),
                          ),
                        ),
                      Text(
                        '${Formatters.dateOnly(dash.window.startDate)} to ${Formatters.dateOnly(dash.window.endDate)} (${dash.window.timezone})${useEc ? ' • E.C.' : ''}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 10),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final cols = constraints.maxWidth >= 720 ? 3 : 2;
                          return GridView.count(
                            crossAxisCount: cols,
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            mainAxisSpacing: 12,
                            crossAxisSpacing: 12,
                            childAspectRatio: cols == 3 ? 1.32 : 1.05,
                            children: [
                              MetricCard(
                                label: s.tr('Net Sales Revenue'),
                                value: Formatters.money(
                                  dash.totalRevenueNet,
                                  currency: dash.currency,
                                ),
                                subtitle: dash.salesGrowthPct != null
                                    ? 'Growth ${dash.salesGrowthPct!.toStringAsFixed(1)}% vs prev'
                                    : '${dash.salesCount} completed sales',
                                icon: Icons.trending_up_rounded,
                                accentColor: theme.colorScheme.primary,
                                onTap: () => context.push('/analytics/sales'),
                              ),
                              MetricCard(
                                label: s.tr('Net Profit'),
                                value: Formatters.money(
                                  dash.netProfit,
                                  currency: dash.currency,
                                ),
                                subtitle: dash.netProfitMarginPct != null
                                    ? s.marginSubtitle(dash.netProfitMarginPct!)
                                    : 'Gross: ${Formatters.money(dash.grossProfit, currency: dash.currency)}',
                                icon: Icons.pie_chart_outline_rounded,
                                accentColor: dash.netProfit >= Decimal.zero
                                    ? AppTheme.successGreen
                                    : AppTheme.errorRed,
                                onTap: () => context.push('/analytics/pnl'),
                              ),
                              MetricCard(
                                label: s.tr('Liquid Cash & Bank'),
                                value: Formatters.money(
                                  dash.totalLiquidBalance,
                                  currency: dash.currency,
                                ),
                                subtitle: 'Cash, Bank & Mobile',
                                icon: Icons.account_balance_wallet_outlined,
                                accentColor: AppTheme.successGreen,
                                onTap: () =>
                                    context.push('/analytics/cash-flow'),
                              ),
                              MetricCard(
                                label: s.tr('Operating Expenses'),
                                value: Formatters.money(
                                  dash.totalExpenses,
                                  currency: dash.currency,
                                ),
                                subtitle:
                                    'Unpaid: ${Formatters.money(dash.unpaidExpenses, currency: dash.currency)}',
                                icon: Icons.receipt_long_outlined,
                                accentColor: AppTheme.errorRed,
                                onTap: () =>
                                    context.push('/analytics/expenses'),
                              ),
                              MetricCard(
                                label: s.tr('Inventory Value (WAC)'),
                                value: Formatters.money(
                                  dash.inventoryValueWac,
                                  currency: dash.currency,
                                ),
                                subtitle: 'Weighted avg stock cost',
                                icon: Icons.inventory_2_outlined,
                                accentColor: AppTheme.secondaryAmber,
                                onTap: () =>
                                    context.push('/analytics/inventory'),
                              ),
                              MetricCard(
                                label: s.tr('Receivables / Payables'),
                                value: Formatters.money(
                                  dash.customerReceivables,
                                  currency: dash.currency,
                                ),
                                subtitle:
                                    'AP: ${Formatters.money(dash.supplierPayables, currency: dash.currency)}',
                                icon: Icons.people_outline_rounded,
                                onTap: () =>
                                    context.push('/analytics/partners'),
                              ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 16),
                      if (pnlAsync.valueOrNull != null &&
                          pnlAsync.valueOrNull!.periodicBreakdown.isNotEmpty)
                        Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Revenue vs. Expenses Trend',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                TrendBarChart(
                                  items: [
                                    for (final pt
                                        in pnlAsync.valueOrNull!.periodicBreakdown)
                                      ChartTrendDatum(
                                        label: pt.label,
                                        primaryValue: pt.amount,
                                        secondaryValue: pt.secondaryAmount,
                                      ),
                                  ],
                                  currency: dash.currency,
                                  primaryLabel: 'Revenue',
                                  secondaryLabel: 'Expenses',
                                  primaryColor: AppTheme.successGreen,
                                  secondaryColor: AppTheme.errorRed,
                                ),
                              ],
                            ),
                          ),
                        ),
                      Card(
                        margin: const EdgeInsets.only(bottom: 16),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Liquid Funds Breakdown',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 12),
                              DonutBreakdownChart(
                                currency: dash.currency,
                                centerLabel: 'Liquid Total',
                                segments: [
                                  DonutSegment(
                                    label: 'Cash',
                                    value: dash.cashBalance,
                                    color: AppTheme.successGreen,
                                  ),
                                  DonutSegment(
                                    label: 'Bank',
                                    value: dash.bankBalance,
                                    color: theme.colorScheme.primary,
                                  ),
                                  DonutSegment(
                                    label: 'Mobile Money',
                                    value: dash.mobileMoneyBalance,
                                    color: AppTheme.secondaryAmber,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      Text(
                        s.tr('Detailed Reports'),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _ReportLink(
                        icon: Icons.assessment_outlined,
                        title: 'Profit & Loss Statement (P&L)',
                        subtitle:
                            'Net revenue, WAC COGS, gross profit, opex & margins',
                        onTap: () => context.push('/analytics/pnl'),
                      ),
                      _ReportLink(
                        icon: Icons.water_drop_outlined,
                        title: 'Cash Flow Statement',
                        subtitle:
                            'Actual cash inflows, outflows, opening & closing cash',
                        onTap: () => context.push('/analytics/cash-flow'),
                      ),
                      _ReportLink(
                        icon: Icons.point_of_sale_outlined,
                        title: 'Sales Performance',
                        subtitle:
                            'Trends, payment methods, top products & categories',
                        onTap: () => context.push('/analytics/sales'),
                      ),
                      _ReportLink(
                        icon: Icons.shopping_bag_outlined,
                        title: 'Purchase Analytics',
                        subtitle:
                            'Supplier spend, quantities received & unpaid payables',
                        onTap: () => context.push('/analytics/purchases'),
                      ),
                      _ReportLink(
                        icon: Icons.inventory_outlined,
                        title: 'Inventory Valuation & Turnover',
                        subtitle: 'Fast/slow moving products & WAC stock value',
                        onTap: () => context.push('/analytics/inventory'),
                      ),
                      _ReportLink(
                        icon: Icons.receipt_outlined,
                        title: 'Expense Breakdown',
                        subtitle: 'Expenses by category & period growth',
                        onTap: () => context.push('/analytics/expenses'),
                      ),
                      _ReportLink(
                        icon: Icons.handshake_outlined,
                        title: 'Customer & Supplier Analytics',
                        subtitle: 'Top buyers, collection rate & vendor volume',
                        onTap: () => context.push('/analytics/partners'),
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

class _ReportLink extends StatelessWidget {
  const _ReportLink({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
  }
}
