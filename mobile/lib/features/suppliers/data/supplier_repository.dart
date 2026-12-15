import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/core/api/api_client.dart';
import 'package:bizledger/features/authentication/data/auth_repository.dart';
import 'package:bizledger/features/suppliers/domain/supplier_model.dart';

class SupplierListPage {
  const SupplierListPage({required this.items, required this.total});

  final List<SupplierModel> items;
  final int total;
}

abstract class SupplierRepository {
  Future<SupplierListPage> listSuppliers(
    String businessId, {
    String? search,
    bool includeInactive = false,
    int limit = 50,
    int offset = 0,
  });

  Future<SupplierModel> getSupplier(String businessId, String supplierId);
  Future<SupplierModel> createSupplier(
    String businessId,
    SupplierCreateInput input,
  );
  Future<SupplierModel> updateSupplier(
    String businessId,
    String supplierId,
    SupplierUpdateInput input,
  );
}

class RemoteSupplierRepository implements SupplierRepository {
  RemoteSupplierRepository(this._api);

  final ApiClient _api;

  @override
  Future<SupplierListPage> listSuppliers(
    String businessId, {
    String? search,
    bool includeInactive = false,
    int limit = 50,
    int offset = 0,
  }) async {
    final query = <String, dynamic>{
      'include_inactive': includeInactive,
      'limit': limit,
      'offset': offset,
    };
    if (search != null && search.trim().isNotEmpty) {
      query['search'] = search.trim();
    }

    final json = await _api.get(
      '/businesses/$businessId/suppliers',
      queryParameters: query,
    ) as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    final meta = json['meta'] as Map<String, dynamic>;
    return SupplierListPage(
      items: list
          .map((e) => SupplierModel.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      total: (meta['total'] as num).toInt(),
    );
  }

  @override
  Future<SupplierModel> getSupplier(
    String businessId,
    String supplierId,
  ) async {
    final json = await _api.get(
      '/businesses/$businessId/suppliers/$supplierId',
    ) as Map<String, dynamic>;
    return SupplierModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<SupplierModel> createSupplier(
    String businessId,
    SupplierCreateInput input,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/suppliers',
      data: input.toJson(),
    ) as Map<String, dynamic>;
    return SupplierModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<SupplierModel> updateSupplier(
    String businessId,
    String supplierId,
    SupplierUpdateInput input,
  ) async {
    final json = await _api.patch(
      '/businesses/$businessId/suppliers/$supplierId',
      data: input.toJson(),
    ) as Map<String, dynamic>;
    return SupplierModel.fromJson(json['data'] as Map<String, dynamic>);
  }
}

final supplierRepositoryProvider = Provider<SupplierRepository>(
  (ref) => RemoteSupplierRepository(ref.watch(apiClientProvider)),
);
