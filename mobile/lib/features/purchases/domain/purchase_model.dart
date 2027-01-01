import 'package:decimal/decimal.dart';
import 'package:bizledger/features/sales/domain/sale_model.dart';

class PurchaseItemModel {
  const PurchaseItemModel({
    required this.id,
    required this.productId,
    required this.productNameSnapshot,
    required this.skuSnapshot,
    required this.unitSnapshot,
    required this.quantity,
    required this.unitCost,
    required this.discountAmount,
    required this.taxRate,
    required this.taxAmount,
    required this.lineSubtotal,
    required this.lineTotal,
  });

  final String id;
  final String productId;
  final String productNameSnapshot;
  final String skuSnapshot;
  final String unitSnapshot;
  final Decimal quantity;
  final Decimal unitCost;
  final Decimal discountAmount;
  final Decimal taxRate;
  final Decimal taxAmount;
  final Decimal lineSubtotal;
  final Decimal lineTotal;

  factory PurchaseItemModel.fromJson(Map<String, dynamic> json) {
    return PurchaseItemModel(
      id: json['id'] as String,
      productId: json['product_id'] as String,
      productNameSnapshot: json['product_name_snapshot'] as String,
      skuSnapshot: json['sku_snapshot'] as String,
      unitSnapshot: json['unit_snapshot'] as String,
      quantity: Decimal.parse('${json['quantity']}'),
      unitCost: Decimal.parse('${json['unit_cost']}'),
      discountAmount: Decimal.parse('${json['discount_amount'] ?? 0}'),
      taxRate: Decimal.parse('${json['tax_rate'] ?? 0}'),
      taxAmount: Decimal.parse('${json['tax_amount'] ?? 0}'),
      lineSubtotal: Decimal.parse('${json['line_subtotal']}'),
      lineTotal: Decimal.parse('${json['line_total']}'),
    );
  }
}

class PurchasePaymentModel {
  const PurchasePaymentModel({
    required this.id,
    required this.businessId,
    required this.purchaseId,
    this.referenceNumberDoc,
    this.supplierName,
    required this.amount,
    required this.paymentMethod,
    required this.paymentDate,
    this.referenceNumber,
    this.notes,
    required this.status,
    required this.recordedByUserId,
    this.recordedByName,
    this.reversedAt,
    this.reversalReason,
    required this.createdAt,
  });

  final String id;
  final String businessId;
  final String purchaseId;
  final String? referenceNumberDoc;
  final String? supplierName;
  final Decimal amount;
  final String paymentMethod;
  final DateTime paymentDate;
  final String? referenceNumber;
  final String? notes;
  final String status;
  final String recordedByUserId;
  final String? recordedByName;
  final DateTime? reversedAt;
  final String? reversalReason;
  final DateTime createdAt;

