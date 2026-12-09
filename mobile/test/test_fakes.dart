import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/core/storage/secure_storage_service.dart';
import 'package:bizledger/features/authentication/data/auth_repository.dart';
import 'package:bizledger/features/authentication/domain/user_profile.dart';
import 'package:bizledger/features/businesses/data/business_repository.dart';
import 'package:bizledger/features/businesses/domain/business_model.dart';
import 'package:bizledger/features/categories/data/category_repository.dart';
import 'package:bizledger/features/categories/domain/category_model.dart';
import 'package:bizledger/features/inventory/data/inventory_repository.dart';
import 'package:bizledger/features/inventory/domain/inventory_models.dart';
import 'package:bizledger/features/products/data/product_repository.dart';
import 'package:bizledger/features/products/domain/product_model.dart';

class InMemorySecureStorageService extends SecureStorageService {
  final Map<String, String> _map = {};

  @override
  Future<void> saveAccessToken(String? token) async {
    if (token == null) {
      _map.remove('token');
    } else {
      _map['token'] = token;
    }
  }

  @override
  Future<String?> readAccessToken() async => _map['token'];

  @override
  Future<void> saveActiveBusinessId(String? businessId) async {
    if (businessId == null) {
      _map.remove('biz');
    } else {
      _map['biz'] = businessId;
    }
  }

  @override
  Future<String?> readActiveBusinessId() async => _map['biz'];

  @override
  Future<void> saveThemeMode(ThemeMode mode) async {
    _map['theme'] = mode.name;
  }

  @override
  Future<ThemeMode> readThemeMode() async => ThemeMode.light;

  @override
  Future<void> clearAuthSession() async {
    _map.remove('token');
    _map.remove('biz');
  }
}

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.initialToken});

  String? initialToken;
  UserProfile profile = UserProfile(
    id: 'user-1',
    authUserId: 'auth-1',
    email: 'abebe@bizledger.et',
    fullName: 'Abebe Bikila',
    phone: '+251911000001',
    isActive: true,
    createdAt: DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 1),
  );

  @override
  Future<String?> getCurrentAccessToken() async => initialToken;

  @override
  Future<void> signIn({required String email, required String password}) async {
    initialToken = 'fake-jwt-token';
  }

  @override
  Future<RegistrationResult> register({
    required String fullName,
    required String email,
    required String password,
    String? phone,
  }) async {
    initialToken = 'fake-jwt-token';
    profile = UserProfile(
      id: 'user-1',
      authUserId: 'auth-1',
      email: email.trim(),
      fullName: fullName.trim(),
      phone: phone,
      isActive: true,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );
    return const RegistrationResult(requiresEmailConfirmation: false);
  }

  @override
  Future<void> sendPasswordReset({required String email}) async {}

  @override
  Future<void> signOut() async {
    initialToken = null;
  }

  @override
  Future<UserProfile> fetchMyProfile() async => profile;

  @override
  Future<UserProfile> updateMyProfile({
    required String fullName,
    String? phone,
  }) async {
    profile = UserProfile(
      id: profile.id,
      authUserId: profile.authUserId,
      email: profile.email,
      fullName: fullName,
      phone: phone,
      isActive: true,
      createdAt: profile.createdAt,
      updatedAt: DateTime.utc(2026, 1, 2),
    );
    return profile;
  }
}

class FakeBusinessRepository implements BusinessRepository {
  FakeBusinessRepository({List<BusinessModel>? seed})
      : businesses = List.of(seed ?? const []);

  final List<BusinessModel> businesses;

  @override
  Future<List<BusinessModel>> listMyBusinesses() async => List.of(businesses);

