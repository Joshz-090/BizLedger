import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/l10n/locale_controller.dart';
import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/finance/presentation/finance_controller.dart';

class FinanceHubScreen extends ConsumerWidget {
  const FinanceHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final biz = ref.watch(activeBusinessProvider);
    if (biz == null) {
      return const Scaffold(
        body: EmptyStateView(
          icon: Icons.storefront_outlined,
          title: 'No business selected',
          subtitle: 'Select a business to manage financial operations.',
        ),
      );
    }

    final summaryAsync = ref.watch(financeSummaryProvider);
    final theme = Theme.of(context);
    final canAccounting = biz.hasPermission('accounting:read');
    final s = ref.watch(appStringsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.tr('Financial Management')),
        actions: [
          if (biz.hasPermission('analytics:read'))
            IconButton(
              tooltip: s.tr('Business Analytics'),
              onPressed: () => context.push('/analytics'),
              icon: const Icon(Icons.analytics_outlined),
            ),
        ],
      ),
      body: summaryAsync.when(
        loading: () =>
            const LoadingView(message: 'Loading financial summary...'),
        error: (err, _) => ErrorStateView(
          message: err.toString(),
          onRetry: () => ref.invalidate(financeSummaryProvider),
        ),
        data: (summary) {
          if (summary == null) return const LoadingView();
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(financeSummaryProvider),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  '${biz.name} • ${summary.currency}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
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
                          label: s.tr('Cash & Bank Total'),
                          value: Formatters.money(
                            summary.totalCashAndBank,
                            currency: summary.currency,
                          ),
                          subtitle:
                              'Cash ${Formatters.money(summary.cashBalance, currency: summary.currency)}',
                          icon: Icons.account_balance_wallet_outlined,
                          accentColor: AppTheme.successGreen,
                          onTap: () => context.push('/finance/accounts'),
                        ),
                        MetricCard(
                          label: s.tr('Receivables (AR)'),
                          value: Formatters.money(
                            summary.totalReceivables,
                            currency: summary.currency,
                          ),
                          subtitle: s.tr('Customers owe you'),
                          icon: Icons.call_received_rounded,
                          accentColor: theme.colorScheme.primary,
                          onTap: () =>
                              context.push('/finance/debts?tab=receivables'),
                        ),
                        MetricCard(
                          label: s.tr('Payables (AP)'),
                          value: Formatters.money(
                            summary.totalPayables,
                            currency: summary.currency,
                          ),
                          subtitle: s.tr('Owed to suppliers'),
                          icon: Icons.call_made_rounded,
                          accentColor: AppTheme.warningAmber,
                          onTap: () =>
                              context.push('/finance/debts?tab=payables'),
                        ),
                        MetricCard(
                          label: s.tr('Operating Expenses'),
                          value: Formatters.money(
                            summary.totalOperatingExpenses,
                            currency: summary.currency,
                          ),
                          subtitle:
                              'Unpaid: ${Formatters.money(summary.unpaidExpensesTotal, currency: summary.currency)}',
                          icon: Icons.receipt_long_outlined,
                          accentColor: AppTheme.errorRed,
                          onTap: () => context.push('/finance/expenses'),
                        ),
                        MetricCard(
                          label: s.tr('Other Income'),
                          value: Formatters.money(
                            summary.totalOtherIncome,
                            currency: summary.currency,
                          ),
                          subtitle: s.tr('Non-sale revenue'),
                          icon: Icons.savings_outlined,
                          accentColor: AppTheme.successGreen,
                          onTap: () => context.push('/finance/income'),
                        ),
                        MetricCard(
                          label: s.tr('Bank & Mobile'),
                          value: Formatters.money(
                            summary.bankBalance + summary.mobileMoneyBalance,
                            currency: summary.currency,
                          ),
                          subtitle:
                              'Bank ${Formatters.money(summary.bankBalance, currency: summary.currency)}',
                          icon: Icons.account_balance_outlined,
                          onTap: () => context.push('/finance/accounts'),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 20),
                Text(
                  s.tr('Modules'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                _NavTile(
                  icon: Icons.account_balance_outlined,
                  title: s.tr('Cash, Bank & Transfers'),
                  subtitle:
                      '${summary.accounts.length} active accounts • Internal transfers & ledgers',
                  onTap: () => context.push('/finance/accounts'),
                ),
                _NavTile(
                  icon: Icons.lock_clock_outlined,
                  title: 'Close Daily Register',
                  subtitle: 'Reconcile physical cash & drawers against expected totals',
                  onTap: () => context.push('/finance/cash-closing'),
                ),
                _NavTile(
                  icon: Icons.receipt_long_outlined,
                  title: s.tr('Operating Expenses'),
                  subtitle: 'Rent, salaries, utilities, paid & unpaid bills',
                  onTap: () => context.push('/finance/expenses'),
                ),
                _NavTile(
                  icon: Icons.add_chart_rounded,
                  title: s.tr('Other Income'),
                  subtitle: 'Non-sale income records & categories',
                  onTap: () => context.push('/finance/income'),
                ),
                _NavTile(
                  icon: Icons.assignment_late_outlined,
                  title: s.tr('Debt Aging & Statements'),
                  subtitle: 'Customer receivables & supplier payables aging',
                  onTap: () => context.push('/finance/debts'),
                ),
                if (canAccounting)
                  _NavTile(
                    icon: Icons.menu_book_outlined,
                    title: s.tr('Accounting & Double-Entry'),
                    subtitle:
                        'Chart of accounts, journal entries, trial balance & periods',
                    onTap: () => context.push('/finance/accounting'),
                  ),
                if (biz.hasPermission('analytics:read'))
                  _NavTile(
                    icon: Icons.bar_chart_rounded,
                    title: s.tr('P&L, Cash Flow & Reports'),
                    subtitle: 'Profit margins, cash flow & performance KPIs',
                    onTap: () => context.push('/analytics'),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({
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
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: theme.colorScheme.primaryContainer,
          child: Icon(icon, color: theme.colorScheme.onPrimaryContainer),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
  }
}
