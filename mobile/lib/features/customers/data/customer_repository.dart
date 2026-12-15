import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/core/api/api_client.dart';
import 'package:bizledger/features/authentication/data/auth_repository.dart';
import 'package:bizledger/features/customers/domain/customer_model.dart';

class CustomerListPage {
  const CustomerListPage({required this.items, required this.total});

  final List<CustomerModel> items;
  final int total;
}

abstract class CustomerRepository {
  Future<CustomerListPage> listCustomers(
    String businessId, {
    String? search,
    String? customerType,
    bool includeInactive = false,
    int limit = 50,
    int offset = 0,
  });

  Future<CustomerModel> getCustomer(String businessId, String customerId);
  Future<CustomerModel> createCustomer(
    String businessId,
    CustomerCreateInput input,
  );
  Future<CustomerModel> updateCustomer(
    String businessId,
    String customerId,
    CustomerUpdateInput input,
  );
}

class RemoteCustomerRepository implements CustomerRepository {
  RemoteCustomerRepository(this._api);

  final ApiClient _api;

  @override
  Future<CustomerListPage> listCustomers(
    String businessId, {
    String? search,
    String? customerType,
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
    if (customerType != null && customerType.isNotEmpty) {
      query['customer_type'] = customerType;
    }

    final json = await _api.get(
      '/businesses/$businessId/customers',
      queryParameters: query,
    ) as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    final meta = json['meta'] as Map<String, dynamic>;
    return CustomerListPage(
      items: list
          .map((e) => CustomerModel.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      total: (meta['total'] as num).toInt(),
    );
  }

  @override
  Future<CustomerModel> getCustomer(
    String businessId,
    String customerId,
  ) async {
    final json = await _api.get(
      '/businesses/$businessId/customers/$customerId',
    ) as Map<String, dynamic>;
    return CustomerModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<CustomerModel> createCustomer(
    String businessId,
    CustomerCreateInput input,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/customers',
      data: input.toJson(),
    ) as Map<String, dynamic>;
    return CustomerModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<CustomerModel> updateCustomer(
    String businessId,
    String customerId,
    CustomerUpdateInput input,
  ) async {
    final json = await _api.patch(
      '/businesses/$businessId/customers/$customerId',
      data: input.toJson(),
    ) as Map<String, dynamic>;
    return CustomerModel.fromJson(json['data'] as Map<String, dynamic>);
  }
}

final customerRepositoryProvider = Provider<CustomerRepository>(
  (ref) => RemoteCustomerRepository(ref.watch(apiClientProvider)),
);
