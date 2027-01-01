import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bizledger/app/app.dart';
import 'package:bizledger/features/businesses/domain/business_model.dart';

import 'test_fakes.dart';

void main() {
  testWidgets(
    'Product list, product creation with opening stock, and stock adjustment work end-to-end',
    (WidgetTester tester) async {
      final authRepo = FakeAuthRepository(initialToken: 'valid-token');
      final businessRepo = FakeBusinessRepository(
        seed: [
          BusinessModel(
            id: 'biz-1',
            name: 'Merkato Provisions',
            businessType: 'Grocery',
            country: 'Ethiopia',
            defaultCurrency: 'ETB',
            allowNegativeStock: false,
            ownerUserId: 'user-1',
            isActive: true,
            roleCode: 'owner',
            permissions: const [
              'business:read',
              'business:update',
              'category:read',
              'category:write',
              'product:read',
              'product:write',
              'inventory:read',
              'inventory:adjust',
            ],
            createdAt: DateTime.utc(2026, 1, 1),
            updatedAt: DateTime.utc(2026, 1, 1),
          ),
        ],
      );
      final productRepo = FakeProductRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: buildTestOverrides(
            authRepo: authRepo,
            businessRepo: businessRepo,
            productRepo: productRepo,
          ),
          child: const BizLedgerApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Products tab
      await tester.tap(find.text('Products'));
      await tester.pumpAndSettle();

      expect(find.text('White Teff'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(Card),
          matching: find.text('Low Stock'),
        ),
        findsOneWidget,
      );
      expect(find.text('ETB 145.00'), findsOneWidget);

      // Tap Add Product FAB
      await tester.tap(find.text('Add Product'));
      await tester.pumpAndSettle();

      // Submit empty -> validation errors
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Create Product'),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Create Product'));
      await tester.pump();
      expect(find.text('Product name is required'), findsOneWidget);
      expect(find.text('SKU is required'), findsOneWidget);

      await tester.ensureVisible(
        find.widgetWithText(DropdownButtonFormField<String>, 'Unit of Measurement *'),
      );
      await tester.tap(
        find.widgetWithText(DropdownButtonFormField<String>, 'Unit of Measurement *'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Number only'), findsWidgets);
      expect(find.text('Unitless'), findsWidgets);
      await tester.tap(find.text('Piece').last);
      await tester.pumpAndSettle();

      // Verify local storage photo picker is shown instead of URL text field
      expect(find.text('Product Photo (optional)'), findsOneWidget);
      expect(find.text('Choose from Storage'), findsOneWidget);
      expect(find.text('Take Photo'), findsOneWidget);

      // Fill product form
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Product Name *'),
        'Berbere Spice',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'SKU *'),
        'SPC-101',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Purchase Cost (ETB) *'),
        '420.00',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Selling Price (ETB) *'),
        '550.00',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Minimum Stock Threshold (pcs) *'),
        '5',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Opening Stock (pcs)'),
        '20',
      );

      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Create Product'),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Create Product'));
      await tester.pumpAndSettle();

      // Lands on Product Detail screen for Berbere Spice
      expect(find.text('Berbere Spice'), findsWidgets);
      expect(find.text('20 pcs'), findsOneWidget);
      expect(find.text('ETB 550.00'), findsOneWidget);

      // Allow the floating confirmation snackbar to auto-dismiss before navigating
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Navigate to Adjust Stock from Product Detail
      await tester.tap(find.text('Adjust Stock'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Quantity (pcs) *'),
        '5',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Reason for Adjustment *'),
        'Restocked from Merkato supplier',
      );
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Record Stock Adjustment'),
      );
      await tester.tap(
        find.widgetWithText(FilledButton, 'Record Stock Adjustment'),
      );
      await tester.pumpAndSettle();

      // Confirm in the Review Stock Movement dialog
      expect(find.text('Review Stock Movement'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
      await tester.pumpAndSettle();

      // Returns to Product Detail with updated stock (20 + 5 = 25 pcs)
      expect(find.text('25 pcs'), findsOneWidget);
    },
  );

  testWidgets(
    'Switching businesses clears previous business products and dashboard state',
    (WidgetTester tester) async {
      final authRepo = FakeAuthRepository(initialToken: 'valid-token');
      final businessRepo = FakeBusinessRepository(
        seed: [
          BusinessModel(
            id: 'biz-1',
            name: 'Addis Branch',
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
            ],
            createdAt: DateTime.utc(2026, 1, 1),
            updatedAt: DateTime.utc(2026, 1, 1),
          ),
          BusinessModel(
            id: 'biz-2',
            name: 'Hawassa Branch',
            businessType: 'Wholesale',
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

      // Multiple businesses -> lands on Select Business
      await tester.tap(find.text('Addis Branch'));
      await tester.pumpAndSettle();

      // Addis Branch has White Teff in Products
      await tester.tap(find.text('Products'));
      await tester.pumpAndSettle();
      expect(find.text('White Teff'), findsOneWidget);

      // Switch to Dashboard -> Business Switcher -> Hawassa Branch
      await tester.tap(find.text('Dashboard'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Addis Branch'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hawassa Branch'));
      await tester.pumpAndSettle();

      // Hawassa Branch has 0 products and never shows Addis Branch's White Teff
      await tester.tap(find.text('Products'));
      await tester.pumpAndSettle();
      expect(find.text('White Teff'), findsNothing);
      expect(find.text('No products found'), findsOneWidget);
    },
  );
}
