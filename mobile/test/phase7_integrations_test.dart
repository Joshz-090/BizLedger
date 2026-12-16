import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bizledger/app/app.dart';
import 'package:bizledger/features/businesses/domain/business_model.dart';

import 'test_fakes.dart';

BusinessModel _p7Biz() => BusinessModel(
  id: 'biz-1',
  name: 'Habesha Mart',
  businessType: 'Retail',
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
    'product:read',
    'inventory:read',
    'sms:read',
    'sms:process',
    'sms:confirm',
    'integrations:read',
    'integrations:manage',
    'finance:read',
  ],
);

void main() {
  testWidgets(
    'SMS Transaction Intelligence and Smart Integrations screens load and display candidates & providers',
    (tester) async {
      final authRepo = FakeAuthRepository(initialToken: 'tok-p7');
      final bizRepo = FakeBusinessRepository(seed: [_p7Biz()]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: buildTestOverrides(
            authRepo: authRepo,
            businessRepo: bizRepo,
          ),
          child: const BizLedgerApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Scroll to SMS Intel chip on Dashboard
      final dashScroll = find.descendant(
        of: find.byType(RefreshIndicator).last,
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('SMS Intel'),
        250,
        scrollable: dashScroll.first,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('SMS Intel'));
      await tester.pumpAndSettle();

      expect(find.text('SMS Transaction Intelligence'), findsOneWidget);
      expect(find.text('ETB 62.34'), findsOneWidget);
      expect(find.text('Income (+): ETB 310.00'), findsOneWidget);
      expect(find.text('Outcome (-): ETB 550.00'), findsOneWidget);
      expect(find.text('Telebirr'), findsWidgets);
      expect(find.text('INCOME (+)'), findsOneWidget);
      expect(find.text('+ETB 3,500.00 • customer_payment'), findsOneWidget);

      await tester.tap(find.text('Auto-Sync & Banks'));
      await tester.pumpAndSettle();
      expect(find.text('Automatic Background SMS Reader'), findsOneWidget);
      expect(
        find.text('Select Business Banks & Wallets to Read'),
        findsOneWidget,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Open Smart Integrations
      await tester.scrollUntilVisible(
        find.text('Integrations'),
        250,
        scrollable: dashScroll.first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Integrations'));
      await tester.pumpAndSettle();
      expect(find.text('Smart Integrations'), findsOneWidget);
      expect(find.text('Ethio Telecom Telebirr'), findsOneWidget);
    },
  );
}