  @override
  Future<BusinessModel> createBusiness({
    required String name,
    required String businessType,
    String? phone,
    String? email,
    String? address,
    String? city,
    String country = 'Ethiopia',
    String defaultCurrency = 'ETB',
    bool allowNegativeStock = false,
  }) async {
    final created = BusinessModel(
      id: 'biz-${businesses.length + 1}',
      name: name,
      businessType: businessType,
      phone: phone,
      email: email,
      address: address,
      city: city,
      country: country,
      defaultCurrency: defaultCurrency,
      allowNegativeStock: allowNegativeStock,
      ownerUserId: 'user-1',
      isActive: true,
      roleCode: 'owner',
      permissions: const [
        'business:read',
        'business:update',
        'category:read',
        'category:write',
        'product:read',
        'product:write',
        'inventory:read',
        'inventory:adjust',
      ],
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );
    businesses.add(created);
    return created;
  }

  @override
  Future<BusinessModel> updateBusiness(
    String businessId, {
    String? name,
    String? businessType,
    String? phone,
    String? email,
    String? address,
    String? city,
    String? country,
    String? defaultCurrency,
    bool? allowNegativeStock,
  }) async {
    final idx = businesses.indexWhere((b) => b.id == businessId);
    final old = businesses[idx];
    final updated = BusinessModel(
      id: old.id,
      name: name ?? old.name,
      businessType: businessType ?? old.businessType,
      phone: phone ?? old.phone,
      email: email ?? old.email,
      address: address ?? old.address,
      city: city ?? old.city,
      country: country ?? old.country,
      defaultCurrency: defaultCurrency ?? old.defaultCurrency,
      allowNegativeStock: allowNegativeStock ?? old.allowNegativeStock,
      ownerUserId: old.ownerUserId,
      isActive: old.isActive,
      roleCode: old.roleCode,
      permissions: old.permissions,
      createdAt: old.createdAt,
      updatedAt: DateTime.utc(2026, 1, 2),
    );
    businesses[idx] = updated;
    return updated;
  }
}

class FakeCategoryRepository implements CategoryRepository {
  final List<CategoryModel> categories = [
    CategoryModel(
      id: 'cat-1',
      businessId: 'biz-1',
      name: 'Grains',
      description: 'Teff and cereals',
      isArchived: false,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    ),
  ];

  @override
  Future<List<CategoryModel>> listCategories(
    String businessId, {
    bool includeArchived = false,
  }) async {
    return categories
        .where((c) => includeArchived || !c.isArchived)
        .toList(growable: false);
  }

  @override
  Future<CategoryModel> createCategory(
    String businessId, {
    required String name,
    String? description,
  }) async {
    final cat = CategoryModel(
      id: 'cat-${categories.length + 1}',
      businessId: businessId,
      name: name,
      description: description,
      isArchived: false,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );
    categories.add(cat);
    return cat;
  }

  @override
  Future<CategoryModel> updateCategory(
    String businessId,
    String categoryId, {
    String? name,
    String? description,
  }) async {
    final idx = categories.indexWhere((c) => c.id == categoryId);
    final old = categories[idx];
    final updated = CategoryModel(
      id: old.id,
      businessId: old.businessId,
      name: name ?? old.name,
      description: description ?? old.description,
      isArchived: old.isArchived,
      createdAt: old.createdAt,
      updatedAt: DateTime.utc(2026, 1, 2),
    );
    categories[idx] = updated;
    return updated;
  }

  @override
  Future<CategoryModel> archiveCategory(
    String businessId,
    String categoryId,
  ) async {
    final idx = categories.indexWhere((c) => c.id == categoryId);
    final old = categories[idx];
    final updated = CategoryModel(
      id: old.id,
      businessId: old.businessId,
      name: old.name,
      description: old.description,
      isArchived: true,
      createdAt: old.createdAt,
      updatedAt: DateTime.utc(2026, 1, 2),
    );
    categories[idx] = updated;
    return updated;
  }

  @override
  Future<CategoryModel> unarchiveCategory(
    String businessId,
    String categoryId,
  ) async {
    final idx = categories.indexWhere((c) => c.id == categoryId);
    final old = categories[idx];
    final updated = CategoryModel(
      id: old.id,
      businessId: old.businessId,
      name: old.name,
      description: old.description,
      isArchived: false,
      createdAt: old.createdAt,
      updatedAt: DateTime.utc(2026, 1, 2),
    );
    categories[idx] = updated;
    return updated;
  }
}

