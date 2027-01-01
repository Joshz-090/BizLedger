import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bizledger/core/services/pdf_export_service.dart';
import 'package:bizledger/core/utils/ethiopian_calendar.dart';
import 'package:bizledger/core/widgets/biz_charts.dart';
import 'package:bizledger/features/authentication/data/auth_repository.dart';
import 'package:bizledger/features/businesses/data/business_repository.dart';
import 'package:bizledger/features/businesses/domain/business_model.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/finance/data/finance_repository.dart';
import 'package:bizledger/features/finance/presentation/cash_closing_screen.dart';
import 'package:bizledger/features/sales/domain/sale_model.dart';

import 'test_fakes.dart';

void main() {
  test('EthiopianDate converts Gregorian dates accurately including leap Pagume 6', () {
    final meskerem1 = EthiopianDate.fromGregorian(DateTime(2026, 9, 11));
    expect(meskerem1.year, 2019);
    expect(meskerem1.month, 1);
    expect(meskerem1.day, 1);
    expect(meskerem1.format(), 'Meskerem 1, 2019 E.C.');
    expect(meskerem1.format(amharic: true), 'መስከረም 1, 2019 ዓ.ም');

    final tahsas23 = EthiopianDate.fromGregorian(DateTime(2027, 1, 1));
    expect(tahsas23.year, 2019);
    expect(tahsas23.month, 4);
    expect(tahsas23.day, 23);

    final pagume6 = EthiopianDate.fromGregorian(DateTime(2027, 9, 11));
    expect(pagume6.year, 2019);
    expect(pagume6.month, 13);
    expect(pagume6.day, 6);
  });

  test('PdfExportService generates valid non-empty PDF invoice bytes', () async {
    final sale = SaleModel(
      id: 'sale-pdf-1',
      businessId: 'biz-1',
      invoiceNumber: 'INV-00099',
      customerName: 'Selam Cafe PLC',
      saleDate: DateTime.utc(2027, 1, 1),
      status: 'completed',
      currency: 'ETB',
      subtotal: Decimal.parse('500.00'),
      discountAmount: Decimal.zero,
      taxRate: Decimal.zero,
      taxAmount: Decimal.zero,
      grandTotal: Decimal.parse('500.00'),
      amountPaid: Decimal.parse('300.00'),
      outstandingAmount: Decimal.parse('200.00'),
      paymentStatus: 'partial',
      createdByUserId: 'user-1',
      items: [
        SaleItemModel(
          id: 'item-1',
          productId: 'prod-1',
          productNameSnapshot: 'White Teff',
          skuSnapshot: 'TEFF-1',
          unitSnapshot: 'kg',
          quantity: Decimal.parse('5'),
          unitPrice: Decimal.parse('100.00'),
          discountAmount: Decimal.zero,
          taxRate: Decimal.zero,
          taxAmount: Decimal.zero,
          lineSubtotal: Decimal.parse('500.00'),
          lineTotal: Decimal.parse('500.00'),
        ),
      ],
      createdAt: DateTime.utc(2027, 1, 1),
      updatedAt: DateTime.utc(2027, 1, 1),
    );

    final bytes = await PdfExportService.buildSaleInvoicePdf(sale: sale);
    expect(bytes.length, greaterThan(500));
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });

  testWidgets('DonutBreakdownChart renders segments and legend', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DonutBreakdownChart(
            currency: 'ETB',
            segments: [
              DonutSegment(
                label: 'Cash',
                value: Decimal.parse('1200'),
                color: Colors.green,
              ),
              DonutSegment(
                label: 'Telebirr',
                value: Decimal.parse('800'),
                color: Colors.teal,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cash'), findsOneWidget);
    expect(find.text('Telebirr'), findsOneWidget);
    expect(find.text('ETB 2,000.00'), findsOneWidget);
  });

  testWidgets('CashClosingScreen calculates expected drawer and records closing', (
    tester,
  ) async {
    final fakeAuth = FakeAuthRepository();
    final fakeBiz = FakeBusinessRepository();
    final fakeFin = FakeFinanceRepository();
    final biz = BusinessModel(
      id: 'biz-1',
      name: 'Merkato Trade PLC',
      businessType: 'Wholesale',
      country: 'Ethiopia',
      defaultCurrency: 'ETB',
      timezone: 'Africa/Addis_Ababa',
      ownerUserId: 'user-1',
      isActive: true,
      allowNegativeStock: false,
      roleCode: 'owner',
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
      permissions: const [
        'business:read',
        'finance:read',
        'finance:manage',
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(fakeAuth),
          businessRepositoryProvider.overrideWithValue(fakeBiz),
          financeRepositoryProvider.overrideWithValue(fakeFin),
          activeBusinessProvider.overrideWithValue(biz),
        ],
        child: const MaterialApp(
          home: CashClosingScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Close Daily Register'), findsOneWidget);
    expect(find.text('Expected Book Balance'), findsOneWidget);
    expect(find.text('ETB 1,300.00'), findsWidgets);

    await tester.scrollUntilVisible(
      find.text('Close Register & Save'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Close Register & Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close Register & Save'));
    await tester.pumpAndSettle();

    expect(fakeFin.cashClosings.length, 1);
    await tester.scrollUntilVisible(
      find.text('CLS-1 • Cash Drawer'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('CLS-1 • Cash Drawer'), findsOneWidget);
  });
}
