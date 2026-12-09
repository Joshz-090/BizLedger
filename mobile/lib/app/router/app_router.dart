import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bizledger/core/widgets/app_shell.dart';
import 'package:bizledger/features/authentication/presentation/auth_controller.dart';
import 'package:bizledger/features/authentication/presentation/forgot_password_screen.dart';
import 'package:bizledger/features/authentication/presentation/login_screen.dart';
import 'package:bizledger/features/authentication/presentation/profile_screen.dart';
import 'package:bizledger/features/authentication/presentation/register_screen.dart';
import 'package:bizledger/features/authentication/presentation/settings_screen.dart';
import 'package:bizledger/features/authentication/presentation/splash_screen.dart';
import 'package:bizledger/features/authentication/presentation/welcome_screen.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/businesses/presentation/business_selection_screen.dart';
import 'package:bizledger/features/businesses/presentation/create_business_screen.dart';
import 'package:bizledger/features/categories/presentation/category_management_screen.dart';
import 'package:bizledger/features/dashboard/presentation/dashboard_screen.dart';
import 'package:bizledger/features/inventory/presentation/inventory_overview_screen.dart';
import 'package:bizledger/features/inventory/presentation/stock_adjustment_screen.dart';
import 'package:bizledger/features/products/presentation/product_detail_screen.dart';
import 'package:bizledger/features/products/presentation/product_form_screen.dart';
import 'package:bizledger/features/products/presentation/product_list_screen.dart';

const _publicPaths = {
  '/welcome',
  '/login',
  '/register',
  '/forgot-password',
};

class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(Ref ref) {
    ref.listen<AuthState>(authControllerProvider, (_, _) => notifyListeners());
    ref.listen<BusinessState>(
      businessControllerProvider,
      (_, _) => notifyListeners(),
    );
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final biz = ref.read(businessControllerProvider);
      final loc = state.matchedLocation;

      if (auth.status == AuthStatus.initializing) {
        return loc == '/splash' ? null : '/splash';
      }

      if (!auth.isAuthenticated) {
        return _publicPaths.contains(loc) ? null : '/welcome';
      }

      if (loc == '/splash' || _publicPaths.contains(loc)) {
        if (biz.activeBusiness != null) return '/dashboard';
        if (biz.hasLoaded && biz.businesses.isEmpty) {
          return '/businesses/create';
        }
        return '/businesses/select';
      }

      final requiresBusiness = loc == '/dashboard' ||
          loc.startsWith('/products') ||
          loc.startsWith('/categories') ||
          loc.startsWith('/inventory');

      if (requiresBusiness && biz.activeBusiness == null) {
        if (biz.hasLoaded && biz.businesses.isEmpty) {
          return '/businesses/create';
        }
        return '/businesses/select';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (_, _) => const SplashScreen(),
      ),
      GoRoute(
        path: '/welcome',
        builder: (_, _) => const WelcomeScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (_, _) => const LoginScreen(),
      ),
      GoRoute(
        path: '/register',
        builder: (_, _) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (_, _) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/businesses/select',
        builder: (_, _) => const BusinessSelectionScreen(),
      ),
      GoRoute(
        path: '/businesses/create',
        builder: (_, _) => const CreateBusinessScreen(),
      ),
      GoRoute(
        path: '/profile',
        builder: (_, _) => const ProfileScreen(),
      ),
      GoRoute(
        path: '/categories',
        builder: (_, _) => const CategoryManagementScreen(),
      ),
      GoRoute(
        path: '/products/new',
        builder: (_, _) => const ProductFormScreen(),
      ),
      GoRoute(
        path: '/products/:productId',
        builder: (_, state) => ProductDetailScreen(
          productId: state.pathParameters['productId']!,
        ),
      ),
      GoRoute(
        path: '/products/:productId/edit',
        builder: (_, state) => ProductFormScreen(
          productId: state.pathParameters['productId']!,
        ),
      ),
      GoRoute(
        path: '/inventory/adjust',
        builder: (_, state) => StockAdjustmentScreen(
          initialProductId: state.uri.queryParameters['productId'],
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (_, _, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/dashboard',
                builder: (_, _) => const DashboardScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/products',
                builder: (_, _) => const ProductListScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/inventory',
                builder: (_, _) => const InventoryOverviewScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                builder: (_, _) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});
