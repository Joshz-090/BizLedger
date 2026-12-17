import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/dashboard/data/dashboard_repository.dart';
import 'package:bizledger/features/inventory/presentation/inventory_controller.dart';
import 'package:bizledger/features/products/presentation/product_controller.dart';
import 'package:bizledger/features/purchases/data/purchase_repository.dart';
import 'package:bizledger/features/purchases/domain/purchase_model.dart';
import 'package:bizledger/features/sales/domain/sale_model.dart';
import 'package:bizledger/features/suppliers/presentation/supplier_controller.dart';

class PurchaseFilter {
  const PurchaseFilter({
    this.search = '',
    this.status,
    this.paymentStatus,
    this.supplierId,
  });

  final String search;
  final String? status;
  final String? paymentStatus;
  final String? supplierId;

  PurchaseFilter copyWith({
    String? search,
    String? status,
    bool clearStatus = false,
    String? paymentStatus,
    bool clearPaymentStatus = false,
    String? supplierId,
    bool clearSupplier = false,
  }) {
    return PurchaseFilter(
      search: search ?? this.search,
      status: clearStatus ? null : (status ?? this.status),
      paymentStatus:
          clearPaymentStatus ? null : (paymentStatus ?? this.paymentStatus),
      supplierId: clearSupplier ? null : (supplierId ?? this.supplierId),
    );
  }
}

class PurchaseFilterController extends Notifier<PurchaseFilter> {
  @override
  PurchaseFilter build() => const PurchaseFilter();

  void setSearch(String v) => state = state.copyWith(search: v);
  void setStatus(String? s) => state = s == null
      ? state.copyWith(clearStatus: true)
      : state.copyWith(status: s);
  void setPaymentStatus(String? p) => state = p == null
      ? state.copyWith(clearPaymentStatus: true)
      : state.copyWith(paymentStatus: p);
  void reset() => state = const PurchaseFilter();
}

final purchaseFilterProvider =
    NotifierProvider<PurchaseFilterController, PurchaseFilter>(
  PurchaseFilterController.new,
);

final purchasesSummaryProvider =
    FutureProvider.autoDispose<PurchasesSummaryModel?>((ref) async {
  final business = ref.watch(activeBusinessProvider);
  if (business == null) return null;
  return ref.read(purchaseRepositoryProvider).getSummary(business.id);
});

class PaginatedPurchasesState {
  const PaginatedPurchasesState({
    required this.items,
    required this.total,
    this.isLoadingMore = false,
  });

  final List<PurchaseModel> items;
  final int total;
  final bool isLoadingMore;

  bool get hasMore => items.length < total;
}

class PurchasesNotifier
    extends AutoDisposeAsyncNotifier<PaginatedPurchasesState> {
  static const int pageSize = 25;

  @override
  Future<PaginatedPurchasesState> build() async {
    final business = ref.watch(activeBusinessProvider);
    if (business == null) {
      return const PaginatedPurchasesState(items: [], total: 0);
    }
    final filter = ref.watch(purchaseFilterProvider);
    final page = await ref.read(purchaseRepositoryProvider).listPurchases(
          business.id,
          search: filter.search,
          status: filter.status,
          paymentStatus: filter.paymentStatus,
          supplierId: filter.supplierId,
          limit: pageSize,
          offset: 0,
        );
    return PaginatedPurchasesState(items: page.items, total: page.total);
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
      PaginatedPurchasesState(
        items: current.items,
        total: current.total,
        isLoadingMore: true,
      ),
    );
    final filter = ref.read(purchaseFilterProvider);
    try {
      final next = await ref.read(purchaseRepositoryProvider).listPurchases(
            business.id,
            search: filter.search,
            status: filter.status,
            paymentStatus: filter.paymentStatus,
            supplierId: filter.supplierId,
            limit: pageSize,
            offset: current.items.length,
          );
      state = AsyncData(
        PaginatedPurchasesState(
          items: [...current.items, ...next.items],
          total: next.total,
        ),
      );
    } catch (exc, st) {
      state = AsyncError(exc, st);
    }
  }

  void _invalidateAfterMutation(String? purchaseId, String? supplierId) {
    ref.invalidateSelf();
    ref.invalidate(purchasesSummaryProvider);
    ref.invalidate(productsProvider);
    ref.invalidate(inventorySummaryProvider);
    ref.invalidate(dashboardOverviewProvider);
    ref.invalidate(inventoryMovementsProvider);
    ref.invalidate(suppliersProvider);
    if (purchaseId != null) {
      ref.invalidate(purchaseDetailProvider(purchaseId));
    }
    if (supplierId != null) {
      ref.invalidate(supplierDetailProvider(supplierId));
      ref.invalidate(supplierPurchasesHistoryProvider(supplierId));
      ref.invalidate(supplierPaymentHistoryProvider(supplierId));
    }
  }

  Future<PurchaseModel> createPurchase(PurchaseCreateInput input) async {
    final business = ref.read(activeBusinessProvider)!;
    final created = await ref
        .read(purchaseRepositoryProvider)
        .createPurchase(business.id, input);
    _invalidateAfterMutation(created.id, created.supplierId);
    return created;
  }

  Future<PurchaseModel> updateStatus(
    String purchaseId,
    String status, {
    SalePaymentInput? initialPayment,
  }) async {
    final business = ref.read(activeBusinessProvider)!;
    final updated = await ref
        .read(purchaseRepositoryProvider)
        .updateStatus(
          business.id,
          purchaseId,
          status,
          initialPayment: initialPayment,
        );
    _invalidateAfterMutation(updated.id, updated.supplierId);
    return updated;
  }

  Future<PurchaseModel> cancelPurchase(String purchaseId, String reason) async {
    final business = ref.read(activeBusinessProvider)!;
    final cancelled = await ref
        .read(purchaseRepositoryProvider)
        .cancelPurchase(business.id, purchaseId, reason: reason);
    _invalidateAfterMutation(cancelled.id, cancelled.supplierId);
    return cancelled;
  }

  Future<PurchasePaymentModel> recordPayment(
    String purchaseId,
    SalePaymentInput input, {
    String? supplierId,
  }) async {
    final business = ref.read(activeBusinessProvider)!;
    final payment = await ref
        .read(purchaseRepositoryProvider)
        .recordPayment(business.id, purchaseId, input);
    _invalidateAfterMutation(purchaseId, supplierId);
    return payment;
  }
}

final purchasesProvider =
    AutoDisposeAsyncNotifierProvider<PurchasesNotifier, PaginatedPurchasesState>(
  PurchasesNotifier.new,
);

final purchaseDetailProvider =
    FutureProvider.autoDispose.family<PurchaseModel?, String>((ref, id) async {
  final business = ref.watch(activeBusinessProvider);
  if (business == null) return null;
  return ref.read(purchaseRepositoryProvider).getPurchase(business.id, id);
});

final supplierPurchasesHistoryProvider =
    FutureProvider.autoDispose.family<List<PurchaseModel>, String>(
  (ref, supplierId) async {
    final business = ref.watch(activeBusinessProvider);
    if (business == null) return const [];
    final page = await ref
        .read(purchaseRepositoryProvider)
        .listSupplierPurchases(business.id, supplierId);
    return page.items;
  },
);

final supplierPaymentHistoryProvider =
    FutureProvider.autoDispose.family<List<PurchasePaymentModel>, String>(
  (ref, supplierId) async {
    final business = ref.watch(activeBusinessProvider);
    if (business == null) return const [];
    return ref
        .read(purchaseRepositoryProvider)
        .listSupplierPayments(business.id, supplierId);
  },
);
