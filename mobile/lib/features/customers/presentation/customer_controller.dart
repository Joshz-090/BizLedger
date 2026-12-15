import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/customers/data/customer_repository.dart';
import 'package:bizledger/features/customers/domain/customer_model.dart';

class CustomerFilter {
  const CustomerFilter({
    this.search = '',
    this.customerType,
    this.includeInactive = false,
  });

  final String search;
  final String? customerType;
  final bool includeInactive;

  CustomerFilter copyWith({
    String? search,
    String? customerType,
    bool clearType = false,
    bool? includeInactive,
  }) {
    return CustomerFilter(
      search: search ?? this.search,
      customerType: clearType ? null : (customerType ?? this.customerType),
      includeInactive: includeInactive ?? this.includeInactive,
    );
  }
}

class CustomerFilterController extends Notifier<CustomerFilter> {
  @override
  CustomerFilter build() => const CustomerFilter();

  void setSearch(String search) => state = state.copyWith(search: search);
  void setCustomerType(String? type) => state = type == null
      ? state.copyWith(clearType: true)
      : state.copyWith(customerType: type);
  void setIncludeInactive(bool value) =>
      state = state.copyWith(includeInactive: value);
  void reset() => state = const CustomerFilter();
}

final customerFilterProvider =
    NotifierProvider<CustomerFilterController, CustomerFilter>(
  CustomerFilterController.new,
);

class PaginatedCustomersState {
  const PaginatedCustomersState({
    required this.items,
    required this.total,
    this.isLoadingMore = false,
  });

  final List<CustomerModel> items;
  final int total;
  final bool isLoadingMore;

  bool get hasMore => items.length < total;
}

class CustomersNotifier
    extends AutoDisposeAsyncNotifier<PaginatedCustomersState> {
  static const int pageSize = 25;

  @override
  Future<PaginatedCustomersState> build() async {
    final business = ref.watch(activeBusinessProvider);
    if (business == null) {
      return const PaginatedCustomersState(items: [], total: 0);
    }
    final filter = ref.watch(customerFilterProvider);
    final page = await ref.read(customerRepositoryProvider).listCustomers(
          business.id,
          search: filter.search,
          customerType: filter.customerType,
          includeInactive: filter.includeInactive,
          limit: pageSize,
          offset: 0,
        );
    return PaginatedCustomersState(items: page.items, total: page.total);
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
      PaginatedCustomersState(
        items: current.items,
        total: current.total,
        isLoadingMore: true,
      ),
    );
    final filter = ref.read(customerFilterProvider);
    try {
      final nextPage = await ref.read(customerRepositoryProvider).listCustomers(
            business.id,
            search: filter.search,
            customerType: filter.customerType,
            includeInactive: filter.includeInactive,
            limit: pageSize,
            offset: current.items.length,
          );
      state = AsyncData(
        PaginatedCustomersState(
          items: [...current.items, ...nextPage.items],
          total: nextPage.total,
        ),
      );
    } catch (exc, st) {
      state = AsyncError(exc, st);
    }
  }

  Future<CustomerModel> createCustomer(CustomerCreateInput input) async {
    final business = ref.read(activeBusinessProvider)!;
    final created = await ref
        .read(customerRepositoryProvider)
        .createCustomer(business.id, input);
    ref.invalidateSelf();
    return created;
  }

  Future<CustomerModel> updateCustomer(
    String customerId,
    CustomerUpdateInput input,
  ) async {
    final business = ref.read(activeBusinessProvider)!;
    final updated = await ref
        .read(customerRepositoryProvider)
        .updateCustomer(business.id, customerId, input);
    ref.invalidateSelf();
    ref.invalidate(customerDetailProvider(customerId));
    return updated;
  }
}

final customersProvider =
    AutoDisposeAsyncNotifierProvider<CustomersNotifier, PaginatedCustomersState>(
  CustomersNotifier.new,
);

final customerDetailProvider =
    FutureProvider.autoDispose.family<CustomerModel?, String>((ref, id) async {
  final business = ref.watch(activeBusinessProvider);
  if (business == null) return null;
  return ref.read(customerRepositoryProvider).getCustomer(business.id, id);
});
