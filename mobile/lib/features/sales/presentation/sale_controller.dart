import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/customers/presentation/customer_controller.dart';
import 'package:bizledger/features/dashboard/data/dashboard_repository.dart';
import 'package:bizledger/features/inventory/presentation/inventory_controller.dart';
import 'package:bizledger/features/products/presentation/product_controller.dart';
import 'package:bizledger/features/sales/data/sale_repository.dart';
import 'package:bizledger/features/sales/domain/sale_model.dart';

class SaleFilter {
  const SaleFilter({
    this.search = '',
    this.status,
    this.paymentStatus,
    this.customerId,
  });

  final String search;
  final String? status;
  final String? paymentStatus;
  final String? customerId;

  SaleFilter copyWith({
    String? search,
    String? status,
    bool clearStatus = false,
    String? paymentStatus,
    bool clearPaymentStatus = false,
    String? customerId,
    bool clearCustomer = false,
  }) {
    return SaleFilter(
      search: search ?? this.search,
      status: clearStatus ? null : (status ?? this.status),
      paymentStatus:
          clearPaymentStatus ? null : (paymentStatus ?? this.paymentStatus),
      customerId: clearCustomer ? null : (customerId ?? this.customerId),
    );
  }
}

class SaleFilterController extends Notifier<SaleFilter> {
  @override
  SaleFilter build() => const SaleFilter();

  void setSearch(String v) => state = state.copyWith(search: v);
  void setStatus(String? s) => state = s == null
      ? state.copyWith(clearStatus: true)
      : state.copyWith(status: s);
  void setPaymentStatus(String? p) => state = p == null
      ? state.copyWith(clearPaymentStatus: true)
      : state.copyWith(paymentStatus: p);
  void reset() => state = const SaleFilter();
}

final saleFilterProvider = NotifierProvider<SaleFilterController, SaleFilter>(
  SaleFilterController.new,
);

final salesSummaryProvider =
    FutureProvider.autoDispose<SalesSummaryModel?>((ref) async {
  final business = ref.watch(activeBusinessProvider);
  if (business == null) return null;
  return ref.read(saleRepositoryProvider).getSummary(business.id);
});

class PaginatedSalesState {
  const PaginatedSalesState({
    required this.items,
    required this.total,
    this.isLoadingMore = false,
  });

  final List<SaleModel> items;
  final int total;
  final bool isLoadingMore;

  bool get hasMore => items.length < total;
}

class SalesNotifier extends AutoDisposeAsyncNotifier<PaginatedSalesState> {
  static const int pageSize = 25;

  @override
  Future<PaginatedSalesState> build() async {
    final business = ref.watch(activeBusinessProvider);
    if (business == null) {
      return const PaginatedSalesState(items: [], total: 0);
    }
    final filter = ref.watch(saleFilterProvider);
    final page = await ref.read(saleRepositoryProvider).listSales(
          business.id,
          search: filter.search,
          status: filter.status,
          paymentStatus: filter.paymentStatus,
          customerId: filter.customerId,
          limit: pageSize,
          offset: 0,
        );
    return PaginatedSalesState(items: page.items, total: page.total);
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
      PaginatedSalesState(
        items: current.items,
        total: current.total,
        isLoadingMore: true,
      ),
    );
    final filter = ref.read(saleFilterProvider);
    try {
      final next = await ref.read(saleRepositoryProvider).listSales(
            business.id,
            search: filter.search,
            status: filter.status,
            paymentStatus: filter.paymentStatus,
            customerId: filter.customerId,
            limit: pageSize,
            offset: current.items.length,
          );
      state = AsyncData(
        PaginatedSalesState(
          items: [...current.items, ...next.items],
          total: next.total,
        ),
      );
    } catch (exc, st) {
      state = AsyncError(exc, st);
    }
  }

  void _invalidateAfterSaleMutation(String? saleId, String? customerId) {
    ref.invalidateSelf();
    ref.invalidate(salesSummaryProvider);
    ref.invalidate(productsProvider);
    ref.invalidate(inventorySummaryProvider);
    ref.invalidate(dashboardOverviewProvider);
    ref.invalidate(inventoryMovementsProvider);
    ref.invalidate(customersProvider);
    if (saleId != null) {
      ref.invalidate(saleDetailProvider(saleId));
    }
    if (customerId != null) {
      ref.invalidate(customerDetailProvider(customerId));
      ref.invalidate(customerSalesHistoryProvider(customerId));
      ref.invalidate(customerPaymentHistoryProvider(customerId));
    }
  }

  Future<SaleModel> createSale(SaleCreateInput input) async {
    final business = ref.read(activeBusinessProvider)!;
    final created =
        await ref.read(saleRepositoryProvider).createSale(business.id, input);
    _invalidateAfterSaleMutation(created.id, created.customerId);
    return created;
  }

  Future<SaleModel> completeSale(
    String saleId, {
    SalePaymentInput? initialPayment,
  }) async {
    final business = ref.read(activeBusinessProvider)!;
    final completed = await ref
        .read(saleRepositoryProvider)
        .completeSale(business.id, saleId, initialPayment: initialPayment);
    _invalidateAfterSaleMutation(completed.id, completed.customerId);
    return completed;
  }

  Future<SaleModel> cancelSale(String saleId, String reason) async {
    final business = ref.read(activeBusinessProvider)!;
    final cancelled = await ref
        .read(saleRepositoryProvider)
        .cancelSale(business.id, saleId, reason: reason);
    _invalidateAfterSaleMutation(cancelled.id, cancelled.customerId);
    return cancelled;
  }

  Future<SalePaymentModel> recordPayment(
    String saleId,
    SalePaymentInput input, {
    String? customerId,
  }) async {
    final business = ref.read(activeBusinessProvider)!;
    final payment = await ref
        .read(saleRepositoryProvider)
        .recordPayment(business.id, saleId, input);
    _invalidateAfterSaleMutation(saleId, customerId);
    return payment;
  }
}

final salesProvider =
    AutoDisposeAsyncNotifierProvider<SalesNotifier, PaginatedSalesState>(
  SalesNotifier.new,
);

final saleDetailProvider =
    FutureProvider.autoDispose.family<SaleModel?, String>((ref, id) async {
  final business = ref.watch(activeBusinessProvider);
  if (business == null) return null;
  return ref.read(saleRepositoryProvider).getSale(business.id, id);
});

final customerSalesHistoryProvider =
    FutureProvider.autoDispose.family<List<SaleModel>, String>(
  (ref, customerId) async {
    final business = ref.watch(activeBusinessProvider);
    if (business == null) return const [];
    final page = await ref
        .read(saleRepositoryProvider)
        .listCustomerSales(business.id, customerId);
    return page.items;
  },
);

final customerPaymentHistoryProvider =
    FutureProvider.autoDispose.family<List<SalePaymentModel>, String>(
  (ref, customerId) async {
    final business = ref.watch(activeBusinessProvider);
    if (business == null) return const [];
    return ref
        .read(saleRepositoryProvider)
        .listCustomerPayments(business.id, customerId);
  },
);
