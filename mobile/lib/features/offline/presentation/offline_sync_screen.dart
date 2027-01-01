import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/errors/error_translator.dart';
import 'package:bizledger/core/l10n/locale_controller.dart';
import 'package:bizledger/core/offline/offline_store.dart';
import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/customers/domain/customer_model.dart';
import 'package:bizledger/features/finance/domain/finance_model.dart';
import 'package:bizledger/features/offline/presentation/offline_controller.dart';
import 'package:bizledger/features/products/domain/product_model.dart';

class OfflineSyncScreen extends ConsumerWidget {
  const OfflineSyncScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final biz = ref.watch(activeBusinessProvider);
    if (biz == null) {
      return const Scaffold(
        body: EmptyStateView(
          icon: Icons.storefront_outlined,
          title: 'No business selected',
          subtitle:
              'Select a business to manage offline catalog caching and queued records.',
        ),
      );
    }

    final syncState = ref.watch(offlineSyncControllerProvider);
    final theme = Theme.of(context);
    final s = ref.watch(appStringsProvider);
    final canCreateSale = biz.hasPermission('sale:write');
    final canCreateCustomer = biz.hasPermission('customer:write');
    final canCreateExpense = biz.hasPermission('expense:write');

    return Scaffold(
      appBar: AppBar(
        title: Text(s.tr('Offline & Sync Center')),
        actions: [
          IconButton(
            tooltip: s.tr('Sync Catalog Snapshot'),
            onPressed: syncState.isRefreshingCatalog
                ? null
                : () => ref
                    .read(offlineSyncControllerProvider.notifier)
                    .refreshCatalogSnapshot(),
            icon: syncState.isRefreshingCatalog
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.cloud_download_outlined),
          ),
        ],
      ),
      floatingActionButton: canCreateSale
          ? FloatingActionButton.extended(
              heroTag: 'offline_sale_fab',
              onPressed: syncState.cachedProducts.isEmpty
                  ? null
                  : () => _showOfflineSaleDialog(
                        context,
                        ref,
                        syncState.cachedProducts,
                        syncState.cachedCustomers,
                        biz.defaultCurrency,
                      ),
              icon: const Icon(Icons.point_of_sale_outlined),
              label: Text(s.tr('New Offline Sale')),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        children: [
          if (syncState.usingCachedFallback)
            Card(
              color: AppTheme.warningAmber.withValues(alpha: 0.12),
              child: const Padding(
                padding: EdgeInsets.all(12),
                child: Row(
                  children: [
                    Icon(Icons.cloud_off_rounded, color: AppTheme.warningAmber),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Offline mode active: displaying last cached snapshot. Stock levels, totals, and balances are verified on the server upon sync.',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (syncState.errorMessage != null) ...[
            const SizedBox(height: 8),
            Card(
              color: AppTheme.errorRed.withValues(alpha: 0.10),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  ErrorTranslator.toUserMessage(syncState.errorMessage!, s),
                  style: const TextStyle(color: AppTheme.errorRed),
                ),
              ),
            ),
          ],
          if (syncState.statusMessage != null) ...[
            const SizedBox(height: 8),
            Card(
              color: AppTheme.successGreen.withValues(alpha: 0.10),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  syncState.statusMessage!,
                  style: const TextStyle(color: AppTheme.successGreen),
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Local Catalog & Partner Snapshot',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${syncState.cachedProducts.length} products • ${syncState.cachedCategories.length} categories cached locally',
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${syncState.cachedCustomers.length} customers • ${syncState.cachedSuppliers.length} suppliers • ${syncState.cachedExpenseCategories.length} expense categories',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    syncState.lastSyncedAt == null
                        ? 'Not synced yet — tap Refresh Cache while online.'
                        : 'Last cached: ${Formatters.dateTime(syncState.lastSyncedAt!)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                          ),
                          onPressed: syncState.isRefreshingCatalog
                              ? null
                              : () => ref
                                  .read(offlineSyncControllerProvider.notifier)
                                  .refreshCatalogSnapshot(),
                          icon: const Icon(Icons.download_for_offline_outlined),
                          label: Text(
                            syncState.isRefreshingCatalog
                                ? 'Caching...'
                                : 'Refresh Cache',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 44),
                          ),
                          onPressed: (syncState.isSyncing ||
                                  syncState.pendingCount == 0)
                              ? null
                              : () => ref
                                  .read(offlineSyncControllerProvider.notifier)
                                  .syncPendingOperations(),
                          icon: const Icon(Icons.sync_rounded),
                          label: Text(
                            syncState.isSyncing
                                ? 'Syncing...'
                                : 'Sync Queue (${syncState.pendingCount})',
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (canCreateCustomer || canCreateExpense) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (canCreateCustomer)
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 40),
                            ),
                            onPressed: () =>
                                _showOfflineCustomerDialog(context, ref),
                            icon: const Icon(Icons.person_add_outlined, size: 18),
                            label: const Text('Offline Customer'),
                          ),
                        if (canCreateExpense)
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 40),
                            ),
                            onPressed: syncState.cachedExpenseCategories.isEmpty
                                ? null
                                : () => _showOfflineExpenseDialog(
                                      context,
                                      ref,
                                      syncState.cachedExpenseCategories,
                                      syncState.cachedAccounts,
                                      biz.defaultCurrency,
                                    ),
                            icon: const Icon(Icons.receipt_long_outlined, size: 18),
                            label: const Text('Offline Expense'),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Offline Queue & Conflict Resolution (${syncState.operations.length})',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          if (syncState.operations.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'No local offline drafts or pending sync operations. Refresh cache above to prepare products, customers, and expense categories for offline use.',
                ),
              ),
            )
          else
            ...syncState.operations.map(
              (op) => _OperationCard(op: op),
            ),
        ],
      ),
    );
  }

  Future<void> _showOfflineSaleDialog(
    BuildContext context,
    WidgetRef ref,
    List<ProductModel> products,
    List<CustomerModel> customers,
    String currency,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _OfflineSaleDialog(
        products: products,
        customers: customers,
        currency: currency,
      ),
    );
  }

  Future<void> _showOfflineCustomerDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    var customerType = 'individual';
    var saveAsDraft = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Record Offline Customer'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Customer Name *'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Phone (Optional)'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: customerType,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: const [
                    DropdownMenuItem(value: 'individual', child: Text('Individual')),
                    DropdownMenuItem(value: 'organization', child: Text('Organization')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => customerType = v);
                  },
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Save as Local Draft'),
                  value: saveAsDraft,
                  onChanged: (v) => setState(() => saveAsDraft = v ?? false),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 42)),
              onPressed: () async {
                if (nameCtrl.text.trim().length < 2) return;
                await ref
                    .read(offlineSyncControllerProvider.notifier)
                    .createOfflineCustomerOperation(
                      name: nameCtrl.text,
                      phone: phoneCtrl.text,
                      customerType: customerType,
                      saveAsDraft: saveAsDraft,
                    );
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: Text(saveAsDraft ? 'Save Draft' : 'Queue Customer'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showOfflineExpenseDialog(
    BuildContext context,
    WidgetRef ref,
    List<FinanceCategoryModel> categories,
    List<FinancialAccountModel> accounts,
    String currency,
  ) async {
    var selectedCat = categories.first;
    FinancialAccountModel? selectedAccount =
        accounts.where((a) => a.isDefault).firstOrNull ?? accounts.firstOrNull;
    final descCtrl = TextEditingController();
    final amtCtrl = TextEditingController();
    var isPaid = false;
    var saveAsDraft = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Record Offline Expense'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<FinanceCategoryModel>(
                  initialValue: selectedCat,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Expense Category'),
                  items: categories
                      .map(
                        (c) => DropdownMenuItem(
                          value: c,
                          child: Text(c.name, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (v) {
                    if (v != null) setState(() => selectedCat = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  decoration: const InputDecoration(labelText: 'Description *'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amtCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(labelText: 'Amount ($currency) *'),
                ),
                if (accounts.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Paid Immediately'),
                    value: isPaid,
                    onChanged: (v) => setState(() => isPaid = v ?? false),
                  ),
                  if (isPaid)
                    DropdownButtonFormField<FinancialAccountModel>(
                      initialValue: selectedAccount,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Account'),
                      items: accounts
                          .map(
                            (a) => DropdownMenuItem(
                              value: a,
                              child: Text(a.name, overflow: TextOverflow.ellipsis),
                            ),
                          )
                          .toList(growable: false),
                      onChanged: (v) => setState(() => selectedAccount = v),
                    ),
                ],
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Save as Local Draft'),
                  value: saveAsDraft,
                  onChanged: (v) => setState(() => saveAsDraft = v ?? false),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 42)),
              onPressed: () async {
                final amt = Decimal.tryParse(amtCtrl.text.trim());
                if (descCtrl.text.trim().length < 2 ||
                    amt == null ||
                    amt <= Decimal.zero) {
                  return;
                }
                await ref
                    .read(offlineSyncControllerProvider.notifier)
                    .createOfflineExpenseOperation(
                      category: selectedCat,
                      description: descCtrl.text,
                      amount: amt,
                      account: isPaid ? selectedAccount : null,
                      isPaid: isPaid,
                      saveAsDraft: saveAsDraft,
                    );
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: Text(saveAsDraft ? 'Save Draft' : 'Queue Expense'),
            ),
          ],
        ),
      ),
    );
  }
}