  factory PurchasePaymentModel.fromJson(Map<String, dynamic> json) {
    return PurchasePaymentModel(
      id: json['id'] as String,
      businessId: json['business_id'] as String,
      purchaseId: json['purchase_id'] as String,
      referenceNumberDoc: json['reference_number_doc'] as String?,
      supplierName: json['supplier_name'] as String?,
      amount: Decimal.parse('${json['amount']}'),
      paymentMethod: json['payment_method'] as String,
      paymentDate: DateTime.parse(json['payment_date'] as String),
      referenceNumber: json['reference_number'] as String?,
      notes: json['notes'] as String?,
      status: json['status'] as String,
      recordedByUserId: json['recorded_by_user_id'] as String,
      recordedByName: json['recorded_by_name'] as String?,
      reversedAt: json['reversed_at'] != null
          ? DateTime.parse(json['reversed_at'] as String)
          : null,
      reversalReason: json['reversal_reason'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

class PurchaseModel {
  const PurchaseModel({
    required this.id,
    required this.businessId,
    required this.referenceNumber,
    this.supplierId,
    this.supplierName,
    required this.purchaseDate,
    required this.status,
    required this.currency,
    required this.subtotal,
    required this.discountAmount,
    required this.taxRate,
    required this.taxAmount,
    required this.grandTotal,
    required this.amountPaid,
    required this.outstandingAmount,
    required this.paymentStatus,
    this.notes,
    required this.createdByUserId,
    this.createdByName,
    this.orderedAt,
    this.receivedAt,
    this.cancelledAt,
    this.cancellationReason,
    this.items = const [],
    this.payments = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String businessId;
  final String referenceNumber;
  final String? supplierId;
  final String? supplierName;
  final DateTime purchaseDate;
  final String status;
  final String currency;
  final Decimal subtotal;
  final Decimal discountAmount;
  final Decimal taxRate;
  final Decimal taxAmount;
  final Decimal grandTotal;
  final Decimal amountPaid;
  final Decimal outstandingAmount;
  final String paymentStatus;
  final String? notes;
  final String createdByUserId;
  final String? createdByName;
  final DateTime? orderedAt;
  final DateTime? receivedAt;
  final DateTime? cancelledAt;
  final String? cancellationReason;
  final List<PurchaseItemModel> items;
  final List<PurchasePaymentModel> payments;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory PurchaseModel.fromJson(Map<String, dynamic> json) {
    final rawItems = (json['items'] as List<dynamic>?) ?? const [];
    final rawPayments = (json['payments'] as List<dynamic>?) ?? const [];
    return PurchaseModel(
      id: json['id'] as String,
      businessId: json['business_id'] as String,
      referenceNumber: json['reference_number'] as String,
      supplierId: json['supplier_id']?.toString(),
      supplierName: json['supplier_name'] as String?,
      purchaseDate: DateTime.parse(json['purchase_date'] as String),
      status: json['status'] as String,
      currency: (json['currency'] as String?) ?? 'ETB',
      subtotal: Decimal.parse('${json['subtotal']}'),
      discountAmount: Decimal.parse('${json['discount_amount'] ?? 0}'),
      taxRate: Decimal.parse('${json['tax_rate'] ?? 0}'),
      taxAmount: Decimal.parse('${json['tax_amount'] ?? 0}'),
      grandTotal: Decimal.parse('${json['grand_total']}'),
      amountPaid: Decimal.parse('${json['amount_paid'] ?? 0}'),
      outstandingAmount: Decimal.parse('${json['outstanding_amount'] ?? 0}'),
      paymentStatus: json['payment_status'] as String,
      notes: json['notes'] as String?,
      createdByUserId: json['created_by_user_id'] as String,
      createdByName: json['created_by_name'] as String?,
      orderedAt: json['ordered_at'] != null
          ? DateTime.parse(json['ordered_at'] as String)
          : null,
      receivedAt: json['received_at'] != null
          ? DateTime.parse(json['received_at'] as String)
          : null,
      cancelledAt: json['cancelled_at'] != null
          ? DateTime.parse(json['cancelled_at'] as String)
          : null,
      cancellationReason: json['cancellation_reason'] as String?,
      items: rawItems
          .map((e) => PurchaseItemModel.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      payments: rawPayments
          .map((e) => PurchasePaymentModel.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }
}

class PurchasesSummaryModel {
  const PurchasesSummaryModel({
    required this.businessId,
    required this.currency,
    required this.totalPurchasesCount,
    required this.receivedPurchasesCount,
    required this.orderedPurchasesCount,
    required this.draftPurchasesCount,
    required this.totalPurchasedValue,
    required this.totalPaid,
    required this.totalOutstanding,
    required this.recentPurchases,
  });

  final String businessId;
  final String currency;
  final int totalPurchasesCount;
  final int receivedPurchasesCount;
  final int orderedPurchasesCount;
  final int draftPurchasesCount;
  final Decimal totalPurchasedValue;
  final Decimal totalPaid;
  final Decimal totalOutstanding;
  final List<PurchaseModel> recentPurchases;

  factory PurchasesSummaryModel.fromJson(Map<String, dynamic> json) {
    final recent = (json['recent_purchases'] as List<dynamic>?) ?? const [];
    return PurchasesSummaryModel(
      businessId: json['business_id'] as String,
      currency: (json['currency'] as String?) ?? 'ETB',
      totalPurchasesCount: (json['total_purchases_count'] as num).toInt(),
      receivedPurchasesCount: (json['received_purchases_count'] as num).toInt(),
      orderedPurchasesCount: (json['ordered_purchases_count'] as num).toInt(),
      draftPurchasesCount: (json['draft_purchases_count'] as num).toInt(),
      totalPurchasedValue:
          Decimal.parse('${json['total_purchased_value'] ?? 0}'),
      totalPaid: Decimal.parse('${json['total_paid'] ?? 0}'),
      totalOutstanding: Decimal.parse('${json['total_outstanding'] ?? 0}'),
      recentPurchases: recent
          .map((e) => PurchaseModel.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
    );
  }
}

class PurchaseItemInput {
  const PurchaseItemInput({
    required this.productId,
    required this.quantity,
    this.unitCost,
    this.discountAmount,
    this.taxRate,
  });

  final String productId;
  final Decimal quantity;
  final Decimal? unitCost;
  final Decimal? discountAmount;
  final Decimal? taxRate;

  Map<String, dynamic> toJson() => {
        'product_id': productId,
        'quantity': quantity.toString(),
        if (unitCost != null) 'unit_cost': unitCost!.toStringAsFixed(2),
        if (discountAmount != null)
          'discount_amount': discountAmount!.toStringAsFixed(2),
        if (taxRate != null) 'tax_rate': taxRate!.toString(),
      };
}

class PurchaseCreateInput {
  const PurchaseCreateInput({
    this.supplierId,
    this.status = 'received',
    this.discountAmount,
    this.taxRate,
    this.notes,
    this.idempotencyKey,
    required this.items,
    this.initialPayment,
  });

  final String? supplierId;
  final String status;
  final Decimal? discountAmount;
  final Decimal? taxRate;
  final String? notes;
  final String? idempotencyKey;
  final List<PurchaseItemInput> items;
  final SalePaymentInput? initialPayment;

  Map<String, dynamic> toJson() => {
        if (supplierId != null) 'supplier_id': supplierId,
        'status': status,
        if (discountAmount != null)
          'discount_amount': discountAmount!.toStringAsFixed(2),
        if (taxRate != null) 'tax_rate': taxRate!.toString(),
        if (notes != null && notes!.trim().isNotEmpty) 'notes': notes!.trim(),
        if (idempotencyKey != null) 'idempotency_key': idempotencyKey,
        'items': items.map((e) => e.toJson()).toList(growable: false),
        if (initialPayment != null)
          'initial_payment': initialPayment!.toJson(),
      };
}
