import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bizledger/app/app.dart';
import 'package:bizledger/features/businesses/domain/business_model.dart';

import 'test_fakes.dart';

void main() {
  testWidgets(
    'Unauthenticated user routes to Welcome, validates Login form, and signs in to Dashboard',
    (WidgetTester tester) async {
      final authRepo = FakeAuthRepository(initialToken: null);
      final businessRepo = FakeBusinessRepository(
        seed: [
          BusinessModel(
            id: 'biz-1',
            name: 'Addis Spice Mart',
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
              'product:write',
              'inventory:read',
              'inventory:adjust',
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

      // Lands on Welcome screen
      expect(find.text('Create Account'), findsOneWidget);
      expect(find.text('Sign In'), findsOneWidget);

      // Navigate to Login
      await tester.ensureVisible(find.text('Sign In'));
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();
      expect(find.text('Welcome back'), findsOneWidget);

      // Submit empty form -> validation errors appear
      await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
      await tester.pump();
      expect(find.text('Email is required'), findsOneWidget);
      expect(find.text('Password is required'), findsOneWidget);

      // Enter valid credentials & sign in
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email Address'),
        'abebe@bizledger.et',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'),
        'StrongPass123',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
      await tester.pumpAndSettle();

      // Auto-selects the single business and opens Dashboard with real metrics
      expect(find.text('Addis Spice Mart'), findsOneWidget);
      expect(find.text('Active Products'), findsOneWidget);
      expect(find.text('Low-Stock Items'), findsOneWidget);
    },
  );

  testWidgets('Registration form validates mismatched passwords', (
    WidgetTester tester,
  ) async {
    final authRepo = FakeAuthRepository(initialToken: null);
    final businessRepo = FakeBusinessRepository();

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

    await tester.ensureVisible(find.text('Create Account'));
    await tester.tap(find.text('Create Account'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Full Name'),
      'Mekdes Hailu',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email Address'),
      'mekdes@bizledger.et',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'Password123',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Confirm Password'),
      'Different123',
    );

    await tester.ensureVisible(
      find.widgetWithText(FilledButton, 'Create Account'),
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Create Account'));
    await tester.pump();

    expect(find.text('Passwords do not match'), findsOneWidget);
  });
}
