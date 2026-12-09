import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/core/api/api_client.dart';
import 'package:bizledger/features/authentication/data/auth_repository.dart';
import 'package:bizledger/features/categories/domain/category_model.dart';

abstract class CategoryRepository {
  Future<List<CategoryModel>> listCategories(
    String businessId, {
    String? search,
    bool includeArchived = false,
  });
  Future<CategoryModel> createCategory(
    String businessId, {
    required String name,
    String? description,
    String? parentCategoryId,
  });
  Future<CategoryModel> updateCategory(
    String businessId,
    String categoryId, {
    String? name,
    String? description,
    String? parentCategoryId,
    bool includeParent = false,
  });
  Future<CategoryModel> archiveCategory(String businessId, String categoryId);
  Future<CategoryModel> unarchiveCategory(String businessId, String categoryId);
}

class RemoteCategoryRepository implements CategoryRepository {
  RemoteCategoryRepository(this._api);

  final ApiClient _api;

  @override
  Future<List<CategoryModel>> listCategories(
    String businessId, {
    String? search,
    bool includeArchived = false,
  }) async {
    final query = <String, dynamic>{'include_archived': includeArchived};
    if (search != null && search.trim().isNotEmpty) {
      query['search'] = search.trim();
    }
    final json = await _api.get(
      '/businesses/$businessId/categories',
      queryParameters: query,
    ) as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    return list
        .map((e) => CategoryModel.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  @override
  Future<CategoryModel> createCategory(
    String businessId, {
    required String name,
    String? description,
    String? parentCategoryId,
  }) async {
    final json = await _api.post(
      '/businesses/$businessId/categories',
      data: {
        'name': name.trim(),
        if (description != null && description.trim().isNotEmpty)
          'description': description.trim(),
        if (parentCategoryId != null) 'parent_category_id': parentCategoryId,
      },
    ) as Map<String, dynamic>;
    return CategoryModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<CategoryModel> updateCategory(
    String businessId,
    String categoryId, {
    String? name,
    String? description,
    String? parentCategoryId,
    bool includeParent = false,
  }) async {
    final payload = <String, dynamic>{};
    if (name != null) payload['name'] = name.trim();
    if (description != null) {
      payload['description'] =
          description.trim().isEmpty ? null : description.trim();
    }
    if (includeParent) {
      payload['parent_category_id'] = parentCategoryId;
    }
    final json = await _api.patch(
      '/businesses/$businessId/categories/$categoryId',
      data: payload,
    ) as Map<String, dynamic>;
    return CategoryModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<CategoryModel> archiveCategory(
    String businessId,
    String categoryId,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/categories/$categoryId/archive',
    ) as Map<String, dynamic>;
    return CategoryModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<CategoryModel> unarchiveCategory(
    String businessId,
    String categoryId,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/categories/$categoryId/unarchive',
    ) as Map<String, dynamic>;
    return CategoryModel.fromJson(json['data'] as Map<String, dynamic>);
  }
}

final categoryRepositoryProvider = Provider<CategoryRepository>(
  (ref) => RemoteCategoryRepository(ref.watch(apiClientProvider)),
);
