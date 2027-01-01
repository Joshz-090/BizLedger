import 'package:decimal/decimal.dart';

class CustomerModel {
  const CustomerModel({
    required this.id,
    required this.businessId,
    required this.name,
    this.phone,
    this.email,
    this.address,
    required this.customerType,
    this.creditLimit,
    this.notes,
    required this.isActive,
    required this.outstandingBalance,
    required this.totalSalesCount,
    required this.totalSalesAmount,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String businessId;
  final String name;
  final String? phone;
  final String? email;
  final String? address;
  final String customerType;
  final Decimal? creditLimit;
  final String? notes;
  final bool isActive;
  final Decimal outstandingBalance;
  final int totalSalesCount;
  final Decimal totalSalesAmount;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory CustomerModel.fromJson(Map<String, dynamic> json) {
    return CustomerModel(
      id: json['id'] as String,
      businessId: json['business_id'] as String,
      name: json['name'] as String,
      phone: json['phone'] as String?,
      email: json['email'] as String?,
      address: json['address'] as String?,
      customerType: (json['customer_type'] as String?) ?? 'individual',
      creditLimit: json['credit_limit'] != null
          ? Decimal.tryParse('${json['credit_limit']}')
          : null,
      notes: json['notes'] as String?,
      isActive: (json['is_active'] as bool?) ?? true,
      outstandingBalance:
          Decimal.tryParse('${json['outstanding_balance'] ?? 0}') ??
              Decimal.zero,
      totalSalesCount: (json['total_sales_count'] as num?)?.toInt() ?? 0,
      totalSalesAmount:
          Decimal.tryParse('${json['total_sales_amount'] ?? 0}') ??
              Decimal.zero,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }
}

class CustomerCreateInput {
  const CustomerCreateInput({
    required this.name,
    this.phone,
    this.email,
    this.address,
    this.customerType = 'individual',
    this.creditLimit,
    this.notes,
  });

  final String name;
  final String? phone;
  final String? email;
  final String? address;
  final String customerType;
  final Decimal? creditLimit;
  final String? notes;

  Map<String, dynamic> toJson() => {
        'name': name.trim(),
        if (phone != null && phone!.trim().isNotEmpty) 'phone': phone!.trim(),
        if (email != null && email!.trim().isNotEmpty) 'email': email!.trim(),
        if (address != null && address!.trim().isNotEmpty)
          'address': address!.trim(),
        'customer_type': customerType,
        if (creditLimit != null) 'credit_limit': creditLimit!.toStringAsFixed(2),
        if (notes != null && notes!.trim().isNotEmpty) 'notes': notes!.trim(),
      };
}

class CustomerUpdateInput {
  const CustomerUpdateInput({
    this.name,
    this.phone,
    this.email,
    this.address,
    this.customerType,
    this.creditLimit,
    this.clearCreditLimit = false,
    this.notes,
    this.isActive,
  });

  final String? name;
  final String? phone;
  final String? email;
  final String? address;
  final String? customerType;
  final Decimal? creditLimit;
  final bool clearCreditLimit;
  final String? notes;
  final bool? isActive;

  Map<String, dynamic> toJson() => {
        if (name != null) 'name': name!.trim(),
        if (phone != null) 'phone': phone!.trim().isEmpty ? null : phone!.trim(),
        if (email != null) 'email': email!.trim().isEmpty ? null : email!.trim(),
        if (address != null)
          'address': address!.trim().isEmpty ? null : address!.trim(),
        if (customerType != null) 'customer_type': customerType,
        if (clearCreditLimit)
          'credit_limit': null
        else if (creditLimit != null)
          'credit_limit': creditLimit!.toStringAsFixed(2),
        if (notes != null) 'notes': notes!.trim().isEmpty ? null : notes!.trim(),
        if (isActive != null) 'is_active': isActive,
      };
}
