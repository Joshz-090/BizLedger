import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/categories/data/category_repository.dart';
import 'package:bizledger/features/categories/domain/category_model.dart';
import 'package:bizledger/features/dashboard/data/dashboard_repository.dart';
import 'package:bizledger/features/inventory/presentation/inventory_controller.dart';

class CategoryQuery {
  const CategoryQuery({this.search = '', this.includeArchived = false});

  final String search;
  final bool includeArchived;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CategoryQuery &&
          search == other.search &&
          includeArchived == other.includeArchived;

  @override
  int get hashCode => Object.hash(search, includeArchived);
}

final categorySearchProvider = StateProvider<String>((ref) => '');

final categoriesProvider = FutureProvider.autoDispose
    .family<List<CategoryModel>, bool>((ref, includeArchived) async {
  final business = ref.watch(activeBusinessProvider);
  if (business == null) return const [];
  final search = ref.watch(categorySearchProvider);
  return ref.read(categoryRepositoryProvider).listCategories(
        business.id,
        search: search,
        includeArchived: includeArchived,
      );
});

class CategoryActions {
  CategoryActions(this._ref);
  final Ref _ref;

  String get _businessId {
    final biz = _ref.read(activeBusinessProvider);
    if (biz == null) throw StateError('No active business selected');
    return biz.id;
  }

  Future<CategoryModel> create({
    required String name,
    String? description,
    String? parentCategoryId,
  }) async {
    final created = await _ref.read(categoryRepositoryProvider).createCategory(
          _businessId,
          name: name,
          description: description,
          parentCategoryId: parentCategoryId,
        );
    _invalidate();
    return created;
  }

  Future<CategoryModel> update(
    String categoryId, {
    String? name,
    String? description,
    String? parentCategoryId,
    bool includeParent = false,
  }) async {
    final updated = await _ref.read(categoryRepositoryProvider).updateCategory(
          _businessId,
          categoryId,
          name: name,
          description: description,
          parentCategoryId: parentCategoryId,
          includeParent: includeParent,
        );
    _invalidate();
    return updated;
  }

  Future<void> setArchived(String categoryId, {required bool archived}) async {
    final repo = _ref.read(categoryRepositoryProvider);
    if (archived) {
      await repo.archiveCategory(_businessId, categoryId);
    } else {
      await repo.unarchiveCategory(_businessId, categoryId);
    }
    _invalidate();
  }

  void _invalidate() {
    _ref.invalidate(categoriesProvider(false));
    _ref.invalidate(categoriesProvider(true));
    _ref.invalidate(inventorySummaryProvider);
    _ref.invalidate(dashboardOverviewProvider);
  }
}

final categoryActionsProvider = Provider<CategoryActions>(
  (ref) => CategoryActions(ref),
);
