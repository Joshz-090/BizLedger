import 'package:decimal/decimal.dart';

/// Supported Phase 1 measurement units matching backend constraints.
const List<String> kProductUnits = [
  'piece',
  'kg',
  'g',
  'l',
  'ml',
  'box',
  'packet',
  'carton',
  'number',
  'unitless',
];

/// Product catalog model with exact Decimal monetary and stock values.
class ProductModel {
  const ProductModel({
    required this.id,
    required this.businessId,
    this.categoryId,
    this.categoryName,
    required this.name,
    this.description,
    required this.sku,
    this.barcode,
    required this.unit,
    required this.purchaseCost,
    required this.sellingPrice,
    required this.minStockThreshold,
    required this.currentStock,
    required this.isLowStock,
    this.imageUrl,
    required this.isArchived,
    required this.createdAt,
    required this.updatedAt,
  });

  factory ProductModel.fromJson(Map<String, dynamic> json) {
    return ProductModel(
      id: json['id'].toString(),
      businessId: json['business_id'].toString(),
      categoryId: json['category_id']?.toString(),
      categoryName: json['category_name']?.toString(),
      name: json['name'].toString(),
      description: json['description']?.toString(),
      sku: json['sku'].toString(),
      barcode: json['barcode']?.toString(),
      unit: json['unit'].toString(),
      purchaseCost: Decimal.parse(json['purchase_cost'].toString()),
      sellingPrice: Decimal.parse(json['selling_price'].toString()),
      minStockThreshold: Decimal.parse(json['min_stock_threshold'].toString()),
      currentStock: Decimal.parse(json['current_stock'].toString()),
      isLowStock: json['is_low_stock'] == true,
      imageUrl: json['image_url']?.toString(),
      isArchived: json['is_archived'] == true,
      createdAt: DateTime.parse(json['created_at'].toString()),
      updatedAt: DateTime.parse(json['updated_at'].toString()),
    );
  }

  final String id;
  final String businessId;
  final String? categoryId;
  final String? categoryName;
  final String name;
  final String? description;
  final String sku;
  final String? barcode;
  final String unit;
  final Decimal purchaseCost;
  final Decimal sellingPrice;
  final Decimal minStockThreshold;
  final Decimal currentStock;
  final bool isLowStock;
  final String? imageUrl;
  final bool isArchived;
  final DateTime createdAt;
  final DateTime updatedAt;
}

class ProductCreateInput {
  const ProductCreateInput({
    required this.name,
    this.description,
    required this.sku,
    this.barcode,
    this.categoryId,
    required this.unit,
    required this.purchaseCost,
    required this.sellingPrice,
    required this.minStockThreshold,
    required this.openingStock,
    this.openingStockReason,
    this.imageUrl,
    this.idempotencyKey,
  });

  final String name;
  final String? description;
  final String sku;
  final String? barcode;
  final String? categoryId;
  final String unit;
  final Decimal purchaseCost;
  final Decimal sellingPrice;
  final Decimal minStockThreshold;
  final Decimal openingStock;
  final String? openingStockReason;
  final String? imageUrl;
  final String? idempotencyKey;

  Map<String, dynamic> toJson() => {
        'name': name.trim(),
        if (description != null && description!.trim().isNotEmpty)
          'description': description!.trim(),
        'sku': sku.trim(),
        if (barcode != null && barcode!.trim().isNotEmpty)
          'barcode': barcode!.trim(),
        if (categoryId != null) 'category_id': categoryId,
        'unit': unit,
        'purchase_cost': purchaseCost.toStringAsFixed(2),
        'selling_price': sellingPrice.toStringAsFixed(2),
        'min_stock_threshold': minStockThreshold.toStringAsFixed(3),
        'opening_stock': openingStock.toStringAsFixed(3),
        if (openingStockReason != null &&
            openingStockReason!.trim().isNotEmpty)
          'opening_stock_reason': openingStockReason!.trim(),
        if (imageUrl != null && imageUrl!.trim().isNotEmpty)
          'image_url': imageUrl!.trim(),
        if (idempotencyKey != null) 'idempotency_key': idempotencyKey,
      };
}

class ProductUpdateInput {
  const ProductUpdateInput({
    this.name,
    this.description,
    this.sku,
    this.barcode,
    this.categoryId,
    this.includeCategory = false,
    this.unit,
    this.purchaseCost,
    this.sellingPrice,
    this.minStockThreshold,
    this.imageUrl,
  });

  final String? name;
  final String? description;
  final String? sku;
  final String? barcode;
  final String? categoryId;
  final bool includeCategory;
  final String? unit;
  final Decimal? purchaseCost;
  final Decimal? sellingPrice;
  final Decimal? minStockThreshold;
  final String? imageUrl;

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{};
    if (name != null) map['name'] = name!.trim();
    if (description != null) {
      map['description'] =
          description!.trim().isEmpty ? null : description!.trim();
    }
    if (sku != null) map['sku'] = sku!.trim();
    if (barcode != null) {
      map['barcode'] = barcode!.trim().isEmpty ? null : barcode!.trim();
    }
    if (includeCategory) map['category_id'] = categoryId;
    if (unit != null) map['unit'] = unit;
    if (purchaseCost != null) {
      map['purchase_cost'] = purchaseCost!.toStringAsFixed(2);
    }
    if (sellingPrice != null) {
      map['selling_price'] = sellingPrice!.toStringAsFixed(2);
    }
    if (minStockThreshold != null) {
      map['min_stock_threshold'] = minStockThreshold!.toStringAsFixed(3);
    }
    if (imageUrl != null) {
      map['image_url'] =
          imageUrl!.trim().isEmpty ? null : imageUrl!.trim();
    }
    return map;
  }
}
