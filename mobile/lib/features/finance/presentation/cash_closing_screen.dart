import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/finance/data/finance_repository.dart';
import 'package:bizledger/features/finance/presentation/finance_controller.dart';

/// End-of-day Cash / Mobile Money Register Reconciliation ("Close Day").
class CashClosingScreen extends ConsumerStatefulWidget {
  const CashClosingScreen({super.key});

  @override
  ConsumerState<CashClosingScreen> createState() => _CashClosingScreenState();
}

class _CashClosingScreenState extends ConsumerState<CashClosingScreen> {
  final _countedCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  bool _submitting = false;
  bool _prefilled = false;

  @override
  void dispose() {
    _countedCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit(
    String businessId,
    String financialAccountId,
    Decimal expected,
    String currency,
  ) async {
    final counted = Decimal.tryParse(_countedCtrl.text.trim());
    if (counted == null || counted < Decimal.zero) {
      showAppSnackBar(
        context,
        'Enter a valid non-negative counted amount',
        isError: true,
      );
      return;
    }

    final variance = counted - expected;
    if (variance != Decimal.zero) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            variance > Decimal.zero
                ? 'Confirm Cash Overage'
                : 'Confirm Cash Shortage',
          ),
          content: Text(
            'Expected: ${Formatters.money(expected, currency: currency)}\n'
            'Counted: ${Formatters.money(counted, currency: currency)}\n'
            'Variance: ${variance > Decimal.zero ? '+' : ''}${Formatters.money(variance, currency: currency)}\n\n'
            'Submitting will adjust the account balance to match your physical count and post a balanced journal entry.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Close & Post'),
            ),
          ],
        ),
      );
      if (confirm != true) return;
    }

    setState(() => _submitting = true);
    try {
      await ref.read(financeRepositoryProvider).createCashClosing(
        businessId,
        {
          'financial_account_id': financialAccountId,
          'counted_balance': counted.toStringAsFixed(2),
          if (_notesCtrl.text.trim().isNotEmpty) 'notes': _notesCtrl.text.trim(),
          'idempotency_key': const Uuid().v4(),
        },
      );
      if (!mounted) return;
      _notesCtrl.clear();
      _prefilled = false;
      ref.invalidate(cashClosingPreviewProvider);
      ref.invalidate(cashClosingsListProvider);
      ref.invalidate(financeSummaryProvider);
      ref.invalidate(financialAccountsProvider);
      showAppSnackBar(context, 'Register closed and reconciled');
    } catch (e) {
      if (mounted) showAppSnackBar(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final biz = ref.watch(activeBusinessProvider);
    if (biz == null) {
      return const Scaffold(
        body: EmptyStateView(
          icon: Icons.storefront_outlined,
          title: 'No business selected',
          subtitle: 'Select a business first.',
        ),
      );
    }

    final accountsAsync = ref.watch(financialAccountsProvider);
    final previewAsync = ref.watch(cashClosingPreviewProvider);
    final historyAsync = ref.watch(cashClosingsListProvider);
    final selectedAccId = ref.watch(cashClosingAccountIdProvider);
    final canManage = biz.hasPermission('finance:manage');
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Close Daily Register')),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(financialAccountsProvider);
          ref.invalidate(cashClosingPreviewProvider);
          ref.invalidate(cashClosingsListProvider);
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            accountsAsync.when(
              loading: () => const LinearProgressIndicator(),
              error: (_, _) => const SizedBox.shrink(),
              data: (accounts) {
                if (accounts.isEmpty) return const SizedBox.shrink();
                final effectiveId = selectedAccId ??
                    previewAsync.valueOrNull?.financialAccountId ??
                    accounts.first.id;
                return DropdownButtonFormField<String>(
                  initialValue: accounts.any((a) => a.id == effectiveId)
                      ? effectiveId
                      : accounts.first.id,
                  decoration: const InputDecoration(
                    labelText: 'Select Account / Drawer',
                    prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                  ),
                  items: [
                    for (final acc in accounts)
                      DropdownMenuItem(
                        value: acc.id,
                        child: Text(
                          '${acc.name} (${Formatters.money(acc.currentBalance, currency: acc.currency)})',
                        ),
                      ),
                  ],
                  onChanged: (val) {
                    _prefilled = false;
                    ref.read(cashClosingAccountIdProvider.notifier).state = val;
                  },
                );
              },
            ),
            const SizedBox(height: 14),
            previewAsync.when(
              loading: () =>
                  const LoadingView(message: 'Calculating today\'s drawer...'),
              error: (e, _) => ErrorStateView(
                message: e.toString(),
                onRetry: () => ref.invalidate(cashClosingPreviewProvider),
              ),
              data: (preview) {
                if (preview == null) return const SizedBox.shrink();
                if (!_prefilled) {
                  _countedCtrl.text =
                      preview.expectedBalance.toStringAsFixed(2);
                  _prefilled = true;
                }
                final countedVal = Decimal.tryParse(_countedCtrl.text.trim());
                final variance = countedVal == null
                    ? null
                    : countedVal - preview.expectedBalance;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (preview.alreadyClosedToday &&
                        preview.lastClosingAt != null)
                      Card(
                        color: AppTheme.successGreen.withValues(alpha: 0.12),
                        margin: const EdgeInsets.only(bottom: 12),
                        child: ListTile(
                          leading: const Icon(
                            Icons.verified_outlined,
                            color: AppTheme.successGreen,
                          ),
                          title: const Text('Already closed today'),
                          subtitle: Text(
                            'Last closed at ${Formatters.dateTime(preview.lastClosingAt!)}. You can perform another count if needed.',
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
                              '${preview.financialAccountName} • ${Formatters.dateOnly(preview.closingDate)}',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 12),
                            _ClosingRow(
                              'Opening Balance',
                              Formatters.money(
                                preview.openingBalance,
                                currency: preview.currency,
                              ),
                            ),
                            _ClosingRow(
                              '+ Today\'s Inflows',
                              Formatters.money(
                                preview.cashInflowsToday,
                                currency: preview.currency,
                              ),
                              valueColor: AppTheme.successGreen,
                            ),
                            _ClosingRow(
                              '- Today\'s Outflows',
                              Formatters.money(
                                preview.cashOutflowsToday,
                                currency: preview.currency,
                              ),
                              valueColor: AppTheme.errorRed,
                            ),
                            const Divider(height: 20),
                            _ClosingRow(
                              'Expected Book Balance',
                              Formatters.money(
                                preview.expectedBalance,
                                currency: preview.currency,
                              ),
                              bold: true,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextField(
                              controller: _countedCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              decoration: InputDecoration(
                                labelText:
                                    'Actual Counted Amount (${preview.currency})',
                                prefixIcon: const Icon(Icons.payments_outlined),
                              ),
                              onChanged: (_) => setState(() {}),
                            ),
                            const SizedBox(height: 10),
                            if (variance != null)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: (variance == Decimal.zero
                                          ? AppTheme.successGreen
                                          : AppTheme.warningAmber)
                                      .withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      variance == Decimal.zero
                                          ? 'Exact Match'
                                          : variance > Decimal.zero
                                              ? 'Cash Overage'
                                              : 'Cash Shortage',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      '${variance > Decimal.zero ? '+' : ''}${Formatters.money(variance, currency: preview.currency)}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _notesCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Closing Notes (Optional)',
                                hintText: 'e.g. Shift 1 drawer count',
                              ),
                              maxLines: 2,
                            ),
                            const SizedBox(height: 14),
                            if (canManage)
                              FilledButton.icon(
                                onPressed: _submitting
                                    ? null
                                    : () => _submit(
                                          biz.id,
                                          preview.financialAccountId,
                                          preview.expectedBalance,
                                          preview.currency,
                                        ),
                                icon: _submitting
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.lock_clock_outlined),
                                label: const Text('Close Register & Save'),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 20),
            Text(
              'Recent Closings',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            historyAsync.when(
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text('Failed to load history: $e'),
              data: (rows) {
                if (rows.isEmpty) {
                  return const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('No daily closings recorded yet.'),
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final row in rows)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: Icon(
                            row.varianceAmount == Decimal.zero
                                ? Icons.check_circle_outline_rounded
                                : Icons.tune_rounded,
                            color: row.varianceAmount == Decimal.zero
                                ? AppTheme.successGreen
                                : AppTheme.warningAmber,
                          ),
                          title: Text(
                            '${row.referenceNumber} • ${row.financialAccountName ?? 'Cash'}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            '${Formatters.dateTime(row.closedAt)} • Counted ${Formatters.money(row.countedBalance, currency: row.currency)}',
                          ),
                          trailing: Text(
                            row.varianceAmount == Decimal.zero
                                ? 'Matched'
                                : '${row.varianceAmount > Decimal.zero ? '+' : ''}${Formatters.money(row.varianceAmount, currency: row.currency)}',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: row.varianceAmount == Decimal.zero
                                  ? AppTheme.successGreen
                                  : AppTheme.warningAmber,
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ClosingRow extends StatelessWidget {
  const _ClosingRow(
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
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: style),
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
