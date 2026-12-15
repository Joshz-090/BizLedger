import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/core/api/api_client.dart';
import 'package:bizledger/features/authentication/data/auth_repository.dart';
import 'package:bizledger/features/purchases/domain/purchase_model.dart';
import 'package:bizledger/features/sales/domain/sale_model.dart';

class PurchaseListPage {
  const PurchaseListPage({required this.items, required this.total});

  final List<PurchaseModel> items;
  final int total;
}

abstract class PurchaseRepository {
  Future<PurchasesSummaryModel> getSummary(String businessId);
  Future<PurchaseListPage> listPurchases(
    String businessId, {
    String? search,
    String? supplierId,
    String? status,
    String? paymentStatus,
    int limit = 25,
    int offset = 0,
  });
  Future<PurchaseModel> getPurchase(String businessId, String purchaseId);
  Future<PurchaseModel> createPurchase(
    String businessId,
    PurchaseCreateInput input,
  );
  Future<PurchaseModel> updateStatus(
    String businessId,
    String purchaseId,
    String status, {
    SalePaymentInput? initialPayment,
  });
  Future<PurchaseModel> cancelPurchase(
    String businessId,
    String purchaseId, {
    required String reason,
  });
  Future<PurchasePaymentModel> recordPayment(
    String businessId,
    String purchaseId,
    SalePaymentInput input,
  );
  Future<PurchaseListPage> listSupplierPurchases(
    String businessId,
    String supplierId, {
    int limit = 25,
    int offset = 0,
  });
  Future<List<PurchasePaymentModel>> listSupplierPayments(
    String businessId,
    String supplierId, {
    int limit = 50,
    int offset = 0,
  });
}

class RemotePurchaseRepository implements PurchaseRepository {
  RemotePurchaseRepository(this._api);

  final ApiClient _api;

  @override
  Future<PurchasesSummaryModel> getSummary(String businessId) async {
    final json = await _api.get('/businesses/$businessId/purchases/summary')
        as Map<String, dynamic>;
    return PurchasesSummaryModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<PurchaseListPage> listPurchases(
    String businessId, {
    String? search,
    String? supplierId,
    String? status,
    String? paymentStatus,
    int limit = 25,
    int offset = 0,
  }) async {
    final query = <String, dynamic>{'limit': limit, 'offset': offset};
    if (search != null && search.trim().isNotEmpty) {
      query['search'] = search.trim();
    }
    if (supplierId != null && supplierId.isNotEmpty) {
      query['supplier_id'] = supplierId;
    }
    if (status != null && status.isNotEmpty) {
      query['status'] = status;
    }
    if (paymentStatus != null && paymentStatus.isNotEmpty) {
      query['payment_status'] = paymentStatus;
    }

    final json = await _api.get(
      '/businesses/$businessId/purchases',
      queryParameters: query,
    ) as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    final meta = json['meta'] as Map<String, dynamic>;
    return PurchaseListPage(
      items: list
          .map((e) => PurchaseModel.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      total: (meta['total'] as num).toInt(),
    );
  }

  @override
  Future<PurchaseModel> getPurchase(
    String businessId,
    String purchaseId,
  ) async {
    final json = await _api.get(
      '/businesses/$businessId/purchases/$purchaseId',
    ) as Map<String, dynamic>;
    return PurchaseModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<PurchaseModel> createPurchase(
    String businessId,
    PurchaseCreateInput input,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/purchases',
      data: input.toJson(),
    ) as Map<String, dynamic>;
    return PurchaseModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<PurchaseModel> updateStatus(
    String businessId,
    String purchaseId,
    String status, {
    SalePaymentInput? initialPayment,
  }) async {
    final json = await _api.patch(
      '/businesses/$businessId/purchases/$purchaseId/status',
      data: {
        'status': status,
        if (initialPayment != null) 'initial_payment': initialPayment.toJson(),
      },
    ) as Map<String, dynamic>;
    return PurchaseModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<PurchaseModel> cancelPurchase(
    String businessId,
    String purchaseId, {
    required String reason,
  }) async {
    final json = await _api.post(
      '/businesses/$businessId/purchases/$purchaseId/cancel',
      data: {'reason': reason.trim()},
    ) as Map<String, dynamic>;
    return PurchaseModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<PurchasePaymentModel> recordPayment(
    String businessId,
    String purchaseId,
    SalePaymentInput input,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/purchases/$purchaseId/payments',
      data: input.toJson(),
    ) as Map<String, dynamic>;
    return PurchasePaymentModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<PurchaseListPage> listSupplierPurchases(
    String businessId,
    String supplierId, {
    int limit = 25,
    int offset = 0,
  }) async {
    final json = await _api.get(
      '/businesses/$businessId/suppliers/$supplierId/purchases',
      queryParameters: {'limit': limit, 'offset': offset},
    ) as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    final meta = json['meta'] as Map<String, dynamic>;
    return PurchaseListPage(
      items: list
          .map((e) => PurchaseModel.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      total: (meta['total'] as num).toInt(),
    );
  }

  @override
  Future<List<PurchasePaymentModel>> listSupplierPayments(
    String businessId,
    String supplierId, {
    int limit = 50,
    int offset = 0,
  }) async {
    final json = await _api.get(
      '/businesses/$businessId/suppliers/$supplierId/payments',
      queryParameters: {'limit': limit, 'offset': offset},
    ) as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    return list
        .map((e) => PurchasePaymentModel.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }
}

final purchaseRepositoryProvider = Provider<PurchaseRepository>(
  (ref) => RemotePurchaseRepository(ref.watch(apiClientProvider)),
);
