import 'package:decimal/decimal.dart';

class SaleItemModel {
  const SaleItemModel({
    required this.id,
    required this.productId,
    required this.productNameSnapshot,
    required this.skuSnapshot,
    required this.unitSnapshot,
    required this.quantity,
    required this.unitPrice,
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
  final Decimal unitPrice;
  final Decimal discountAmount;
  final Decimal taxRate;
  final Decimal taxAmount;
  final Decimal lineSubtotal;
  final Decimal lineTotal;

  factory SaleItemModel.fromJson(Map<String, dynamic> json) {
    return SaleItemModel(
      id: json['id'] as String,
      productId: json['product_id'] as String,
      productNameSnapshot: json['product_name_snapshot'] as String,
      skuSnapshot: json['sku_snapshot'] as String,
      unitSnapshot: json['unit_snapshot'] as String,
      quantity: Decimal.parse('${json['quantity']}'),
      unitPrice: Decimal.parse('${json['unit_price']}'),
      discountAmount: Decimal.parse('${json['discount_amount'] ?? 0}'),
      taxRate: Decimal.parse('${json['tax_rate'] ?? 0}'),
      taxAmount: Decimal.parse('${json['tax_amount'] ?? 0}'),
      lineSubtotal: Decimal.parse('${json['line_subtotal']}'),
      lineTotal: Decimal.parse('${json['line_total']}'),
    );
  }
}

class SalePaymentModel {
  const SalePaymentModel({
    required this.id,
    required this.businessId,
    required this.saleId,
    this.invoiceNumber,
    this.customerName,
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
  final String saleId;
  final String? invoiceNumber;
  final String? customerName;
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

  factory SalePaymentModel.fromJson(Map<String, dynamic> json) {
    return SalePaymentModel(
      id: json['id'] as String,
      businessId: json['business_id'] as String,
      saleId: json['sale_id'] as String,
      invoiceNumber: json['invoice_number'] as String?,
      customerName: json['customer_name'] as String?,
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

class SaleModel {
  const SaleModel({
    required this.id,
    required this.businessId,
    required this.invoiceNumber,
    this.customerId,
    this.customerName,
    required this.saleDate,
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
    this.completedAt,
    this.cancelledAt,
    this.cancellationReason,
    this.items = const [],
    this.payments = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String businessId;
  final String invoiceNumber;
  final String? customerId;
  final String? customerName;
  final DateTime saleDate;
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
  final DateTime? completedAt;
  final DateTime? cancelledAt;
  final String? cancellationReason;
  final List<SaleItemModel> items;
  final List<SalePaymentModel> payments;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory SaleModel.fromJson(Map<String, dynamic> json) {
    final rawItems = (json['items'] as List<dynamic>?) ?? const [];
    final rawPayments = (json['payments'] as List<dynamic>?) ?? const [];
    return SaleModel(
      id: json['id'] as String,
      businessId: json['business_id'] as String,
      invoiceNumber: json['invoice_number'] as String,
      customerId: json['customer_id'] as String?,
      customerName: json['customer_name'] as String?,
      saleDate: DateTime.parse(json['sale_date'] as String),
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
      completedAt: json['completed_at'] != null
          ? DateTime.parse(json['completed_at'] as String)
          : null,
      cancelledAt: json['cancelled_at'] != null
          ? DateTime.parse(json['cancelled_at'] as String)
          : null,
      cancellationReason: json['cancellation_reason'] as String?,
      items: rawItems
          .map((e) => SaleItemModel.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      payments: rawPayments
          .map((e) => SalePaymentModel.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }
}

class SalesSummaryModel {
  const SalesSummaryModel({
    required this.businessId,
    required this.currency,
    required this.totalSalesCount,
    required this.completedSalesCount,
    required this.draftSalesCount,
    required this.cancelledSalesCount,
    required this.totalRevenue,
    required this.totalCollected,
    required this.totalOutstanding,
    required this.recentSales,
  });

  final String businessId;
  final String currency;
  final int totalSalesCount;
  final int completedSalesCount;
  final int draftSalesCount;
  final int cancelledSalesCount;
  final Decimal totalRevenue;
  final Decimal totalCollected;
  final Decimal totalOutstanding;
  final List<SaleModel> recentSales;

  factory SalesSummaryModel.fromJson(Map<String, dynamic> json) {
    final recent = (json['recent_sales'] as List<dynamic>?) ?? const [];
    return SalesSummaryModel(
      businessId: json['business_id'] as String,
      currency: (json['currency'] as String?) ?? 'ETB',
      totalSalesCount: (json['total_sales_count'] as num).toInt(),
      completedSalesCount: (json['completed_sales_count'] as num).toInt(),
      draftSalesCount: (json['draft_sales_count'] as num).toInt(),
      cancelledSalesCount: (json['cancelled_sales_count'] as num).toInt(),
      totalRevenue: Decimal.parse('${json['total_revenue'] ?? 0}'),
      totalCollected: Decimal.parse('${json['total_collected'] ?? 0}'),
      totalOutstanding: Decimal.parse('${json['total_outstanding'] ?? 0}'),
      recentSales: recent
          .map((e) => SaleModel.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
    );
  }
}

class SaleItemInput {
  const SaleItemInput({
    required this.productId,
    required this.quantity,
    this.unitPrice,
    this.discountAmount,
    this.taxRate,
  });

  final String productId;
  final Decimal quantity;
  final Decimal? unitPrice;
  final Decimal? discountAmount;
  final Decimal? taxRate;

  Map<String, dynamic> toJson() => {
        'product_id': productId,
        'quantity': quantity.toString(),
        if (unitPrice != null) 'unit_price': unitPrice!.toStringAsFixed(2),
        if (discountAmount != null)
          'discount_amount': discountAmount!.toStringAsFixed(2),
        if (taxRate != null) 'tax_rate': taxRate!.toString(),
      };
}

class SalePaymentInput {
  const SalePaymentInput({
    required this.amount,
    required this.paymentMethod,
    this.referenceNumber,
    this.notes,
    this.idempotencyKey,
  });

  final Decimal amount;
  final String paymentMethod;
  final String? referenceNumber;
  final String? notes;
  final String? idempotencyKey;

  Map<String, dynamic> toJson() => {
        'amount': amount.toStringAsFixed(2),
        'payment_method': paymentMethod,
        if (referenceNumber != null && referenceNumber!.trim().isNotEmpty)
          'reference_number': referenceNumber!.trim(),
        if (notes != null && notes!.trim().isNotEmpty) 'notes': notes!.trim(),
        if (idempotencyKey != null) 'idempotency_key': idempotencyKey,
      };
}

class SaleCreateInput {
  const SaleCreateInput({
    this.customerId,
    this.status = 'completed',
    this.discountAmount,
    this.taxRate,
    this.notes,
    this.idempotencyKey,
    required this.items,
    this.initialPayment,
  });

  final String? customerId;
  final String status;
  final Decimal? discountAmount;
  final Decimal? taxRate;
  final String? notes;
  final String? idempotencyKey;
  final List<SaleItemInput> items;
  final SalePaymentInput? initialPayment;

  Map<String, dynamic> toJson() => {
        if (customerId != null) 'customer_id': customerId,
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
