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
import 'package:bizledger/features/finance/domain/finance_model.dart';
import 'package:bizledger/features/finance/presentation/finance_controller.dart';

class ExpenseListScreen extends ConsumerWidget {
  const ExpenseListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final biz = ref.watch(activeBusinessProvider);
    final filter = ref.watch(expensePaymentFilterProvider);
    final expensesAsync = ref.watch(expenseListProvider);
    final catsAsync = ref.watch(expenseCategoriesProvider);
    final accountsAsync = ref.watch(financialAccountsProvider);
    final canWrite = biz?.hasPermission('expense:write') ?? false;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Operating Expenses')),
      floatingActionButton: canWrite
          ? FloatingActionButton.extended(
              heroTag: 'expense_fab',
              onPressed: () {
                final cats = catsAsync.valueOrNull ?? const [];
                final accounts = accountsAsync.valueOrNull ?? const [];
                if (cats.isEmpty) {
                  showAppSnackBar(
                    context,
                    'Loading expense categories...',
                    isError: true,
                  );
                  return;
                }
                _showCreateExpenseDialog(context, ref, cats, accounts);
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add Expense'),
            )
          : null,
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: Row(
              children: [
                for (final opt in <(String?, String)>[
                  (null, 'All'),
                  ('paid', 'Paid'),
                  ('partial', 'Partial'),
                  ('unpaid', 'Unpaid'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(opt.$2),
                      selected: filter == opt.$1,
                      onSelected: (_) => ref
                          .read(expensePaymentFilterProvider.notifier)
                          .state = opt.$1,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: expensesAsync.when(
              loading: () => const LoadingView(message: 'Loading expenses...'),
              error: (err, _) => ErrorStateView(
                message: err.toString(),
                onRetry: () => ref.invalidate(expenseListProvider),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.receipt_long_outlined,
                    title: 'No expenses recorded',
                    subtitle:
                        'Record operating costs (rent, salaries, utilities, transport) separately from inventory purchases.',
                  );
                }

                return RefreshIndicator(
                  onRefresh: () async => ref.invalidate(expenseListProvider),
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
                    itemCount: items.length,
                    itemBuilder: (context, idx) {
                      final exp = items[idx];
                      final isPaid = exp.paymentStatus == 'paid';
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      exp.description,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                  Text(
                                    Formatters.money(
                                      exp.amount,
                                      currency: exp.currency,
                                    ),
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.errorRed,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${exp.referenceNumber} • ${exp.categoryName ?? 'Expense'} • ${Formatters.dateTime(exp.expenseDate)}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Chip(
                                    label: Text(
                                      exp.paymentStatus.toUpperCase(),
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    visualDensity: VisualDensity.compact,
                                    backgroundColor: isPaid
                                        ? AppTheme.successGreen.withValues(
                                            alpha: 0.14,
                                          )
                                        : AppTheme.warningAmber.withValues(
                                            alpha: 0.14,
                                          ),
                                  ),
                                  const SizedBox(width: 8),
                                  if (exp.outstandingAmount > Decimal.zero)
                                    Expanded(
                                      child: Text(
                                        'Due: ${Formatters.money(exp.outstandingAmount, currency: exp.currency)}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    )
                                  else
                                    const Spacer(),
                                  if (canWrite &&
                                      exp.status == 'posted' &&
                                      exp.outstandingAmount > Decimal.zero)
                                    FilledButton(
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size(0, 38),
                                      ),
                                      onPressed: () => _showPayExpenseDialog(
                                        context,
                                        ref,
                                        exp,
                                        accountsAsync.valueOrNull ?? const [],
                                      ),
                                      child: const Text('Pay'),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showCreateExpenseDialog(
    BuildContext context,
    WidgetRef ref,
    List<FinanceCategoryModel> cats,
    List<FinancialAccountModel> accounts,
  ) async {
    var categoryId = cats.first.id;
    String? accountId = accounts.isNotEmpty ? accounts.first.id : null;
    var paymentMethod = 'cash';
    var isPaid = true;
    final descCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final payeeCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Record Operating Expense'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: categoryId,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: [
                    for (final c in cats)
                      DropdownMenuItem(value: c.id, child: Text(c.name)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => categoryId = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Amount'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: payeeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Payee / Vendor (optional)',
                  ),
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Paid Immediately'),
                  value: isPaid,
                  onChanged: (v) => setState(() => isPaid = v),
                ),
                if (isPaid && accounts.isNotEmpty) ...[
                  DropdownButtonFormField<String>(
                    initialValue: accountId,
                    decoration: const InputDecoration(
                      labelText: 'Payment Account',
                    ),
                    items: [
                      for (final a in accounts)
                        DropdownMenuItem(value: a.id, child: Text(a.name)),
                    ],
                    onChanged: (v) => setState(() => accountId = v),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: paymentMethod,
                    decoration: const InputDecoration(labelText: 'Method'),
                    items: const [
                      DropdownMenuItem(value: 'cash', child: Text('Cash')),
                      DropdownMenuItem(
                        value: 'bank_transfer',
                        child: Text('Bank Transfer'),
                      ),
                      DropdownMenuItem(
                        value: 'mobile_money',
                        child: Text('Mobile Money'),
                      ),
                      DropdownMenuItem(value: 'other', child: Text('Other')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => paymentMethod = v);
                    },
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () async {
                final biz = ref.read(activeBusinessProvider);
                if (biz == null || descCtrl.text.trim().length < 2) return;
                try {
                  await ref.read(financeRepositoryProvider).createExpense(
                    biz.id,
                    {
                      'category_id': categoryId,
                      if (isPaid && accountId != null)
                        'financial_account_id': accountId,
                      if (payeeCtrl.text.trim().isNotEmpty)
                        'payee_name': payeeCtrl.text.trim(),
                      'description': descCtrl.text.trim(),
                      'amount': amountCtrl.text.trim(),
                      'payment_method': paymentMethod,
                      'is_paid': isPaid,
                      'status': 'posted',
                      'idempotency_key': const Uuid().v4(),
                    },
                  );
                  ref.invalidate(expenseListProvider);
                  ref.invalidate(financeSummaryProvider);
                  ref.invalidate(financialAccountsProvider);
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  if (context.mounted) {
                    showAppSnackBar(context, e.toString(), isError: true);
                  }
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showPayExpenseDialog(
    BuildContext context,
    WidgetRef ref,
    ExpenseRecordModel expense,
    List<FinancialAccountModel> accounts,
  ) async {
    final amountCtrl = TextEditingController(
      text: expense.outstandingAmount.toStringAsFixed(2),
    );
    String? accountId = accounts.isNotEmpty ? accounts.first.id : null;
    var method = 'cash';

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text('Pay ${expense.referenceNumber}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Payment Amount'),
                ),
                const SizedBox(height: 10),
                if (accounts.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue: accountId,
                    decoration: const InputDecoration(labelText: 'Pay From'),
                    items: [
                      for (final a in accounts)
                        DropdownMenuItem(value: a.id, child: Text(a.name)),
                    ],
                    onChanged: (v) => setState(() => accountId = v),
                  ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: method,
                  decoration: const InputDecoration(labelText: 'Method'),
                  items: const [
                    DropdownMenuItem(value: 'cash', child: Text('Cash')),
                    DropdownMenuItem(
                      value: 'bank_transfer',
                      child: Text('Bank Transfer'),
                    ),
                    DropdownMenuItem(
                      value: 'mobile_money',
                      child: Text('Mobile Money'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => method = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () async {
                final biz = ref.read(activeBusinessProvider);
                if (biz == null) return;
                try {
                  await ref.read(financeRepositoryProvider).payExpense(
                    biz.id,
                    expense.id,
                    {
                      'amount': amountCtrl.text.trim(),
                      'financial_account_id': ?accountId,
                      'payment_method': method,
                      'idempotency_key': const Uuid().v4(),
                    },
                  );
                  ref.invalidate(expenseListProvider);
                  ref.invalidate(financeSummaryProvider);
                  ref.invalidate(financialAccountsProvider);
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  if (context.mounted) {
                    showAppSnackBar(context, e.toString(), isError: true);
                  }
                }
              },
              child: const Text('Record Payment'),
            ),
          ],
        ),
      ),
    );
  }
}
