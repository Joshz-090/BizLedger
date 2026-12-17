import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/dashboard/data/dashboard_repository.dart';
import 'package:bizledger/features/inventory/presentation/inventory_controller.dart';
import 'package:bizledger/features/products/data/product_repository.dart';
import 'package:bizledger/features/products/domain/product_model.dart';

class ProductFilter {
  const ProductFilter({
    this.search = '',
    this.categoryId,
    this.lowStockOnly = false,
    this.includeArchived = false,
  });

  final String search;
  final String? categoryId;
  final bool lowStockOnly;
  final bool includeArchived;

  ProductFilter copyWith({
    String? search,
    String? categoryId,
    bool clearCategory = false,
    bool? lowStockOnly,
    bool? includeArchived,
  }) {
    return ProductFilter(
      search: search ?? this.search,
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      lowStockOnly: lowStockOnly ?? this.lowStockOnly,
      includeArchived: includeArchived ?? this.includeArchived,
    );
  }
}

class ProductFilterController extends Notifier<ProductFilter> {
  @override
  ProductFilter build() => const ProductFilter();

  void setSearch(String search) => state = state.copyWith(search: search);

  void setCategory(String? categoryId) => state = categoryId == null
      ? state.copyWith(clearCategory: true)
      : state.copyWith(categoryId: categoryId);

  void setLowStockOnly(bool value) =>
      state = state.copyWith(lowStockOnly: value);

  void setIncludeArchived(bool value) =>
      state = state.copyWith(includeArchived: value);

  void reset() => state = const ProductFilter();
}

final productFilterProvider =
    NotifierProvider<ProductFilterController, ProductFilter>(
  ProductFilterController.new,
);

class PaginatedProductsState {
  const PaginatedProductsState({
    required this.items,
    required this.total,
    this.isLoadingMore = false,
  });

  final List<ProductModel> items;
  final int total;
  final bool isLoadingMore;

  bool get hasMore => items.length < total;
}

class ProductsNotifier extends AutoDisposeAsyncNotifier<PaginatedProductsState> {
  static const int pageSize = 25;

  @override
  Future<PaginatedProductsState> build() async {
    final business = ref.watch(activeBusinessProvider);
    if (business == null) {
      return const PaginatedProductsState(items: [], total: 0);
    }
    final filter = ref.watch(productFilterProvider);
    final page = await ref.read(productRepositoryProvider).listProducts(
          business.id,
          search: filter.search,
          categoryId: filter.categoryId,
          lowStockOnly: filter.lowStockOnly,
          includeArchived: filter.includeArchived,
          limit: pageSize,
          offset: 0,
        );
    return PaginatedProductsState(items: page.items, total: page.total);
  }

  Future<void> loadMore() async {
    final current = state.valueOrNull;
    final business = ref.read(activeBusinessProvider);
    if (current == null ||
        business == null ||
        current.isLoadingMore ||
        !current.hasMore) {
      return;
    }

    state = AsyncData(
      PaginatedProductsState(
        items: current.items,
        total: current.total,
        isLoadingMore: true,
      ),
    );
    try {
      final filter = ref.read(productFilterProvider);
      final nextPage = await ref.read(productRepositoryProvider).listProducts(
            business.id,
            search: filter.search,
            categoryId: filter.categoryId,
            lowStockOnly: filter.lowStockOnly,
            includeArchived: filter.includeArchived,
            limit: pageSize,
            offset: current.items.length,
          );
      state = AsyncData(
        PaginatedProductsState(
          items: [...current.items, ...nextPage.items],
          total: nextPage.total,
          isLoadingMore: false,
        ),
      );
    } catch (err, st) {
      state = AsyncError(err, st);
    }
  }
}

final productsProvider =
    AsyncNotifierProvider.autoDispose<ProductsNotifier, PaginatedProductsState>(
  ProductsNotifier.new,
);

final productDetailProvider = FutureProvider.autoDispose
    .family<ProductModel, String>((ref, productId) async {
  final business = ref.watch(activeBusinessProvider);
  if (business == null) {
    throw StateError('No active business selected');
  }
  return ref.read(productRepositoryProvider).getProduct(business.id, productId);
});

class ProductActions {
  ProductActions(this._ref);
  final Ref _ref;

  String get _businessId {
    final biz = _ref.read(activeBusinessProvider);
    if (biz == null) throw StateError('No active business selected');
    return biz.id;
  }

  Future<ProductModel> create(ProductCreateInput input) async {
    final created = await _ref
        .read(productRepositoryProvider)
        .createProduct(_businessId, input);
    _invalidateAll(created.id);
    return created;
  }

  Future<ProductModel> update(
    String productId,
    ProductUpdateInput input,
  ) async {
    final updated = await _ref
        .read(productRepositoryProvider)
        .updateProduct(_businessId, productId, input);
    _invalidateAll(productId);
    return updated;
  }

  Future<ProductModel> setArchived(
    String productId, {
    required bool archived,
  }) async {
    final repo = _ref.read(productRepositoryProvider);
    final updated = archived
        ? await repo.archiveProduct(_businessId, productId)
        : await repo.unarchiveProduct(_businessId, productId);
    _invalidateAll(productId);
    return updated;
  }

  void _invalidateAll(String productId) {
    _ref.invalidate(productsProvider);
    _ref.invalidate(productDetailProvider(productId));
    _ref.invalidate(inventorySummaryProvider);
    _ref.invalidate(dashboardOverviewProvider);
    _ref.invalidate(inventoryMovementsProvider(null));
    _ref.invalidate(inventoryMovementsProvider(productId));
  }
}

final productActionsProvider = Provider<ProductActions>(
  (ref) => ProductActions(ref),
);
