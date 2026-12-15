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

class IncomeListScreen extends ConsumerWidget {
  const IncomeListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final biz = ref.watch(activeBusinessProvider);
    final incomeAsync = ref.watch(incomeListProvider);
    final catsAsync = ref.watch(incomeCategoriesProvider);
    final accountsAsync = ref.watch(financialAccountsProvider);
    final canWrite = biz?.hasPermission('income:write') ?? false;

    return Scaffold(
      appBar: AppBar(title: const Text('Other Income')),
      floatingActionButton: canWrite
          ? FloatingActionButton.extended(
              heroTag: 'income_fab',
              onPressed: () {
                final cats = catsAsync.valueOrNull ?? const [];
                final accounts = accountsAsync.valueOrNull ?? const [];
                if (cats.isEmpty) {
                  showAppSnackBar(
                    context,
                    'Loading income categories...',
                    isError: true,
                  );
                  return;
                }
                _showCreateIncomeDialog(context, ref, cats, accounts);
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Record Income'),
            )
          : null,
      body: incomeAsync.when(
        loading: () => const LoadingView(message: 'Loading income records...'),
        error: (err, _) => ErrorStateView(
          message: err.toString(),
          onRetry: () => ref.invalidate(incomeListProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return EmptyStateView(
              icon: Icons.savings_outlined,
              title: 'No other income recorded',
              subtitle:
                  'Track non-sale operating income (commissions, service fees, rental income) separately from product sales.',
              actionLabel: canWrite ? 'Record Income' : null,
              onAction: canWrite
                  ? () {
                      final cats = catsAsync.valueOrNull ?? const [];
                      final accounts = accountsAsync.valueOrNull ?? const [];
                      if (cats.isNotEmpty) {
                        _showCreateIncomeDialog(context, ref, cats, accounts);
                      }
                    }
                  : null,
            );
          }

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(incomeListProvider),
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
              itemCount: items.length,
              itemBuilder: (context, idx) {
                final item = items[idx];
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: AppTheme.successGreen.withValues(
                        alpha: 0.14,
                      ),
                      child: const Icon(
                        Icons.savings_outlined,
                        color: AppTheme.successGreen,
                      ),
                    ),
                    title: Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.description,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        Text(
                          Formatters.money(item.amount, currency: item.currency),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppTheme.successGreen,
                          ),
                        ),
                      ],
                    ),
                    subtitle: Text(
                      '${item.referenceNumber} • ${item.categoryName ?? 'Income'} • ${Formatters.dateTime(item.incomeDate)} (${item.status.toUpperCase()})',
                    ),
                    trailing: (item.status == 'draft' && canWrite)
                        ? TextButton(
                            onPressed: () async {
                              if (biz == null) return;
                              await ref
                                  .read(financeRepositoryProvider)
                                  .updateIncome(biz.id, item.id, {
                                    'status': 'posted',
                                  });
                              ref.invalidate(incomeListProvider);
                              ref.invalidate(financeSummaryProvider);
                              ref.invalidate(financialAccountsProvider);
                            },
                            child: const Text('Post'),
                          )
                        : null,
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  Future<void> _showCreateIncomeDialog(
    BuildContext context,
    WidgetRef ref,
    List<FinanceCategoryModel> cats,
    List<FinancialAccountModel> accounts,
  ) async {
    var categoryId = cats.first.id;
    String? accountId = accounts.isNotEmpty ? accounts.first.id : null;
    var paymentMethod = 'cash';
    var status = 'posted';
    final descCtrl = TextEditingController();
    final amountCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Record Other Income'),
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
                if (accounts.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue: accountId,
                    decoration: const InputDecoration(
                      labelText: 'Receiving Account',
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
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: status,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: const [
                    DropdownMenuItem(
                      value: 'posted',
                      child: Text('Post Immediately'),
                    ),
                    DropdownMenuItem(
                      value: 'draft',
                      child: Text('Save as Draft'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => status = v);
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
                if (biz == null || descCtrl.text.trim().length < 2) return;
                try {
                  await ref.read(financeRepositoryProvider).createIncome(
                    biz.id,
                    {
                      'category_id': categoryId,
                      'financial_account_id': ?accountId,
                      'description': descCtrl.text.trim(),
                      'amount': amountCtrl.text.trim(),
                      'payment_method': paymentMethod,
                      'status': status,
                      'idempotency_key': const Uuid().v4(),
                    },
                  );
                  ref.invalidate(incomeListProvider);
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
}
