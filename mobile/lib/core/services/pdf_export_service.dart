import 'dart:io';
import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/features/analytics/domain/analytics_model.dart';
import 'package:bizledger/features/businesses/domain/business_model.dart';
import 'package:bizledger/features/purchases/domain/purchase_model.dart';
import 'package:bizledger/features/sales/domain/sale_model.dart';

/// Generates branded PDF invoices/receipts, P&L statements, and CSV exports.
class PdfExportService {
  static const PdfColor _primaryColor = PdfColor.fromInt(0xFF0F766E);
  static const PdfColor _mutedColor = PdfColor.fromInt(0xFF64748B);
  static const PdfColor _borderColor = PdfColor.fromInt(0xFFE2E8F0);
  static const PdfColor _bgSoft = PdfColor.fromInt(0xFFF8FAFC);

  static Future<Uint8List> buildSaleInvoicePdf({
    required SaleModel sale,
    BusinessModel? business,
  }) async {
    final doc = pw.Document();
    final bizName = business?.name ?? 'BizLedger Business';
    final bizMeta = [
      if (business?.city != null && business!.city!.isNotEmpty) business.city!,
      if (business?.phone != null && business!.phone!.isNotEmpty)
        business.phone!,
      if (business?.email != null && business!.email!.isNotEmpty)
        business.email!,
    ].join('  |  ');

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (ctx) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      bizName,
                      style: pw.TextStyle(
                        fontSize: 20,
                        fontWeight: pw.FontWeight.bold,
                        color: _primaryColor,
                      ),
                    ),
                    if (bizMeta.isNotEmpty) ...[
                      pw.SizedBox(height: 4),
                      pw.Text(
                        bizMeta,
                        style: const pw.TextStyle(
                          fontSize: 10,
                          color: _mutedColor,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: pw.BoxDecoration(
                  color: _bgSoft,
                  borderRadius: pw.BorderRadius.circular(6),
                  border: pw.Border.all(color: _borderColor),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'SALES RECEIPT / INVOICE',
                      style: pw.TextStyle(
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                        color: _mutedColor,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      sale.invoiceNumber,
                      style: pw.TextStyle(
                        fontSize: 15,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Divider(color: _borderColor),
          pw.SizedBox(height: 10),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'BILL TO',
                    style: pw.TextStyle(
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                      color: _mutedColor,
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    sale.customerName ?? 'Guest (Walk-in Customer)',
                    style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'Date: ${Formatters.dateDual(sale.saleDate)}',
                    style: const pw.TextStyle(fontSize: 10),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    'Status: ${sale.status.toUpperCase()}  |  ${sale.paymentStatus.toUpperCase()}',
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                      color: _primaryColor,
                    ),
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 18),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 10,
              color: PdfColors.white,
            ),
            headerDecoration: const pw.BoxDecoration(color: _primaryColor),
            cellStyle: const pw.TextStyle(fontSize: 10),
            cellPadding: const pw.EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 6,
            ),
            border: pw.TableBorder.all(color: _borderColor, width: 0.5),
            headers: const ['Item', 'SKU', 'Qty', 'Unit Price', 'Total'],
            columnWidths: {
              0: const pw.FlexColumnWidth(3),
              1: const pw.FlexColumnWidth(1.4),
              2: const pw.FlexColumnWidth(1.3),
              3: const pw.FlexColumnWidth(1.6),
              4: const pw.FlexColumnWidth(1.7),
            },
            data: [
              for (final it in sale.items)
                [
                  it.productNameSnapshot,
                  it.skuSnapshot,
                  Formatters.quantity(it.quantity, it.unitSnapshot),
                  Formatters.money(it.unitPrice, currency: sale.currency),
                  Formatters.money(it.lineTotal, currency: sale.currency),
                ],
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Container(
              width: 240,
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: _bgSoft,
                borderRadius: pw.BorderRadius.circular(6),
                border: pw.Border.all(color: _borderColor),
              ),
              child: pw.Column(
                children: [
                  _pdfSummaryRow(
                    'Subtotal',
                    Formatters.money(sale.subtotal, currency: sale.currency),
                  ),
                  if (sale.discountAmount > Decimal.zero)
                    _pdfSummaryRow(
                      'Discount',
                      '-${Formatters.money(sale.discountAmount, currency: sale.currency)}',
                    ),
                  if (sale.taxAmount > Decimal.zero)
                    _pdfSummaryRow(
                      'Tax',
                      Formatters.money(sale.taxAmount, currency: sale.currency),
                    ),
                  pw.Divider(color: _borderColor),
                  _pdfSummaryRow(
                    'Grand Total',
                    Formatters.money(sale.grandTotal, currency: sale.currency),
                    bold: true,
                  ),
                  _pdfSummaryRow(
                    'Amount Paid',
                    Formatters.money(sale.amountPaid, currency: sale.currency),
                  ),
                  _pdfSummaryRow(
                    'Balance Due',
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
          if (sale.notes != null && sale.notes!.trim().isNotEmpty) ...[
            pw.SizedBox(height: 14),
            pw.Text(
              'Notes: ${sale.notes}',
              style: const pw.TextStyle(fontSize: 10, color: _mutedColor),
            ),
          ],
          pw.SizedBox(height: 24),
          pw.Center(
            child: pw.Text(
              'Thank you for your business! | Powered by BizLedger',
              style: const pw.TextStyle(fontSize: 9, color: _mutedColor),
            ),
          ),
        ],
      ),
    );
    return doc.save();
  }

  static Future<Uint8List> buildPurchasePdf({
    required PurchaseModel purchase,
    BusinessModel? business,
  }) async {
    final doc = pw.Document();
    final bizName = business?.name ?? 'BizLedger Business';

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (ctx) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                bizName,
                style: pw.TextStyle(
                  fontSize: 18,
                  fontWeight: pw.FontWeight.bold,
                  color: _primaryColor,
                ),
              ),
              pw.Text(
                'PURCHASE ${purchase.referenceNumber}',
                style: pw.TextStyle(
                  fontSize: 14,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 10),
          pw.Text(
            'Supplier: ${purchase.supplierName ?? 'Guest (One-time Supplier)'}',
            style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
          ),
          pw.Text(
            'Date: ${Formatters.dateDual(purchase.purchaseDate)}  |  Status: ${purchase.status.toUpperCase()}',
            style: const pw.TextStyle(fontSize: 10, color: _mutedColor),
          ),
          pw.SizedBox(height: 14),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 10,
              color: PdfColors.white,
            ),
            headerDecoration: const pw.BoxDecoration(color: _primaryColor),
            cellStyle: const pw.TextStyle(fontSize: 10),
            headers: const ['Product', 'Qty', 'Unit Cost', 'Total'],
            data: [
              for (final it in purchase.items)
                [
                  it.productNameSnapshot,
                  Formatters.quantity(it.quantity, it.unitSnapshot),
                  Formatters.money(it.unitCost, currency: purchase.currency),
                  Formatters.money(it.lineTotal, currency: purchase.currency),
                ],
            ],
          ),
          pw.SizedBox(height: 14),
          _pdfSummaryRow(
            'Grand Total',
            Formatters.money(purchase.grandTotal, currency: purchase.currency),
            bold: true,
          ),
          _pdfSummaryRow(
            'Paid',
            Formatters.money(purchase.amountPaid, currency: purchase.currency),
          ),
          _pdfSummaryRow(
            'Outstanding Payable',
            Formatters.money(
              purchase.outstandingAmount,
              currency: purchase.currency,
            ),
            bold: true,
          ),
        ],
      ),
    );
    return doc.save();
  }

  static Future<Uint8List> buildProfitAndLossPdf({
    required ProfitAndLossModel pnl,
    BusinessModel? business,
  }) async {
    final doc = pw.Document();
    final bizName = business?.name ?? 'BizLedger Business';

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (ctx) => [
          pw.Text(
            '$bizName — Profit & Loss Statement',
            style: pw.TextStyle(
              fontSize: 18,
              fontWeight: pw.FontWeight.bold,
              color: _primaryColor,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            'Period: ${Formatters.dateDual(pnl.window.startDate)} to ${Formatters.dateDual(pnl.window.endDate)} (${pnl.currency})',
            style: const pw.TextStyle(fontSize: 10, color: _mutedColor),
          ),
          pw.SizedBox(height: 16),
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: _borderColor),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Column(
              children: [
                _pdfSummaryRow(
                  'Gross Sales',
                  Formatters.money(pnl.grossSales, currency: pnl.currency),
                ),
                _pdfSummaryRow(
                  'Discounts',
                  Formatters.money(pnl.discounts, currency: pnl.currency),
                ),
                _pdfSummaryRow(
                  'Sales Tax Excluded',
                  Formatters.money(pnl.salesTaxExcluded, currency: pnl.currency),
                ),
                pw.Divider(color: _borderColor),
                _pdfSummaryRow(
                  'Net Sales Revenue',
                  Formatters.money(pnl.netSalesRevenue, currency: pnl.currency),
                  bold: true,
                ),
                _pdfSummaryRow(
                  'Cost of Goods Sold (WAC)',
                  Formatters.money(pnl.costOfGoodsSold, currency: pnl.currency),
                ),
                _pdfSummaryRow(
                  'Gross Profit',
                  Formatters.money(pnl.grossProfit, currency: pnl.currency),
                  bold: true,
                ),
                _pdfSummaryRow(
                  'Operating Expenses',
                  Formatters.money(
                    pnl.operatingExpensesTotal,
                    currency: pnl.currency,
                  ),
                ),
                _pdfSummaryRow(
                  'Other Income',
                  Formatters.money(pnl.otherIncome, currency: pnl.currency),
                ),
                pw.Divider(color: _borderColor),
                _pdfSummaryRow(
                  'Net Profit',
                  Formatters.money(pnl.netProfit, currency: pnl.currency),
                  bold: true,
                ),
              ],
            ),
          ),
          if (pnl.operatingExpensesByCategory.isNotEmpty) ...[
            pw.SizedBox(height: 18),
            pw.Text(
              'Expenses by Category',
              style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 8),
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                fontSize: 10,
                color: PdfColors.white,
              ),
              headerDecoration: const pw.BoxDecoration(color: _primaryColor),
              cellStyle: const pw.TextStyle(fontSize: 10),
              headers: const ['Category', 'Amount', 'Share'],
              data: [
                for (final row in pnl.operatingExpensesByCategory)
                  [
                    row.name,
                    Formatters.money(row.amount, currency: pnl.currency),
                    '${Formatters.decimalPlain(row.percentage, maxDecimals: 1)}%',
                  ],
              ],
            ),
          ],
        ],
      ),
    );
    return doc.save();
  }

  static pw.Widget _pdfSummaryRow(
    String label,
    String value, {
    bool bold = false,
  }) {
    final style = pw.TextStyle(
      fontSize: bold ? 11 : 10,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    );
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: style),
          pw.Text(value, style: style),
        ],
      ),
    );
  }

  static Future<void> sharePdf(Uint8List bytes, String filename) async {
    await Printing.sharePdf(bytes: bytes, filename: filename);
  }

  static Future<void> printPdf(Uint8List bytes, String jobName) async {
    await Printing.layoutPdf(onLayout: (_) async => bytes, name: jobName);
  }

  static Future<void> shareCsv({
    required String filename,
    required String csvContent,
    String? subject,
  }) async {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, filename));
    await file.writeAsString(csvContent, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'text/csv')],
        subject: subject ?? filename,
      ),
    );
  }

  static String buildDashboardCsv(
    DashboardAnalyticsModel dash, {
    BusinessModel? business,
  }) {
    final buf = StringBuffer();
    buf.writeln('Metric,Value,Currency');
    buf.writeln('Business,"${(business?.name ?? 'BizLedger').replaceAll('"', '""')}",${dash.currency}');
    buf.writeln('Start Date,${dash.window.startDate.toIso8601String().split('T').first},');
    buf.writeln('End Date,${dash.window.endDate.toIso8601String().split('T').first},');
    buf.writeln('Gross Sales,${dash.totalSalesGross},${dash.currency}');
    buf.writeln('Net Sales Revenue,${dash.totalRevenueNet},${dash.currency}');
    buf.writeln('Cost of Goods Sold,${dash.totalCogs},${dash.currency}');
    buf.writeln('Gross Profit,${dash.grossProfit},${dash.currency}');
    buf.writeln('Other Income,${dash.otherIncome},${dash.currency}');
    buf.writeln('Operating Expenses,${dash.totalExpenses},${dash.currency}');
    buf.writeln('Net Profit,${dash.netProfit},${dash.currency}');
    buf.writeln('Cash Balance,${dash.cashBalance},${dash.currency}');
    buf.writeln('Bank Balance,${dash.bankBalance},${dash.currency}');
    buf.writeln('Mobile Money Balance,${dash.mobileMoneyBalance},${dash.currency}');
    buf.writeln('Customer Receivables,${dash.customerReceivables},${dash.currency}');
    buf.writeln('Supplier Payables,${dash.supplierPayables},${dash.currency}');
    buf.writeln('Inventory Valuation (WAC),${dash.inventoryValueWac},${dash.currency}');
    return buf.toString();
  }

  static String buildPnlCsv(ProfitAndLossModel pnl) {
    final buf = StringBuffer();
    buf.writeln('Line Item,Amount,Currency');
    buf.writeln('Gross Sales,${pnl.grossSales},${pnl.currency}');
    buf.writeln('Discounts,${pnl.discounts},${pnl.currency}');
    buf.writeln('Sales Tax Excluded,${pnl.salesTaxExcluded},${pnl.currency}');
    buf.writeln('Net Sales Revenue,${pnl.netSalesRevenue},${pnl.currency}');
    buf.writeln('Cost of Goods Sold (WAC),${pnl.costOfGoodsSold},${pnl.currency}');
    buf.writeln('Gross Profit,${pnl.grossProfit},${pnl.currency}');
    buf.writeln('Operating Expenses,${pnl.operatingExpensesTotal},${pnl.currency}');
    buf.writeln('Operating Profit,${pnl.operatingProfit},${pnl.currency}');
    buf.writeln('Other Income,${pnl.otherIncome},${pnl.currency}');
    buf.writeln('Net Profit,${pnl.netProfit},${pnl.currency}');
    if (pnl.operatingExpensesByCategory.isNotEmpty) {
      buf.writeln('');
      buf.writeln('Expense Category,Amount,Share (%)');
      for (final row in pnl.operatingExpensesByCategory) {
        buf.writeln('"${row.name.replaceAll('"', '""')}",${row.amount},${row.percentage}');
      }
    }
    return buf.toString();
  }
}