class FakeProductRepository implements ProductRepository {
  final List<ProductModel> products = [
    ProductModel(
      id: 'prod-1',
      businessId: 'biz-1',
      categoryId: 'cat-1',
      categoryName: 'Grains',
      name: 'White Teff',
      sku: 'TEFF-01',
      unit: 'kg',
      purchaseCost: Decimal.parse('110.00'),
      sellingPrice: Decimal.parse('145.00'),
      minStockThreshold: Decimal.parse('10.000'),
      currentStock: Decimal.parse('8.000'),
      isLowStock: true,
      isArchived: false,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    ),
  ];

  @override
  Future<ProductListPage> listProducts(
    String businessId, {
    String? search,
    String? categoryId,
    bool lowStockOnly = false,
    bool includeArchived = false,
    int limit = 100,
    int offset = 0,
  }) async {
    final filtered = products.where((p) {
      if (!includeArchived && p.isArchived) return false;
      if (categoryId != null && p.categoryId != categoryId) return false;
      if (lowStockOnly && !p.isLowStock) return false;
      if (search != null && search.trim().isNotEmpty) {
        final q = search.trim().toLowerCase();
        return p.name.toLowerCase().contains(q) ||
            p.sku.toLowerCase().contains(q);
      }
      return true;
    }).toList(growable: false);
    return ProductListPage(items: filtered, total: filtered.length);
  }

  @override
  Future<ProductModel> getProduct(String businessId, String productId) async {
    return products.firstWhere((p) => p.id == productId);
  }

  @override
  Future<ProductModel> createProduct(
    String businessId,
    ProductCreateInput input,
  ) async {
    final created = ProductModel(
      id: 'prod-${products.length + 1}',
      businessId: businessId,
      categoryId: input.categoryId,
      categoryName: input.categoryId == 'cat-1' ? 'Grains' : null,
      name: input.name,
      description: input.description,
      sku: input.sku,
      barcode: input.barcode,
      unit: input.unit,
      purchaseCost: input.purchaseCost,
      sellingPrice: input.sellingPrice,
      minStockThreshold: input.minStockThreshold,
      currentStock: input.openingStock,
      isLowStock: input.openingStock <= input.minStockThreshold,
      isArchived: false,
      createdAt: DateTime.utc(2026, 1, 2),
      updatedAt: DateTime.utc(2026, 1, 2),
    );
    products.add(created);
    return created;
  }

  @override
  Future<ProductModel> updateProduct(
    String businessId,
    String productId,
    ProductUpdateInput input,
  ) async {
    final idx = products.indexWhere((p) => p.id == productId);
    final old = products[idx];
    final updated = ProductModel(
      id: old.id,
      businessId: old.businessId,
      categoryId: input.includeCategory ? input.categoryId : old.categoryId,
      categoryName: old.categoryName,
      name: input.name ?? old.name,
      description: input.description ?? old.description,
      sku: input.sku ?? old.sku,
      barcode: input.barcode ?? old.barcode,
      unit: input.unit ?? old.unit,
      purchaseCost: input.purchaseCost ?? old.purchaseCost,
      sellingPrice: input.sellingPrice ?? old.sellingPrice,
      minStockThreshold: input.minStockThreshold ?? old.minStockThreshold,
      currentStock: old.currentStock,
      isLowStock:
          old.currentStock <= (input.minStockThreshold ?? old.minStockThreshold),
      isArchived: old.isArchived,
      createdAt: old.createdAt,
      updatedAt: DateTime.utc(2026, 1, 3),
    );
    products[idx] = updated;
    return updated;
  }

  @override
  Future<ProductModel> archiveProduct(String businessId, String productId) async {
    return products.firstWhere((p) => p.id == productId);
  }

  @override
  Future<ProductModel> unarchiveProduct(
    String businessId,
    String productId,
  ) async {
    return products.firstWhere((p) => p.id == productId);
  }
}

