import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/suppliers/data/supplier_repository.dart';
import 'package:bizledger/features/suppliers/domain/supplier_model.dart';

class SupplierFilter {
  const SupplierFilter({
    this.search = '',
    this.includeInactive = false,
  });

  final String search;
  final bool includeInactive;

  SupplierFilter copyWith({
    String? search,
    bool? includeInactive,
  }) {
    return SupplierFilter(
      search: search ?? this.search,
      includeInactive: includeInactive ?? this.includeInactive,
    );
  }
}

class SupplierFilterController extends Notifier<SupplierFilter> {
  @override
  SupplierFilter build() => const SupplierFilter();

  void setSearch(String search) => state = state.copyWith(search: search);
  void setIncludeInactive(bool value) =>
      state = state.copyWith(includeInactive: value);
  void reset() => state = const SupplierFilter();
}

final supplierFilterProvider =
    NotifierProvider<SupplierFilterController, SupplierFilter>(
  SupplierFilterController.new,
);

class PaginatedSuppliersState {
  const PaginatedSuppliersState({
    required this.items,
    required this.total,
    this.isLoadingMore = false,
  });

  final List<SupplierModel> items;
  final int total;
  final bool isLoadingMore;

  bool get hasMore => items.length < total;
}

class SuppliersNotifier
    extends AutoDisposeAsyncNotifier<PaginatedSuppliersState> {
  static const int pageSize = 25;

  @override
  Future<PaginatedSuppliersState> build() async {
    final business = ref.watch(activeBusinessProvider);
    if (business == null) {
      return const PaginatedSuppliersState(items: [], total: 0);
    }
    final filter = ref.watch(supplierFilterProvider);
    final page = await ref.read(supplierRepositoryProvider).listSuppliers(
          business.id,
          search: filter.search,
          includeInactive: filter.includeInactive,
          limit: pageSize,
          offset: 0,
        );
    return PaginatedSuppliersState(items: page.items, total: page.total);
  }

  Future<void> loadMore() async {
    final current = state.valueOrNull;
    final business = ref.read(activeBusinessProvider);
    if (current == null ||
        business == null ||
        !current.hasMore ||
        current.isLoadingMore) {
      return;
    }
    state = AsyncData(
      PaginatedSuppliersState(
        items: current.items,
        total: current.total,
        isLoadingMore: true,
      ),
    );
    final filter = ref.read(supplierFilterProvider);
    try {
      final nextPage = await ref.read(supplierRepositoryProvider).listSuppliers(
            business.id,
            search: filter.search,
            includeInactive: filter.includeInactive,
            limit: pageSize,
            offset: current.items.length,
          );
      state = AsyncData(
        PaginatedSuppliersState(
          items: [...current.items, ...nextPage.items],
          total: nextPage.total,
        ),
      );
    } catch (exc, st) {
      state = AsyncError(exc, st);
    }
  }

  Future<SupplierModel> createSupplier(SupplierCreateInput input) async {
    final business = ref.read(activeBusinessProvider)!;
    final created = await ref
        .read(supplierRepositoryProvider)
        .createSupplier(business.id, input);
    ref.invalidateSelf();
    return created;
  }

  Future<SupplierModel> updateSupplier(
    String supplierId,
    SupplierUpdateInput input,
  ) async {
    final business = ref.read(activeBusinessProvider)!;
    final updated = await ref
        .read(supplierRepositoryProvider)
        .updateSupplier(business.id, supplierId, input);
    ref.invalidateSelf();
    ref.invalidate(supplierDetailProvider(supplierId));
    return updated;
  }
}

final suppliersProvider =
    AutoDisposeAsyncNotifierProvider<SuppliersNotifier, PaginatedSuppliersState>(
  SuppliersNotifier.new,
);

final supplierDetailProvider =
    FutureProvider.autoDispose.family<SupplierModel?, String>((ref, id) async {
  final business = ref.watch(activeBusinessProvider);
  if (business == null) return null;
  return ref.read(supplierRepositoryProvider).getSupplier(business.id, id);
});
