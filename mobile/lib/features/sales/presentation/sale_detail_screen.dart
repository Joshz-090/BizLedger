import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/services/pdf_export_service.dart';
import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/debt_reminder_sheet.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/customers/presentation/customer_controller.dart';
import 'package:bizledger/features/sales/domain/sale_model.dart';
import 'package:bizledger/features/sales/presentation/sale_controller.dart';

class SaleDetailScreen extends ConsumerStatefulWidget {
  const SaleDetailScreen({super.key, required this.saleId});

  final String saleId;

  @override
  ConsumerState<SaleDetailScreen> createState() => _SaleDetailScreenState();
}

class _SaleDetailScreenState extends ConsumerState<SaleDetailScreen> {
  bool _busyAction = false;

  Future<void> _recordPayment(SaleModel sale) async {
    if (_busyAction) return;
    final amountCtrl = TextEditingController(
      text: sale.outstandingAmount.toStringAsFixed(2),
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
                  'Record Sale Payment',
                  style: Theme.of(ctx)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  'Outstanding: ${Formatters.money(sale.outstandingAmount, currency: sale.currency)}',
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: amountCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Payment Amount (${sale.currency})',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: method,
                  decoration: const InputDecoration(labelText: 'Method'),
                  items: const [
                    DropdownMenuItem(value: 'cash', child: Text('Cash')),
                    DropdownMenuItem(
                      value: 'mobile_money',
                      child: Text('Mobile Money'),
                    ),
                    DropdownMenuItem(
                      value: 'bank_transfer',
                      child: Text('Bank Transfer'),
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
                    if (parsed > sale.outstandingAmount) {
                      setModalState(
                        () => modalError =
                            'Payment amount cannot exceed outstanding balance.',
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
        await ref.read(salesProvider.notifier).recordPayment(
              sale.id,
              SalePaymentInput(
                amount: amt,
                paymentMethod: method,
                referenceNumber: refCtrl.text,
                notes: notesCtrl.text,
                idempotencyKey: idempKey,
              ),
              customerId: sale.customerId,
            );
        if (mounted) {
          showAppSnackBar(context, 'Payment recorded');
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

  Future<void> _completeDraft(SaleModel sale) async {
    if (_busyAction) return;
    setState(() => _busyAction = true);
    try {
      await ref.read(salesProvider.notifier).completeSale(sale.id);
      if (mounted) {
        showAppSnackBar(context, 'Sale completed & stock deducted');
      }
    } catch (exc) {
      if (mounted) {
        showAppSnackBar(context, exc.toString(), isError: true);
      }
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _cancelSale(SaleModel sale) async {
    if (_busyAction) return;
    final reasonCtrl = TextEditingController();
    String? dialogError;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Cancel ${sale.invoiceNumber}?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                sale.status == 'completed'
                    ? 'Cancelling this completed sale will restore product stock and mark posted payments reversed.'
                    : 'Cancel this draft sale?',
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
              child: const Text('Keep Sale'),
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
            .read(salesProvider.notifier)
            .cancelSale(sale.id, reasonCtrl.text.trim());
        if (mounted) {
          showAppSnackBar(context, 'Sale cancelled');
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
    final detailAsync = ref.watch(saleDetailProvider(widget.saleId));
    final canWrite = activeBiz?.hasPermission('sale:write') ?? false;
    final canPay = activeBiz?.hasPermission('sale:payment') ?? false;
    final canCancel = activeBiz?.hasPermission('sale:cancel') ?? false;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sale Details'),
        actions: [
          IconButton(
            tooltip: 'View Invoice',
            icon: const Icon(Icons.receipt_outlined),
            onPressed: () => context.push('/sales/${widget.saleId}/invoice'),
          ),
        ],
      ),
      body: detailAsync.when(
        loading: () => const LoadingView(),
        error: (err, _) => ErrorStateView(
          message: err.toString(),
          onRetry: () => ref.invalidate(saleDetailProvider(widget.saleId)),
        ),
        data: (sale) {
          if (sale == null) {
            return const ErrorStateView(message: 'Sale not found');
          }

          return RefreshIndicator(
            onRefresh: () async =>
                ref.invalidate(saleDetailProvider(widget.saleId)),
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
                              sale.invoiceNumber,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            Chip(label: Text(sale.status.toUpperCase())),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Customer: ${sale.customerName ?? 'Guest (Walk-in)'}',
                        ),
                        Text(
                          'Date: ${Formatters.dateTime(sale.saleDate)}',
                          style: TextStyle(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (sale.cancellationReason != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Cancelled: ${sale.cancellationReason}',
                            style: const TextStyle(color: AppTheme.errorRed),
                          ),
                        ],
                        const Divider(height: 24),
                        _Row('Subtotal', Formatters.money(sale.subtotal, currency: sale.currency)),
                        _Row('Discount', Formatters.money(sale.discountAmount, currency: sale.currency)),
                        _Row('Tax', Formatters.money(sale.taxAmount, currency: sale.currency)),
                        const Divider(),
                        _Row(
                          'Grand Total',
                          Formatters.money(sale.grandTotal, currency: sale.currency),
                          bold: true,
                        ),
                        _Row(
                          'Amount Paid',
                          Formatters.money(sale.amountPaid, currency: sale.currency),
                        ),
                        _Row(
                          'Outstanding',
                          Formatters.money(
                            sale.outstandingAmount,
                            currency: sale.currency,
                          ),
                          bold: sale.outstandingAmount > Decimal.zero,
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
                    if (sale.status == 'draft' && canWrite)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed:
                            _busyAction ? null : () => _completeDraft(sale),
                        icon: const Icon(Icons.check_rounded),
                        label: const Text('Complete Sale'),
                      ),
                    if (sale.status == 'completed' &&
                        sale.outstandingAmount > Decimal.zero &&
                        canPay)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed:
                            _busyAction ? null : () => _recordPayment(sale),
                        icon: const Icon(Icons.payments_outlined),
                        label: const Text('Record Payment'),
                      ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                      ),
                      onPressed: () =>
                          context.push('/sales/${sale.id}/invoice'),
                      icon: const Icon(Icons.receipt_long_outlined),
                      label: const Text('Invoice View'),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                      ),
                      onPressed: () async {
                        final biz = ref.read(activeBusinessProvider);
                        final bytes =
                            await PdfExportService.buildSaleInvoicePdf(
                          sale: sale,
                          business: biz,
                        );
                        await PdfExportService.sharePdf(
                          bytes,
                          'Invoice_${sale.invoiceNumber}.pdf',
                        );
                      },
                      icon: const Icon(Icons.picture_as_pdf_outlined),
                      label: const Text('Share PDF'),
                    ),
                    if (sale.status == 'completed' &&
                        sale.outstandingAmount > Decimal.zero &&
                        sale.customerId != null)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: () async {
                          final biz = ref.read(activeBusinessProvider);
                          final cust = await ref.read(
                            customerDetailProvider(sale.customerId!).future,
                          );
                          if (!context.mounted) return;
                          await showDebtReminderSheet(
                            context,
                            customerName:
                                cust?.name ?? sale.customerName ?? 'Customer',
                            customerPhone: cust?.phone,
                            amountOwed: sale.outstandingAmount,
                            currency: sale.currency,
                            businessName: biz?.name ?? 'BizLedger',
                            businessPhone: biz?.phone,
                            invoiceNumber: sale.invoiceNumber,
                          );
                        },
                        icon: const Icon(Icons.notifications_active_outlined),
                        label: const Text('Send Reminder'),
                      ),
                    if (sale.status != 'cancelled' && canCancel)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                          foregroundColor: AppTheme.errorRed,
                        ),
                        onPressed: _busyAction ? null : () => _cancelSale(sale),
                        icon: const Icon(Icons.cancel_outlined),
                        label: const Text('Cancel Sale'),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  'Line Items (${sale.items.length})',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                ...sale.items.map(
                  (item) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      title: Text(item.productNameSnapshot),
                      subtitle: Text(
                        '${Formatters.quantity(item.quantity, item.unitSnapshot)} × ${Formatters.money(item.unitPrice, currency: sale.currency)}'
                        '${item.discountAmount > Decimal.zero ? ' (-${Formatters.money(item.discountAmount, currency: sale.currency)})' : ''}',
                      ),
                      trailing: Text(
                        Formatters.money(
                          item.lineTotal,
                          currency: sale.currency,
                        ),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Payments (${sale.payments.length})',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                if (sale.payments.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('No payments recorded yet.'),
                    ),
                  )
                else
                  ...sale.payments.map(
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
                          Formatters.money(p.amount, currency: sale.currency),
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
