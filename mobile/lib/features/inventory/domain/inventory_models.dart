import 'package:decimal/decimal.dart';

import 'package:bizledger/features/products/domain/product_model.dart';

/// Append-only inventory ledger movement entry.
class InventoryMovementModel {
  const InventoryMovementModel({
    required this.id,
    required this.businessId,
    required this.productId,
    required this.productName,
    required this.productSku,
    required this.productUnit,
    required this.movementType,
    required this.quantityDelta,
    required this.quantityBefore,
    required this.quantityAfter,
    this.unitCost,
    required this.reason,
    this.notes,
    this.referenceType,
    this.referenceId,
    required this.performedByUserId,
    required this.performedByName,
    required this.createdAt,
  });

  factory InventoryMovementModel.fromJson(Map<String, dynamic> json) {
    return InventoryMovementModel(
      id: json['id'].toString(),
      businessId: json['business_id'].toString(),
      productId: json['product_id'].toString(),
      productName: json['product_name'].toString(),
      productSku: json['product_sku'].toString(),
      productUnit: json['product_unit'].toString(),
      movementType: json['movement_type'].toString(),
      quantityDelta: Decimal.parse(json['quantity_delta'].toString()),
      quantityBefore: Decimal.parse(json['quantity_before'].toString()),
      quantityAfter: Decimal.parse(json['quantity_after'].toString()),
      unitCost: json['unit_cost'] != null
          ? Decimal.parse(json['unit_cost'].toString())
          : null,
      reason: json['reason'].toString(),
      notes: json['notes']?.toString(),
      referenceType: json['reference_type']?.toString(),
      referenceId: json['reference_id']?.toString(),
      performedByUserId: json['performed_by_user_id'].toString(),
      performedByName: json['performed_by_name'].toString(),
      createdAt: DateTime.parse(json['created_at'].toString()),
    );
  }

  final String id;
  final String businessId;
  final String productId;
  final String productName;
  final String productSku;
  final String productUnit;
  final String movementType;
  final Decimal quantityDelta;
  final Decimal quantityBefore;
  final Decimal quantityAfter;
  final Decimal? unitCost;
  final String reason;
  final String? notes;
  final String? referenceType;
  final String? referenceId;
  final String performedByUserId;
  final String performedByName;
  final DateTime createdAt;

  String get movementLabel {
    return switch (movementType) {
      'opening_stock' => 'Opening Stock',
      'adjustment_in' => 'Stock Added',
      'adjustment_out' => 'Stock Removed',
      'sale' => 'Sale',
      'purchase' => 'Purchase',
      _ => movementType,
    };
  }
}

/// Live inventory summary metrics for Dashboard and Inventory Overview.
class InventorySummaryModel {
  const InventorySummaryModel({
    required this.businessId,
    required this.currency,
    required this.totalProducts,
    required this.totalCategories,
    required this.archivedProducts,
    required this.lowStockCount,
    required this.outOfStockCount,
    required this.totalStockQuantity,
    required this.totalInventoryCostValue,
    required this.lowStockProducts,
    required this.recentMovements,
  });

  factory InventorySummaryModel.fromJson(Map<String, dynamic> json) {
    return InventorySummaryModel(
      businessId: json['business_id'].toString(),
      currency: (json['currency'] ?? 'ETB').toString(),
      totalProducts: (json['total_products'] as num).toInt(),
      totalCategories: (json['total_categories'] as num? ?? 0).toInt(),
      archivedProducts: (json['archived_products'] as num).toInt(),
      lowStockCount: (json['low_stock_count'] as num).toInt(),
      outOfStockCount: (json['out_of_stock_count'] as num? ?? 0).toInt(),
      totalStockQuantity: Decimal.parse(json['total_stock_quantity'].toString()),
      totalInventoryCostValue:
          Decimal.parse(json['total_inventory_cost_value'].toString()),
      lowStockProducts: (json['low_stock_products'] as List<dynamic>)
          .map((e) => ProductModel.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      recentMovements: (json['recent_movements'] as List<dynamic>)
          .map(
            (e) => InventoryMovementModel.fromJson(e as Map<String, dynamic>),
          )
          .toList(growable: false),
    );
  }

  final String businessId;
  final String currency;
  final int totalProducts;
  final int totalCategories;
  final int archivedProducts;
  final int lowStockCount;
  final int outOfStockCount;
  final Decimal totalStockQuantity;
  final Decimal totalInventoryCostValue;
  final List<ProductModel> lowStockProducts;
  final List<InventoryMovementModel> recentMovements;
}

class StockAdjustmentInput {
  const StockAdjustmentInput({
    required this.productId,
    required this.direction,
    this.movementType,
    required this.quantity,
    required this.reason,
    this.notes,
    this.unitCost,
    this.idempotencyKey,
  });

  final String productId;
  final String direction; // 'in' | 'out'
  final String? movementType; // 'adjustment_in' | 'adjustment_out' | 'stock_in' | 'stock_out'
  final Decimal quantity;
  final String reason;
  final String? notes;
  final Decimal? unitCost;
  final String? idempotencyKey;

  Map<String, dynamic> toJson() => {
        'product_id': productId,
        'direction': direction,
        if (movementType != null) 'movement_type': movementType,
        'quantity': quantity.toStringAsFixed(3),
        'reason': reason.trim(),
        if (notes != null && notes!.trim().isNotEmpty) 'notes': notes!.trim(),
        if (unitCost != null) 'unit_cost': unitCost!.toStringAsFixed(2),
        if (idempotencyKey != null) 'idempotency_key': idempotencyKey,
      };
}
