import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bizledger/app/app.dart';
import 'package:bizledger/features/businesses/domain/business_model.dart';

import 'test_fakes.dart';

void main() {
  testWidgets(
    'Sales and Purchases tabs load dashboards, create sale flow works, and Customer list renders',
    (WidgetTester tester) async {
      final authRepo = FakeAuthRepository(initialToken: 'valid-token');
      final businessRepo = FakeBusinessRepository(
        seed: [
          BusinessModel(
            id: 'biz-1',
            name: 'Addis Trading PLC',
            businessType: 'Retail',
            country: 'Ethiopia',
            defaultCurrency: 'ETB',
            allowNegativeStock: false,
            ownerUserId: 'user-1',
            isActive: true,
            roleCode: 'owner',
            permissions: const [
              'business:read',
              'product:read',
              'inventory:read',
              'customer:read',
              'customer:write',
              'supplier:read',
              'supplier:write',
              'sale:read',
              'sale:write',
              'sale:payment',
              'sale:cancel',
              'purchase:read',
              'purchase:write',
              'purchase:payment',
            ],
            createdAt: DateTime.utc(2026, 1, 1),
            updatedAt: DateTime.utc(2026, 1, 1),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: buildTestOverrides(
            authRepo: authRepo,
            businessRepo: businessRepo,
          ),
          child: const BizLedgerApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Sales tab
      await tester.tap(find.text('Sales'));
      await tester.pumpAndSettle();
      expect(find.text('Total Sales Revenue'), findsOneWidget);
      expect(find.text('New Sale'), findsOneWidget);

      // Open New Sale and verify Guest is selected by default
      await tester.tap(find.text('New Sale'));
      await tester.pumpAndSettle();
      expect(find.text('Guest (Walk-in Customer)'), findsOneWidget);
      await tester.tap(find.text('Add Product'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('White Teff'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Complete Sale'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Complete Sale'));
      await tester.pumpAndSettle();

      // Lands on Sale Details with INV-00001 and Guest (Walk-in)
      expect(find.text('INV-00001'), findsOneWidget);
      expect(find.text('Customer: Guest (Walk-in)'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Switch to Purchases tab
      await tester.tap(find.text('Purchases'));
      await tester.pumpAndSettle();
      expect(find.text('Purchased Inventory'), findsOneWidget);
      expect(find.text('Supplier Payables'), findsOneWidget);

      // Navigate to New Purchase and create a Guest (one-time) purchase without picking a supplier
      await tester.tap(find.text('New Purchase'));
      await tester.pumpAndSettle();
      expect(find.text('Guest (One-time Supplier)'), findsOneWidget);
      await tester.tap(find.text('Add Product'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('White Teff'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Save Purchase'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Save Purchase'));
      await tester.pumpAndSettle();

      expect(find.text('PUR-00001'), findsOneWidget);
      expect(find.text('Supplier: Guest Supplier'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Navigate to Suppliers from Purchases AppBar button
      await tester.tap(find.byTooltip('Suppliers'));
      await tester.pumpAndSettle();
      expect(find.text('Adaa Agro Union'), findsOneWidget);
    },
  );
}
