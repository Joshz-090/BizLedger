import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/core/api/api_client.dart';
import 'package:bizledger/features/authentication/data/auth_repository.dart';
import 'package:bizledger/features/products/domain/product_model.dart';

class ProductListPage {
  const ProductListPage({required this.items, required this.total});

  final List<ProductModel> items;
  final int total;
}

abstract class ProductRepository {
  Future<ProductListPage> listProducts(
    String businessId, {
    String? search,
    String? categoryId,
    bool lowStockOnly = false,
    bool includeArchived = false,
    int limit = 100,
    int offset = 0,
  });

  Future<ProductModel> getProduct(String businessId, String productId);
  Future<ProductModel> createProduct(
    String businessId,
    ProductCreateInput input,
  );
  Future<ProductModel> updateProduct(
    String businessId,
    String productId,
    ProductUpdateInput input,
  );
  Future<ProductModel> archiveProduct(String businessId, String productId);
  Future<ProductModel> unarchiveProduct(String businessId, String productId);
}

class RemoteProductRepository implements ProductRepository {
  RemoteProductRepository(this._api);

  final ApiClient _api;

  @override
  Future<ProductListPage> listProducts(
    String businessId, {
    String? search,
    String? categoryId,
    bool lowStockOnly = false,
    bool includeArchived = false,
    int limit = 100,
    int offset = 0,
  }) async {
    final query = <String, dynamic>{
      'low_stock_only': lowStockOnly,
      'include_archived': includeArchived,
      'limit': limit,
      'offset': offset,
    };
    if (search != null && search.trim().isNotEmpty) {
      query['search'] = search.trim();
    }
    if (categoryId != null && categoryId.isNotEmpty) {
      query['category_id'] = categoryId;
    }

    final json = await _api.get(
      '/businesses/$businessId/products',
      queryParameters: query,
    ) as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    final meta = json['meta'] as Map<String, dynamic>;
    return ProductListPage(
      items: list
          .map((e) => ProductModel.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      total: (meta['total'] as num).toInt(),
    );
  }

  @override
  Future<ProductModel> getProduct(String businessId, String productId) async {
    final json = await _api.get(
      '/businesses/$businessId/products/$productId',
    ) as Map<String, dynamic>;
    return ProductModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<ProductModel> createProduct(
    String businessId,
    ProductCreateInput input,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/products',
      data: input.toJson(),
    ) as Map<String, dynamic>;
    return ProductModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<ProductModel> updateProduct(
    String businessId,
    String productId,
    ProductUpdateInput input,
  ) async {
    final json = await _api.patch(
      '/businesses/$businessId/products/$productId',
      data: input.toJson(),
    ) as Map<String, dynamic>;
    return ProductModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<ProductModel> archiveProduct(
    String businessId,
    String productId,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/products/$productId/archive',
    ) as Map<String, dynamic>;
    return ProductModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<ProductModel> unarchiveProduct(
    String businessId,
    String productId,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/products/$productId/unarchive',
    ) as Map<String, dynamic>;
    return ProductModel.fromJson(json['data'] as Map<String, dynamic>);
  }
}

final productRepositoryProvider = Provider<ProductRepository>(
  (ref) => RemoteProductRepository(ref.watch(apiClientProvider)),
);
