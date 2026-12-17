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
import 'package:bizledger/features/dashboard/data/dashboard_repository.dart';

/// Screen 8: Main business dashboard showing live Phase 1 metrics, movements, and quick actions.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeBiz = ref.watch(activeBusinessProvider);
    if (activeBiz == null) {
      return EmptyStateView(
        icon: Icons.storefront_outlined,
        title: 'No business selected',
        subtitle: 'Select or create a business to view your dashboard.',
        actionLabel: 'Select Business',
        onAction: () => context.go('/businesses/select'),
      );
    }

    final overviewAsync = ref.watch(dashboardOverviewProvider);
    final canReadFinance = activeBiz.hasPermission('finance:read');
    final canReadAnalytics = activeBiz.hasPermission('analytics:read');
    final theme = Theme.of(context);
    final s = ref.watch(appStringsProvider);

    return Scaffold(
      appBar: AppBar(
        title: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => context.push('/businesses/select'),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  activeBiz.name,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.keyboard_arrow_down_rounded, size: 22),
            ],
          ),
        ),
        actions: [
          IconButton(
            tooltip: s.tr('Notifications'),
            onPressed: () => context.push('/notifications'),
            icon: const Icon(Icons.notifications_outlined),
          ),
          if (activeBiz.hasPermission('ai:read'))
            IconButton(
              tooltip: s.tr('AI Business Assistant'),
              onPressed: () => context.push('/ai'),
              icon: const Icon(Icons.auto_awesome_outlined),
            ),
          IconButton(
            tooltip: s.tr('Categories'),
            onPressed: () => context.push('/categories'),
            icon: const Icon(Icons.category_outlined),
          ),
          IconButton(
            tooltip: s.settings,
            onPressed: () => context.go('/settings'),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: overviewAsync.when(
        loading: () => const LoadingView(message: 'Loading business overview...'),
        error: (err, _) => ErrorStateView(
          message: err.toString(),
          onRetry: () => ref.invalidate(dashboardOverviewProvider),
        ),
        data: (overview) {
          if (overview == null) {
            return const LoadingView();
          }
          final summary = overview.inventorySummary;
          final salesSummary = overview.salesSummary;
          final purchasesSummary = overview.purchasesSummary;
          final financeSummary = overview.financeSummary;
          final dashAnalytics = overview.dashboardAnalytics;
          final smsBalances = overview.smsBalances;

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(dashboardOverviewProvider);
            },
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _DashboardHeroCard(
                  businessSubtitle:
                      '${activeBiz.businessType} • ${activeBiz.defaultCurrency} • ${s.roleSubtitle(activeBiz.roleCode)}',
                  primaryLabel: smsBalances != null
                      ? s.tr('Telebirr + Bank (SMS)')
                      : financeSummary != null
                          ? s.tr('Cash & Bank')
                          : s.tr('Stock Cost Value'),
                  primaryValue: smsBalances != null
                      ? Formatters.money(
                          smsBalances.totalBalance,
                          currency: smsBalances.currency,
                        )
                      : financeSummary != null
                          ? Formatters.money(
                              financeSummary.totalCashAndBank,
                              currency: financeSummary.currency,
                            )
                          : Formatters.money(
                              summary.totalInventoryCostValue,
                              currency: summary.currency,
                            ),
                  primarySubtitle: smsBalances != null
                      ? (smsBalances.accounts.isEmpty
                            ? s.tr('Tap to enable SMS sync')
                            : smsBalances.accounts
                                  .take(2)
                                  .map(
                                    (a) =>
                                        '${a.providerCode.toUpperCase()}: ${Formatters.decimalPlain(a.balance)}',
                                  )
                                  .join(' • '))
                      : financeSummary != null
                          ? s.expensesSubtitle(
                              Formatters.money(
                                financeSummary.totalOperatingExpenses,
                                currency: financeSummary.currency,
                              ),
                            )
                          : s.tr('At purchase cost'),
                  onPrimaryTap: smsBalances != null
                      ? () => context.push('/sms')
                      : financeSummary != null
                          ? () => context.push('/finance')
                          : () => context.push('/inventory'),
                  secondaryLabel: (smsBalances != null && financeSummary != null)
                      ? s.tr('Cash & Bank')
                      : null,
                  secondaryValue: (smsBalances != null && financeSummary != null)
                      ? Formatters.money(
                          financeSummary.totalCashAndBank,
                          currency: financeSummary.currency,
                        )
                      : null,
                  onSecondaryTap: (smsBalances != null && financeSummary != null)
                      ? () => context.push('/finance')
                      : null,
                  tertiaryLabel: (purchasesSummary != null)
                      ? s.tr('Purchases Value')
                      : null,
                  tertiaryValue: (purchasesSummary != null)
                      ? Formatters.money(
                          purchasesSummary.totalPurchasedValue,
                          currency: purchasesSummary.currency,
                        )
                      : null,
                  onTertiaryTap: (purchasesSummary != null)
                      ? () => context.go('/purchases')
                      : null,
                ),
                const SizedBox(height: 16),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final crossAxisCount = constraints.maxWidth >= 720 ? 4 : 2;
                    return GridView.count(
                      crossAxisCount: crossAxisCount,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: crossAxisCount == 4 ? 1.25 : 1.18,
                      children: [
                        if (salesSummary != null)
                          MetricCard(
                            animationIndex: 0,
                            label: s.tr('Sales Revenue'),
                            value: Formatters.money(
                              salesSummary.totalRevenue,
                              currency: salesSummary.currency,
                            ),
                            subtitle: s.receivableSubtitle(
                              Formatters.money(
                                salesSummary.totalOutstanding,
                                currency: salesSummary.currency,
                              ),
                            ),
                            icon: Icons.point_of_sale_rounded,
                            accentColor: AppTheme.successGreen,
                            onTap: () => context.go('/sales'),
                          ),
                        if (dashAnalytics != null)
                          MetricCard(
                            animationIndex: 1,
                            label: s.tr('Net Profit (Month)'),
                            value: Formatters.money(
                              dashAnalytics.netProfit,
                              currency: dashAnalytics.currency,
                            ),
                            subtitle: dashAnalytics.netProfitMarginPct != null
                                ? s.marginSubtitle(
                                    dashAnalytics.netProfitMarginPct!,
                                  )
                                : s.tr('Tap for reports'),
                            icon: Icons.analytics_outlined,
                            accentColor: dashAnalytics.netProfit >= Decimal.zero
                                ? AppTheme.successGreen
                                : AppTheme.errorRed,
                            onTap: () => context.push('/analytics'),
                          ),
                        MetricCard(
                          animationIndex: 2,
                          label: s.tr('Active Products'),
                          value: '${summary.totalProducts}',
                          subtitle: s.archivedSubtitle(summary.archivedProducts),
                          icon: Icons.inventory_2_outlined,
                          onTap: () => context.go('/products'),
                        ),
                        MetricCard(
                          animationIndex: 3,
                          label: s.tr('Low-Stock Items'),
                          value: '${summary.lowStockCount}',
                          subtitle: summary.outOfStockCount > 0
                              ? '${summary.outOfStockCount} • ${s.tr('Zero available stock')}'
                              : summary.lowStockCount > 0
                                  ? s.tr('At or below threshold')
                                  : s.tr('All levels healthy'),
                          icon: Icons.warning_amber_rounded,
                          accentColor: summary.outOfStockCount > 0
                              ? AppTheme.errorRed
                              : summary.lowStockCount > 0
                                  ? AppTheme.warningAmber
                                  : AppTheme.successGreen,
                          onTap: () => context.push('/inventory'),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 22),
                _FadeSlideIn(
                  delayMs: 180,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.tr('Quick Actions'),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          if (activeBiz.hasPermission('sale:write'))
                            ActionChip(
                              avatar: const Icon(
                                Icons.point_of_sale_outlined,
                                size: 18,
                              ),
                              label: Text(s.tr('New Sale')),
                              onPressed: () => context.push('/sales/new'),
                            ),
                          if (activeBiz.hasPermission('purchase:write'))
                            ActionChip(
                              avatar: const Icon(
                                Icons.shopping_bag_outlined,
                                size: 18,
                              ),
                              label: Text(s.tr('New Purchase')),
                              onPressed: () => context.push('/purchases/new'),
                            ),
                          if (activeBiz.hasPermission('product:write'))
                            ActionChip(
                              avatar: const Icon(
                                Icons.add_box_outlined,
                                size: 18,
                              ),
                              label: Text(s.tr('Add Product')),
                              onPressed: () => context.push('/products/new'),
                            ),
                          if (activeBiz.hasPermission('inventory:adjust'))
                            ActionChip(
                              avatar: const Icon(Icons.tune_rounded, size: 18),
                              label: Text(s.tr('Adjust Stock')),
                              onPressed: () =>
                                  context.push('/inventory/adjust'),
                            ),
                          if (canReadFinance)
                            ActionChip(
                              avatar: const Icon(
                                Icons.account_balance_outlined,
                                size: 18,
                              ),
                              label: Text(s.tr('Finance Hub')),
                              onPressed: () => context.push('/finance'),
                            ),
                          if (canReadAnalytics)
                            ActionChip(
                              avatar: const Icon(
                                Icons.analytics_outlined,
                                size: 18,
                              ),
                              label: Text(s.tr('Reports & P&L')),
                              onPressed: () => context.push('/analytics'),
                            ),
                          if (activeBiz.hasPermission('ai:read'))
                            ActionChip(
                              avatar: const Icon(
                                Icons.auto_awesome_rounded,
                                size: 18,
                              ),
                              label: Text(s.tr('AI Assistant')),
                              onPressed: () => context.push('/ai'),
                            ),
                          if (activeBiz.hasPermission('sms:read'))
                            ActionChip(
                              avatar: const Icon(Icons.sms_outlined, size: 18),
                              label: Text(s.tr('SMS Intel')),
                              onPressed: () => context.push('/sms'),
                            ),
                          if (activeBiz.hasPermission('integrations:read'))
                            ActionChip(
                              avatar: const Icon(Icons.hub_outlined, size: 18),
                              label: Text(s.tr('Integrations')),
                              onPressed: () => context.push('/integrations'),
                            ),
                          if (activeBiz.hasPermission('membership:read'))
                            ActionChip(
                              avatar: const Icon(
                                Icons.group_outlined,
                                size: 18,
                              ),
                              label: Text(s.tr('Team & Roles')),
                              onPressed: () => context.push('/team'),
                            ),
                          ActionChip(
                            avatar: const Icon(
                              Icons.cloud_sync_outlined,
                              size: 18,
                            ),
                            label: Text(s.tr('Offline Sync')),
                            onPressed: () => context.push('/offline'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                _FadeSlideIn(
                  delayMs: 260,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            s.tr('Recent Inventory Movements'),
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          TextButton(
                            onPressed: () => context.push('/inventory'),
                            child: Text(s.tr('View Ledger')),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (summary.recentMovements.isEmpty)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.history_toggle_off_rounded,
                                  size: 32,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  s.tr('No inventory movements recorded yet'),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  s.tr(
                                    'Add a product with opening stock or record a manual stock adjustment.',
                                  ),
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        Card(
                          child: ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: summary.recentMovements.length,
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final mov = summary.recentMovements[index];
                              final isPositive =
                                  mov.quantityDelta >= Decimal.zero;
                              return ListTile(
                                leading: CircleAvatar(
                                  backgroundColor:
                                      (isPositive
                                              ? AppTheme.successGreen
                                              : AppTheme.warningAmber)
                                          .withValues(alpha: 0.12),
                                  child: Icon(
                                    isPositive
                                        ? Icons.arrow_downward_rounded
                                        : Icons.arrow_upward_rounded,
                                    color: isPositive
                                        ? AppTheme.successGreen
                                        : AppTheme.warningAmber,
                                    size: 20,
                                  ),
                                ),
                                title: Text(
                                  mov.productName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  '${mov.movementLabel} • ${mov.reason}\nBy ${mov.performedByName} • ${Formatters.dateTime(mov.createdAt)}',
                                ),
                                isThreeLine: true,
                                trailing: Text(
                                  '${isPositive ? '+' : ''}${Formatters.quantity(mov.quantityDelta, mov.productUnit)}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: isPositive
                                        ? AppTheme.successGreen
                                        : AppTheme.warningAmber,
                                  ),
                                ),
                                onTap: () =>
                                    context.push('/products/${mov.productId}'),
                              );
                            },
                          ),
                        ),
                    ],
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

class _FadeSlideIn extends StatelessWidget {
  const _FadeSlideIn({
    required this.child,
    this.delayMs = 0,
  });

  final Widget child;
  final int delayMs;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 380 + delayMs),
      curve: Curves.easeOutCubic,
      builder: (context, t, builtChild) {
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1 - t) * 14),
            child: builtChild,
          ),
        );
      },
      child: child,
    );
  }
}

