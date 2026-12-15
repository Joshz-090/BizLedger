import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bizledger/app/app.dart';
import 'package:bizledger/features/businesses/domain/business_model.dart';

import 'test_fakes.dart';

Future<void> _scrollToText(WidgetTester tester, String label) async {
  final listFinder = find.descendant(
    of: find.byType(RefreshIndicator).last,
    matching: find.byType(Scrollable),
  );
  await tester.scrollUntilVisible(
    find.text(label),
    250,
    scrollable: listFinder.first,
  );
  await tester.pumpAndSettle();
}

BusinessModel _ownerBiz() => BusinessModel(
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
    'product:read',
    'inventory:read',
    'sale:read',
    'purchase:read',
    'finance:read',
    'finance:manage',
    'accounting:read',
    'accounting:manage',
    'income:read',
    'income:write',
    'expense:read',
    'expense:write',
    'analytics:read',
  ],
);

void main() {
  testWidgets(
    'Finance Hub, Accounts, Expenses, Trial Balance, Analytics, P&L and Cash Flow render',
    (tester) async {
      final authRepo = FakeAuthRepository(initialToken: 'token-ok');
      final bizRepo = FakeBusinessRepository(seed: [_ownerBiz()]);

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

      // Scroll Dashboard to Quick Actions and tap Finance Hub
      await _scrollToText(tester, 'Finance Hub');
      expect(find.text('Finance Hub'), findsOneWidget);
      expect(find.text('Reports & P&L'), findsOneWidget);

      await tester.tap(find.text('Finance Hub'));
      await tester.pumpAndSettle();

      expect(find.text('Financial Management'), findsOneWidget);
      expect(find.text('Cash & Bank Total'), findsOneWidget);
      expect(find.text('ETB 17,000.00'), findsOneWidget);

      // Open Cash, Bank & Transfers
      await _scrollToText(tester, 'Cash, Bank & Transfers');
      await tester.tap(find.text('Cash, Bank & Transfers'));
      await tester.pumpAndSettle();
      expect(find.text('Cash on Hand'), findsOneWidget);
      expect(find.text('CBE Business Bank'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Open Accounting & Double-Entry (Trial Balance tab default)
      await _scrollToText(tester, 'Accounting & Double-Entry');
      await tester.tap(find.text('Accounting & Double-Entry'));
      await tester.pumpAndSettle();
      expect(find.text('Books Balanced'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Navigate to Reports & Analytics
      await _scrollToText(tester, 'P&L, Cash Flow & Reports');
      await tester.tap(find.text('P&L, Cash Flow & Reports'));
      await tester.pumpAndSettle();

      expect(find.text('Reports & Analytics'), findsOneWidget);
      expect(find.text('Net Sales Revenue'), findsOneWidget);
      expect(find.text('ETB 10,000.00'), findsOneWidget);
      expect(find.text('ETB 2,500.00'), findsOneWidget);

      // Switch date preset pill
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();

      // Open Profit & Loss Statement
      await _scrollToText(tester, 'Profit & Loss Statement (P&L)');
      await tester.tap(find.text('Profit & Loss Statement (P&L)'));
      await tester.pumpAndSettle();
      expect(find.text('Income Statement'), findsOneWidget);
      expect(find.text('Gross Profit (40.0%)'), findsOneWidget);
      expect(find.text('ETB 4,000.00'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Open Cash Flow Statement
      await _scrollToText(tester, 'Cash Flow Statement');
      await tester.tap(find.text('Cash Flow Statement'));
      await tester.pumpAndSettle();
      expect(find.text('Cash Movement Reconciliation'), findsOneWidget);
      expect(find.text('Closing Cash & Bank Balance'), findsOneWidget);
      expect(find.text('ETB 6,000.00'), findsWidgets);
    },
  );
}
