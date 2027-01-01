import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/app/router/app_router.dart';
import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/l10n/locale_controller.dart';
import 'package:bizledger/features/authentication/presentation/theme_controller.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/integrations/presentation/integration_controller.dart';
import 'package:bizledger/features/integrations/presentation/sms_auto_sync_service.dart';

/// Root BizLedger Flutter application widget.
class BizLedgerApp extends ConsumerStatefulWidget {
  const BizLedgerApp({super.key});

  @override
  ConsumerState<BizLedgerApp> createState() => _BizLedgerAppState();
}

class _BizLedgerAppState extends ConsumerState<BizLedgerApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() {
      ref.read(smsAutoSyncControllerProvider);
      ref.read(localeControllerProvider);
      ref.read(ethiopianCalendarProvider);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(smsAutoSyncControllerProvider).syncNow(lookbackDays: 1));
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeControllerProvider);

    ref.listen(activeBusinessProvider, (_, next) {
      if (next != null) {
        ref.invalidate(smsSourcesProvider);
        ref.invalidate(smsBalancesProvider);
      } else {
        unawaited(
          ref.read(smsAutoSyncControllerProvider).syncWatcherConfiguration(),
        );
      }
    });

    ref.listen(smsSourcesProvider, (_, next) {
      if (next.hasValue) {
        final ctrl = ref.read(smsAutoSyncControllerProvider);
        unawaited(ctrl.syncWatcherConfiguration());
        unawaited(ctrl.syncNow(lookbackDays: 1));
      }
    });

    return MaterialApp.router(
      title: 'BizLedger',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
