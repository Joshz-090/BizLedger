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

class AccountingScreen extends ConsumerWidget {
  const AccountingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Double-Entry Accounting'),
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'Trial Balance'),
              Tab(text: 'Chart of Accounts'),
              Tab(text: 'Journal Entries'),
              Tab(text: 'Periods'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _TrialBalanceTab(),
            _CoaTab(),
            _JournalsTab(),
            _PeriodsTab(),
          ],
        ),
      ),
    );
  }
}

class _TrialBalanceTab extends ConsumerWidget {
  const _TrialBalanceTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tbAsync = ref.watch(trialBalanceProvider);
    final theme = Theme.of(context);
    return tbAsync.when(
      loading: () => const LoadingView(message: 'Computing trial balance...'),
      error: (e, _) => ErrorStateView(
        message: e.toString(),
        onRetry: () => ref.invalidate(trialBalanceProvider),
      ),
      data: (tb) {
        if (tb == null) return const LoadingView();
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(trialBalanceProvider),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Icon(
                        tb.isBalanced
                            ? Icons.verified_outlined
                            : Icons.error_outline,
                        color: tb.isBalanced
                            ? AppTheme.successGreen
                            : AppTheme.errorRed,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tb.isBalanced
                                  ? 'Books Balanced'
                                  : 'Out of Balance',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Debits: ${Formatters.money(tb.totalDebit, currency: tb.currency)} • Credits: ${Formatters.money(tb.totalCredit, currency: tb.currency)}',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              for (final r in tb.rows)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    title: Text(
                      '${r.code} • ${r.name}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${r.accountType.toUpperCase()} (${r.normalBalance})',
                    ),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          Formatters.money(r.netBalance, currency: tb.currency),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          'Dr ${r.totalDebit.toStringAsFixed(0)} / Cr ${r.totalCredit.toStringAsFixed(0)}',
                          style: const TextStyle(fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _CoaTab extends ConsumerWidget {
  const _CoaTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final biz = ref.watch(activeBusinessProvider);
    final coaAsync = ref.watch(chartOfAccountsProvider);
    final canManage = biz?.hasPermission('accounting:manage') ?? false;

    return Scaffold(
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              heroTag: 'coa_fab',
              onPressed: () => _showAddAccountDialog(context, ref),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add Account'),
            )
          : null,
      body: coaAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorStateView(message: e.toString()),
        data: (accounts) => ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
          itemCount: accounts.length,
          itemBuilder: (_, idx) {
            final a = accounts[idx];
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(
                  '${a.code} — ${a.name}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  '${a.accountType.toUpperCase()} • Normal ${a.normalBalance}${a.isSystem ? ' • System' : ''}',
                ),
                trailing: Text(
                  Formatters.money(
                    a.balance,
                    currency: biz?.defaultCurrency ?? 'ETB',
                  ),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _showAddAccountDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final codeCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    var type = 'expense';

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('New CoA Account'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: codeCtrl,
                decoration: const InputDecoration(
                  labelText: 'Code (e.g. 5210)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Account Name'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: type,
                decoration: const InputDecoration(labelText: 'Account Type'),
                items: const [
                  DropdownMenuItem(value: 'asset', child: Text('Asset')),
                  DropdownMenuItem(
                    value: 'liability',
                    child: Text('Liability'),
                  ),
                  DropdownMenuItem(value: 'equity', child: Text('Equity')),
                  DropdownMenuItem(value: 'revenue', child: Text('Revenue')),
                  DropdownMenuItem(
                    value: 'cogs',
                    child: Text('Cost of Goods Sold'),
                  ),
                  DropdownMenuItem(value: 'expense', child: Text('Expense')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => type = v);
                },
              ),
            ],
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
                  await ref
                      .read(financeRepositoryProvider)
                      .createChartOfAccount(biz.id, {
                        'code': codeCtrl.text.trim(),
                        'name': nameCtrl.text.trim(),
                        'account_type': type,
                      });
                  ref.invalidate(chartOfAccountsProvider);
                  ref.invalidate(trialBalanceProvider);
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
}

class _JournalsTab extends ConsumerWidget {
  const _JournalsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final biz = ref.watch(activeBusinessProvider);
    final entriesAsync = ref.watch(journalEntriesProvider);
    final coaAsync = ref.watch(chartOfAccountsProvider);
    final canManage = biz?.hasPermission('accounting:manage') ?? false;
    final currency = biz?.defaultCurrency ?? 'ETB';

    return Scaffold(
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              heroTag: 'je_fab',
              onPressed: () {
                final coa = coaAsync.valueOrNull ?? const [];
                if (coa.length < 2) return;
                _showManualJournalDialog(context, ref, coa);
              },
              icon: const Icon(Icons.edit_note_rounded),
              label: const Text('Manual Entry'),
            )
          : null,
      body: entriesAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorStateView(message: e.toString()),
        data: (entries) {
          if (entries.isEmpty) {
            return const EmptyStateView(
              icon: Icons.menu_book_outlined,
              title: 'No journal entries yet',
              subtitle:
                  'Sales, purchases, expenses, and transfers automatically post balanced double-entry journals.',
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
            itemCount: entries.length,
            itemBuilder: (_, idx) {
              final je = entries[idx];
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ExpansionTile(
                  title: Text(
                    '${je.entryNumber} • ${je.description}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${Formatters.dateTime(je.entryDate)} • ${je.status.toUpperCase()} • ${Formatters.money(je.totalDebit, currency: currency)}',
                  ),
                  children: [
                    for (final l in je.lines)
                      ListTile(
                        dense: true,
                        title: Text(
                          '${l.accountCode ?? ''} ${l.accountName ?? ''}',
                        ),
                        trailing: Text(
                          l.debitAmount > Decimal.zero
                              ? 'Dr ${Formatters.money(l.debitAmount, currency: currency)}'
                              : 'Cr ${Formatters.money(l.creditAmount, currency: currency)}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    if (canManage &&
                        je.status == 'posted' &&
                        je.reversedEntryId == null)
                      Padding(
                        padding: const EdgeInsets.only(right: 12, bottom: 10),
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 38),
                            ),
                            onPressed: () async {
                              if (biz == null) return;
                              try {
                                await ref
                                    .read(financeRepositoryProvider)
                                    .reverseJournalEntry(
                                      biz.id,
                                      je.id,
                                      'Manual reversal',
                                    );
                                ref.invalidate(journalEntriesProvider);
                                ref.invalidate(trialBalanceProvider);
                              } catch (e) {
                                if (context.mounted) {
                                  showAppSnackBar(
                                    context,
                                    e.toString(),
                                    isError: true,
                                  );
                                }
                              }
                            },
                            child: const Text('Reverse Entry'),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _showManualJournalDialog(
    BuildContext context,
    WidgetRef ref,
    List<ChartOfAccountModel> coa,
  ) async {
    var debitId = coa.first.id;
    var creditId = coa.last.id;
    final descCtrl = TextEditingController();
    final amtCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Manual Journal Entry'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: descCtrl,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amtCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Amount'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: debitId,
                  decoration: const InputDecoration(labelText: 'Debit Account'),
                  items: [
                    for (final c in coa)
                      DropdownMenuItem(
                        value: c.id,
                        child: Text('${c.code} ${c.name}'),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => debitId = v);
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: creditId,
                  decoration: const InputDecoration(
                    labelText: 'Credit Account',
                  ),
                  items: [
                    for (final c in coa)
                      DropdownMenuItem(
                        value: c.id,
                        child: Text('${c.code} ${c.name}'),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => creditId = v);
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
                  await ref
                      .read(financeRepositoryProvider)
                      .createJournalEntry(biz.id, {
                        'description': descCtrl.text.trim(),
                        'status': 'posted',
                        'idempotency_key': const Uuid().v4(),
                        'lines': [
                          {
                            'account_id': debitId,
                            'debit_amount': amtCtrl.text.trim(),
                          },
                          {
                            'account_id': creditId,
                            'credit_amount': amtCtrl.text.trim(),
                          },
                        ],
                      });
                  ref.invalidate(journalEntriesProvider);
                  ref.invalidate(trialBalanceProvider);
                  ref.invalidate(chartOfAccountsProvider);
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  if (context.mounted) {
                    showAppSnackBar(context, e.toString(), isError: true);
                  }
                }
              },
              child: const Text('Post'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PeriodsTab extends ConsumerWidget {
  const _PeriodsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final biz = ref.watch(activeBusinessProvider);
    final periodsAsync = ref.watch(financialPeriodsProvider);
    final canManage = biz?.hasPermission('accounting:manage') ?? false;

    return Scaffold(
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              heroTag: 'period_fab',
              onPressed: () => _showCreatePeriodDialog(context, ref),
              icon: const Icon(Icons.date_range_outlined),
              label: const Text('Add Period'),
            )
          : null,
      body: periodsAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorStateView(message: e.toString()),
        data: (periods) {
          if (periods.isEmpty) {
            return const EmptyStateView(
              icon: Icons.date_range_outlined,
              title: 'No accounting periods',
              subtitle:
                  'Define monthly or yearly periods to lock historical books against edits.',
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
            itemCount: periods.length,
            itemBuilder: (_, idx) {
              final p = periods[idx];
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(
                    p.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${Formatters.dateOnly(p.startDate)} - ${Formatters.dateOnly(p.endDate)} • ${p.status.toUpperCase()}',
                  ),
                  trailing: canManage
                      ? PopupMenuButton<String>(
                          onSelected: (next) async {
                            if (biz == null) return;
                            await ref
                                .read(financeRepositoryProvider)
                                .updatePeriodStatus(biz.id, p.id, next);
                            ref.invalidate(financialPeriodsProvider);
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'open', child: Text('Open')),
                            PopupMenuItem(
                              value: 'closed',
                              child: Text('Close'),
                            ),
                            PopupMenuItem(value: 'locked', child: Text('Lock')),
                          ],
                        )
                      : null,
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _showCreatePeriodDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final now = DateTime.now();
    final nameCtrl = TextEditingController(
      text: '${now.year}-${now.month.toString().padLeft(2, '0')}',
    );
    final start = DateTime(now.year, now.month, 1);
    final end = DateTime(now.year, now.month + 1, 0);

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create Monthly Period'),
        content: TextField(
          controller: nameCtrl,
          decoration: const InputDecoration(labelText: 'Period Name'),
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
                await ref.read(financeRepositoryProvider).createPeriod(biz.id, {
                  'name': nameCtrl.text.trim(),
                  'period_type': 'monthly',
                  'start_date': start.toIso8601String().split('T').first,
                  'end_date': end.toIso8601String().split('T').first,
                });
                ref.invalidate(financialPeriodsProvider);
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
    );
  }
}
