import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/app/router/app_router.dart';
import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/features/authentication/presentation/theme_controller.dart';

/// Root BizLedger Flutter application widget.
class BizLedgerApp extends ConsumerWidget {
  const BizLedgerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeControllerProvider);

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
