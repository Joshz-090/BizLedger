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

class AccountsAndTransfersScreen extends ConsumerWidget {
  const AccountsAndTransfersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final biz = ref.watch(activeBusinessProvider);
    final accountsAsync = ref.watch(financialAccountsProvider);
    final transfersAsync = ref.watch(accountTransfersProvider);
    final canManage = biz?.hasPermission('finance:manage') ?? false;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Accounts & Transfers'),
        actions: [
          if (canManage)
            IconButton(
              tooltip: 'New Account',
              onPressed: () => _showCreateAccountDialog(context, ref),
              icon: const Icon(Icons.add_card_outlined),
            ),
        ],
      ),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              heroTag: 'transfer_fab',
              onPressed: () {
                final accounts = accountsAsync.valueOrNull ?? const [];
                if (accounts.length < 2) {
                  showAppSnackBar(
                    context,
                    'At least 2 accounts are needed for a transfer.',
                    isError: true,
                  );
                  return;
                }
                _showTransferDialog(context, ref, accounts);
              },
              icon: const Icon(Icons.swap_horiz_rounded),
              label: const Text('Transfer'),
            )
          : null,
      body: accountsAsync.when(
        loading: () => const LoadingView(message: 'Loading accounts...'),
        error: (err, _) => ErrorStateView(
          message: err.toString(),
          onRetry: () => ref.invalidate(financialAccountsProvider),
        ),
        data: (accounts) {
          final transfers = transfersAsync.valueOrNull ?? const [];
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(financialAccountsProvider);
              ref.invalidate(accountTransfersProvider);
              ref.invalidate(financeSummaryProvider);
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
              children: [
                Text(
                  'Cash, Bank & Mobile Money Accounts',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                if (accounts.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text('No financial accounts configured yet.'),
                    ),
                  )
                else
                  for (final acc in accounts)
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: theme.colorScheme.primaryContainer,
                          child: Icon(
                            switch (acc.accountType) {
                              'bank' => Icons.account_balance_outlined,
                              'mobile_money' => Icons.phone_android_rounded,
                              _ => Icons.payments_outlined,
                            },
                            color: theme.colorScheme.onPrimaryContainer,
                          ),
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                acc.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              Formatters.money(
                                acc.currentBalance,
                                currency: acc.currency,
                              ),
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: AppTheme.successGreen,
                              ),
                            ),
                          ],
                        ),
                        subtitle: Text(
                          '${acc.accountType.toUpperCase()}${acc.isDefault ? ' • Default' : ''}',
                        ),
                        trailing: const Icon(Icons.receipt_outlined),
                        onTap: () => _showAccountLedgerSheet(context, acc),
                      ),
                    ),
                const SizedBox(height: 20),
                Text(
                  'Recent Internal Transfers',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                if (transfers.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text(
                        'No transfers recorded. Internal transfers move cash between accounts without affecting Profit & Loss.',
                      ),
                    ),
                  )
                else
                  for (final t in transfers)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: const Icon(Icons.swap_horiz_rounded),
                        title: Text(
                          '${t.fromAccountName ?? 'Source'} -> ${t.toAccountName ?? 'Destination'}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${t.transferNumber} • ${Formatters.dateTime(t.transferDate)}',
                        ),
                        trailing: Text(
                          Formatters.money(t.amount, currency: t.currency),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _showAccountLedgerSheet(
    BuildContext context,
    FinancialAccountModel account,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return Consumer(
          builder: (ctx, ref, _) {
            final ledgerAsync = ref.watch(accountLedgerProvider(account.id));
            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.65,
              maxChildSize: 0.9,
              builder: (_, controller) {
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${account.name} Ledger',
                              style: Theme.of(ctx).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          Text(
                            Formatters.money(
                              account.currentBalance,
                              currency: account.currency,
                            ),
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: ledgerAsync.when(
                        loading: () => const LoadingView(),
                        error: (e, _) => ErrorStateView(message: e.toString()),
                        data: (rows) {
                          if (rows.isEmpty) {
                            return const Center(
                              child: Text('No posted transactions yet.'),
                            );
                          }
                          return ListView.separated(
                            controller: controller,
                            itemCount: rows.length,
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1),
                            itemBuilder: (_, idx) {
                              final r = rows[idx];
                              final positive = r.netEffect >= .zero;
                              return ListTile(
                                title: Text(r.description),
                                subtitle: Text(
                                  '${r.entryNumber} • ${Formatters.dateTime(r.entryDate)}',
                                ),
                                trailing: Text(
                                  '${positive ? '+' : ''}${Formatters.money(r.netEffect, currency: account.currency)}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: positive
                                        ? AppTheme.successGreen
                                        : AppTheme.errorRed,
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  Future<void> _showCreateAccountDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final nameCtrl = TextEditingController();
    final openingCtrl = TextEditingController(text: '0.00');
    String accType = 'bank';

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('New Financial Account'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Account Name',
                    hintText: 'e.g. CBE Main Account',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: accType,
                  decoration: const InputDecoration(labelText: 'Account Type'),
                  items: const [
                    DropdownMenuItem(value: 'cash', child: Text('Cash')),
                    DropdownMenuItem(value: 'bank', child: Text('Bank')),
                    DropdownMenuItem(
                      value: 'mobile_money',
                      child: Text('Mobile Money'),
                    ),
                    DropdownMenuItem(value: 'other', child: Text('Other')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => accType = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: openingCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Opening Balance',
                  ),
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
                if (biz == null || nameCtrl.text.trim().length < 2) return;
                try {
                  await ref.read(financeRepositoryProvider).createAccount(
                    biz.id,
                    {
                      'name': nameCtrl.text.trim(),
                      'account_type': accType,
                      'opening_balance': openingCtrl.text.trim().isEmpty
                          ? '0.00'
                          : openingCtrl.text.trim(),
                      'idempotency_key': const Uuid().v4(),
                    },
                  );
                  ref.invalidate(financialAccountsProvider);
                  ref.invalidate(financeSummaryProvider);
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  if (context.mounted) {
                    showAppSnackBar(context, e.toString(), isError: true);
                  }
                }
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showTransferDialog(
    BuildContext context,
    WidgetRef ref,
    List<FinancialAccountModel> accounts,
  ) async {
    var fromId = accounts.first.id;
    var toId = accounts.length > 1 ? accounts[1].id : accounts.first.id;
    final amountCtrl = TextEditingController();
    final refCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Internal Fund Transfer'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: fromId,
                  decoration: const InputDecoration(labelText: 'From Account'),
                  items: [
                    for (final a in accounts)
                      DropdownMenuItem(
                        value: a.id,
                        child: Text(
                          '${a.name} (${Formatters.money(a.currentBalance, currency: a.currency)})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => fromId = v);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: toId,
                  decoration: const InputDecoration(labelText: 'To Account'),
                  items: [
                    for (final a in accounts)
                      DropdownMenuItem(
                        value: a.id,
                        child: Text(a.name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => toId = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Amount'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: refCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Reference (optional)',
                  ),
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
                if (biz == null || fromId == toId) {
                  showAppSnackBar(
                    context,
                    'Select two different accounts.',
                    isError: true,
                  );
                  return;
                }
                try {
                  await ref
                      .read(financeRepositoryProvider)
                      .createTransfer(biz.id, {
                        'from_account_id': fromId,
                        'to_account_id': toId,
                        'amount': amountCtrl.text.trim(),
                        if (refCtrl.text.trim().isNotEmpty)
                          'reference_number': refCtrl.text.trim(),
                        'idempotency_key': const Uuid().v4(),
                      });
                  ref.invalidate(financialAccountsProvider);
                  ref.invalidate(accountTransfersProvider);
                  ref.invalidate(financeSummaryProvider);
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  if (context.mounted) {
                    showAppSnackBar(context, e.toString(), isError: true);
                  }
                }
              },
              child: const Text('Transfer'),
            ),
          ],
        ),
      ),
    );
  }
}
