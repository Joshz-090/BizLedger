import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/services/pdf_export_service.dart';
import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/purchases/domain/purchase_model.dart';
import 'package:bizledger/features/purchases/presentation/purchase_controller.dart';
import 'package:bizledger/features/sales/domain/sale_model.dart';

class PurchaseDetailScreen extends ConsumerStatefulWidget {
  const PurchaseDetailScreen({super.key, required this.purchaseId});

  final String purchaseId;

  @override
  ConsumerState<PurchaseDetailScreen> createState() =>
      _PurchaseDetailScreenState();
}

class _PurchaseDetailScreenState extends ConsumerState<PurchaseDetailScreen> {
  bool _busyAction = false;

  Future<void> _recordPayment(PurchaseModel purchase) async {
    if (_busyAction) return;
    final amountCtrl = TextEditingController(
      text: purchase.outstandingAmount.toStringAsFixed(2),
    );
    final refCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    var method = 'cash';
    final idempKey = const Uuid().v4();
    String? modalError;

    final submitted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.viewInsetsOf(ctx).bottom + 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Record Supplier Payment',
                  style: Theme.of(ctx)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  'Outstanding: ${Formatters.money(purchase.outstandingAmount, currency: purchase.currency)}',
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: amountCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Payment Amount (${purchase.currency})',
                  ),
                ),
                const SizedBox(height: 12),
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
                    DropdownMenuItem(value: 'other', child: Text('Other')),
                  ],
                  onChanged: (v) {
                    if (v != null) setModalState(() => method = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: refCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Reference # (Optional)',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Notes (Optional)',
                  ),
                ),
                if (modalError != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    modalError!,
                    style: const TextStyle(
                      color: AppTheme.errorRed,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: () {
                    final parsed = Decimal.tryParse(amountCtrl.text.trim());
                    if (parsed == null || parsed <= Decimal.zero) {
                      setModalState(
                        () => modalError = 'Enter a payment amount greater than 0.',
                      );
                      return;
                    }
                    if (parsed > purchase.outstandingAmount) {
                      setModalState(
                        () => modalError =
                            'Payment amount cannot exceed payable balance.',
                      );
                      return;
                    }
                    Navigator.pop(ctx, true);
                  },
                  child: const Text('Save Payment'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (submitted == true && mounted) {
      final amt = Decimal.tryParse(amountCtrl.text.trim()) ?? Decimal.zero;
      setState(() => _busyAction = true);
      try {
        await ref.read(purchasesProvider.notifier).recordPayment(
              purchase.id,
              SalePaymentInput(
                amount: amt,
                paymentMethod: method,
                referenceNumber: refCtrl.text,
                notes: notesCtrl.text,
                idempotencyKey: idempKey,
              ),
              supplierId: purchase.supplierId,
            );
        if (mounted) {
          showAppSnackBar(context, 'Supplier payment recorded');
        }
      } catch (exc) {
        if (mounted) {
          showAppSnackBar(context, exc.toString(), isError: true);
        }
      } finally {
        if (mounted) setState(() => _busyAction = false);
      }
    }

    Future<void>.delayed(const Duration(milliseconds: 300), () {
      amountCtrl.dispose();
      refCtrl.dispose();
      notesCtrl.dispose();
    });
  }

  Future<void> _advanceStatus(
    PurchaseModel purchase,
    String targetStatus,
  ) async {
    if (_busyAction) return;
    setState(() => _busyAction = true);
    try {
      await ref
          .read(purchasesProvider.notifier)
          .updateStatus(purchase.id, targetStatus);
      if (mounted) {
        showAppSnackBar(
          context,
          targetStatus == 'received'
              ? 'Purchase received & stock increased'
              : 'Purchase marked ordered',
        );
      }
    } catch (exc) {
      if (mounted) {
        showAppSnackBar(context, exc.toString(), isError: true);
      }
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _cancelPurchase(PurchaseModel purchase) async {
    if (_busyAction) return;
    final reasonCtrl = TextEditingController();
    String? dialogError;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Cancel ${purchase.referenceNumber}?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                purchase.status == 'received'
                    ? 'Cancelling a received purchase will reverse stock additions and mark payments reversed.'
                    : 'Cancel this purchase order?',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                decoration: InputDecoration(
                  labelText: 'Cancellation Reason *',
                  errorText: dialogError,
                ),
                maxLines: 2,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppTheme.errorRed),
              onPressed: () {
                if (reasonCtrl.text.trim().length < 2) {
                  setDialogState(
                    () => dialogError = 'Please enter a cancellation reason.',
                  );
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Confirm Cancel'),
            ),
          ],
        ),
      ),
    );
    if (confirm == true && mounted) {
      setState(() => _busyAction = true);
      try {
        await ref
            .read(purchasesProvider.notifier)
            .cancelPurchase(purchase.id, reasonCtrl.text.trim());
        if (mounted) {
          showAppSnackBar(context, 'Purchase cancelled');
        }
      } catch (exc) {
        if (mounted) {
          showAppSnackBar(context, exc.toString(), isError: true);
        }
      } finally {
        if (mounted) setState(() => _busyAction = false);
      }
    }
    Future<void>.delayed(const Duration(milliseconds: 300), reasonCtrl.dispose);
  }

  @override
  Widget build(BuildContext context) {
    final activeBiz = ref.watch(activeBusinessProvider);
    final detailAsync = ref.watch(purchaseDetailProvider(widget.purchaseId));
    final canWrite = activeBiz?.hasPermission('purchase:write') ?? false;
    final canPay = activeBiz?.hasPermission('purchase:payment') ?? false;
    final canCancel = activeBiz?.hasPermission('purchase:cancel') ?? false;

    return Scaffold(
      appBar: AppBar(title: const Text('Purchase Details')),
      body: detailAsync.when(
        loading: () => const LoadingView(),
        error: (err, _) => ErrorStateView(
          message: err.toString(),
          onRetry: () =>
              ref.invalidate(purchaseDetailProvider(widget.purchaseId)),
        ),
        data: (purchase) {
          if (purchase == null) {
            return const ErrorStateView(message: 'Purchase not found');
          }

          return RefreshIndicator(
            onRefresh: () async =>
                ref.invalidate(purchaseDetailProvider(widget.purchaseId)),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              purchase.referenceNumber,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            Chip(label: Text(purchase.status.toUpperCase())),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text('Supplier: ${purchase.supplierName ?? 'Guest Supplier'}'),
                        Text(
                          'Date: ${Formatters.dateTime(purchase.purchaseDate)}',
                          style: TextStyle(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (purchase.cancellationReason != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Cancelled: ${purchase.cancellationReason}',
                            style: const TextStyle(color: AppTheme.errorRed),
                          ),
                        ],
                        const Divider(height: 24),
                        _Row('Subtotal', Formatters.money(purchase.subtotal, currency: purchase.currency)),
                        _Row('Discount', Formatters.money(purchase.discountAmount, currency: purchase.currency)),
                        _Row('Tax', Formatters.money(purchase.taxAmount, currency: purchase.currency)),
                        const Divider(),
                        _Row(
                          'Grand Total',
                          Formatters.money(
                            purchase.grandTotal,
                            currency: purchase.currency,
                          ),
                          bold: true,
                        ),
                        _Row(
                          'Paid',
                          Formatters.money(
                            purchase.amountPaid,
                            currency: purchase.currency,
                          ),
                        ),
                        _Row(
                          'Payable Balance',
                          Formatters.money(
                            purchase.outstandingAmount,
                            currency: purchase.currency,
                          ),
                          bold: purchase.outstandingAmount > Decimal.zero,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    if (purchase.status == 'draft' && canWrite)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: _busyAction
                            ? null
                            : () => _advanceStatus(purchase, 'ordered'),
                        icon: const Icon(Icons.local_shipping_outlined),
                        label: const Text('Mark Ordered'),
                      ),
                    if ((purchase.status == 'draft' ||
                            purchase.status == 'ordered') &&
                        canWrite)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: _busyAction
                            ? null
                            : () => _advanceStatus(purchase, 'received'),
                        icon: const Icon(Icons.inventory_rounded),
                        label: const Text('Mark Received (+Stock)'),
                      ),
                    if (purchase.status != 'draft' &&
                        purchase.status != 'cancelled' &&
                        purchase.outstandingAmount > Decimal.zero &&
                        canPay)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: _busyAction
                            ? null
                            : () => _recordPayment(purchase),
                        icon: const Icon(Icons.payments_outlined),
                        label: const Text('Record Payment'),
                      ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                      ),
                      onPressed: () async {
                        final biz = ref.read(activeBusinessProvider);
                        final bytes = await PdfExportService.buildPurchasePdf(
                          purchase: purchase,
                          business: biz,
                        );
                        await PdfExportService.sharePdf(
                          bytes,
                          'Purchase_${purchase.referenceNumber}.pdf',
                        );
                      },
                      icon: const Icon(Icons.picture_as_pdf_outlined),
                      label: const Text('Share PDF'),
                    ),
                    if (purchase.status != 'cancelled' && canCancel)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                          foregroundColor: AppTheme.errorRed,
                        ),
                        onPressed: _busyAction
                            ? null
                            : () => _cancelPurchase(purchase),
                        icon: const Icon(Icons.cancel_outlined),
                        label: const Text('Cancel Purchase'),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  'Line Items (${purchase.items.length})',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                ...purchase.items.map(
                  (item) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      title: Text(item.productNameSnapshot),
                      subtitle: Text(
                        '${Formatters.quantity(item.quantity, item.unitSnapshot)} × ${Formatters.money(item.unitCost, currency: purchase.currency)}',
                      ),
                      trailing: Text(
                        Formatters.money(
                          item.lineTotal,
                          currency: purchase.currency,
                        ),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Payments (${purchase.payments.length})',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                if (purchase.payments.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('No supplier payments recorded yet.'),
                    ),
                  )
                else
                  ...purchase.payments.map(
                    (p) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: Icon(
                          p.status == 'reversed'
                              ? Icons.undo_rounded
                              : Icons.check_circle_outline_rounded,
                          color: p.status == 'reversed'
                              ? AppTheme.errorRed
                              : AppTheme.successGreen,
                        ),
                        title: Text(
                          Formatters.money(
                            p.amount,
                            currency: purchase.currency,
                          ),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            decoration: p.status == 'reversed'
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                        subtitle: Text(
                          '${p.paymentMethod} • ${Formatters.dateTime(p.paymentDate)}'
                          '${p.referenceNumber != null ? ' • Ref: ${p.referenceNumber}' : ''}',
                        ),
                        trailing: Text(p.status.toUpperCase()),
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
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value, {this.bold = false});

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = bold
        ? const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)
        : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: style),
          Text(value, style: style),
        ],
      ),
    );
  }
}
