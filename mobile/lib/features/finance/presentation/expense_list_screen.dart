import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/errors/error_translator.dart';
import 'package:bizledger/core/l10n/locale_controller.dart';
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
    await showDialog<void>(
      context: context,
      builder: (_) => _AddExpenseDialog(cats: cats, accounts: accounts),
    );
  }

  Future<void> _showPayExpenseDialog(
    BuildContext context,
    WidgetRef ref,
    ExpenseRecordModel expense,
    List<FinancialAccountModel> accounts,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _PayExpenseDialog(expense: expense, accounts: accounts),
    );
  }
}

class _AddExpenseDialog extends ConsumerStatefulWidget {
  const _AddExpenseDialog({required this.cats, required this.accounts});

  final List<FinanceCategoryModel> cats;
  final List<FinancialAccountModel> accounts;

  @override
  ConsumerState<_AddExpenseDialog> createState() => _AddExpenseDialogState();
}

class _AddExpenseDialogState extends ConsumerState<_AddExpenseDialog> {
  late String _categoryId;
  String? _accountId;
  String _paymentMethod = 'cash';
  bool _isPaid = true;
  final _descCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _payeeCtrl = TextEditingController();
  bool _saving = false;
  String? _dialogError;

  @override
  void initState() {
    super.initState();
    _categoryId = widget.cats.first.id;
    _accountId = widget.accounts.isNotEmpty ? widget.accounts.first.id : null;
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _amountCtrl.dispose();
    _payeeCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final biz = ref.read(activeBusinessProvider);
    if (biz == null) return;
    if (_descCtrl.text.trim().length < 2) {
      setState(
        () => _dialogError = 'Enter a description (at least 2 characters).',
      );
      return;
    }
    final parsedAmt = Decimal.tryParse(_amountCtrl.text.trim());
    if (parsedAmt == null || parsedAmt <= Decimal.zero) {
      setState(() => _dialogError = 'Enter a valid amount greater than 0.');
      return;
    }
    setState(() {
      _saving = true;
      _dialogError = null;
    });
    try {
      await ref.read(financeRepositoryProvider).createExpense(
        biz.id,
        {
          'category_id': _categoryId,
          if (_isPaid && _accountId != null) 'financial_account_id': _accountId,
          if (_payeeCtrl.text.trim().isNotEmpty)
            'payee_name': _payeeCtrl.text.trim(),
          'description': _descCtrl.text.trim(),
          'amount': parsedAmt.toStringAsFixed(2),
          'payment_method': _paymentMethod,
          'is_paid': _isPaid,
          'status': 'posted',
          'idempotency_key': const Uuid().v4(),
        },
      );
      ref.invalidate(expenseListProvider);
      ref.invalidate(financeSummaryProvider);
      ref.invalidate(financialAccountsProvider);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        final s = ref.read(appStringsProvider);
        setState(() {
          _saving = false;
          _dialogError = ErrorTranslator.toUserMessage(e, s);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Record Operating Expense'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _categoryId,
              decoration: const InputDecoration(labelText: 'Category'),
              items: [
                for (final c in widget.cats)
                  DropdownMenuItem(value: c.id, child: Text(c.name)),
              ],
              onChanged: _saving
                  ? null
                  : (v) {
                      if (v != null) setState(() => _categoryId = v);
                    },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _descCtrl,
              enabled: !_saving,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _amountCtrl,
              enabled: !_saving,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Amount'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _payeeCtrl,
              enabled: !_saving,
              decoration: const InputDecoration(
                labelText: 'Payee / Vendor (optional)',
              ),
            ),
            const SizedBox(height: 10),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Paid Immediately'),
              value: _isPaid,
              onChanged: _saving ? null : (v) => setState(() => _isPaid = v),
            ),
            if (_isPaid && widget.accounts.isNotEmpty) ...[
              DropdownButtonFormField<String>(
                initialValue: _accountId,
                decoration: const InputDecoration(labelText: 'Payment Account'),
                items: [
                  for (final a in widget.accounts)
                    DropdownMenuItem(value: a.id, child: Text(a.name)),
                ],
                onChanged:
                    _saving ? null : (v) => setState(() => _accountId = v),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _paymentMethod,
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
                onChanged: _saving
                    ? null
                    : (v) {
                        if (v != null) setState(() => _paymentMethod = v);
                      },
              ),
            ],
            if (_dialogError != null) ...[
              const SizedBox(height: 10),
              Text(
                _dialogError!,
                style: const TextStyle(
                  color: AppTheme.errorRed,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving...' : 'Save'),
        ),
      ],
    );
  }
}

class _PayExpenseDialog extends ConsumerStatefulWidget {
  const _PayExpenseDialog({required this.expense, required this.accounts});

  final ExpenseRecordModel expense;
  final List<FinancialAccountModel> accounts;

  @override
  ConsumerState<_PayExpenseDialog> createState() => _PayExpenseDialogState();
}

class _PayExpenseDialogState extends ConsumerState<_PayExpenseDialog> {
  late final TextEditingController _amountCtrl;
  String? _accountId;
  String _method = 'cash';
  bool _saving = false;
  String? _dialogError;

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController(
      text: widget.expense.outstandingAmount.toStringAsFixed(2),
    );
    _accountId = widget.accounts.isNotEmpty ? widget.accounts.first.id : null;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final biz = ref.read(activeBusinessProvider);
    if (biz == null) return;
    final parsedAmt = Decimal.tryParse(_amountCtrl.text.trim());
    if (parsedAmt == null || parsedAmt <= Decimal.zero) {
      setState(() => _dialogError = 'Enter a payment amount greater than 0.');
      return;
    }
    if (parsedAmt > widget.expense.outstandingAmount) {
      setState(
        () => _dialogError = 'Payment exceeds outstanding expense balance.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _dialogError = null;
    });
    try {
      await ref.read(financeRepositoryProvider).payExpense(
        biz.id,
        widget.expense.id,
        {
          'amount': parsedAmt.toStringAsFixed(2),
          'financial_account_id': ?_accountId,
          'payment_method': _method,
          'idempotency_key': const Uuid().v4(),
        },
      );
      ref.invalidate(expenseListProvider);
      ref.invalidate(financeSummaryProvider);
      ref.invalidate(financialAccountsProvider);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        final s = ref.read(appStringsProvider);
        setState(() {
          _saving = false;
          _dialogError = ErrorTranslator.toUserMessage(e, s);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Pay ${widget.expense.referenceNumber}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _amountCtrl,
              enabled: !_saving,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Payment Amount'),
            ),
            const SizedBox(height: 10),
            if (widget.accounts.isNotEmpty)
              DropdownButtonFormField<String>(
                initialValue: _accountId,
                decoration: const InputDecoration(labelText: 'Pay From'),
                items: [
                  for (final a in widget.accounts)
                    DropdownMenuItem(value: a.id, child: Text(a.name)),
                ],
                onChanged:
                    _saving ? null : (v) => setState(() => _accountId = v),
              ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _method,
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
              onChanged: _saving
                  ? null
                  : (v) {
                      if (v != null) setState(() => _method = v);
                    },
            ),
            if (_dialogError != null) ...[
              const SizedBox(height: 10),
              Text(
                _dialogError!,
                style: const TextStyle(
                  color: AppTheme.errorRed,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving...' : 'Record Payment'),
        ),
      ],
    );
  }
}
