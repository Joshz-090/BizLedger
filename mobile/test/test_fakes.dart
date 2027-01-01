import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/core/errors/app_exception.dart';
import 'package:bizledger/core/offline/offline_store.dart';
import 'package:bizledger/core/storage/secure_storage_service.dart';
import 'package:bizledger/features/authentication/data/auth_repository.dart';
import 'package:bizledger/features/authentication/domain/user_profile.dart';
import 'package:bizledger/features/businesses/data/business_repository.dart';
import 'package:bizledger/features/businesses/domain/business_model.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/categories/data/category_repository.dart';
import 'package:bizledger/features/categories/domain/category_model.dart';
import 'package:bizledger/features/customers/data/customer_repository.dart';
import 'package:bizledger/features/customers/domain/customer_model.dart';
import 'package:bizledger/features/dashboard/data/dashboard_repository.dart';
import 'package:bizledger/features/inventory/data/inventory_repository.dart';
import 'package:bizledger/features/inventory/domain/inventory_models.dart';
import 'package:bizledger/features/products/data/product_repository.dart';
import 'package:bizledger/features/products/domain/product_model.dart';
import 'package:bizledger/features/purchases/data/purchase_repository.dart';
import 'package:bizledger/features/purchases/domain/purchase_model.dart';
import 'package:bizledger/features/sales/data/sale_repository.dart';
import 'package:bizledger/features/sales/domain/sale_model.dart';
import 'package:bizledger/features/suppliers/data/supplier_repository.dart';
import 'package:bizledger/features/suppliers/domain/supplier_model.dart';
import 'package:bizledger/features/analytics/data/analytics_repository.dart';
import 'package:bizledger/features/analytics/domain/analytics_model.dart';
import 'package:bizledger/features/finance/data/finance_repository.dart';
import 'package:bizledger/features/finance/domain/finance_model.dart';
import 'package:bizledger/features/ai/data/ai_repository.dart';
import 'package:bizledger/features/ai/domain/ai_model.dart';
import 'package:bizledger/features/integrations/data/integration_repository.dart';
import 'package:bizledger/features/integrations/domain/integration_model.dart';
import 'package:bizledger/features/notifications/data/notification_repository.dart';
import 'package:bizledger/features/notifications/domain/notification_model.dart';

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
    String? avatarUrl,
  }) async {
    profile = UserProfile(
      id: profile.id,
      authUserId: profile.authUserId,
      email: profile.email,
      fullName: fullName,
      phone: phone,
      avatarUrl: avatarUrl,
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
  final List<MembershipModel> memberships = [];
  final List<InvitationModel> invitations = [];

  @override
  Future<List<BusinessModel>> listMyBusinesses() async => List.of(businesses);

  @override
  Future<BusinessModel> createBusiness({
    required String name,
    required String businessType,
    String? description,
    String? phone,
    String? email,
    String? address,
    String? city,
    String country = 'Ethiopia',
    String defaultCurrency = 'ETB',
    String timezone = 'Africa/Addis_Ababa',
    bool allowNegativeStock = false,
  }) async {
    final created = BusinessModel(
      id: 'biz-${businesses.length + 1}',
      name: name,
      businessType: businessType,
      description: description,
      phone: phone,
      email: email,
      address: address,
      city: city,
      country: country,
      defaultCurrency: defaultCurrency,
      timezone: timezone,
      allowNegativeStock: allowNegativeStock,
      ownerUserId: 'user-1',
      isActive: true,
      roleCode: 'owner',
      permissions: const [
        'business:read',
        'business:update',
        'membership:read',
        'membership:manage',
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
    String? description,
    String? phone,
    String? email,
    String? address,
    String? city,
    String? country,
    String? defaultCurrency,
    String? timezone,
    bool? allowNegativeStock,
  }) async {
    final idx = businesses.indexWhere((b) => b.id == businessId);
    final old = businesses[idx];
    final updated = BusinessModel(
      id: old.id,
      name: name ?? old.name,
      businessType: businessType ?? old.businessType,
      description: description ?? old.description,
      phone: phone ?? old.phone,
      email: email ?? old.email,
      address: address ?? old.address,
      city: city ?? old.city,
      country: country ?? old.country,
      defaultCurrency: defaultCurrency ?? old.defaultCurrency,
      timezone: timezone ?? old.timezone,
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

  @override
  Future<void> archiveBusiness(String businessId) async {
    businesses.removeWhere((b) => b.id == businessId);
  }

  @override
  Future<List<MembershipModel>> listMemberships(String businessId) async =>
      memberships;

  @override
  Future<MembershipModel> updateMembership(
    String businessId,
    String membershipId, {
    String? roleCode,
    String? status,
  }) async {
    return memberships.firstWhere((m) => m.id == membershipId);
  }

  @override
  Future<void> removeMembership(String businessId, String membershipId) async {
    memberships.removeWhere((m) => m.id == membershipId);
  }

  @override
  Future<BusinessModel> transferOwnership(
    String businessId,
    String targetMembershipId,
  ) async {
    return businesses.firstWhere((b) => b.id == businessId);
  }

  @override
  Future<List<InvitationModel>> listBusinessInvitations(
    String businessId,
  ) async =>
      invitations;

  @override
  Future<InvitationCreateResult> createInvitation(
    String businessId, {
    required String email,
    required String roleCode,
    int expiresInDays = 7,
  }) async {
    final inv = InvitationModel(
      id: 'inv-${invitations.length + 1}',
      businessId: businessId,
      businessName: 'Test Biz',
      email: email,
      roleCode: roleCode,
      roleName: roleCode,
      status: 'pending',
      invitedByUserId: 'user-1',
      invitedByName: 'Abebe Bikila',
      expiresAt: DateTime.utc(2026, 12, 31),
      createdAt: DateTime.utc(2026, 1, 1),
    );
    invitations.add(inv);
    return InvitationCreateResult(invitation: inv, inviteToken: 'tok-123');
  }

  @override
  Future<InvitationModel> revokeInvitation(
    String businessId,
    String invitationId,
  ) async {
    return invitations.firstWhere((i) => i.id == invitationId);
  }

  @override
  Future<List<InvitationModel>> listMyPendingInvitations() async => invitations;

  @override
  Future<MembershipModel> acceptInvitationById(String invitationId) async {
    final idx = invitations.indexWhere((i) => i.id == invitationId);
    if (idx == -1) {
      throw const AppException(
        message: 'Invitation not found',
        code: 'NOT_FOUND',
        statusCode: 404,
      );
    }
    final inv = invitations.removeAt(idx);
    return MembershipModel(
      id: 'mem-accepted',
      businessId: inv.businessId,
      userId: 'user-1',
      userEmail: inv.email,
      userFullName: 'Abebe Bikila',
      roleCode: inv.roleCode,
      roleName: inv.roleName,
      status: 'active',
      joinedAt: DateTime.utc(2026, 1, 2),
      createdAt: DateTime.utc(2026, 1, 2),
    );
  }

  @override
  Future<MembershipModel> acceptInvitationByToken(String inviteToken) async {
    if (inviteToken.trim() != 'valid-invite-token-123') {
      throw const AppException(
        message: 'Invalid invitation token',
        code: 'NOT_FOUND',
        statusCode: 404,
      );
    }
    return MembershipModel(
      id: 'mem-token',
      businessId: 'biz-1',
      userId: 'user-1',
      userEmail: 'abebe@bizledger.et',
      userFullName: 'Abebe Bikila',
      roleCode: 'cashier',
      roleName: 'Cashier',
      status: 'active',
      joinedAt: DateTime.utc(2026, 1, 2),
      createdAt: DateTime.utc(2026, 1, 2),
    );
  }

  @override
  Future<List<AuditLogModel>> listAuditLogs(String businessId) async => const [];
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
    String? search,
    bool includeArchived = false,
  }) async {
    return categories.where((c) {
      if (c.businessId != businessId) return false;
      if (!includeArchived && c.isArchived) return false;
      if (search != null && search.trim().isNotEmpty) {
        return c.name.toLowerCase().contains(search.trim().toLowerCase());
      }
      return true;
    }).toList(growable: false);
  }

  @override
  Future<CategoryModel> createCategory(
    String businessId, {
    required String name,
    String? description,
    String? parentCategoryId,
  }) async {
    final cat = CategoryModel(
      id: 'cat-${categories.length + 1}',
      businessId: businessId,
      parentCategoryId: parentCategoryId,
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
    String? parentCategoryId,
    bool includeParent = false,
  }) async {
    final idx = categories.indexWhere((c) => c.id == categoryId);
    final old = categories[idx];
    final updated = CategoryModel(
      id: old.id,
      businessId: old.businessId,
      parentCategoryId:
          includeParent ? parentCategoryId : old.parentCategoryId,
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
      parentCategoryId: old.parentCategoryId,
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
      parentCategoryId: old.parentCategoryId,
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
      if (p.businessId != businessId) return false;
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
    final end = (offset + limit).clamp(0, filtered.length);
    final slice = offset >= filtered.length
        ? const <ProductModel>[]
        : filtered.sublist(offset, end);
    return ProductListPage(items: slice, total: filtered.length);
  }

  @override
  Future<ProductModel> getProduct(String businessId, String productId) async {
    return products.firstWhere(
      (p) => p.businessId == businessId && p.id == productId,
    );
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
      imageUrl: input.imageUrl,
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
      imageUrl: input.imageUrl ?? old.imageUrl,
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
    final active = _productRepo.products
        .where((p) => p.businessId == businessId && !p.isArchived)
        .toList();
    final lowStock = active.where((p) => p.isLowStock).toList();
    final outOfStock =
        active.where((p) => p.currentStock <= Decimal.zero).length;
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
      totalCategories: 1,
      archivedProducts: 0,
      lowStockCount: lowStock.length,
      outOfStockCount: outOfStock,
      totalStockQuantity: totalQty,
      totalInventoryCostValue: totalVal,
      lowStockProducts: lowStock,
      recentMovements:
          movements.where((m) => m.businessId == businessId).toList(),
    );
  }

  @override
  Future<MovementListPage> listMovements(
    String businessId, {
    String? productId,
    int limit = 50,
    int offset = 0,
  }) async {
    final filtered = movements
        .where((m) => m.businessId == businessId)
        .where((m) => productId == null || m.productId == productId)
        .toList();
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
      imageUrl: prod.imageUrl,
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
      movementType: input.movementType ??
          (input.direction == 'in' ? 'adjustment_in' : 'adjustment_out'),
      quantityDelta: delta,
      quantityBefore: prod.currentStock,
      quantityAfter: after,
      reason: input.reason,
      notes: input.notes,
      performedByUserId: 'user-1',
      performedByName: 'Abebe Bikila',
      createdAt: DateTime.utc(2026, 1, 3),
    );
    movements.insert(0, movement);
    return movement;
  }
}

class FakeCustomerRepository implements CustomerRepository {
  final List<CustomerModel> customers = [
    CustomerModel(
      id: 'cust-1',
      businessId: 'biz-1',
      name: 'Selam Cafe PLC',
      phone: '+251911223344',
      customerType: 'organization',
      isActive: true,
      outstandingBalance: Decimal.zero,
      totalSalesCount: 0,
      totalSalesAmount: Decimal.zero,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    ),
  ];

  @override
  Future<CustomerListPage> listCustomers(
    String businessId, {
    String? search,
    String? customerType,
    bool includeInactive = false,
    int limit = 50,
    int offset = 0,
  }) async {
    final items = customers
        .where((c) => c.businessId == businessId)
        .where((c) => includeInactive || c.isActive)
        .toList();
    return CustomerListPage(items: items, total: items.length);
  }

  @override
  Future<CustomerModel> getCustomer(
    String businessId,
    String customerId,
  ) async {
    return customers.firstWhere((c) => c.id == customerId);
  }

  @override
  Future<CustomerModel> createCustomer(
    String businessId,
    CustomerCreateInput input,
  ) async {
    final c = CustomerModel(
      id: 'cust-${customers.length + 1}',
      businessId: businessId,
      name: input.name,
      phone: input.phone,
      email: input.email,
      address: input.address,
      customerType: input.customerType,
      creditLimit: input.creditLimit,
      notes: input.notes,
      isActive: true,
      outstandingBalance: Decimal.zero,
      totalSalesCount: 0,
      totalSalesAmount: Decimal.zero,
      createdAt: DateTime.utc(2026, 1, 2),
      updatedAt: DateTime.utc(2026, 1, 2),
    );
    customers.add(c);
    return c;
  }

  @override
  Future<CustomerModel> updateCustomer(
    String businessId,
    String customerId,
    CustomerUpdateInput input,
  ) async {
    return customers.firstWhere((c) => c.id == customerId);
  }
}

class FakeSupplierRepository implements SupplierRepository {
  final List<SupplierModel> suppliers = [
    SupplierModel(
      id: 'sup-1',
      businessId: 'biz-1',
      name: 'Adaa Agro Union',
      phone: '+251933445566',
      isActive: true,
      outstandingBalance: Decimal.zero,
      totalPurchasesCount: 0,
      totalPurchasesAmount: Decimal.zero,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    ),
  ];

  @override
  Future<SupplierListPage> listSuppliers(
    String businessId, {
    String? search,
    bool includeInactive = false,
    int limit = 50,
    int offset = 0,
  }) async {
    final items = suppliers
        .where((s) => s.businessId == businessId)
        .where((s) => includeInactive || s.isActive)
        .toList();
    return SupplierListPage(items: items, total: items.length);
  }

  @override
  Future<SupplierModel> getSupplier(
    String businessId,
    String supplierId,
  ) async {
    return suppliers.firstWhere((s) => s.id == supplierId);
  }

  @override
  Future<SupplierModel> createSupplier(
    String businessId,
    SupplierCreateInput input,
  ) async {
    final s = SupplierModel(
      id: 'sup-${suppliers.length + 1}',
      businessId: businessId,
      name: input.name,
      contactPerson: input.contactPerson,
      phone: input.phone,
      email: input.email,
      address: input.address,
      taxId: input.taxId,
      notes: input.notes,
      isActive: true,
      outstandingBalance: Decimal.zero,
      totalPurchasesCount: 0,
      totalPurchasesAmount: Decimal.zero,
      createdAt: DateTime.utc(2026, 1, 2),
      updatedAt: DateTime.utc(2026, 1, 2),
    );
    suppliers.add(s);
    return s;
  }

  @override
  Future<SupplierModel> updateSupplier(
    String businessId,
    String supplierId,
    SupplierUpdateInput input,
  ) async {
    return suppliers.firstWhere((s) => s.id == supplierId);
  }
}

class FakeSaleRepository implements SaleRepository {
  FakeSaleRepository(this._productRepo);

  final FakeProductRepository _productRepo;
  final List<SaleModel> sales = [];

  @override
  Future<SalesSummaryModel> getSummary(String businessId) async {
    final scoped = sales.where((s) => s.businessId == businessId).toList();
    var rev = Decimal.zero;
    var paid = Decimal.zero;
    var out = Decimal.zero;
    for (final s in scoped) {
      if (s.status == 'completed') {
        rev += s.grandTotal;
        paid += s.amountPaid;
        out += s.outstandingAmount;
      }
    }
    return SalesSummaryModel(
      businessId: businessId,
      currency: 'ETB',
      totalSalesCount: scoped.length,
      completedSalesCount: scoped.where((s) => s.status == 'completed').length,
      draftSalesCount: scoped.where((s) => s.status == 'draft').length,
      cancelledSalesCount: scoped.where((s) => s.status == 'cancelled').length,
      totalRevenue: rev,
      totalCollected: paid,
      totalOutstanding: out,
      recentSales: scoped,
    );
  }

  @override
  Future<SaleListPage> listSales(
    String businessId, {
    String? search,
    String? customerId,
    String? status,
    String? paymentStatus,
    int limit = 25,
    int offset = 0,
  }) async {
    final scoped = sales
        .where((s) => s.businessId == businessId)
        .where((s) => status == null || s.status == status)
        .toList();
    return SaleListPage(items: scoped, total: scoped.length);
  }

  @override
  Future<SaleModel> getSale(String businessId, String saleId) async {
    return sales.firstWhere((s) => s.id == saleId);
  }

  @override
  Future<SaleModel> createSale(String businessId, SaleCreateInput input) async {
    var total = Decimal.zero;
    final items = <SaleItemModel>[];
    for (final it in input.items) {
      final prod = _productRepo.products.firstWhere((p) => p.id == it.productId);
      final price = it.unitPrice ?? prod.sellingPrice;
      final sub = it.quantity * price;
      final lineTotal = sub - (it.discountAmount ?? Decimal.zero);
      total += lineTotal;
      items.add(
        SaleItemModel(
          id: 'si-${items.length + 1}',
          productId: prod.id,
          productNameSnapshot: prod.name,
          skuSnapshot: prod.sku,
          unitSnapshot: prod.unit,
          quantity: it.quantity,
          unitPrice: price,
          discountAmount: it.discountAmount ?? Decimal.zero,
          taxRate: Decimal.zero,
          taxAmount: Decimal.zero,
          lineSubtotal: sub,
          lineTotal: lineTotal,
        ),
      );
    }
    final paid = input.initialPayment?.amount ?? Decimal.zero;
    final outstanding = total - paid;
    final sale = SaleModel(
      id: 'sale-${sales.length + 1}',
      businessId: businessId,
      invoiceNumber: 'INV-${(sales.length + 1).toString().padLeft(5, '0')}',
      customerId: input.customerId,
      saleDate: DateTime.utc(2026, 1, 5),
      status: input.status,
      currency: 'ETB',
      subtotal: total,
      discountAmount: input.discountAmount ?? Decimal.zero,
      taxRate: Decimal.zero,
      taxAmount: Decimal.zero,
      grandTotal: total,
      amountPaid: paid,
      outstandingAmount: outstanding,
      paymentStatus: outstanding == Decimal.zero
          ? 'paid'
          : (paid > Decimal.zero ? 'partial' : 'unpaid'),
      createdByUserId: 'user-1',
      items: items,
      createdAt: DateTime.utc(2026, 1, 5),
      updatedAt: DateTime.utc(2026, 1, 5),
    );
    sales.insert(0, sale);
    return sale;
  }

  @override
  Future<SaleModel> completeSale(
    String businessId,
    String saleId, {
    SalePaymentInput? initialPayment,
  }) async =>
      getSale(businessId, saleId);

  @override
  Future<SaleModel> cancelSale(
    String businessId,
    String saleId, {
    required String reason,
  }) async =>
      getSale(businessId, saleId);

  @override
  Future<SalePaymentModel> recordPayment(
    String businessId,
    String saleId,
    SalePaymentInput input,
  ) async {
    return SalePaymentModel(
      id: 'sp-1',
      businessId: businessId,
      saleId: saleId,
      amount: input.amount,
      paymentMethod: input.paymentMethod,
      paymentDate: DateTime.utc(2026, 1, 5),
      status: 'posted',
      recordedByUserId: 'user-1',
      createdAt: DateTime.utc(2026, 1, 5),
    );
  }

  @override
  Future<SaleListPage> listCustomerSales(
    String businessId,
    String customerId, {
    int limit = 25,
    int offset = 0,
  }) async {
    return listSales(businessId, customerId: customerId);
  }

  @override
  Future<List<SalePaymentModel>> listCustomerPayments(
    String businessId,
    String customerId, {
    int limit = 50,
    int offset = 0,
  }) async =>
      const [];
}

class FakePurchaseRepository implements PurchaseRepository {
  FakePurchaseRepository(this._productRepo);

  final FakeProductRepository _productRepo;
  final List<PurchaseModel> purchases = [];

  @override
  Future<PurchasesSummaryModel> getSummary(String businessId) async {
    final scoped = purchases.where((p) => p.businessId == businessId).toList();
    return PurchasesSummaryModel(
      businessId: businessId,
      currency: 'ETB',
      totalPurchasesCount: scoped.length,
      receivedPurchasesCount:
          scoped.where((p) => p.status == 'received').length,
      orderedPurchasesCount: scoped.where((p) => p.status == 'ordered').length,
      draftPurchasesCount: scoped.where((p) => p.status == 'draft').length,
      totalPurchasedValue: Decimal.zero,
      totalPaid: Decimal.zero,
      totalOutstanding: Decimal.zero,
      recentPurchases: scoped,
    );
  }

  @override
  Future<PurchaseListPage> listPurchases(
    String businessId, {
    String? search,
    String? supplierId,
    String? status,
    String? paymentStatus,
    int limit = 25,
    int offset = 0,
  }) async {
    final scoped = purchases.where((p) => p.businessId == businessId).toList();
    return PurchaseListPage(items: scoped, total: scoped.length);
  }

  @override
  Future<PurchaseModel> getPurchase(
    String businessId,
    String purchaseId,
  ) async {
    return purchases.firstWhere((p) => p.id == purchaseId);
  }

  @override
  Future<PurchaseModel> createPurchase(
    String businessId,
    PurchaseCreateInput input,
  ) async {
    var total = Decimal.zero;
    for (final it in input.items) {
      final prod = _productRepo.products.firstWhere((p) => p.id == it.productId);
      total += it.quantity * (it.unitCost ?? prod.purchaseCost);
    }
    final pur = PurchaseModel(
      id: 'pur-${purchases.length + 1}',
      businessId: businessId,
      referenceNumber:
          'PUR-${(purchases.length + 1).toString().padLeft(5, '0')}',
      supplierId: input.supplierId,
      supplierName: input.supplierId == null ? null : 'Adaa Agro Union',
      purchaseDate: DateTime.utc(2026, 1, 5),
      status: input.status,
      currency: 'ETB',
      subtotal: total,
      discountAmount: Decimal.zero,
      taxRate: Decimal.zero,
      taxAmount: Decimal.zero,
      grandTotal: total,
      amountPaid: Decimal.zero,
      outstandingAmount: total,
      paymentStatus: 'unpaid',
      createdByUserId: 'user-1',
      createdAt: DateTime.utc(2026, 1, 5),
      updatedAt: DateTime.utc(2026, 1, 5),
    );
    purchases.insert(0, pur);
    return pur;
  }

  @override
  Future<PurchaseModel> updateStatus(
    String businessId,
    String purchaseId,
    String status, {
    SalePaymentInput? initialPayment,
  }) async =>
      getPurchase(businessId, purchaseId);

  @override
  Future<PurchaseModel> cancelPurchase(
    String businessId,
    String purchaseId, {
    required String reason,
  }) async =>
      getPurchase(businessId, purchaseId);

  @override
  Future<PurchasePaymentModel> recordPayment(
    String businessId,
    String purchaseId,
    SalePaymentInput input,
  ) async {
    return PurchasePaymentModel(
      id: 'pp-1',
      businessId: businessId,
      purchaseId: purchaseId,
      amount: input.amount,
      paymentMethod: input.paymentMethod,
      paymentDate: DateTime.utc(2026, 1, 5),
      status: 'posted',
      recordedByUserId: 'user-1',
      createdAt: DateTime.utc(2026, 1, 5),
    );
  }

  @override
  Future<PurchaseListPage> listSupplierPurchases(
    String businessId,
    String supplierId, {
    int limit = 25,
    int offset = 0,
  }) async =>
      listPurchases(businessId, supplierId: supplierId);

  @override
  Future<List<PurchasePaymentModel>> listSupplierPayments(
    String businessId,
    String supplierId, {
    int limit = 50,
    int offset = 0,
  }) async =>
      const [];
}

class FakeFinanceRepository implements FinanceRepository {
  final List<FinancialAccountModel> accounts = [
    FinancialAccountModel(
      id: 'fin-acc-cash',
      businessId: 'biz-1',
      coaAccountId: 'coa-1000',
      name: 'Cash on Hand',
      accountType: 'cash',
      currency: 'ETB',
      openingBalance: Decimal.zero,
      currentBalance: Decimal.parse('4500.00'),
      isDefault: true,
      isActive: true,
    ),
    FinancialAccountModel(
      id: 'fin-acc-bank',
      businessId: 'biz-1',
      coaAccountId: 'coa-1010',
      name: 'CBE Business Bank',
      accountType: 'bank',
      currency: 'ETB',
      openingBalance: Decimal.zero,
      currentBalance: Decimal.parse('12500.00'),
      isDefault: false,
      isActive: true,
    ),
  ];

  final List<ExpenseRecordModel> expenses = [
    ExpenseRecordModel(
      id: 'exp-1',
      referenceNumber: 'EXP-00001',
      categoryId: 'exp-cat-1',
      categoryName: 'Rent',
      description: 'Shop monthly rent',
      amount: Decimal.parse('2000.00'),
      amountPaid: Decimal.parse('2000.00'),
      outstandingAmount: Decimal.zero,
      currency: 'ETB',
      expenseDate: DateTime.utc(2026, 2, 1),
      paymentMethod: 'cash',
      paymentStatus: 'paid',
      status: 'posted',
    ),
  ];

  @override
  Future<FinanceSummaryModel> getSummary(String businessId) async =>
      FinanceSummaryModel(
        businessId: businessId,
        currency: 'ETB',
        totalCashAndBank: Decimal.parse('17000.00'),
        cashBalance: Decimal.parse('4500.00'),
        bankBalance: Decimal.parse('12500.00'),
        mobileMoneyBalance: Decimal.zero,
        totalReceivables: Decimal.parse('3000.00'),
        totalPayables: Decimal.parse('1500.00'),
        unpaidExpensesTotal: Decimal.zero,
        totalOtherIncome: Decimal.parse('500.00'),
        totalOperatingExpenses: Decimal.parse('2000.00'),
        accounts: accounts,
      );

  @override
  Future<List<FinancialAccountModel>> listAccounts(String businessId) async =>
      accounts;

  @override
  Future<FinancialAccountModel> createAccount(
    String businessId,
    Map<String, dynamic> body,
  ) async =>
      accounts.first;

  @override
  Future<List<AccountLedgerEntryModel>> getAccountLedger(
    String businessId,
    String accountId,
  ) async =>
      const [];

  @override
  Future<List<AccountTransferModel>> listTransfers(String businessId) async =>
      const [];

  @override
  Future<AccountTransferModel> createTransfer(
    String businessId,
    Map<String, dynamic> body,
  ) async =>
      AccountTransferModel(
        id: 'trf-1',
        transferNumber: 'TRF-00001',
        fromAccountId: accounts.first.id,
        fromAccountName: 'Cash on Hand',
        toAccountId: accounts.last.id,
        toAccountName: 'CBE Business Bank',
        amount: Decimal.parse('500.00'),
        currency: 'ETB',
        transferDate: DateTime.utc(2026, 2, 2),
        status: 'posted',
      );

  @override
  Future<List<FinanceCategoryModel>> listIncomeCategories(
    String businessId,
  ) async =>
      [
        const FinanceCategoryModel(
          id: 'inc-cat-1',
          coaAccountId: 'coa-4100',
          name: 'Other Operating Revenue',
          isActive: true,
        ),
      ];

  @override
  Future<List<IncomeRecordModel>> listIncome(
    String businessId, {
    String? status,
  }) async =>
      const [];

  @override
  Future<IncomeRecordModel> createIncome(
    String businessId,
    Map<String, dynamic> body,
  ) async =>
      IncomeRecordModel(
        id: 'inc-1',
        referenceNumber: 'INC-00001',
        categoryId: 'inc-cat-1',
        categoryName: 'Other Operating Revenue',
        description: body['description'] as String? ?? 'Income',
        amount: Decimal.parse(body['amount'].toString()),
        currency: 'ETB',
        incomeDate: DateTime.utc(2026, 2, 2),
        paymentMethod: 'cash',
        status: 'posted',
      );

  @override
  Future<IncomeRecordModel> updateIncome(
    String businessId,
    String incomeId,
    Map<String, dynamic> body,
  ) async =>
      createIncome(businessId, {'description': 'Updated', 'amount': '100.00'});

  @override
  Future<List<FinanceCategoryModel>> listExpenseCategories(
    String businessId,
  ) async =>
      [
        const FinanceCategoryModel(
          id: 'exp-cat-1',
          coaAccountId: 'coa-6000',
          name: 'Rent',
          isActive: true,
        ),
      ];

  @override
  Future<FinanceCategoryModel> createExpenseCategory(
    String businessId,
    Map<String, dynamic> body,
  ) async =>
      const FinanceCategoryModel(
        id: 'exp-cat-2',
        coaAccountId: 'coa-6000',
        name: 'Utilities',
        isActive: true,
      );

  @override
  Future<List<ExpenseRecordModel>> listExpenses(
    String businessId, {
    String? paymentStatus,
    String? categoryId,
  }) async =>
      expenses;

  @override
  Future<ExpenseRecordModel> createExpense(
    String businessId,
    Map<String, dynamic> body,
  ) async {
    final amt = Decimal.tryParse('${body['amount'] ?? 0}') ?? Decimal.zero;
    final paid = body['is_paid'] == true ? amt : Decimal.zero;
    final rec = ExpenseRecordModel(
      id: 'exp-${expenses.length + 1}',
      referenceNumber: 'EXP-${(expenses.length + 1).toString().padLeft(5, '0')}',
      categoryId: '${body['category_id'] ?? 'exp-cat-1'}',
      categoryName: 'Rent',
      description: '${body['description'] ?? 'Expense'}',
      amount: amt,
      amountPaid: paid,
      outstandingAmount: amt - paid,
      currency: 'ETB',
      expenseDate: DateTime.utc(2026, 2, 10),
      paymentMethod: '${body['payment_method'] ?? 'cash'}',
      paymentStatus: paid == amt ? 'paid' : 'unpaid',
      status: '${body['status'] ?? 'posted'}',
    );
    expenses.insert(0, rec);
    return rec;
  }

  @override
  Future<ExpenseRecordModel> payExpense(
    String businessId,
    String expenseId,
    Map<String, dynamic> body,
  ) async =>
      expenses.first;

  @override
  Future<DebtAgingReportModel> getReceivablesAging(String businessId) async =>
      DebtAgingReportModel(
        partnerKind: 'customer',
        currency: 'ETB',
        totals: DebtAgingBucketModel(
          current: Decimal.zero,
          days1To30: Decimal.zero,
          days31To60: Decimal.zero,
          days61To90: Decimal.zero,
          daysOver90: Decimal.zero,
          total: Decimal.zero,
        ),
        partners: [],
      );

  @override
  Future<PartnerDebtStatementModel> getCustomerStatement(
    String businessId,
    String customerId,
  ) async =>
      PartnerDebtStatementModel(
        partnerId: 'cust-1',
        partnerName: 'Habesha Cafe',
        partnerKind: 'customer',
        currency: 'ETB',
        openingBalance: Decimal.zero,
        totalBilled: Decimal.zero,
        totalPaidOrCredited: Decimal.zero,
        closingBalance: Decimal.zero,
        overdueBalance: Decimal.zero,
        lines: [],
      );

  @override
  Future<DebtAgingReportModel> getPayablesAging(String businessId) async =>
      DebtAgingReportModel(
        partnerKind: 'supplier',
        currency: 'ETB',
        totals: DebtAgingBucketModel(
          current: Decimal.zero,
          days1To30: Decimal.zero,
          days31To60: Decimal.zero,
          days61To90: Decimal.zero,
          daysOver90: Decimal.zero,
          total: Decimal.zero,
        ),
        partners: [],
      );

  @override
  Future<PartnerDebtStatementModel> getSupplierStatement(
    String businessId,
    String supplierId,
  ) async =>
      PartnerDebtStatementModel(
        partnerId: 'sup-1',
        partnerName: 'Horn Traders',
        partnerKind: 'supplier',
        currency: 'ETB',
        openingBalance: Decimal.zero,
        totalBilled: Decimal.zero,
        totalPaidOrCredited: Decimal.zero,
        closingBalance: Decimal.zero,
        overdueBalance: Decimal.zero,
        lines: [],
      );

  @override
  Future<List<ChartOfAccountModel>> listChartOfAccounts(
    String businessId,
  ) async =>
      [
        ChartOfAccountModel(
          id: 'coa-1000',
          code: '1000',
          name: 'Cash on Hand',
          accountType: 'asset',
          normalBalance: 'debit',
          isSystem: true,
          isActive: true,
          balance: Decimal.parse('4500.00'),
        ),
      ];

  @override
  Future<ChartOfAccountModel> createChartOfAccount(
    String businessId,
    Map<String, dynamic> body,
  ) async =>
      (await listChartOfAccounts(businessId)).first;

  @override
  Future<List<JournalEntryModel>> listJournalEntries(String businessId) async =>
      const [];

  @override
  Future<JournalEntryModel> createJournalEntry(
    String businessId,
    Map<String, dynamic> body,
  ) async =>
      JournalEntryModel(
        id: 'je-1',
        entryNumber: 'JE-00001',
        entryDate: DateTime.utc(2026, 2, 1),
        description: 'Test Entry',
        status: 'posted',
        totalDebit: Decimal.parse('100.00'),
        totalCredit: Decimal.parse('100.00'),
        lines: const [],
      );

  @override
  Future<JournalEntryModel> reverseJournalEntry(
    String businessId,
    String entryId,
    String reason,
  ) async =>
      createJournalEntry(businessId, {});

  @override
  Future<TrialBalanceModel> getTrialBalance(String businessId) async =>
      TrialBalanceModel(
        currency: 'ETB',
        totalDebit: Decimal.parse('17000.00'),
        totalCredit: Decimal.parse('17000.00'),
        isBalanced: true,
        rows: [
          TrialBalanceRowModel(
            accountId: 'coa-1000',
            code: '1000',
            name: 'Cash on Hand',
            accountType: 'asset',
            normalBalance: 'debit',
            totalDebit: Decimal.parse('17000.00'),
            totalCredit: Decimal.zero,
            netBalance: Decimal.parse('17000.00'),
          ),
        ],
      );

  @override
  Future<List<FinancialPeriodModel>> listPeriods(String businessId) async =>
      const [];

  @override
  Future<FinancialPeriodModel> createPeriod(
    String businessId,
    Map<String, dynamic> body,
  ) async =>
      FinancialPeriodModel(
        id: 'per-1',
        name: '2026-02',
        periodType: 'monthly',
        startDate: DateTime.utc(2026, 2, 1),
        endDate: DateTime.utc(2026, 2, 28),
        status: 'open',
      );

  @override
  Future<FinancialPeriodModel> updatePeriodStatus(
    String businessId,
    String periodId,
    String status,
  ) async =>
      createPeriod(businessId, {});

  final List<CashClosingModel> cashClosings = [];

  @override
  Future<CashClosingPreviewModel> previewCashClosing(
    String businessId, {
    String? financialAccountId,
  }) async {
    return CashClosingPreviewModel(
      businessId: businessId,
      financialAccountId: financialAccountId ?? 'acc-cash',
      financialAccountName: 'Cash Drawer',
      accountType: 'cash',
      currency: 'ETB',
      closingDate: DateTime.utc(2027, 1, 1),
      openingBalance: Decimal.parse('1000.00'),
      cashInflowsToday: Decimal.parse('500.00'),
      cashOutflowsToday: Decimal.parse('200.00'),
      expectedBalance: Decimal.parse('1300.00'),
      alreadyClosedToday: cashClosings.isNotEmpty,
      lastClosingAt:
          cashClosings.isNotEmpty ? cashClosings.first.closedAt : null,
    );
  }

  @override
  Future<List<CashClosingModel>> listCashClosings(String businessId) async =>
      List.unmodifiable(cashClosings);

  @override
  Future<CashClosingModel> createCashClosing(
    String businessId,
    Map<String, dynamic> body,
  ) async {
    final counted =
        Decimal.tryParse('${body['counted_balance'] ?? 0}') ?? Decimal.zero;
    final expected = Decimal.parse('1300.00');
    final closing = CashClosingModel(
      id: 'cls-${cashClosings.length + 1}',
      businessId: businessId,
      referenceNumber: 'CLS-${cashClosings.length + 1}',
      financialAccountId:
          (body['financial_account_id'] as String?) ?? 'acc-cash',
      financialAccountName: 'Cash Drawer',
      closingDate: DateTime.utc(2027, 1, 1),
      openingBalance: Decimal.parse('1000.00'),
      cashInflowsToday: Decimal.parse('500.00'),
      cashOutflowsToday: Decimal.parse('200.00'),
      expectedBalance: expected,
      countedBalance: counted,
      varianceAmount: counted - expected,
      currency: 'ETB',
      notes: body['notes'] as String?,
      status: 'completed',
      closedByName: 'Abebe Bikila',
      closedAt: DateTime.utc(2027, 1, 1, 18, 0),
    );
    cashClosings.insert(0, closing);
    return closing;
  }
}

class FakeAnalyticsRepository implements AnalyticsRepository {
  DateWindowInfoModel _win(String preset) => DateWindowInfoModel(
    preset: preset,
    timezone: 'Africa/Addis_Ababa',
    startDate: DateTime.utc(2026, 2, 1),
    endDate: DateTime.utc(2026, 2, 28),
  );

  @override
  Future<DashboardAnalyticsModel> getDashboard(
    String businessId, {
    String preset = 'this_month',
    DateTime? startDate,
    DateTime? endDate,
  }) async =>
      DashboardAnalyticsModel(
        businessId: businessId,
        currency: 'ETB',
        window: _win(preset),
        totalSalesGross: Decimal.parse('11500.00'),
        totalRevenueNet: Decimal.parse('10000.00'),
        totalCogs: Decimal.parse('6000.00'),
        grossProfit: Decimal.parse('4000.00'),
        otherIncome: Decimal.parse('500.00'),
        totalExpenses: Decimal.parse('2000.00'),
        netProfit: Decimal.parse('2500.00'),
        cashBalance: Decimal.parse('4500.00'),
        bankBalance: Decimal.parse('12500.00'),
        mobileMoneyBalance: Decimal.zero,
        totalLiquidBalance: Decimal.parse('17000.00'),
        customerReceivables: Decimal.parse('3000.00'),
        supplierPayables: Decimal.parse('1500.00'),
        unpaidExpenses: Decimal.zero,
        inventoryValueWac: Decimal.parse('9000.00'),
        salesCount: 4,
        averageTransactionValue: Decimal.parse('2500.00'),
        grossProfitMarginPct: Decimal.parse('40.00'),
        netProfitMarginPct: Decimal.parse('25.00'),
        hasCompleteCostData: true,
      );

  @override
  Future<ProfitAndLossModel> getProfitAndLoss(
    String businessId, {
    String preset = 'this_month',
    DateTime? startDate,
    DateTime? endDate,
  }) async =>
      ProfitAndLossModel(
        currency: 'ETB',
        window: _win(preset),
        accountingPolicy: 'Accrual Revenue - WAC COGS - Operating Expenses',
        grossSales: Decimal.parse('11500.00'),
        discounts: Decimal.zero,
        salesTaxExcluded: Decimal.parse('1500.00'),
        netSalesRevenue: Decimal.parse('10000.00'),
        costOfGoodsSold: Decimal.parse('6000.00'),
        grossProfit: Decimal.parse('4000.00'),
        grossProfitMarginPct: Decimal.parse('40.00'),
        operatingExpensesTotal: Decimal.parse('2000.00'),
        operatingExpensesByCategory: [
          BreakdownRowModel(
            name: 'Rent',
            amount: Decimal.parse('2000.00'),
            quantity: Decimal.zero,
            count: 1,
            secondaryAmount: Decimal.zero,
            percentage: Decimal.parse('100.00'),
          ),
        ],
        operatingProfit: Decimal.parse('2000.00'),
        otherIncome: Decimal.parse('500.00'),
        netProfit: Decimal.parse('2500.00'),
        netProfitMarginPct: Decimal.parse('25.00'),
        hasCompleteCostData: true,
        periodicBreakdown: [
          TrendPointModel(
            label: '2026-02',
            periodStart: DateTime.utc(2026, 2, 1),
            amount: Decimal.parse('10000.00'),
            secondaryAmount: Decimal.parse('2000.00'),
            count: 4,
          ),
        ],
      );

  @override
  Future<CashFlowModel> getCashFlow(
    String businessId, {
    String preset = 'this_month',
    DateTime? startDate,
    DateTime? endDate,
  }) async =>
      CashFlowModel(
        currency: 'ETB',
        window: _win(preset),
        openingCashBalance: Decimal.zero,
        cashFromSalesAndReceivables: Decimal.parse('8500.00'),
        otherIncomeReceived: Decimal.parse('500.00'),
        totalCashInflows: Decimal.parse('9000.00'),
        paymentsToSuppliers: Decimal.parse('1000.00'),
        operatingExpensesPaid: Decimal.parse('2000.00'),
        otherCashOutflows: Decimal.zero,
        totalCashOutflows: Decimal.parse('3000.00'),
        netCashFlow: Decimal.parse('6000.00'),
        internalTransfersVolume: Decimal.parse('1000.00'),
        closingCashBalance: Decimal.parse('6000.00'),
        note: 'Cash flow excludes unpaid credit and internal transfers.',
      );

  @override
  Future<SalesAnalyticsModel> getSalesAnalytics(
    String businessId, {
    String preset = 'this_month',
    DateTime? startDate,
    DateTime? endDate,
  }) async =>
      SalesAnalyticsModel(
        currency: 'ETB',
        window: _win(preset),
        totalSalesGross: Decimal.parse('11500.00'),
        totalRevenueNet: Decimal.parse('10000.00'),
        totalDiscounts: Decimal.zero,
        totalTax: Decimal.parse('1500.00'),
        refundsCancelledAmount: Decimal.zero,
        transactionCount: 4,
        averageTransactionValue: Decimal.parse('2500.00'),
        cashSalesAmount: Decimal.parse('8500.00'),
        creditOutstandingAmount: Decimal.parse('3000.00'),
        paymentMethods: const [],
        dailyTrend: const [],
        monthlyTrend: const [],
        topProducts: const [],
        byCategory: const [],
        byCustomer: const [],
        byEmployee: const [],
      );

  @override
  Future<PurchaseAnalyticsModel> getPurchaseAnalytics(
    String businessId, {
    String preset = 'this_month',
    DateTime? startDate,
    DateTime? endDate,
  }) async =>
      PurchaseAnalyticsModel(
        currency: 'ETB',
        window: _win(preset),
        totalPurchases: Decimal.parse('3000.00'),
        amountPaid: Decimal.parse('1500.00'),
        outstandingPayables: Decimal.parse('1500.00'),
        purchaseCount: 1,
        totalQuantityReceived: Decimal.parse('5.000'),
        paymentMethods: const [],
        dailyTrend: const [],
        bySupplier: const [],
        byProduct: const [],
        byCategory: const [],
        policyNote: 'Purchases increase inventory assets, not opex.',
      );

  @override
  Future<InventoryAnalyticsModel> getInventoryAnalytics(
    String businessId, {
    String preset = 'this_month',
    DateTime? startDate,
    DateTime? endDate,
  }) async =>
      InventoryAnalyticsModel(
        currency: 'ETB',
        window: _win(preset),
        totalProducts: 1,
        totalStockUnits: Decimal.parse('15.000'),
        totalValuationWac: Decimal.parse('9000.00'),
        estimatedRetailValue: Decimal.parse('15000.00'),
        lowStockCount: 0,
        outOfStockCount: 0,
        stockInQty: Decimal.parse('25.000'),
        stockOutQty: Decimal.parse('10.000'),
        manualAdjustmentsNetQty: Decimal.zero,
        byCategory: const [],
        fastMovingProducts: const [],
        slowMovingProducts: const [],
        lowStockProducts: const [],
      );

  @override
  Future<ExpenseAnalyticsModel> getExpenseAnalytics(
    String businessId, {
    String preset = 'this_month',
    DateTime? startDate,
    DateTime? endDate,
  }) async =>
      ExpenseAnalyticsModel(
        currency: 'ETB',
        window: _win(preset),
        totalExpenses: Decimal.parse('2000.00'),
        paidExpenses: Decimal.parse('2000.00'),
        unpaidExpenses: Decimal.zero,
        expenseCount: 1,
        previousPeriodTotal: Decimal.zero,
        byCategory: const [],
        dailyTrend: const [],
        monthlyTrend: const [],
      );

  @override
  Future<CustomerAnalyticsModel> getCustomerAnalytics(
    String businessId, {
    String preset = 'this_month',
    DateTime? startDate,
    DateTime? endDate,
  }) async =>
      CustomerAnalyticsModel(
        currency: 'ETB',
        window: _win(preset),
        totalCustomers: 1,
        activeCreditCustomers: 1,
        totalCustomerSales: Decimal.parse('11500.00'),
        totalReceivables: Decimal.parse('3000.00'),
        overdueReceivables: Decimal.zero,
        topCustomers: const [],
      );

  @override
  Future<SupplierAnalyticsModel> getSupplierAnalytics(
    String businessId, {
    String preset = 'this_month',
    DateTime? startDate,
    DateTime? endDate,
  }) async =>
      SupplierAnalyticsModel(
        currency: 'ETB',
        window: _win(preset),
        totalSuppliers: 1,
        activePayableSuppliers: 1,
        totalSupplierPurchases: Decimal.parse('3000.00'),
        totalPayables: Decimal.parse('1500.00'),
        overduePayables: Decimal.zero,
        topSuppliers: const [],
      );
}

class FakeAIRepository implements AIRepository {
  final List<AIConversationModel> conversations = [];
  final Map<String, List<AIMessageModel>> messagesByConv = {};

  @override
  Future<List<AIConversationModel>> listConversations(String businessId) async =>
      conversations.where((c) => c.businessId == businessId).toList();

  @override
  Future<AIConversationModel> createConversation(
    String businessId, {
    String? title,
  }) async {
    final now = DateTime.utc(2026, 2, 10);
    final conv = AIConversationModel(
      id: 'conv-${conversations.length + 1}',
      businessId: businessId,
      userId: 'user-1',
      title: title ?? 'New Business Chat',
      status: 'active',
      lastMessageAt: now,
      createdAt: now,
      updatedAt: now,
    );
    conversations.insert(0, conv);
    messagesByConv[conv.id] = [];
    return conv;
  }

  @override
  Future<AIConversationModel> renameConversation(
    String businessId,
    String conversationId,
    String title,
  ) async {
    final idx = conversations.indexWhere((c) => c.id == conversationId);
    final old = conversations[idx];
    final updated = AIConversationModel(
      id: old.id,
      businessId: old.businessId,
      userId: old.userId,
      title: title,
      status: old.status,
      lastMessageAt: old.lastMessageAt,
      createdAt: old.createdAt,
      updatedAt: DateTime.utc(2026, 2, 11),
    );
    conversations[idx] = updated;
    return updated;
  }

  @override
  Future<void> deleteConversation(
    String businessId,
    String conversationId,
  ) async {
    conversations.removeWhere((c) => c.id == conversationId);
    messagesByConv.remove(conversationId);
  }

  @override
  Future<List<AIMessageModel>> listMessages(
    String businessId,
    String conversationId,
  ) async =>
      List.of(messagesByConv[conversationId] ?? const []);

  @override
  Future<AIChatTurnModel> sendMessage(
    String businessId,
    String conversationId,
    String content,
  ) async {
    final list = messagesByConv.putIfAbsent(conversationId, () => []);
    final now = DateTime.utc(2026, 2, 10, 10, list.length + 1);
    final uMsg = AIMessageModel(
      id: 'msg-u-${list.length + 1}',
      businessId: businessId,
      conversationId: conversationId,
      role: 'user',
      content: content,
      messageType: 'text',
      createdAt: now,
    );
    final aMsg = AIMessageModel(
      id: 'msg-a-${list.length + 2}',
      businessId: businessId,
      conversationId: conversationId,
      role: 'assistant',
      content:
          '### Business Data Summary\n- **Profit & Loss (ETB)**: Net Sales Revenue `10000.00`, Net Profit `2500.00`.',
      messageType: 'insight',
      provider: 'mock',
      model: 'bizledger-deterministic-v1',
      referencedTools: const ['get_profit_and_loss'],
      totalTokens: 330,
      createdAt: now.add(const Duration(seconds: 1)),
    );
    list.addAll([uMsg, aMsg]);
    final conv = await renameConversation(businessId, conversationId, content);
    return AIChatTurnModel(
      conversation: conv,
      userMessage: uMsg,
      assistantMessage: aMsg,
    );
  }

  @override
  Future<List<AISuggestionModel>> getSuggestions(String businessId) async =>
      const [
        AISuggestionModel(
          title: 'Profit & Loss',
          prompt: 'Explain my current profit and loss.',
          category: 'finance',
        ),
        AISuggestionModel(
          title: 'Low Stock Alert',
          prompt: 'Which products are running low?',
          category: 'inventory',
        ),
      ];

  @override
  Future<AIInsightsResponseModel> getInsights(String businessId) async =>
      AIInsightsResponseModel(
        currency: 'ETB',
        generatedAt: DateTime.utc(2026, 2, 10),
        insights: const [
          AIBusinessInsightModel(
            category: 'inventory',
            severity: 'warning',
            title: 'Inventory Replenishment Review',
            finding: '2 item(s) low on stock.',
            supportingData: 'Coffee Machine, Espresso Maker',
            whyItMatters: 'Stockouts halt sales on popular items.',
            nextStep: 'Review supplier lead times.',
          ),
        ],
      );

  @override
  Future<AIUsageSummaryModel> getUsage(String businessId) async =>
      AIUsageSummaryModel(
        provider: 'mock',
        model: 'bizledger-deterministic-v1',
        isConfigured: true,
        requestsToday: 1,
        tokensUsedToday: 330,
        dailyTokenLimit: 100000,
        tokensRemainingToday: 99670,
        rateLimitPerMinute: 20,
        estimatedCostUsdToday: Decimal.parse('0.000100'),
        totalTokensAllTime: 330,
      );

  final List<AIActionProposalModel> proposals = [
    AIActionProposalModel(
      id: 'prop-1',
      businessId: 'biz-1',
      actionType: 'stock_adjustment',
      title: 'Adjust stock: White Teff (+10.000 kg)',
      rationale: 'Restock recommendation for low-stock item White Teff.',
      riskLevel: 'medium',
      payload: const {'product_id': 'prod-1', 'quantity': '10.000'},
      preview: const {
        'impact': '+10.000 kg',
      },
      status: 'pending',
      createdAt: DateTime.utc(2026, 2, 10),
    ),
  ];

  @override
  Future<List<AIActionProposalModel>> listProposals(
    String businessId, {
    String? status,
  }) async {
    return proposals
        .where((p) => p.businessId == businessId)
        .where((p) => status == null || p.status == status)
        .toList(growable: false);
  }

  @override
  Future<AIActionProposalModel> approveProposal(
    String businessId,
    String proposalId,
  ) async {
    final idx = proposals.indexWhere((p) => p.id == proposalId);
    final old = proposals[idx];
    final updated = AIActionProposalModel(
      id: old.id,
      businessId: old.businessId,
      conversationId: old.conversationId,
      actionType: old.actionType,
      title: old.title,
      rationale: old.rationale,
      riskLevel: old.riskLevel,
      payload: old.payload,
      preview: old.preview,
      status: 'executed',
      resultSummary: 'Adjusted stock for White Teff (+10.000 kg).',
      createdAt: old.createdAt,
    );
    proposals[idx] = updated;
    return updated;
  }

  @override
  Future<AIActionProposalModel> rejectProposal(
    String businessId,
    String proposalId, {
    String? reason,
  }) async {
    final idx = proposals.indexWhere((p) => p.id == proposalId);
    final old = proposals[idx];
    final updated = AIActionProposalModel(
      id: old.id,
      businessId: old.businessId,
      conversationId: old.conversationId,
      actionType: old.actionType,
      title: old.title,
      rationale: old.rationale,
      riskLevel: old.riskLevel,
      payload: old.payload,
      preview: old.preview,
      status: 'rejected',
      rejectionReason: reason ?? 'Rejected by reviewer',
      createdAt: old.createdAt,
    );
    proposals[idx] = updated;
    return updated;
  }
}

class FakeIntegrationRepository implements IntegrationRepository {
  final List<SmsSourceConfigModel> sources = [
    const SmsSourceConfigModel(
      id: 'src-1',
      sourceType: 'manual_paste',
      isEnabled: true,
      consentGranted: true,
      retentionDays: 90,
      filterOtp: true,
      autoDetectDuplicates: true,
    ),
  ];

  final List<TransactionCandidateModel> candidates = [
    TransactionCandidateModel(
      id: 'cand-1',
      inputMethod: 'manual_paste',
      sanitizedPreview: 'You received ETB 3,500.00 from Abebe via Telebirr Ref: TB8844',
      senderLabel: 'Telebirr',
      status: 'pending',
      isOtpFiltered: false,
      receivedAt: DateTime.utc(2026, 2, 12),
      detection: TransactionDetectionModel(
        id: 'det-1',
        isFinancialTransaction: true,
        transactionCategory: 'customer_payment',
        direction: 'inflow',
        amount: Decimal.parse('3500.00'),
        currency: 'ETB',
        providerName: 'Telebirr',
        transactionReference: 'TB8844',
        confidenceScore: Decimal.parse('0.90'),
      ),
    ),
  ];

  @override
  Future<List<SmsSourceConfigModel>> listSmsSources(String businessId) async =>
      sources;

  @override
  Future<SmsSourceConfigModel> updateSmsSource(
    String businessId,
    String sourceType,
    Map<String, dynamic> body,
  ) async =>
      sources.first;

  @override
  Future<TransactionCandidateModel> submitSmsMessage(
    String businessId, {
    required String messageText,
    String inputMethod = 'manual_paste',
    String? senderLabel,
  }) async =>
      candidates.first;

  @override
  Future<List<TransactionCandidateModel>> listSmsCandidates(
    String businessId, {
    String? status,
  }) async =>
      status == null
          ? candidates
          : candidates.where((c) => c.status == status).toList();

  @override
  Future<TransactionCandidateModel> confirmSmsCandidate(
    String businessId,
    String candidateId,
    Map<String, dynamic> body,
  ) async =>
      candidates.first;

  @override
  Future<SmsProviderBalanceSummaryModel> getSmsBalances(
    String businessId,
  ) async =>
      SmsProviderBalanceSummaryModel(
        currency: 'ETB',
        totalBalance: Decimal.parse('62.34'),
        recentInflowTotal: Decimal.parse('310.00'),
        recentOutflowTotal: Decimal.parse('550.00'),
        selectedProviders: const ['telebirr', 'cbe'],
        accounts: [
          SmsAccountBalanceModel(
            providerCode: 'telebirr',
            providerName: 'Telebirr',
            balance: Decimal.parse('57.00'),
            currency: 'ETB',
            lastMessageAt: DateTime.utc(2026, 2, 12),
            lastDirection: 'outflow',
            lastAmount: Decimal.parse('200.00'),
          ),
          SmsAccountBalanceModel(
            providerCode: 'cbe',
            providerName: 'Commercial Bank of Ethiopia (CBE)',
            accountHint: '****3865',
            balance: Decimal.parse('5.34'),
            currency: 'ETB',
            lastMessageAt: DateTime.utc(2026, 2, 12),
            lastDirection: 'outflow',
            lastAmount: Decimal.parse('350.00'),
          ),
        ],
      );

  @override
  Future<SmsBatchSyncResultModel> syncSmsBatch(
    String businessId,
    List<Map<String, dynamic>> messages, {
    String inputMethod = 'android_sms_limited',
  }) async =>
      SmsBatchSyncResultModel(
        ingestedCount: 0,
        skippedDuplicates: 0,
        otpFilteredCount: 0,
        ignoredUnselectedProviderCount: 0,
        balanceSummary: await getSmsBalances(businessId),
      );

  @override
  Future<TransactionCandidateModel> rejectSmsCandidate(
    String businessId,
    String candidateId,
    String reason,
  ) async =>
      candidates.first;

  @override
  Future<List<IntegrationProviderModel>> listProviders() async => const [
    IntegrationProviderModel(
      code: 'telebirr',
      name: 'Ethio Telecom Telebirr',
      category: 'mobile_money',
      isSandboxSupported: true,
      isLiveSupported: false,
      capabilities: ['webhook_receive', 'sms_match'],
      limitationsNote: 'Sandbox & HMAC webhook ready; live API requires merchant keys.',
    ),
  ];

  @override
  Future<List<BusinessIntegrationModel>> listBusinessIntegrations(
    String businessId,
  ) async =>
      const [];

  @override
  Future<BusinessIntegrationModel> configureIntegration(
    String businessId,
    String providerCode,
    Map<String, dynamic> body,
  ) async =>
      const BusinessIntegrationModel(
        id: 'int-1',
        providerCode: 'telebirr',
        displayName: 'Ethio Telecom Telebirr',
        environment: 'sandbox',
        status: 'active',
        hasWebhookSecret: true,
      );

  @override
  Future<(bool, String)> testIntegration(
    String businessId,
    String providerCode,
  ) async =>
      (true, 'Telebirr (sandbox) configuration verified.');

  @override
  Future<int> importCsvTransactions(
    String businessId,
    String csvContent, {
    String? providerHint,
  }) async =>
      1;

  @override
  Future<List<IntegrationSyncLogModel>> listSyncLogs(
    String businessId,
  ) async =>
      const [];
}

class FakeNotificationRepository implements NotificationRepository {
  final List<AppNotificationModel> items = [
    AppNotificationModel(
      id: 'notif-1',
      category: 'low_stock',
      severity: 'warning',
      title: 'Low stock: White Teff',
      message: 'Stock (8.000 kg) is below threshold (10.000 kg).',
      targetType: 'product',
      targetId: 'prod-1',
      isRead: false,
      createdAt: DateTime.utc(2026, 2, 1, 9, 0),
    ),
  ];

  final List<NotificationPreferenceModel> prefs = [
    const NotificationPreferenceModel(
      category: 'low_stock',
      inAppEnabled: true,
      emailEnabled: false,
      pushEnabled: true,
    ),
    const NotificationPreferenceModel(
      category: 'sync_failure',
      inAppEnabled: true,
      emailEnabled: false,
      pushEnabled: true,
    ),
  ];

  @override
  Future<List<AppNotificationModel>> listNotifications(
    String businessId, {
    bool unreadOnly = false,
    int limit = 50,
  }) async {
    return items
        .where((n) => !unreadOnly || !n.isRead)
        .take(limit)
        .toList(growable: false);
  }

  @override
  Future<({int createdCount, int totalUnread})> scanAlerts(
    String businessId,
  ) async {
    return (
      createdCount: 0,
      totalUnread: items.where((n) => !n.isRead).length,
    );
  }

  @override
  Future<AppNotificationModel> markRead(
    String businessId,
    String notificationId,
  ) async {
    final idx = items.indexWhere((n) => n.id == notificationId);
    final old = items[idx];
    final updated = AppNotificationModel(
      id: old.id,
      category: old.category,
      severity: old.severity,
      title: old.title,
      message: old.message,
      targetType: old.targetType,
      targetId: old.targetId,
      isRead: true,
      createdAt: old.createdAt,
    );
    items[idx] = updated;
    return updated;
  }

  @override
  Future<int> markAllRead(String businessId) async {
    var count = 0;
    for (var i = 0; i < items.length; i++) {
      if (!items[i].isRead) {
        count++;
        final old = items[i];
        items[i] = AppNotificationModel(
          id: old.id,
          category: old.category,
          severity: old.severity,
          title: old.title,
          message: old.message,
          targetType: old.targetType,
          targetId: old.targetId,
          isRead: true,
          createdAt: old.createdAt,
        );
      }
    }
    return count;
  }

  @override
  Future<List<NotificationPreferenceModel>> getPreferences(
    String businessId,
  ) async =>
      List.of(prefs);

  @override
  Future<NotificationPreferenceModel> updatePreference(
    String businessId,
    String category, {
    bool? inAppEnabled,
    bool? emailEnabled,
    bool? pushEnabled,
  }) async {
    final idx = prefs.indexWhere((p) => p.category == category);
    final old = prefs[idx];
    final updated = NotificationPreferenceModel(
      category: old.category,
      inAppEnabled: inAppEnabled ?? old.inAppEnabled,
      emailEnabled: emailEnabled ?? old.emailEnabled,
      pushEnabled: pushEnabled ?? old.pushEnabled,
    );
    prefs[idx] = updated;
    return updated;
  }

  @override
  Future<void> reportSyncFailure(
    String businessId, {
    required String operationSummary,
    required String errorReason,
  }) async {
    items.insert(
      0,
      AppNotificationModel(
        id: 'notif-${items.length + 1}',
        category: 'sync_failure',
        severity: 'warning',
        title: 'Offline sync issue: $operationSummary',
        message: errorReason,
        targetType: 'offline_queue',
        isRead: false,
        createdAt: DateTime.now().toUtc(),
      ),
    );
  }
}

List<Override> buildTestOverrides({
  required FakeAuthRepository authRepo,
  required FakeBusinessRepository businessRepo,
  FakeCategoryRepository? categoryRepo,
  FakeProductRepository? productRepo,
  FakeInventoryRepository? inventoryRepo,
  FakeCustomerRepository? customerRepo,
  FakeSupplierRepository? supplierRepo,
  FakeSaleRepository? saleRepo,
  FakePurchaseRepository? purchaseRepo,
  FakeFinanceRepository? financeRepo,
  FakeAnalyticsRepository? analyticsRepo,
  FakeAIRepository? aiRepo,
  FakeIntegrationRepository? integrationRepo,
  FakeNotificationRepository? notificationRepo,
  OfflineStore? offlineStore,
}) {
  final prodRepo = productRepo ?? FakeProductRepository();
  final invRepo = inventoryRepo ?? FakeInventoryRepository(prodRepo);
  final catRepo = categoryRepo ?? FakeCategoryRepository();
  final custRepo = customerRepo ?? FakeCustomerRepository();
  final supRepo = supplierRepo ?? FakeSupplierRepository();
  final slRepo = saleRepo ?? FakeSaleRepository(prodRepo);
  final purRepo = purchaseRepo ?? FakePurchaseRepository(prodRepo);
  final finRepo = financeRepo ?? FakeFinanceRepository();
  final anaRepo = analyticsRepo ?? FakeAnalyticsRepository();
  final assistantRepo = aiRepo ?? FakeAIRepository();
  final intRepo = integrationRepo ?? FakeIntegrationRepository();
  final notifRepo = notificationRepo ?? FakeNotificationRepository();
  final localStore = offlineStore ?? InMemoryOfflineStore();
  return [
    secureStorageProvider.overrideWithValue(InMemorySecureStorageService()),
    offlineStoreProvider.overrideWithValue(localStore),
    authRepositoryProvider.overrideWithValue(authRepo),
    businessRepositoryProvider.overrideWithValue(businessRepo),
    categoryRepositoryProvider.overrideWithValue(catRepo),
    productRepositoryProvider.overrideWithValue(prodRepo),
    inventoryRepositoryProvider.overrideWithValue(invRepo),
    customerRepositoryProvider.overrideWithValue(custRepo),
    supplierRepositoryProvider.overrideWithValue(supRepo),
    saleRepositoryProvider.overrideWithValue(slRepo),
    purchaseRepositoryProvider.overrideWithValue(purRepo),
    financeRepositoryProvider.overrideWithValue(finRepo),
    analyticsRepositoryProvider.overrideWithValue(anaRepo),
    aiRepositoryProvider.overrideWithValue(assistantRepo),
    integrationRepositoryProvider.overrideWithValue(intRepo),
    notificationRepositoryProvider.overrideWithValue(notifRepo),
    dashboardRepositoryProvider.overrideWith(
      (ref) => _FakeDashboardRepository(
        ref: ref,
        invRepo: invRepo,
        saleRepo: slRepo,
        purRepo: purRepo,
        finRepo: finRepo,
        anaRepo: anaRepo,
        intRepo: intRepo,
      ),
    ),
  ];
}

class _FakeDashboardRepository implements DashboardRepository {
  _FakeDashboardRepository({
    required this.ref,
    required this.invRepo,
    required this.saleRepo,
    required this.purRepo,
    required this.finRepo,
    required this.anaRepo,
    required this.intRepo,
  });

  final Ref ref;
  final FakeInventoryRepository invRepo;
  final FakeSaleRepository saleRepo;
  final FakePurchaseRepository purRepo;
  final FakeFinanceRepository finRepo;
  final FakeAnalyticsRepository anaRepo;
  final FakeIntegrationRepository intRepo;

  @override
  Future<DashboardOverviewModel> getOverview(
    String businessId, {
    BusinessModel? business,
  }) async {
    final biz = ref.read(activeBusinessProvider);
    final inv = await invRepo.getSummary(businessId);
    final sales = biz != null && biz.hasPermission('sale:read')
        ? await saleRepo.getSummary(businessId)
        : null;
    final purchases = biz != null && biz.hasPermission('purchase:read')
        ? await purRepo.getSummary(businessId)
        : null;
    final finance = biz != null && biz.hasPermission('finance:read')
        ? await finRepo.getSummary(businessId)
        : null;
    final analytics = biz != null && biz.hasPermission('analytics:read')
        ? await anaRepo.getDashboard(businessId)
        : null;
    final sms = biz != null && biz.hasPermission('sms:read')
        ? await intRepo.getSmsBalances(businessId)
        : null;
    return DashboardOverviewModel(
      inventorySummary: inv,
      salesSummary: sales,
      purchasesSummary: purchases,
      financeSummary: finance,
      dashboardAnalytics: analytics,
      smsBalances: sms,
    );
  }
}
