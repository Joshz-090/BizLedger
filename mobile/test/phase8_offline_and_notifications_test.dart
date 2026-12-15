import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bizledger/app/app.dart';
import 'package:bizledger/core/errors/app_exception.dart';
import 'package:bizledger/core/offline/offline_store.dart';
import 'package:bizledger/features/businesses/domain/business_model.dart';
import 'package:bizledger/features/sales/domain/sale_model.dart';

import 'test_fakes.dart';

class _ConflictSaleRepository extends FakeSaleRepository {
  _ConflictSaleRepository(super.productRepo);

  bool rejectWithConflict = false;

  @override
  Future<SaleModel> createSale(String businessId, SaleCreateInput input) async {
    if (rejectWithConflict) {
      throw const AppException(
        statusCode: 422,
        code: 'INSUFFICIENT_STOCK',
        message: 'Insufficient stock for White Teff on server.',
      );
    }
    return super.createSale(businessId, input);
  }
}

BusinessModel _p8Biz() => BusinessModel(
  id: 'biz-1',
  name: 'Selam Traders',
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
    'category:read',
    'inventory:read',
    'sale:read',
    'sale:write',
    'customer:read',
    'customer:write',
    'supplier:read',
    'expense:read',
    'expense:write',
    'finance:read',
  ],
);

void main() {
  testWidgets(
    'Notifications screen displays alerts, marks read, and manages preferences',
    (tester) async {
      final authRepo = FakeAuthRepository(initialToken: 'tok-p8');
      final bizRepo = FakeBusinessRepository(seed: [_p8Biz()]);
      final notifRepo = FakeNotificationRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: buildTestOverrides(
            authRepo: authRepo,
            businessRepo: bizRepo,
            notificationRepo: notifRepo,
          ),
          child: const BizLedgerApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Notifications'));
      await tester.pumpAndSettle();

      expect(find.text('Notifications & Alerts'), findsOneWidget);
      expect(find.text('Low stock: White Teff'), findsOneWidget);

      // Tap alert to mark read, then filter Unread Only
      await tester.tap(find.text('Low stock: White Teff'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Unread Only'));
      await tester.pumpAndSettle();
      expect(find.text('No unread notifications'), findsOneWidget);

      // Preferences tab
      await tester.tap(find.text('Preferences'));
      await tester.pumpAndSettle();
      expect(find.text('Low Stock'), findsOneWidget);
      expect(find.text('In-App Alerts'), findsWidgets);
    },
  );

  testWidgets(
    'Offline & Sync Center caches catalog, replays queued sales, and preserves server conflicts',
    (tester) async {
      final authRepo = FakeAuthRepository(initialToken: 'tok-p8');
      final bizRepo = FakeBusinessRepository(seed: [_p8Biz()]);
      final prodRepo = FakeProductRepository();
      final saleRepo = _ConflictSaleRepository(prodRepo);
      final custRepo = FakeCustomerRepository();
      final finRepo = FakeFinanceRepository();
      final notifRepo = FakeNotificationRepository();
      final localStore = InMemoryOfflineStore();

      await tester.pumpWidget(
        ProviderScope(
          overrides: buildTestOverrides(
            authRepo: authRepo,
            businessRepo: bizRepo,
            productRepo: prodRepo,
            saleRepo: saleRepo,
            customerRepo: custRepo,
            financeRepo: finRepo,
            notificationRepo: notifRepo,
            offlineStore: localStore,
          ),
          child: const BizLedgerApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Scroll to Offline Sync chip on Dashboard
      final dashScroll = find.descendant(
        of: find.byType(RefreshIndicator).last,
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('Offline Sync'),
        250,
        scrollable: dashScroll.first,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Offline Sync'));
      await tester.pumpAndSettle();
      expect(find.text('Offline & Sync Center'), findsOneWidget);

      // Refresh local catalog cache
      await tester.tap(find.text('Refresh Cache'));
      await tester.pumpAndSettle();
      expect(
        find.text('1 products • 1 categories cached locally'),
        findsOneWidget,
      );

      // Record an offline sale and queue for sync
      await tester.tap(find.text('New Offline Sale'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Queue Sale'));
      await tester.pumpAndSettle();
      expect(find.text('PENDING SYNC'), findsOneWidget);
      expect(find.text('Sync Queue (1)'), findsOneWidget);

      // Sync cleanly while server accepts it
      await tester.tap(find.text('Sync Queue (1)'));
      await tester.pumpAndSettle();
      expect(find.text('SYNCED'), findsOneWidget);
      expect(find.text('Confirmed Server ID: sale-1'), findsOneWidget);
      expect(saleRepo.sales.length, 1);

      // Now simulate a stock conflict on server (422) for a second offline sale
      saleRepo.rejectWithConflict = true;
      await tester.tap(find.text('New Offline Sale'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Queue Sale'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Sync Queue (1)'));
      await tester.pumpAndSettle();

      // Conflict is surfaced honestly without deleting local operation
      expect(find.text('CONFLICT'), findsOneWidget);
      expect(
        find.textContaining('Insufficient stock for White Teff on server.'),
        findsOneWidget,
      );
      expect(find.text('Retry Sync'), findsOneWidget);
      expect(find.text('Keep as Draft'), findsOneWidget);
      expect(
        notifRepo.items.any((n) => n.category == 'sync_failure'),
        isTrue,
      );

      // Queue an offline customer and offline expense, then sync both cleanly
      await tester.tap(find.text('Offline Customer'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Customer Name *'),
        'Mekonnen Bakery',
      );
      await tester.tap(find.text('Queue Customer'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Offline Expense'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Description *'),
        'Generator Fuel',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Amount (ETB) *'),
        '350.00',
      );
      await tester.tap(find.text('Queue Expense'));
      await tester.pumpAndSettle();

      expect(find.text('Sync Queue (2)'), findsOneWidget);
      await tester.tap(find.text('Sync Queue (2)'));
      await tester.pumpAndSettle();

      expect(custRepo.customers.any((c) => c.name == 'Mekonnen Bakery'), isTrue);
      expect(finRepo.expenses.any((e) => e.description == 'Generator Fuel'), isTrue);
    },
  );
}
