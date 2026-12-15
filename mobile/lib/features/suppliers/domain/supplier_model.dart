import 'package:decimal/decimal.dart';

class SupplierModel {
  const SupplierModel({
    required this.id,
    required this.businessId,
    required this.name,
    this.contactPerson,
    this.phone,
    this.email,
    this.address,
    this.taxId,
    this.notes,
    required this.isActive,
    required this.outstandingBalance,
    required this.totalPurchasesCount,
    required this.totalPurchasesAmount,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String businessId;
  final String name;
  final String? contactPerson;
  final String? phone;
  final String? email;
  final String? address;
  final String? taxId;
  final String? notes;
  final bool isActive;
  final Decimal outstandingBalance;
  final int totalPurchasesCount;
  final Decimal totalPurchasesAmount;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory SupplierModel.fromJson(Map<String, dynamic> json) {
    return SupplierModel(
      id: json['id'] as String,
      businessId: json['business_id'] as String,
      name: json['name'] as String,
      contactPerson: json['contact_person'] as String?,
      phone: json['phone'] as String?,
      email: json['email'] as String?,
      address: json['address'] as String?,
      taxId: json['tax_id'] as String?,
      notes: json['notes'] as String?,
      isActive: (json['is_active'] as bool?) ?? true,
      outstandingBalance:
          Decimal.tryParse('${json['outstanding_balance'] ?? 0}') ??
              Decimal.zero,
      totalPurchasesCount: (json['total_purchases_count'] as num?)?.toInt() ?? 0,
      totalPurchasesAmount:
          Decimal.tryParse('${json['total_purchases_amount'] ?? 0}') ??
              Decimal.zero,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }
}

class SupplierCreateInput {
  const SupplierCreateInput({
    required this.name,
    this.contactPerson,
    this.phone,
    this.email,
    this.address,
    this.taxId,
    this.notes,
  });

  final String name;
  final String? contactPerson;
  final String? phone;
  final String? email;
  final String? address;
  final String? taxId;
  final String? notes;

  Map<String, dynamic> toJson() => {
        'name': name.trim(),
        if (contactPerson != null && contactPerson!.trim().isNotEmpty)
          'contact_person': contactPerson!.trim(),
        if (phone != null && phone!.trim().isNotEmpty) 'phone': phone!.trim(),
        if (email != null && email!.trim().isNotEmpty) 'email': email!.trim(),
        if (address != null && address!.trim().isNotEmpty)
          'address': address!.trim(),
        if (taxId != null && taxId!.trim().isNotEmpty)
          'tax_id': taxId!.trim(),
        if (notes != null && notes!.trim().isNotEmpty) 'notes': notes!.trim(),
      };
}

class SupplierUpdateInput {
  const SupplierUpdateInput({
    this.name,
    this.contactPerson,
    this.phone,
    this.email,
    this.address,
    this.taxId,
    this.notes,
    this.isActive,
  });

  final String? name;
  final String? contactPerson;
  final String? phone;
  final String? email;
  final String? address;
  final String? taxId;
  final String? notes;
  final bool? isActive;

  Map<String, dynamic> toJson() => {
        if (name != null) 'name': name!.trim(),
        if (contactPerson != null)
          'contact_person':
              contactPerson!.trim().isEmpty ? null : contactPerson!.trim(),
        if (phone != null) 'phone': phone!.trim().isEmpty ? null : phone!.trim(),
        if (email != null) 'email': email!.trim().isEmpty ? null : email!.trim(),
        if (address != null)
          'address': address!.trim().isEmpty ? null : address!.trim(),
        if (taxId != null)
          'tax_id': taxId!.trim().isEmpty ? null : taxId!.trim(),
        if (notes != null) 'notes': notes!.trim().isEmpty ? null : notes!.trim(),
        if (isActive != null) 'is_active': isActive,
      };
}