class FakeInventoryRepository implements InventoryRepository {
  FakeInventoryRepository(this._productRepo);

  final FakeProductRepository _productRepo;
  final List<InventoryMovementModel> movements = [];

  @override
  Future<InventorySummaryModel> getSummary(String businessId) async {
    final active = _productRepo.products.where((p) => !p.isArchived).toList();
    final lowStock = active.where((p) => p.isLowStock).toList();
    final totalQty = active.fold<Decimal>(
      Decimal.zero,
      (sum, p) => sum + p.currentStock,
    );
    final totalVal = active.fold<Decimal>(
      Decimal.zero,
      (sum, p) => sum + (p.currentStock * p.purchaseCost),
    );
    return InventorySummaryModel(
      businessId: businessId,
      currency: 'ETB',
      totalProducts: active.length,
      archivedProducts: 0,
      lowStockCount: lowStock.length,
      totalStockQuantity: totalQty,
      totalInventoryCostValue: totalVal,
      lowStockProducts: lowStock,
      recentMovements: movements,
    );
  }

  @override
  Future<MovementListPage> listMovements(
    String businessId, {
    String? productId,
    int limit = 50,
    int offset = 0,
  }) async {
    final filtered = productId == null
        ? movements
        : movements.where((m) => m.productId == productId).toList();
    return MovementListPage(items: filtered, total: filtered.length);
  }

  @override
  Future<InventoryMovementModel> adjustStock(
    String businessId,
    StockAdjustmentInput input,
  ) async {
    final idx = _productRepo.products.indexWhere((p) => p.id == input.productId);
    final prod = _productRepo.products[idx];
    final delta = input.direction == 'in' ? input.quantity : -input.quantity;
    final after = prod.currentStock + delta;

    final updatedProd = ProductModel(
      id: prod.id,
      businessId: prod.businessId,
      categoryId: prod.categoryId,
      categoryName: prod.categoryName,
      name: prod.name,
      sku: prod.sku,
      unit: prod.unit,
      purchaseCost: prod.purchaseCost,
      sellingPrice: prod.sellingPrice,
      minStockThreshold: prod.minStockThreshold,
      currentStock: after,
      isLowStock: after <= prod.minStockThreshold,
      isArchived: prod.isArchived,
      createdAt: prod.createdAt,
      updatedAt: DateTime.utc(2026, 1, 3),
    );
    _productRepo.products[idx] = updatedProd;

    final movement = InventoryMovementModel(
      id: 'mov-${movements.length + 1}',
      businessId: businessId,
      productId: prod.id,
      productName: prod.name,
      productSku: prod.sku,
      productUnit: prod.unit,
      movementType:
          input.direction == 'in' ? 'adjustment_in' : 'adjustment_out',
      quantityDelta: delta,
      quantityBefore: prod.currentStock,
      quantityAfter: after,
      reason: input.reason,
      performedByUserId: 'user-1',
      performedByName: 'Abebe Bikila',
      createdAt: DateTime.utc(2026, 1, 3),
    );
    movements.insert(0, movement);
    return movement;
  }
}

List<Override> buildTestOverrides({
  required FakeAuthRepository authRepo,
  required FakeBusinessRepository businessRepo,
  FakeCategoryRepository? categoryRepo,
  FakeProductRepository? productRepo,
  FakeInventoryRepository? inventoryRepo,
}) {
  final prodRepo = productRepo ?? FakeProductRepository();
  final invRepo = inventoryRepo ?? FakeInventoryRepository(prodRepo);
  final catRepo = categoryRepo ?? FakeCategoryRepository();
  return [
    secureStorageProvider.overrideWithValue(InMemorySecureStorageService()),
    authRepositoryProvider.overrideWithValue(authRepo),
    businessRepositoryProvider.overrideWithValue(businessRepo),
    categoryRepositoryProvider.overrideWithValue(catRepo),
    productRepositoryProvider.overrideWithValue(prodRepo),
    inventoryRepositoryProvider.overrideWithValue(invRepo),
  ];
}
