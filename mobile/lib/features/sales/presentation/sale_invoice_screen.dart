import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/core/services/pdf_export_service.dart';
import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/sales/presentation/sale_controller.dart';

class SaleInvoiceScreen extends ConsumerWidget {
  const SaleInvoiceScreen({super.key, required this.saleId});

  final String saleId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final biz = ref.watch(activeBusinessProvider);
    final saleAsync = ref.watch(saleDetailProvider(saleId));
    final saleVal = saleAsync.valueOrNull;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sales Invoice'),
        actions: [
          if (saleVal != null) ...[
            IconButton(
              tooltip: 'Print Receipt',
              icon: const Icon(Icons.print_outlined),
              onPressed: () async {
                try {
                  final bytes = await PdfExportService.buildSaleInvoicePdf(
                    sale: saleVal,
                    business: biz,
                  );
                  await PdfExportService.printPdf(
                    bytes,
                    'Invoice_${saleVal.invoiceNumber}',
                  );
                } catch (e) {
                  if (context.mounted) {
                    showAppSnackBar(context, e.toString(), isError: true);
                  }
                }
              },
            ),
            IconButton(
              tooltip: 'Share PDF',
              icon: const Icon(Icons.share_outlined),
              onPressed: () async {
                try {
                  final bytes = await PdfExportService.buildSaleInvoicePdf(
                    sale: saleVal,
                    business: biz,
                  );
                  await PdfExportService.sharePdf(
                    bytes,
                    'Invoice_${saleVal.invoiceNumber}.pdf',
                  );
                } catch (e) {
                  if (context.mounted) {
                    showAppSnackBar(context, e.toString(), isError: true);
                  }
                }
              },
            ),
          ],
        ],
      ),
      body: saleAsync.when(
        loading: () => const LoadingView(),
        error: (err, _) => ErrorStateView(message: err.toString()),
        data: (sale) {
          if (sale == null) {
            return const ErrorStateView(message: 'Invoice not found');
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      biz?.name ?? 'BizLedger Business',
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    if (biz?.phone != null || biz?.city != null)
                      Text(
                        [
                          if (biz?.city != null) biz!.city!,
                          if (biz?.phone != null) biz!.phone!,
                        ].join(' • '),
                      ),
                    const Divider(height: 28),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'INVOICE',
                              style: Theme.of(context).textTheme.labelMedium,
                            ),
                            Text(
                              sale.invoiceNumber,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'Date',
                              style: Theme.of(context).textTheme.labelMedium,
                            ),
                            Text(Formatters.dateOnly(sale.saleDate)),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Bill To: ${sale.customerName ?? 'Guest (Walk-in)'}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const Divider(height: 24),
                    ...sale.items.map(
                      (it) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    it.productNameSnapshot,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    '${Formatters.quantity(it.quantity, it.unitSnapshot)} × ${Formatters.money(it.unitPrice, currency: sale.currency)}',
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              Formatters.money(
                                it.lineTotal,
                                currency: sale.currency,
                              ),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 24),
                    _InvRow('Subtotal', Formatters.money(sale.subtotal, currency: sale.currency)),
                    if (sale.discountAmount > Decimal.zero)
                      _InvRow('Discount', '-${Formatters.money(sale.discountAmount, currency: sale.currency)}'),
                    if (sale.taxAmount > Decimal.zero)
                      _InvRow('Tax', Formatters.money(sale.taxAmount, currency: sale.currency)),
                    const Divider(),
                    _InvRow(
                      'Total Due',
                      Formatters.money(sale.grandTotal, currency: sale.currency),
                      bold: true,
                    ),
                    _InvRow(
                      'Paid',
                      Formatters.money(sale.amountPaid, currency: sale.currency),
                    ),
                    _InvRow(
                      'Balance Remaining',
                      Formatters.money(
                        sale.outstandingAmount,
                        currency: sale.currency,
                      ),
                      bold: true,
                    ),
                    const SizedBox(height: 18),
                    Center(
                      child: Text(
                        'Status: ${sale.status.toUpperCase()} (${sale.paymentStatus.toUpperCase()})',
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () async {
                              try {
                                final bytes =
                                    await PdfExportService.buildSaleInvoicePdf(
                                  sale: sale,
                                  business: biz,
                                );
                                await PdfExportService.sharePdf(
                                  bytes,
                                  'Invoice_${sale.invoiceNumber}.pdf',
                                );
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
                            icon: const Icon(Icons.picture_as_pdf_outlined),
                            label: const Text('Share PDF'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              try {
                                final bytes =
                                    await PdfExportService.buildSaleInvoicePdf(
                                  sale: sale,
                                  business: biz,
                                );
                                await PdfExportService.printPdf(
                                  bytes,
                                  'Invoice_${sale.invoiceNumber}',
                                );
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
                            icon: const Icon(Icons.print_outlined),
                            label: const Text('Print'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _InvRow extends StatelessWidget {
  const _InvRow(this.label, this.value, {this.bold = false});

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = bold
        ? const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)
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
