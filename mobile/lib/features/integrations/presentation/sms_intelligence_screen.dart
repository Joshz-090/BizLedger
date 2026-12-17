import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/errors/error_translator.dart';
import 'package:bizledger/core/l10n/locale_controller.dart';
import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/finance/presentation/finance_controller.dart';
import 'package:bizledger/features/integrations/data/integration_repository.dart';
import 'package:bizledger/features/integrations/domain/integration_model.dart';
import 'package:bizledger/features/integrations/presentation/integration_controller.dart';
import 'package:bizledger/features/integrations/presentation/sms_auto_sync_service.dart';

class SmsIntelligenceScreen extends ConsumerWidget {
  const SmsIntelligenceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final biz = ref.watch(activeBusinessProvider);
    if (biz == null) {
      return const Scaffold(
        body: EmptyStateView(
          icon: Icons.storefront_outlined,
          title: 'No business selected',
          subtitle: 'Select a business to review SMS transaction candidates.',
        ),
      );
    }

    final canProcess = biz.hasPermission('sms:process');
    final s = ref.watch(appStringsProvider);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.tr('SMS Transaction Intelligence')),
          bottom: TabBar(
            tabs: [
              Tab(text: s.tr('Balances & Review')),
              Tab(text: s.tr('Auto-Sync & Banks')),
            ],
          ),
        ),
        floatingActionButton: canProcess
            ? FloatingActionButton.extended(
                heroTag: 'sms_paste_fab',
                onPressed: () => _showSubmitMessageDialog(context, ref, biz.id),
                icon: const Icon(Icons.sms_outlined),
                label: const Text('Analyze SMS'),
              )
            : null,
        body: const TabBarView(
          children: [_CandidatesTab(), _SourcesPrivacyTab()],
        ),
      ),
    );
  }

  Future<void> _showSubmitMessageDialog(
    BuildContext context,
    WidgetRef ref,
    String businessId,
  ) async {
    final msgCtrl = TextEditingController();
    final senderCtrl = TextEditingController();
    var method = 'manual_paste';

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Analyze Transaction Message'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: method,
                  decoration: const InputDecoration(labelText: 'Input Method'),
                  items: const [
                    DropdownMenuItem(
                      value: 'manual_paste',
                      child: Text('Manual Paste / Copy-In'),
                    ),
                    DropdownMenuItem(
                      value: 'share_sheet',
                      child: Text('Shared Text'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => method = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: senderCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Sender Hint (optional, e.g. Telebirr, CBE)',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: msgCtrl,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Paste SMS / Bank Notification',
                    hintText:
                        'Example: You received ETB 2,500.00 from Abebe via Telebirr Ref: TB12345',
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
                if (msgCtrl.text.trim().length < 3) return;
                try {
                  final cand = await ref
                      .read(integrationRepositoryProvider)
                      .submitSmsMessage(
                        businessId,
                        messageText: msgCtrl.text.trim(),
                        inputMethod: method,
                        senderLabel: senderCtrl.text.trim().isEmpty
                            ? null
                            : senderCtrl.text.trim(),
                      );
                  ref.invalidate(smsCandidatesProvider);
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (context.mounted) {
                    showAppSnackBar(
                      context,
                      cand.isOtpFiltered
                          ? 'OTP message ignored for privacy.'
                          : 'Message analyzed (${cand.status}). Review before posting.',
                    );
                  }
                } catch (e) {
                  if (context.mounted) {
                    showAppSnackBar(context, e.toString(), isError: true);
                  }
                }
              },
              child: const Text('Extract'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CandidatesTab extends ConsumerWidget {
  const _CandidatesTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final biz = ref.watch(activeBusinessProvider)!;
    final filter = ref.watch(smsCandidateFilterProvider);
    final async = ref.watch(smsCandidatesProvider);
    final canConfirm = biz.hasPermission('sms:confirm');
    final canProcess = biz.hasPermission('sms:process');
    final theme = Theme.of(context);
    final str = ref.watch(appStringsProvider);

    return Column(
      children: [
        const _BalancesHeaderCard(),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: Row(
            children: [
              for (final opt in <(String?, String)>[
                ('pending', 'Pending'),
                ('confirmed', 'Confirmed'),
                ('duplicate', 'Duplicates'),
                ('rejected', 'Rejected'),
                (null, 'All'),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(str.tr(opt.$2)),
                    selected: filter == opt.$1,
                    onSelected: (_) => ref
                        .read(smsCandidateFilterProvider.notifier)
                        .state = opt.$1,
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: async.when(
            loading: () => const LoadingView(message: 'Loading candidates...'),
            error: (e, _) => ErrorStateView(
              message: e.toString(),
              onRetry: () => ref.invalidate(smsCandidatesProvider),
            ),
            data: (items) {
              if (items.isEmpty) {
                return const EmptyStateView(
                  icon: Icons.mark_chat_read_outlined,
                  title: 'No transaction messages here',
                  subtitle:
                      'Enable consent under "Consent & Privacy", then paste or import a transaction notification for review.',
                );
              }
              return RefreshIndicator(
                onRefresh: () async => ref.invalidate(smsCandidatesProvider),
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
                  itemCount: items.length,
                  itemBuilder: (_, idx) {
                    final cand = items[idx];
                    final det = cand.detection;
                    final cur = det?.currency ?? biz.defaultCurrency;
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
                                    det?.providerName ??
                                        cand.senderLabel ??
                                        cand.inputMethod,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                Chip(
                                  label: Text(
                                    cand.status.toUpperCase(),
                                    style: const TextStyle(fontSize: 10),
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                              ],
                            ),
                            if (det?.amount != null) ...[
                              const SizedBox(height: 6),
                              Builder(
                                builder: (_) {
                                  final isIn = det!.direction == 'inflow';
                                  final isOut =
                                      det.direction == 'outflow' ||
                                      det.direction == 'fee';
                                  final badgeColor = isIn
                                      ? AppTheme.successGreen
                                      : (isOut
                                            ? AppTheme.errorRed
                                            : AppTheme.warningAmber);
                                  final dirLabel = isIn
                                      ? 'INCOME (+)'
                                      : (isOut
                                            ? 'OUTCOME (-)'
                                            : det.direction.toUpperCase());
                                  final sign = isIn
                                      ? '+'
                                      : (isOut ? '-' : '');
                                  return Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: badgeColor.withValues(
                                            alpha: 0.14,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                        child: Text(
                                          dirLabel,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: badgeColor,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '$sign${Formatters.money(det.amount!, currency: cur)} • ${det.transactionCategory}',
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                              color: badgeColor,
                                            ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ],
                            if (det?.counterpartyName != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  '${det!.direction == 'inflow' ? 'From' : 'To'}: ${det.counterpartyName}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            const SizedBox(height: 6),
                            Text(
                              cand.sanitizedPreview,
                              style: theme.textTheme.bodySmall,
                            ),
                            if (det?.transactionReference != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  'Ref: ${det!.transactionReference}${det.accountHint != null ? ' • Acct ${det.accountHint}' : ''}',
                                  style: theme.textTheme.labelSmall,
                                ),
                              ),
                            if (det?.reportedBalance != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  'Reported Balance: ${Formatters.money(det!.reportedBalance!, currency: cur)}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            if (det?.duplicateWarning != null)
                              Container(
                                margin: const EdgeInsets.only(top: 8),
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: AppTheme.warningAmber.withValues(
                                    alpha: 0.14,
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.warning_amber_rounded,
                                      size: 16,
                                      color: AppTheme.warningAmber,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        det!.duplicateWarning!,
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            if (cand.suggestions.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                'Suggested matches: ${cand.suggestions.take(2).map((s) => s.targetLabel).join(', ')}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                            if (cand.status == 'pending' ||
                                cand.status == 'duplicate') ...[
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  if (canProcess)
                                    OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(0, 38),
                                      ),
                                      onPressed: () async {
                                        await ref
                                            .read(integrationRepositoryProvider)
                                            .rejectSmsCandidate(
                                              biz.id,
                                              cand.id,
                                              'Dismissed by user',
                                            );
                                        ref.invalidate(smsCandidatesProvider);
                                      },
                                      child: const Text('Reject'),
                                    ),
                                  if (canConfirm) ...[
                                    const SizedBox(width: 8),
                                    FilledButton(
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size(0, 38),
                                      ),
                                      onPressed: () => _showConfirmDialog(
                                        context,
                                        ref,
                                        biz.id,
                                        cand,
                                      ),
                                      child: const Text('Review & Confirm'),
                                    ),
                                  ],
                                ],
                              ),
                            ],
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
    );
  }

  Future<void> _showConfirmDialog(
    BuildContext context,
    WidgetRef ref,
    String businessId,
    TransactionCandidateModel cand,
  ) async {
    final det = cand.detection;
    final accounts =
        ref.read(financialAccountsProvider).valueOrNull ?? const [];
    final expCats = ref.read(expenseCategoriesProvider).valueOrNull ?? const [];
    final incCats = ref.read(incomeCategoriesProvider).valueOrNull ?? const [];

    final saleSugs = cand.suggestions
        .where((s) => s.matchType == 'sale_payment')
        .toList();
    final purSugs = cand.suggestions
        .where((s) => s.matchType == 'purchase_payment')
        .toList();

    var actionType = saleSugs.isNotEmpty
        ? 'sale_payment'
        : (purSugs.isNotEmpty
              ? 'purchase_payment'
              : (det?.direction == 'outflow' || det?.direction == 'fee'
                    ? 'expense'
                    : 'income'));
    String? saleId = saleSugs.isNotEmpty ? saleSugs.first.targetId : null;
    String? purchaseId = purSugs.isNotEmpty ? purSugs.first.targetId : null;
    String? accountId = accounts.isNotEmpty ? accounts.first.id : null;
    String? categoryId = actionType == 'expense'
        ? (expCats.isNotEmpty ? expCats.first.id : null)
        : (incCats.isNotEmpty ? incCats.first.id : null);
    final amountCtrl = TextEditingController(
      text: det?.amount?.toStringAsFixed(2) ?? '',
    );

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Confirm & Post Transaction'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: actionType,
                  decoration: const InputDecoration(labelText: 'Action Type'),
                  items: const [
                    DropdownMenuItem(
                      value: 'sale_payment',
                      child: Text('Customer Sale Payment (AR)'),
                    ),
                    DropdownMenuItem(
                      value: 'purchase_payment',
                      child: Text('Supplier Purchase Payment (AP)'),
                    ),
                    DropdownMenuItem(
                      value: 'income',
                      child: Text('Other Business Income'),
                    ),
                    DropdownMenuItem(
                      value: 'expense',
                      child: Text('Operating Expense'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() {
                      actionType = v;
                      if (v == 'expense' && expCats.isNotEmpty) {
                        categoryId = expCats.first.id;
                      } else if (v == 'income' && incCats.isNotEmpty) {
                        categoryId = incCats.first.id;
                      }
                    });
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Amount'),
                ),
                if (actionType == 'sale_payment' && saleSugs.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: saleId,
                    decoration: const InputDecoration(
                      labelText: 'Matched Sale Invoice',
                    ),
                    items: [
                      for (final s in saleSugs)
                        DropdownMenuItem(
                          value: s.targetId,
                          child: Text(s.targetLabel),
                        ),
                    ],
                    onChanged: (v) => setState(() => saleId = v),
                  ),
                ],
                if (actionType == 'purchase_payment' &&
                    purSugs.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: purchaseId,
                    decoration: const InputDecoration(
                      labelText: 'Matched Purchase',
                    ),
                    items: [
                      for (final p in purSugs)
                        DropdownMenuItem(
                          value: p.targetId,
                          child: Text(p.targetLabel),
                        ),
                    ],
                    onChanged: (v) => setState(() => purchaseId = v),
                  ),
                ],
                if (accounts.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: accountId,
                    decoration: const InputDecoration(
                      labelText: 'Financial Account',
                    ),
                    items: [
                      for (final a in accounts)
                        DropdownMenuItem(value: a.id, child: Text(a.name)),
                    ],
                    onChanged: (v) => setState(() => accountId = v),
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
                try {
                  await ref
                      .read(integrationRepositoryProvider)
                      .confirmSmsCandidate(businessId, cand.id, {
                        'action_type': actionType,
                        'amount': amountCtrl.text.trim(),
                        'financial_account_id': ?accountId,
                        if (actionType == 'sale_payment') 'sale_id': ?saleId,
                        if (actionType == 'purchase_payment')
                          'purchase_id': ?purchaseId,
                        if (actionType == 'income' || actionType == 'expense')
                          'category_id': ?categoryId,
                        'payment_method': 'mobile_money',
                      });
                  ref.invalidate(smsCandidatesProvider);
                  ref.invalidate(financeSummaryProvider);
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (context.mounted) {
                    showAppSnackBar(
                      context,
                      'Transaction confirmed and posted via accounting service.',
                    );
                  }
                } catch (e) {
                  if (context.mounted) {
                    showAppSnackBar(context, e.toString(), isError: true);
                  }
                }
              },
              child: const Text('Confirm & Post'),
            ),
          ],
        ),
      ),
    );
  }
}

class _BalancesHeaderCard extends ConsumerWidget {
  const _BalancesHeaderCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final biz = ref.watch(activeBusinessProvider)!;
    final balAsync = ref.watch(smsBalancesProvider);
    final srcAsync = ref.watch(smsSourcesProvider);
    final busy = ref.watch(smsSyncBusyProvider);
    final canProcess = biz.hasPermission('sms:process');
    final theme = Theme.of(context);
    final str = ref.watch(appStringsProvider);

    SmsSourceConfigModel? androidSrc;
    for (final s in srcAsync.valueOrNull ?? const <SmsSourceConfigModel>[]) {
      if (s.sourceType == 'android_sms_limited') {
        androidSrc = s;
        break;
      }
    }
    final isAutoActive =
        androidSrc != null && androidSrc.consentGranted && androidSrc.isEnabled;

    return Card(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      color: theme.colorScheme.primaryContainer.withValues(alpha: 0.45),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: balAsync.when(
          loading: () => const SizedBox(
            height: 44,
            child: Center(child: LinearProgressIndicator()),
          ),
          error: (e, _) => Row(
            children: [
              Expanded(
                child: Text(ErrorTranslator.toUserMessage(e, str)),
              ),
              IconButton(
                onPressed: () => ref.invalidate(smsBalancesProvider),
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          data: (summary) {
            final cur = summary?.currency ?? biz.defaultCurrency;
            final total = summary?.totalBalance;
            final accounts = summary?.accounts ?? const <SmsAccountBalanceModel>[];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.account_balance_wallet_rounded,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        str.tr('Combined Business Balance (SMS)'),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (canProcess && isAutoActive) ...[
                      TextButton.icon(
                        onPressed: busy
                            ? null
                            : () async {
                                try {
                                  final res = await ref
                                      .read(smsAutoSyncControllerProvider)
                                      .syncNow(lookbackDays: 1);
                                  if (context.mounted) {
                                    showAppSnackBar(
                                      context,
                                      res == null
                                          ? 'Last 24h checked — no new bank SMS.'
                                          : 'Synced ${res.ingestedCount} new SMS (${res.skippedDuplicates} already synced).',
                                    );
                                  }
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
                        icon: busy
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.sync_rounded, size: 18),
                        label: Text(busy ? 'Syncing' : 'Sync (1d)'),
                      ),
                      PopupMenuButton<int>(
                        tooltip: 'Sync older messages',
                        enabled: !busy,
                        icon: const Icon(Icons.more_vert_rounded, size: 18),
                        onSelected: (days) async {
                          try {
                            final res = await ref
                                .read(smsAutoSyncControllerProvider)
                                .syncNow(lookbackDays: days);
                            if (context.mounted) {
                              showAppSnackBar(
                                context,
                                res == null
                                    ? 'Last ${days}d checked — no new bank SMS.'
                                    : 'Synced ${res.ingestedCount} SMS from last ${days}d.',
                              );
                            }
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
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 7,
                            child: Text('Sync last 7 days'),
                          ),
                          PopupMenuItem(
                            value: 30,
                            child: Text('Sync last 30 days'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  total != null
                      ? Formatters.money(total, currency: cur)
                      : Formatters.money(Decimal.zero, currency: cur),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.primary,
                  ),
                ),
                if (summary != null) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.successGreen.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'Income (+): ${Formatters.money(summary.recentInflowTotal, currency: cur)}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppTheme.successGreen,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.errorRed.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'Outcome (-): ${Formatters.money(summary.recentOutflowTotal, currency: cur)}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppTheme.errorRed,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (accounts.isEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    isAutoActive
                        ? 'Auto-reader is active. Waiting for Telebirr or CBE balance SMS, or tap Sync Inbox.'
                        : 'Turn on Automatic SMS Reading to compute your Telebirr + CBE total automatically.',
                    style: theme.textTheme.bodySmall,
                  ),
                  if (!isAutoActive && canProcess) ...[
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 46),
                      ),
                      onPressed: busy
                          ? null
                          : () async {
                              try {
                                final res = await ref
                                    .read(smsAutoSyncControllerProvider)
                                    .enableAutoReader(
                                      selectedProviders:
                                          androidSrc?.selectedProviders ??
                                          const ['telebirr', 'cbe'],
                                    );
                                if (context.mounted) {
                                  showAppSnackBar(
                                    context,
                                    res == null
                                        ? 'Automatic Telebirr & CBE reader enabled.'
                                        : 'Enabled! Synced ${res.ingestedCount} recent bank messages.',
                                  );
                                }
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
                      icon: const Icon(Icons.bolt_rounded),
                      label: const Text('Enable Telebirr & CBE Auto-Read'),
                    ),
                  ],
                ] else ...[
                  const SizedBox(height: 8),
                  for (final acc in accounts)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              acc.accountHint != null
                                  ? '${acc.providerName} (${acc.accountHint})'
                                  : acc.providerName,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            Formatters.money(
                              acc.balance,
                              currency: acc.currency,
                            ),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SourcesPrivacyTab extends ConsumerStatefulWidget {
  const _SourcesPrivacyTab();

  @override
  ConsumerState<_SourcesPrivacyTab> createState() => _SourcesPrivacyTabState();
}

class _SourcesPrivacyTabState extends ConsumerState<_SourcesPrivacyTab> {
  Set<String>? _draftProviders;

  @override
  Widget build(BuildContext context) {
    final biz = ref.watch(activeBusinessProvider)!;
    final async = ref.watch(smsSourcesProvider);
    final busy = ref.watch(smsSyncBusyProvider);
    final canEdit = biz.hasPermission('sms:process');
    final theme = Theme.of(context);
    final str = ref.watch(appStringsProvider);

    return async.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorStateView(message: e.toString()),
      data: (sources) {
        SmsSourceConfigModel? androidSrc;
        final otherSources = <SmsSourceConfigModel>[];
        for (final s in sources) {
          if (s.sourceType == 'android_sms_limited') {
            androidSrc = s;
          } else {
            otherSources.add(s);
          }
        }
        final isAutoActive =
            androidSrc != null &&
            androidSrc.consentGranted &&
            androidSrc.isEnabled;
        final selected = _draftProviders ??
            (androidSrc?.selectedProviders.toSet() ?? {'telebirr', 'cbe'});

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        str.tr('Automatic Background SMS Reader'),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(
                        isAutoActive
                            ? 'Active — reads selected bank/wallet SMS in background & on resume.'
                            : 'Off — enable to grant Android SMS permission & read Telebirr/CBE automatically.',
                      ),
                      value: isAutoActive,
                      onChanged: (!canEdit || busy)
                          ? null
                          : (val) async {
                              try {
                                final ctrl = ref.read(
                                  smsAutoSyncControllerProvider,
                                );
                                if (val) {
                                  final res = await ctrl.enableAutoReader(
                                    selectedProviders: selected.toList(),
                                  );
                                  if (context.mounted) {
                                    showAppSnackBar(
                                      context,
                                      res == null
                                          ? 'Automatic SMS reader enabled.'
                                          : 'Enabled! Imported ${res.ingestedCount} recent SMS.',
                                    );
                                  }
                                } else {
                                  await ctrl.disableAutoReader();
                                  if (context.mounted) {
                                    showAppSnackBar(
                                      context,
                                      'Automatic background SMS reading paused.',
                                    );
                                  }
                                }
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
                    ),
                    const Divider(),
                    const SizedBox(height: 6),
                    Text(
                      str.tr('Select Business Banks & Wallets to Read'),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Only SMS matching these selected providers are read. Personal SMS and OTP codes are always ignored on your phone.',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final entry in kSupportedSmsProviders)
                          FilterChip(
                            label: Text(entry.$2),
                            selected: selected.contains(entry.$1),
                            onSelected: canEdit
                                ? (picked) {
                                    setState(() {
                                      final next = Set<String>.from(selected);
                                      if (picked) {
                                        next.add(entry.$1);
                                      } else {
                                        next.remove(entry.$1);
                                      }
                                      _draftProviders = next;
                                    });
                                  }
                                : null,
                          ),
                      ],
                    ),
                    if (canEdit) ...[
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 46),
                        ),
                        onPressed: busy || selected.isEmpty
                            ? null
                            : () async {
                                try {
                                  final res = await ref
                                      .read(smsAutoSyncControllerProvider)
                                      .updateSelectedProviders(
                                        selected.toList(),
                                      );
                                  setState(() => _draftProviders = null);
                                  if (context.mounted) {
                                    showAppSnackBar(
                                      context,
                                      res == null
                                          ? 'Saved selected providers.'
                                          : 'Saved & synced ${res.ingestedCount} SMS.',
                                    );
                                  }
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
                        icon: const Icon(Icons.save_outlined, size: 18),
                        label: const Text('Save Banks & Sync'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Card(
              child: ListTile(
                leading: Icon(Icons.privacy_tip_outlined),
                title: Text('On-Device Filtering & Confirmation'),
                subtitle: Text(
                  'Personal chats and OTP/PIN messages are filtered locally on your Android phone before anything is synced. Accounting entries still wait for your review.',
                ),
              ),
            ),
            const SizedBox(height: 12),
            for (final src in otherSources)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: SwitchListTile(
                  title: Text(
                    src.sourceType.replaceAll('_', ' ').toUpperCase(),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    'Consent: ${src.consentGranted ? 'Granted' : 'Not granted'} • Retention: ${src.retentionDays} days • OTP Filter: ${src.filterOtp ? 'On' : 'Off'}',
                  ),
                  value: src.consentGranted && src.isEnabled,
                  onChanged: canEdit
                      ? (val) async {
                          await ref
                              .read(integrationRepositoryProvider)
                              .updateSmsSource(biz.id, src.sourceType, {
                                'consent_granted': val,
                                'is_enabled': val,
                              });
                          ref.invalidate(smsSourcesProvider);
                        }
                      : null,
                ),
              ),
          ],
        );
      },
    );
  }
}
