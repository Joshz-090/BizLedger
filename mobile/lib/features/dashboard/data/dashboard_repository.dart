import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/core/api/api_client.dart';
import 'package:bizledger/features/analytics/domain/analytics_model.dart';
import 'package:bizledger/features/authentication/data/auth_repository.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/finance/domain/finance_model.dart';
import 'package:bizledger/features/integrations/domain/integration_model.dart';
import 'package:bizledger/features/inventory/domain/inventory_models.dart';
import 'package:bizledger/features/purchases/domain/purchase_model.dart';
import 'package:bizledger/features/sales/domain/sale_model.dart';

class DashboardOverviewModel {
  const DashboardOverviewModel({
    required this.inventorySummary,
    this.salesSummary,
    this.purchasesSummary,
    this.financeSummary,
    this.dashboardAnalytics,
    this.smsBalances,
  });

  final InventorySummaryModel inventorySummary;
  final SalesSummaryModel? salesSummary;
  final PurchasesSummaryModel? purchasesSummary;
  final FinanceSummaryModel? financeSummary;
  final DashboardAnalyticsModel? dashboardAnalytics;
  final SmsProviderBalanceSummaryModel? smsBalances;

  factory DashboardOverviewModel.fromJson(Map<String, dynamic> json) {
    return DashboardOverviewModel(
      inventorySummary: InventorySummaryModel.fromJson(
        json['inventory_summary'] as Map<String, dynamic>,
      ),
      salesSummary: json['sales_summary'] != null
          ? SalesSummaryModel.fromJson(
              json['sales_summary'] as Map<String, dynamic>,
            )
          : null,
      purchasesSummary: json['purchases_summary'] != null
          ? PurchasesSummaryModel.fromJson(
              json['purchases_summary'] as Map<String, dynamic>,
            )
          : null,
      financeSummary: json['finance_summary'] != null
          ? FinanceSummaryModel.fromJson(
              json['finance_summary'] as Map<String, dynamic>,
            )
          : null,
      dashboardAnalytics: json['dashboard_analytics'] != null
          ? DashboardAnalyticsModel.fromJson(
              json['dashboard_analytics'] as Map<String, dynamic>,
            )
          : null,
      smsBalances: json['sms_balances'] != null
          ? SmsProviderBalanceSummaryModel.fromJson(
              json['sms_balances'] as Map<String, dynamic>,
            )
          : null,
    );
  }
}

abstract class DashboardRepository {
  Future<DashboardOverviewModel> getOverview(String businessId);
}

class RemoteDashboardRepository implements DashboardRepository {
  RemoteDashboardRepository(this._api);

  final ApiClient _api;

  @override
  Future<DashboardOverviewModel> getOverview(String businessId) async {
    final json =
        await _api.get('/businesses/$businessId/dashboard/overview')
            as Map<String, dynamic>;
    return DashboardOverviewModel.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }
}

final dashboardRepositoryProvider = Provider<DashboardRepository>((ref) {
  return RemoteDashboardRepository(ref.watch(apiClientProvider));
});

final dashboardOverviewProvider = FutureProvider<DashboardOverviewModel?>((
  ref,
) async {
  final activeBiz = ref.watch(activeBusinessProvider);
  if (activeBiz == null) return null;
  return ref.read(dashboardRepositoryProvider).getOverview(activeBiz.id);
});
