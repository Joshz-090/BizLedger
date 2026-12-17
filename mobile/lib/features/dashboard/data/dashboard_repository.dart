import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/core/api/api_client.dart';
import 'package:bizledger/core/errors/app_exception.dart';
import 'package:bizledger/features/analytics/domain/analytics_model.dart';
import 'package:bizledger/features/authentication/data/auth_repository.dart';
import 'package:bizledger/features/businesses/domain/business_model.dart';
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
  Future<DashboardOverviewModel> getOverview(
    String businessId, {
    BusinessModel? business,
  });
}

class RemoteDashboardRepository implements DashboardRepository {
  RemoteDashboardRepository(this._api);

  final ApiClient _api;

  @override
  Future<DashboardOverviewModel> getOverview(
    String businessId, {
    BusinessModel? business,
  }) async {
    try {
      final json =
          await _api.get('/businesses/$businessId/dashboard/overview')
              as Map<String, dynamic>;
      return DashboardOverviewModel.fromJson(
        json['data'] as Map<String, dynamic>,
      );
    } on AppException catch (exc) {
      if (exc.statusCode != 404) rethrow;
      return _fallbackParallelFetch(businessId, business);
    }
  }

  Future<DashboardOverviewModel> _fallbackParallelFetch(
    String businessId,
    BusinessModel? business,
  ) async {
    Future<T?> safeOpt<T>(
      bool allowed,
      Future<T> Function() loader,
    ) async {
      if (!allowed) return null;
      try {
        return await loader();
      } on AppException catch (e) {
        if (e.statusCode == 403 || e.statusCode == 404) return null;
        rethrow;
      }
    }

    final invFut = _api
        .get('/businesses/$businessId/inventory/summary')
        .then(
          (j) => InventorySummaryModel.fromJson(
            (j as Map<String, dynamic>)['data'] as Map<String, dynamic>,
          ),
        );
    final salesFut = safeOpt<SalesSummaryModel>(
      business == null || business.hasPermission('sale:read'),
      () async {
        final j =
            await _api.get('/businesses/$businessId/sales/summary')
                as Map<String, dynamic>;
        return SalesSummaryModel.fromJson(j['data'] as Map<String, dynamic>);
      },
    );
    final purFut = safeOpt<PurchasesSummaryModel>(
      business == null || business.hasPermission('purchase:read'),
      () async {
        final j =
            await _api.get('/businesses/$businessId/purchases/summary')
                as Map<String, dynamic>;
        return PurchasesSummaryModel.fromJson(
          j['data'] as Map<String, dynamic>,
        );
      },
    );
    final finFut = safeOpt<FinanceSummaryModel>(
      business == null || business.hasPermission('finance:read'),
      () async {
        final j =
            await _api.get('/businesses/$businessId/finance/summary')
                as Map<String, dynamic>;
        return FinanceSummaryModel.fromJson(j['data'] as Map<String, dynamic>);
      },
    );
    final anaFut = safeOpt<DashboardAnalyticsModel>(
      business == null || business.hasPermission('analytics:read'),
      () async {
        final j =
            await _api.get(
                  '/businesses/$businessId/analytics/dashboard',
                  queryParameters: const {'preset': 'this_month'},
                )
                as Map<String, dynamic>;
        return DashboardAnalyticsModel.fromJson(
          j['data'] as Map<String, dynamic>,
        );
      },
    );
    final smsFut = safeOpt<SmsProviderBalanceSummaryModel>(
      business == null || business.hasPermission('sms:read'),
      () async {
        final j =
            await _api.get('/businesses/$businessId/sms-intelligence/balances')
                as Map<String, dynamic>;
        return SmsProviderBalanceSummaryModel.fromJson(
          j['data'] as Map<String, dynamic>,
        );
      },
    );

    final inv = await invFut;
    final sales = await salesFut;
    final pur = await purFut;
    final fin = await finFut;
    final ana = await anaFut;
    final sms = await smsFut;

    return DashboardOverviewModel(
      inventorySummary: inv,
      salesSummary: sales,
      purchasesSummary: pur,
      financeSummary: fin,
      dashboardAnalytics: ana,
      smsBalances: sms,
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
  return ref
      .read(dashboardRepositoryProvider)
      .getOverview(activeBiz.id, business: activeBiz);
});