class _OperationCard extends ConsumerWidget {
  const _OperationCard({required this.op});

  final OfflineQueuedOperation op;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = _statusColor(op.status);
    final label = _statusLabel(op.status);
    final notifier = ref.read(offlineSyncControllerProvider.notifier);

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
                    op.title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Created ${Formatters.dateTime(op.createdAt)} • Key: ${op.idempotencyKey}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (op.errorMessage != null) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.errorRed.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Server/Sync Notice (Retries: ${op.retryCount}): ${op.errorMessage}',
                  style: const TextStyle(color: AppTheme.errorRed, fontSize: 12),
                ),
              ),
            ],
            if (op.serverRecordId != null) ...[
              const SizedBox(height: 6),
              Text(
                'Confirmed Server ID: ${op.serverRecordId}',
                style: const TextStyle(
                  color: AppTheme.successGreen,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (op.status == OfflineSyncStatus.localDraft)
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 38),
                    ),
                    onPressed: () => notifier.queueOperationForSync(op.id),
                    child: const Text('Queue for Sync'),
                  ),
                if (op.status == OfflineSyncStatus.failed ||
                    op.status == OfflineSyncStatus.conflict) ...[
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 38),
                    ),
                    onPressed: () async {
                      await notifier.queueOperationForSync(op.id);
                      await notifier.syncPendingOperations();
                    },
                    child: const Text('Retry Sync'),
                  ),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 38),
                    ),
                    onPressed: () => notifier.revertToDraft(op.id),
                    child: const Text('Keep as Draft'),
                  ),
                ],
                if (op.status != OfflineSyncStatus.synced)
                  TextButton(
                    onPressed: () => _confirmDiscard(context, notifier, op),
                    child: const Text(
                      'Discard',
                      style: TextStyle(color: AppTheme.errorRed),
                    ),
                  )
                else
                  TextButton(
                    onPressed: () => notifier.discardOperation(op.id),
                    child: const Text('Clear Record'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDiscard(
    BuildContext context,
    OfflineSyncController notifier,
    OfflineQueuedOperation op,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard Offline Operation?'),
        content: Text(
          'This removes "${op.title}" from local storage without syncing it to the server.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.errorRed,
              minimumSize: const Size(0, 40),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await notifier.discardOperation(op.id);
    }
  }

  Color _statusColor(OfflineSyncStatus status) {
    return switch (status) {
      OfflineSyncStatus.localDraft => Colors.blueGrey,
      OfflineSyncStatus.pendingSync => AppTheme.primaryEmerald,
      OfflineSyncStatus.synced => AppTheme.successGreen,
      OfflineSyncStatus.failed => AppTheme.warningAmber,
      OfflineSyncStatus.conflict => AppTheme.errorRed,
    };
  }

  String _statusLabel(OfflineSyncStatus status) {
    return switch (status) {
      OfflineSyncStatus.localDraft => 'LOCAL DRAFT',
      OfflineSyncStatus.pendingSync => 'PENDING SYNC',
      OfflineSyncStatus.synced => 'SYNCED',
      OfflineSyncStatus.failed => 'RETRYABLE ERROR',
      OfflineSyncStatus.conflict => 'CONFLICT',
    };
  }
}

class _OfflineSaleDialog extends ConsumerStatefulWidget {
  const _OfflineSaleDialog({
    required this.products,
    required this.customers,
    required this.currency,
  });

  final List<ProductModel> products;
  final List<CustomerModel> customers;
  final String currency;

  @override
  ConsumerState<_OfflineSaleDialog> createState() => _OfflineSaleDialogState();
}

class _OfflineSaleDialogState extends ConsumerState<_OfflineSaleDialog> {
  late ProductModel _selectedProduct;
  CustomerModel? _selectedCustomer;
  final _qtyCtrl = TextEditingController(text: '1');
  final _notesCtrl = TextEditingController();
  bool _saveAsDraft = false;
  bool _saving = false;
  String? _dialogError;

  @override
  void initState() {
    super.initState();
    _selectedProduct = widget.products.first;
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    final qty = Decimal.tryParse(_qtyCtrl.text.trim());
    if (qty == null || qty <= Decimal.zero) {
      setState(() => _dialogError = 'Enter a positive valid quantity.');
      return;
    }
    setState(() {
      _saving = true;
      _dialogError = null;
    });
    try {
      await ref
          .read(offlineSyncControllerProvider.notifier)
          .createOfflineSaleOperation(
            lines: [
              OfflineLineDraft(
                product: _selectedProduct,
                quantity: qty,
              ),
            ],
            customerId: _selectedCustomer?.id,
            customerName: _selectedCustomer?.name,
            notes: _notesCtrl.text,
            saveAsDraft: _saveAsDraft,
          );
      if (mounted) Navigator.of(context).pop();
    } catch (exc) {
      if (mounted) {
        setState(() {
          _saving = false;
          _dialogError = exc.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Record Offline Sale'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<ProductModel>(
              initialValue: _selectedProduct,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Cached Product'),
              items: widget.products
                  .map(
                    (p) => DropdownMenuItem(
                      value: p,
                      child: Text(
                        '${p.name} (${Formatters.money(p.sellingPrice, currency: widget.currency)} • Est. Stock ${Formatters.decimalPlain(p.currentStock)})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(growable: false),
              onChanged: _saving
                  ? null
                  : (v) {
                      if (v != null) setState(() => _selectedProduct = v);
                    },
            ),
            if (widget.customers.isNotEmpty) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<CustomerModel?>(
                initialValue: _selectedCustomer,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Customer (Optional)',
                ),
                items: [
                  const DropdownMenuItem<CustomerModel?>(
                    value: null,
                    child: Text('Guest (Walk-in Customer)'),
                  ),
                  ...widget.customers.map(
                    (c) => DropdownMenuItem<CustomerModel?>(
                      value: c,
                      child: Text(c.name, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ],
                onChanged: _saving
                    ? null
                    : (v) => setState(() => _selectedCustomer = v),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _qtyCtrl,
              enabled: !_saving,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(labelText: 'Quantity'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notesCtrl,
              enabled: !_saving,
              decoration: const InputDecoration(
                labelText: 'Offline Notes (Optional)',
              ),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Save as Local Draft (do not auto-queue)'),
              value: _saveAsDraft,
              onChanged: _saving
                  ? null
                  : (v) => setState(() => _saveAsDraft = v ?? false),
            ),
            if (_dialogError != null) ...[
              const SizedBox(height: 8),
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
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 42)),
          onPressed: _saving ? null : _submit,
          child: Text(
            _saving
                ? 'Saving...'
                : (_saveAsDraft ? 'Save Draft' : 'Queue Sale'),
          ),
        ),
      ],
    );
  }
}
