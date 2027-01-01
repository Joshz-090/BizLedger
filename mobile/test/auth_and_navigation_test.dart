import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bizledger/app/app.dart';
import 'package:bizledger/core/errors/app_exception.dart';
import 'package:bizledger/core/errors/error_translator.dart';
import 'package:bizledger/core/l10n/app_strings.dart';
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

  testWidgets('Welcome and Sign In switch cleanly between English and Amharic', (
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

    // Switch Welcome screen to Amharic
    await tester.tap(find.text('አማርኛ'));
    await tester.pumpAndSettle();

    expect(find.text('መለያ ይፍጠሩ'), findsOneWidget);
    expect(find.text('ይግቡ'), findsOneWidget);

    await tester.ensureVisible(find.text('ይግቡ'));
    await tester.tap(find.text('ይግቡ'));
    await tester.pumpAndSettle();
    expect(find.text('እንኳን ደህና መጡ'), findsOneWidget);
    expect(find.text('ኢሜይል አድራሻ'), findsOneWidget);
    expect(find.text('የይለፍ ቃል'), findsOneWidget);
  });

  test('ErrorTranslator turns raw developer errors into plain English and Amharic', () {
    const en = AppStrings(AppLanguage.en);
    const am = AppStrings(AppLanguage.am);

    final netErr = ErrorTranslator.toUserMessage(
      'ClientException with SocketException: Failed host lookup: db.supabase.co (OS Error: errno = 7)',
      en,
    );
    expect(netErr, en.errNoInternet);
    expect(netErr.toLowerCase(), isNot(contains('socket')));

    final netErrAm = ErrorTranslator.toUserMessage(
      const AppException(message: 'raw', code: 'NO_INTERNET'),
      am,
    );
    expect(netErrAm, am.errNoInternet);

    final srvErr = ErrorTranslator.toUserMessage(
      const AppException(message: '502 Bad Gateway', code: 'SERVER_UNAVAILABLE', statusCode: 502),
      en,
    );
    expect(srvErr, en.errServerUnavailable);

    final pwdErr = ErrorTranslator.toUserMessage(
      'Invalid login credentials',
      am,
    );
    expect(pwdErr, am.errInvalidCredentials);
  });

  testWidgets('Default language is English and Settings switches Dashboard & Tabs to Amharic', (
    WidgetTester tester,
  ) async {
    final authRepo = FakeAuthRepository(initialToken: 'tok-lang');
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

    // Default must always be English
    expect(find.text('Active Products'), findsOneWidget);
    expect(find.text('Dashboard'), findsOneWidget);
    final dashScroll = find.descendant(
      of: find.byType(RefreshIndicator).last,
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('Quick Actions'),
      250,
      scrollable: dashScroll.first,
    );
    expect(find.text('Quick Actions'), findsOneWidget);

    // Go to Settings and switch to Amharic
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Sign Out'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('አማርኛ'));
    await tester.tap(find.text('አማርኛ'));
    await tester.pumpAndSettle();

    // Bottom navigation & Dashboard reflect Amharic
    expect(find.text('ዳሽቦርድ'), findsOneWidget);
    await tester.tap(find.text('ዳሽቦርድ'));
    await tester.pumpAndSettle();
    expect(find.text('ንቁ ምርቶች'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('ፈጣን ተግባራት'),
      250,
      scrollable: dashScroll.first,
    );
    expect(find.text('ፈጣን ተግባራት'), findsOneWidget);
  });

  testWidgets('Settings -> My Business Invitations handles Accept token validation, inline errors, and success', (
    WidgetTester tester,
  ) async {
    final authRepo = FakeAuthRepository(initialToken: 'tok-inv');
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

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('My Business Invitations'));
    await tester.tap(find.text('My Business Invitations'));
    await tester.pumpAndSettle();

    expect(find.text('Pending Invitations'), findsOneWidget);
    await tester.tap(find.text('Enter Invite Token'));
    await tester.pumpAndSettle();

    // Empty submit validates cleanly
    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();
    expect(find.text('Please enter an invite token.'), findsOneWidget);

    // Invalid token shows friendly inline error inside the dialog
    await tester.enterText(find.byType(TextFormField), 'wrong-token-value');
    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Invalid or expired invite token. Please check the token and try again.',
      ),
      findsOneWidget,
    );

    // Valid token succeeds and returns to Business Selection
    await tester.enterText(
      find.byType(TextFormField),
      'valid-invite-token-123',
    );
    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();
    expect(find.text('Select Business'), findsOneWidget);
  });
}
