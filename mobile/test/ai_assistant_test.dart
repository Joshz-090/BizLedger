import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bizledger/app/app.dart';
import 'package:bizledger/features/businesses/domain/business_model.dart';

import 'test_fakes.dart';

BusinessModel _aiOwnerBiz() => BusinessModel(
  id: 'biz-1',
  name: 'Addis AI Trade',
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
    'analytics:read',
    'finance:read',
    'ai:read',
    'ai:use',
  ],
);

void main() {
  testWidgets(
    'AI Business Assistant displays suggestions, insights, grounded chat, and usage settings',
    (tester) async {
      final authRepo = FakeAuthRepository(initialToken: 'tok-ai');
      final bizRepo = FakeBusinessRepository(seed: [_aiOwnerBiz()]);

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

      // Open AI Business Assistant from Dashboard AppBar action
      await tester.tap(find.byTooltip('AI Business Assistant'));
      await tester.pumpAndSettle();

      expect(find.text('AI Business Assistant'), findsOneWidget);
      expect(find.text('Context: Addis AI Trade'), findsOneWidget);
      expect(find.text('Inventory Replenishment Review'), findsOneWidget);
      expect(find.text('Profit & Loss'), findsOneWidget);

      // Open AI Usage & Safety
      await tester.tap(find.byTooltip('AI Usage & Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Provider: MOCK'), findsOneWidget);
      expect(find.text('Daily Business Token Budget'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Tap suggested question -> creates conversation and executes grounded prompt
      await tester.tap(find.text('Profit & Loss'));
      await tester.pumpAndSettle();

      expect(find.text('Explain my current profit and loss.'), findsOneWidget);
      expect(find.textContaining('Net Sales Revenue'), findsOneWidget);
      expect(find.text('Tools: get_profit_and_loss'), findsOneWidget);
    },
  );
}
