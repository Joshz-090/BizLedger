import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/core/api/api_client.dart';
import 'package:bizledger/features/authentication/data/auth_repository.dart';
import 'package:bizledger/features/inventory/domain/inventory_models.dart';

class MovementListPage {
  const MovementListPage({required this.items, required this.total});

  final List<InventoryMovementModel> items;
  final int total;
}

abstract class InventoryRepository {
  Future<InventorySummaryModel> getSummary(String businessId);
  Future<MovementListPage> listMovements(
    String businessId, {
    String? productId,
    int limit = 50,
    int offset = 0,
  });
  Future<InventoryMovementModel> adjustStock(
    String businessId,
    StockAdjustmentInput input,
  );
}

class RemoteInventoryRepository implements InventoryRepository {
  RemoteInventoryRepository(this._api);

  final ApiClient _api;

  @override
  Future<InventorySummaryModel> getSummary(String businessId) async {
    final json = await _api.get(
      '/businesses/$businessId/inventory/summary',
    ) as Map<String, dynamic>;
    return InventorySummaryModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<MovementListPage> listMovements(
    String businessId, {
    String? productId,
    int limit = 50,
    int offset = 0,
  }) async {
    final query = <String, dynamic>{
      'limit': limit,
      'offset': offset,
    };
    if (productId != null && productId.isNotEmpty) {
      query['product_id'] = productId;
    }

    final json = await _api.get(
      '/businesses/$businessId/inventory/movements',
      queryParameters: query,
    ) as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    final meta = json['meta'] as Map<String, dynamic>;
    return MovementListPage(
      items: list
          .map(
            (e) => InventoryMovementModel.fromJson(e as Map<String, dynamic>),
          )
          .toList(growable: false),
      total: (meta['total'] as num).toInt(),
    );
  }

  @override
  Future<InventoryMovementModel> adjustStock(
    String businessId,
    StockAdjustmentInput input,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/inventory/adjustments',
      data: input.toJson(),
    ) as Map<String, dynamic>;
    return InventoryMovementModel.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }
}

final inventoryRepositoryProvider = Provider<InventoryRepository>(
  (ref) => RemoteInventoryRepository(ref.watch(apiClientProvider)),
);
