import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/core/api/api_client.dart';
import 'package:bizledger/features/analytics/domain/analytics_model.dart';
import 'package:bizledger/features/authentication/data/auth_repository.dart';

abstract class AnalyticsRepository {
  Future<DashboardAnalyticsModel> getDashboard(
    String businessId, {
    String preset = 'this_month',
    DateTime? startDate,
    DateTime? endDate,
  });
  Future<SalesAnalyticsModel> getSalesAnalytics(
    String businessId, {
    String preset = 'this_month',
    DateTime? startDate,
    DateTime? endDate,
  });
  Future<PurchaseAnalyticsModel> getPurchaseAnalytics(
    String businessId, {
    String preset = 'this_month',
    DateTime? startDate,
    DateTime? endDate,
  });
  Future<ProfitAndLossModel> getProfitAndLoss(
    String businessId, {
    String preset = 'this_month',
    DateTime? startDate,
    DateTime? endDate,
  });
  Future<CashFlowModel> getCashFlow(
    String businessId, {
    String preset = 'this_month',
    DateTime? startDate,
    DateTime? endDate,
  });
  Future<InventoryAnalyticsModel> getInventoryAnalytics(
    String businessId, {
    String preset = 'this_month',
    DateTime? startDate,
    DateTime? endDate,
  });
  Future<ExpenseAnalyticsModel> getExpenseAnalytics(
    String businessId, {
    String preset = 'this_month',
    DateTime? startDate,
    DateTime? endDate,
  });
  Future<CustomerAnalyticsModel> getCustomerAnalytics(
    String businessId, {
    String preset = 'this_month',
    DateTime? startDate,
    DateTime? endDate,
  });
  Future<SupplierAnalyticsModel> getSupplierAnalytics(
    String businessId, {
    String preset = 'this_month',
    DateTime? startDate,
    DateTime? endDate,
  });
}

Map<String, dynamic> _windowParams(
  String preset,
  DateTime? start,
  DateTime? end,
) {
  return {
    'preset': preset,
    if (preset == 'custom' && start != null)
      'start_date': start.toIso8601String().split('T').first,
    if (preset == 'custom' && end != null)
      'end_date': end.toIso8601String().split('T').first,
  };
}

class RemoteAnalyticsRepository implements AnalyticsRepository {
  RemoteAnalyticsRepository(this._api);

  final ApiClient _api;

  @override
  Future<DashboardAnalyticsModel> getDashboard(
    String businessId, {
    String preset = 'this_month',
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final json = await _api.get(
      '/businesses/$businessId/analytics/dashboard',
      queryParameters: _windowParams(preset, startDate, endDate),
    ) as Map<String, dynamic>;
    return DashboardAnalyticsModel.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }

  @override
  Future<SalesAnalyticsModel> getSalesAnalytics(
    String businessId, {
    String preset = 'this_month',
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final json = await _api.get(
      '/businesses/$businessId/analytics/sales',
      queryParameters: _windowParams(preset, startDate, endDate),
    ) as Map<String, dynamic>;
    return SalesAnalyticsModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<PurchaseAnalyticsModel> getPurchaseAnalytics(
    String businessId, {
    String preset = 'this_month',
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final json = await _api.get(
      '/businesses/$businessId/analytics/purchases',
      queryParameters: _windowParams(preset, startDate, endDate),
    ) as Map<String, dynamic>;
    return PurchaseAnalyticsModel.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }

  @override
  Future<ProfitAndLossModel> getProfitAndLoss(
    String businessId, {
    String preset = 'this_month',
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final json = await _api.get(
      '/businesses/$businessId/analytics/profit-and-loss',
      queryParameters: _windowParams(preset, startDate, endDate),
    ) as Map<String, dynamic>;
    return ProfitAndLossModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<CashFlowModel> getCashFlow(
    String businessId, {
    String preset = 'this_month',
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final json = await _api.get(
      '/businesses/$businessId/analytics/cash-flow',
      queryParameters: _windowParams(preset, startDate, endDate),
    ) as Map<String, dynamic>;
    return CashFlowModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<InventoryAnalyticsModel> getInventoryAnalytics(
    String businessId, {
    String preset = 'this_month',
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final json = await _api.get(
      '/businesses/$businessId/analytics/inventory',
      queryParameters: _windowParams(preset, startDate, endDate),
    ) as Map<String, dynamic>;
    return InventoryAnalyticsModel.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }

  @override
  Future<ExpenseAnalyticsModel> getExpenseAnalytics(
    String businessId, {
    String preset = 'this_month',
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final json = await _api.get(
      '/businesses/$businessId/analytics/expenses',
      queryParameters: _windowParams(preset, startDate, endDate),
    ) as Map<String, dynamic>;
    return ExpenseAnalyticsModel.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }

  @override
  Future<CustomerAnalyticsModel> getCustomerAnalytics(
    String businessId, {
    String preset = 'this_month',
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final json = await _api.get(
      '/businesses/$businessId/analytics/customers',
      queryParameters: _windowParams(preset, startDate, endDate),
    ) as Map<String, dynamic>;
    return CustomerAnalyticsModel.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }

  @override
  Future<SupplierAnalyticsModel> getSupplierAnalytics(
    String businessId, {
    String preset = 'this_month',
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final json = await _api.get(
      '/businesses/$businessId/analytics/suppliers',
      queryParameters: _windowParams(preset, startDate, endDate),
    ) as Map<String, dynamic>;
    return SupplierAnalyticsModel.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }
}

final analyticsRepositoryProvider = Provider<AnalyticsRepository>(
  (ref) => RemoteAnalyticsRepository(ref.watch(apiClientProvider)),
);
