import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/core/api/api_client.dart';
import 'package:bizledger/features/authentication/data/auth_repository.dart';
import 'package:bizledger/features/sales/domain/sale_model.dart';

class SaleListPage {
  const SaleListPage({required this.items, required this.total});

  final List<SaleModel> items;
  final int total;
}

abstract class SaleRepository {
  Future<SalesSummaryModel> getSummary(String businessId);
  Future<SaleListPage> listSales(
    String businessId, {
    String? search,
    String? customerId,
    String? status,
    String? paymentStatus,
    int limit = 25,
    int offset = 0,
  });
  Future<SaleModel> getSale(String businessId, String saleId);
  Future<SaleModel> createSale(String businessId, SaleCreateInput input);
  Future<SaleModel> completeSale(
    String businessId,
    String saleId, {
    SalePaymentInput? initialPayment,
  });
  Future<SaleModel> cancelSale(
    String businessId,
    String saleId, {
    required String reason,
  });
  Future<SalePaymentModel> recordPayment(
    String businessId,
    String saleId,
    SalePaymentInput input,
  );
  Future<SaleListPage> listCustomerSales(
    String businessId,
    String customerId, {
    int limit = 25,
    int offset = 0,
  });
  Future<List<SalePaymentModel>> listCustomerPayments(
    String businessId,
    String customerId, {
    int limit = 50,
    int offset = 0,
  });
}

class RemoteSaleRepository implements SaleRepository {
  RemoteSaleRepository(this._api);

  final ApiClient _api;

  @override
  Future<SalesSummaryModel> getSummary(String businessId) async {
    final json = await _api.get('/businesses/$businessId/sales/summary')
        as Map<String, dynamic>;
    return SalesSummaryModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<SaleListPage> listSales(
    String businessId, {
    String? search,
    String? customerId,
    String? status,
    String? paymentStatus,
    int limit = 25,
    int offset = 0,
  }) async {
    final query = <String, dynamic>{'limit': limit, 'offset': offset};
    if (search != null && search.trim().isNotEmpty) {
      query['search'] = search.trim();
    }
    if (customerId != null && customerId.isNotEmpty) {
      query['customer_id'] = customerId;
    }
    if (status != null && status.isNotEmpty) {
      query['status'] = status;
    }
    if (paymentStatus != null && paymentStatus.isNotEmpty) {
      query['payment_status'] = paymentStatus;
    }

    final json = await _api.get(
      '/businesses/$businessId/sales',
      queryParameters: query,
    ) as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    final meta = json['meta'] as Map<String, dynamic>;
    return SaleListPage(
      items: list
          .map((e) => SaleModel.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      total: (meta['total'] as num).toInt(),
    );
  }

  @override
  Future<SaleModel> getSale(String businessId, String saleId) async {
    final json = await _api.get('/businesses/$businessId/sales/$saleId')
        as Map<String, dynamic>;
    return SaleModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<SaleModel> createSale(String businessId, SaleCreateInput input) async {
    final json = await _api.post(
      '/businesses/$businessId/sales',
      data: input.toJson(),
    ) as Map<String, dynamic>;
    return SaleModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<SaleModel> completeSale(
    String businessId,
    String saleId, {
    SalePaymentInput? initialPayment,
  }) async {
    final json = await _api.post(
      '/businesses/$businessId/sales/$saleId/complete',
      data: {
        if (initialPayment != null) 'initial_payment': initialPayment.toJson(),
      },
    ) as Map<String, dynamic>;
    return SaleModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<SaleModel> cancelSale(
    String businessId,
    String saleId, {
    required String reason,
  }) async {
    final json = await _api.post(
      '/businesses/$businessId/sales/$saleId/cancel',
      data: {'reason': reason.trim()},
    ) as Map<String, dynamic>;
    return SaleModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<SalePaymentModel> recordPayment(
    String businessId,
    String saleId,
    SalePaymentInput input,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/sales/$saleId/payments',
      data: input.toJson(),
    ) as Map<String, dynamic>;
    return SalePaymentModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<SaleListPage> listCustomerSales(
    String businessId,
    String customerId, {
    int limit = 25,
    int offset = 0,
  }) async {
    final json = await _api.get(
      '/businesses/$businessId/customers/$customerId/sales',
      queryParameters: {'limit': limit, 'offset': offset},
    ) as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    final meta = json['meta'] as Map<String, dynamic>;
    return SaleListPage(
      items: list
          .map((e) => SaleModel.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      total: (meta['total'] as num).toInt(),
    );
  }

  @override
  Future<List<SalePaymentModel>> listCustomerPayments(
    String businessId,
    String customerId, {
    int limit = 50,
    int offset = 0,
  }) async {
    final json = await _api.get(
      '/businesses/$businessId/customers/$customerId/payments',
      queryParameters: {'limit': limit, 'offset': offset},
    ) as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    return list
        .map((e) => SalePaymentModel.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }
}

final saleRepositoryProvider = Provider<SaleRepository>(
  (ref) => RemoteSaleRepository(ref.watch(apiClientProvider)),
);