class _DashboardHeroCard extends StatefulWidget {
  const _DashboardHeroCard({
    required this.businessSubtitle,
    required this.primaryLabel,
    required this.primaryValue,
    required this.primarySubtitle,
    required this.onPrimaryTap,
    this.secondaryLabel,
    this.secondaryValue,
    this.onSecondaryTap,
    this.tertiaryLabel,
    this.tertiaryValue,
    this.onTertiaryTap,
  });

  final String businessSubtitle;
  final String primaryLabel;
  final String primaryValue;
  final String primarySubtitle;
  final VoidCallback onPrimaryTap;
  final String? secondaryLabel;
  final String? secondaryValue;
  final VoidCallback? onSecondaryTap;
  final String? tertiaryLabel;
  final String? tertiaryValue;
  final VoidCallback? onTertiaryTap;

  @override
  State<_DashboardHeroCard> createState() => _DashboardHeroCardState();
}

class _DashboardHeroCardState extends State<_DashboardHeroCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasFooterMetrics =
        (widget.secondaryLabel != null && widget.secondaryValue != null) ||
        (widget.tertiaryLabel != null && widget.tertiaryValue != null);

    return _FadeSlideIn(
      child: AnimatedScale(
        scale: _pressed ? 0.985 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF064E3B),
                Color(0xFF0F766E),
                Color(0xFF115E59),
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primaryEmerald.withValues(alpha: 0.24),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(22),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: widget.onPrimaryTap,
              onTapDown: (_) => setState(() => _pressed = true),
              onTapUp: (_) => setState(() => _pressed = false),
              onTapCancel: () => setState(() => _pressed = false),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              widget.businessSubtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: Colors.white.withValues(alpha: 0.94),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(
                          Icons.arrow_forward_rounded,
                          color: Colors.white70,
                          size: 18,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      widget.primaryLabel,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: Colors.white.withValues(alpha: 0.82),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        widget.primaryValue,
                        maxLines: 1,
                        style: theme.textTheme.headlineMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.6,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.primarySubtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.78),
                      ),
                    ),
                    if (hasFooterMetrics) ...[
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (widget.secondaryLabel != null &&
                              widget.secondaryValue != null)
                            _HeroMiniPill(
                              label: widget.secondaryLabel!,
                              value: widget.secondaryValue!,
                              onTap: widget.onSecondaryTap,
                            ),
                          if (widget.tertiaryLabel != null &&
                              widget.tertiaryValue != null)
                            _HeroMiniPill(
                              label: widget.tertiaryLabel!,
                              value: widget.tertiaryValue!,
                              onTap: widget.onTertiaryTap,
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroMiniPill extends StatelessWidget {
  const _HeroMiniPill({
    required this.label,
    required this.value,
    this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$label: ',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
            Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
