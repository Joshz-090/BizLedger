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
import 'package:bizledger/features/businesses/presentation/business_detail_edit_screen.dart';
import 'package:bizledger/features/businesses/presentation/business_selection_screen.dart';
import 'package:bizledger/features/businesses/presentation/create_business_screen.dart';
import 'package:bizledger/features/businesses/presentation/invite_member_screen.dart';
import 'package:bizledger/features/businesses/presentation/pending_invitations_screen.dart';
import 'package:bizledger/features/businesses/presentation/team_members_screen.dart';
import 'package:bizledger/features/categories/presentation/category_management_screen.dart';
import 'package:bizledger/features/customers/presentation/customer_detail_screen.dart';
import 'package:bizledger/features/customers/presentation/customer_form_screen.dart';
import 'package:bizledger/features/customers/presentation/customer_list_screen.dart';
import 'package:bizledger/features/dashboard/presentation/dashboard_screen.dart';
import 'package:bizledger/features/inventory/presentation/inventory_overview_screen.dart';
import 'package:bizledger/features/inventory/presentation/stock_adjustment_screen.dart';
import 'package:bizledger/features/products/presentation/product_detail_screen.dart';
import 'package:bizledger/features/products/presentation/product_form_screen.dart';
import 'package:bizledger/features/products/presentation/product_list_screen.dart';
import 'package:bizledger/features/purchases/presentation/create_purchase_screen.dart';
import 'package:bizledger/features/purchases/presentation/purchase_detail_screen.dart';
import 'package:bizledger/features/purchases/presentation/purchases_dashboard_screen.dart';
import 'package:bizledger/features/purchases/presentation/purchases_history_screen.dart';
import 'package:bizledger/features/sales/presentation/create_sale_screen.dart';
import 'package:bizledger/features/sales/presentation/sale_detail_screen.dart';
import 'package:bizledger/features/sales/presentation/sale_invoice_screen.dart';
import 'package:bizledger/features/sales/presentation/sales_dashboard_screen.dart';
import 'package:bizledger/features/sales/presentation/sales_history_screen.dart';
import 'package:bizledger/features/suppliers/presentation/supplier_detail_screen.dart';
import 'package:bizledger/features/suppliers/presentation/supplier_form_screen.dart';
import 'package:bizledger/features/suppliers/presentation/supplier_list_screen.dart';
import 'package:bizledger/features/ai/presentation/ai_assistant_home_screen.dart';
import 'package:bizledger/features/ai/presentation/ai_chat_screen.dart';
import 'package:bizledger/features/ai/presentation/ai_proposals_screen.dart';
import 'package:bizledger/features/ai/presentation/ai_settings_screen.dart';
import 'package:bizledger/features/integrations/presentation/smart_integrations_screen.dart';
import 'package:bizledger/features/integrations/presentation/sms_intelligence_screen.dart';
import 'package:bizledger/features/notifications/presentation/notifications_screen.dart';
import 'package:bizledger/features/offline/presentation/offline_sync_screen.dart';
import 'package:bizledger/features/analytics/presentation/analytics_hub_screen.dart';
import 'package:bizledger/features/analytics/presentation/profit_and_loss_screen.dart';
import 'package:bizledger/features/analytics/presentation/report_detail_screens.dart';
import 'package:bizledger/features/finance/presentation/accounting_screen.dart';
import 'package:bizledger/features/finance/presentation/accounts_and_transfers_screen.dart';
import 'package:bizledger/features/finance/presentation/cash_closing_screen.dart';
import 'package:bizledger/features/finance/presentation/debt_reports_screen.dart';
import 'package:bizledger/features/finance/presentation/expense_list_screen.dart';
import 'package:bizledger/features/finance/presentation/finance_hub_screen.dart';
import 'package:bizledger/features/finance/presentation/income_list_screen.dart';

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
          loc.startsWith('/inventory') ||
          loc.startsWith('/customers') ||
          loc.startsWith('/suppliers') ||
          loc.startsWith('/sales') ||
          loc.startsWith('/purchases') ||
          loc.startsWith('/finance') ||
          loc.startsWith('/analytics') ||
          loc.startsWith('/ai') ||
          loc.startsWith('/sms') ||
          loc.startsWith('/integrations') ||
          loc.startsWith('/notifications') ||
          loc.startsWith('/offline');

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
        path: '/businesses/active/edit',
        builder: (_, _) => const BusinessDetailEditScreen(),
      ),
      GoRoute(
        path: '/team',
        builder: (_, _) => const TeamMembersScreen(),
      ),
      GoRoute(
        path: '/team/invite',
        builder: (_, _) => const InviteMemberScreen(),
      ),
      GoRoute(
        path: '/invitations',
        builder: (_, _) => const PendingInvitationsScreen(),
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
        path: '/inventory',
        builder: (_, _) => const InventoryOverviewScreen(),
      ),
      GoRoute(
        path: '/inventory/adjust',
        builder: (_, state) => StockAdjustmentScreen(
          initialProductId: state.uri.queryParameters['productId'],
        ),
      ),
      GoRoute(
        path: '/customers',
        builder: (_, _) => const CustomerListScreen(),
      ),
      GoRoute(
        path: '/customers/new',
        builder: (_, _) => const CustomerFormScreen(),
      ),
      GoRoute(
        path: '/customers/:customerId',
        builder: (_, state) => CustomerDetailScreen(
          customerId: state.pathParameters['customerId']!,
        ),
      ),
      GoRoute(
        path: '/customers/:customerId/edit',
        builder: (_, state) => CustomerFormScreen(
          customerId: state.pathParameters['customerId']!,
        ),
      ),
      GoRoute(
        path: '/suppliers',
        builder: (_, _) => const SupplierListScreen(),
      ),
      GoRoute(
        path: '/suppliers/new',
        builder: (_, _) => const SupplierFormScreen(),
      ),
      GoRoute(
        path: '/suppliers/:supplierId',
        builder: (_, state) => SupplierDetailScreen(
          supplierId: state.pathParameters['supplierId']!,
        ),
      ),
      GoRoute(
        path: '/suppliers/:supplierId/edit',
        builder: (_, state) => SupplierFormScreen(
          supplierId: state.pathParameters['supplierId']!,
        ),
      ),
      GoRoute(
        path: '/sales/new',
        builder: (_, _) => const CreateSaleScreen(),
      ),
      GoRoute(
        path: '/sales/history',
        builder: (_, _) => const SalesHistoryScreen(),
      ),
      GoRoute(
        path: '/sales/:saleId',
        builder: (_, state) => SaleDetailScreen(
          saleId: state.pathParameters['saleId']!,
        ),
      ),
      GoRoute(
        path: '/sales/:saleId/invoice',
        builder: (_, state) => SaleInvoiceScreen(
          saleId: state.pathParameters['saleId']!,
        ),
      ),
      GoRoute(
        path: '/purchases/new',
        builder: (_, _) => const CreatePurchaseScreen(),
      ),
      GoRoute(
        path: '/purchases/history',
        builder: (_, _) => const PurchasesHistoryScreen(),
      ),
      GoRoute(
        path: '/purchases/:purchaseId',
        builder: (_, state) => PurchaseDetailScreen(
          purchaseId: state.pathParameters['purchaseId']!,
        ),
      ),
      GoRoute(
        path: '/finance',
        builder: (_, _) => const FinanceHubScreen(),
      ),
      GoRoute(
        path: '/finance/accounts',
        builder: (_, _) => const AccountsAndTransfersScreen(),
      ),
      GoRoute(
        path: '/finance/cash-closing',
        builder: (_, _) => const CashClosingScreen(),
      ),
      GoRoute(
        path: '/finance/income',
        builder: (_, _) => const IncomeListScreen(),
      ),
      GoRoute(
        path: '/finance/expenses',
        builder: (_, _) => const ExpenseListScreen(),
      ),
      GoRoute(
        path: '/finance/debts',
        builder: (_, state) => DebtReportsScreen(
          initialTab: state.uri.queryParameters['tab'] ?? 'receivables',
        ),
      ),
      GoRoute(
        path: '/finance/accounting',
        builder: (_, _) => const AccountingScreen(),
      ),
      GoRoute(
        path: '/analytics',
        builder: (_, _) => const AnalyticsHubScreen(),
      ),
      GoRoute(
        path: '/analytics/pnl',
        builder: (_, _) => const ProfitAndLossScreen(),
      ),
      GoRoute(
        path: '/analytics/cash-flow',
        builder: (_, _) => const CashFlowScreen(),
      ),
      GoRoute(
        path: '/analytics/sales',
        builder: (_, _) => const SalesAnalyticsScreen(),
      ),
      GoRoute(
        path: '/analytics/purchases',
        builder: (_, _) => const PurchaseAnalyticsScreen(),
      ),
      GoRoute(
        path: '/analytics/inventory',
        builder: (_, _) => const InventoryAnalyticsScreen(),
      ),
      GoRoute(
        path: '/analytics/expenses',
        builder: (_, _) => const ExpenseAnalyticsScreen(),
      ),
      GoRoute(
        path: '/analytics/partners',
        builder: (_, _) => const PartnerAnalyticsScreen(),
      ),
      GoRoute(
        path: '/ai',
        builder: (_, _) => const AIAssistantHomeScreen(),
      ),
      GoRoute(
        path: '/ai/settings',
        builder: (_, _) => const AISettingsScreen(),
      ),
      GoRoute(
        path: '/ai/proposals',
        builder: (_, _) => const AIProposalsScreen(),
      ),
      GoRoute(
        path: '/ai/chat/:conversationId',
        builder: (_, state) => AIChatScreen(
          conversationId: state.pathParameters['conversationId']!,
          initialPrompt: state.uri.queryParameters['prompt'],
        ),
      ),
      GoRoute(
        path: '/sms',
        builder: (_, _) => const SmsIntelligenceScreen(),
      ),
      GoRoute(
        path: '/integrations',
        builder: (_, _) => const SmartIntegrationsScreen(),
      ),
      GoRoute(
        path: '/notifications',
        builder: (_, _) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/offline',
        builder: (_, _) => const OfflineSyncScreen(),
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
                path: '/sales',
                builder: (_, _) => const SalesDashboardScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/purchases',
                builder: (_, _) => const PurchasesDashboardScreen(),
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
