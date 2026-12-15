import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bizledger/app/app.dart';
import 'package:bizledger/features/businesses/domain/business_model.dart';

import 'test_fakes.dart';

BusinessModel _p6Biz() => BusinessModel(
  id: 'biz-1',
  name: 'Zema Trading',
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
    'inventory:adjust',
    'ai:read',
    'ai:use',
    'ai:propose',
    'ai:approve',
  ],
);

void main() {
  testWidgets(
    'AI Action Proposals screen lists pending proposals and executes upon human approval',
    (tester) async {
      final authRepo = FakeAuthRepository(initialToken: 'tok-p6');
      final bizRepo = FakeBusinessRepository(seed: [_p6Biz()]);
      final aiRepo = FakeAIRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: buildTestOverrides(
            authRepo: authRepo,
            businessRepo: bizRepo,
            aiRepo: aiRepo,
          ),
          child: const BizLedgerApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('AI Business Assistant'));
      await tester.pumpAndSettle();

      expect(find.text('AI Action Proposals'), findsOneWidget);
      await tester.tap(find.text('AI Action Proposals'));
      await tester.pumpAndSettle();

      expect(find.text('Adjust stock: White Teff (+10.000 kg)'), findsOneWidget);
      expect(find.text('PENDING'), findsOneWidget);
      expect(find.text('Approve & Execute'), findsOneWidget);

      await tester.tap(find.text('Approve & Execute'));
      await tester.pumpAndSettle();

      expect(find.text('EXECUTED'), findsOneWidget);
      expect(
        find.text('Adjusted stock for White Teff (+10.000 kg).'),
        findsWidgets,
      );
    },
  );
}
