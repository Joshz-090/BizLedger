import 'dart:convert';

import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:bizledger/core/errors/app_exception.dart';
import 'package:bizledger/core/offline/offline_store.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/categories/data/category_repository.dart';
import 'package:bizledger/features/categories/domain/category_model.dart';
import 'package:bizledger/features/customers/data/customer_repository.dart';
import 'package:bizledger/features/customers/domain/customer_model.dart';
import 'package:bizledger/features/customers/presentation/customer_controller.dart';
import 'package:bizledger/features/finance/data/finance_repository.dart';
import 'package:bizledger/features/finance/domain/finance_model.dart';
import 'package:bizledger/features/finance/presentation/finance_controller.dart';
import 'package:bizledger/features/inventory/presentation/inventory_controller.dart';
import 'package:bizledger/features/notifications/data/notification_repository.dart';
import 'package:bizledger/features/products/data/product_repository.dart';
import 'package:bizledger/features/products/domain/product_model.dart';
import 'package:bizledger/features/products/presentation/product_controller.dart';
import 'package:bizledger/features/sales/data/sale_repository.dart';
import 'package:bizledger/features/sales/domain/sale_model.dart';
import 'package:bizledger/features/sales/presentation/sale_controller.dart';
import 'package:bizledger/features/suppliers/data/supplier_repository.dart';
import 'package:bizledger/features/suppliers/domain/supplier_model.dart';

class OfflineLineDraft {
  const OfflineLineDraft({
    required this.product,
    required this.quantity,
    this.unitPrice,
  });

  final ProductModel product;
  final Decimal quantity;
  final Decimal? unitPrice;

  Decimal get effectivePrice => unitPrice ?? product.sellingPrice;
  Decimal get lineTotalPreview => quantity * effectivePrice;
}

class OfflineSyncState {
  const OfflineSyncState({
    this.cachedProducts = const [],
    this.cachedCategories = const [],
    this.cachedCustomers = const [],
    this.cachedSuppliers = const [],
    this.cachedExpenseCategories = const [],
    this.cachedAccounts = const [],
    this.lastSyncedAt,
    this.operations = const [],
    this.isRefreshingCatalog = false,
    this.isSyncing = false,
    this.usingCachedFallback = false,
    this.statusMessage,
    this.errorMessage,
  });

  final List<ProductModel> cachedProducts;
  final List<CategoryModel> cachedCategories;
  final List<CustomerModel> cachedCustomers;
  final List<SupplierModel> cachedSuppliers;
  final List<FinanceCategoryModel> cachedExpenseCategories;
  final List<FinancialAccountModel> cachedAccounts;
  final DateTime? lastSyncedAt;
  final List<OfflineQueuedOperation> operations;
  final bool isRefreshingCatalog;
  final bool isSyncing;
  final bool usingCachedFallback;
  final String? statusMessage;
  final String? errorMessage;

  int get pendingCount => operations
      .where((o) => o.status == OfflineSyncStatus.pendingSync)
      .length;
  int get conflictOrFailedCount => operations
      .where(
        (o) =>
            o.status == OfflineSyncStatus.conflict ||
            o.status == OfflineSyncStatus.failed,
      )
      .length;

  OfflineSyncState copyWith({
    List<ProductModel>? cachedProducts,
    List<CategoryModel>? cachedCategories,
    List<CustomerModel>? cachedCustomers,
    List<SupplierModel>? cachedSuppliers,
    List<FinanceCategoryModel>? cachedExpenseCategories,
    List<FinancialAccountModel>? cachedAccounts,
    DateTime? lastSyncedAt,
    List<OfflineQueuedOperation>? operations,
    bool? isRefreshingCatalog,
    bool? isSyncing,
    bool? usingCachedFallback,
    String? statusMessage,
    bool clearStatus = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return OfflineSyncState(
      cachedProducts: cachedProducts ?? this.cachedProducts,
      cachedCategories: cachedCategories ?? this.cachedCategories,
      cachedCustomers: cachedCustomers ?? this.cachedCustomers,
      cachedSuppliers: cachedSuppliers ?? this.cachedSuppliers,
      cachedExpenseCategories:
          cachedExpenseCategories ?? this.cachedExpenseCategories,
      cachedAccounts: cachedAccounts ?? this.cachedAccounts,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      operations: operations ?? this.operations,
      isRefreshingCatalog: isRefreshingCatalog ?? this.isRefreshingCatalog,
      isSyncing: isSyncing ?? this.isSyncing,
      usingCachedFallback: usingCachedFallback ?? this.usingCachedFallback,
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class OfflineSyncController extends Notifier<OfflineSyncState> {
  static const _uuid = Uuid();
  String? _loadedBusinessId;

  @override
  OfflineSyncState build() {
    final biz = ref.watch(activeBusinessProvider);
    if (biz != null && biz.id != _loadedBusinessId) {
      _loadedBusinessId = biz.id;
      Future.microtask(() => loadLocalState(biz.id));
    } else if (biz == null) {
      _loadedBusinessId = null;
    }
    return const OfflineSyncState();
  }

  Future<void> loadLocalState(String businessId) async {
    final store = ref.read(offlineStoreProvider);
    final prodSnap = await store.readSnapshot(businessId, 'products');
    final catSnap = await store.readSnapshot(businessId, 'categories');
    final custSnap = await store.readSnapshot(businessId, 'customers');
    final supSnap = await store.readSnapshot(businessId, 'suppliers');
    final expCatSnap =
        await store.readSnapshot(businessId, 'expense_categories');
    final acctSnap = await store.readSnapshot(businessId, 'financial_accounts');
    final ops = await store.listOperations(businessId);

    List<T> decodeList<T>(
      CachedCatalogSnapshot? snap,
      T Function(Map<String, dynamic>) parser,
    ) {
      if (snap == null) return <T>[];
      return (jsonDecode(snap.payloadJson) as List<dynamic>)
          .map((e) => parser(e as Map<String, dynamic>))
          .toList(growable: false);
    }

    state = state.copyWith(
      cachedProducts: decodeList(prodSnap, ProductModel.fromJson),
      cachedCategories: decodeList(catSnap, CategoryModel.fromJson),
      cachedCustomers: decodeList(custSnap, CustomerModel.fromJson),
      cachedSuppliers: decodeList(supSnap, SupplierModel.fromJson),
      cachedExpenseCategories:
          decodeList(expCatSnap, FinanceCategoryModel.fromJson),
      cachedAccounts: decodeList(acctSnap, FinancialAccountModel.fromJson),
      lastSyncedAt: prodSnap?.syncedAt ?? catSnap?.syncedAt,
      operations: ops,
      clearError: true,
    );
  }

  Future<void> refreshCatalogSnapshot() async {
    final biz = ref.read(activeBusinessProvider);
    if (biz == null) return;
    state = state.copyWith(
      isRefreshingCatalog: true,
      clearError: true,
      clearStatus: true,
    );

    final store = ref.read(offlineStoreProvider);
    try {
      final prodPage = await ref.read(productRepositoryProvider).listProducts(
            biz.id,
            limit: 200,
            offset: 0,
          );
      final cats = await ref
          .read(categoryRepositoryProvider)
          .listCategories(biz.id);

      await store.saveSnapshot(
        biz.id,
        'products',
        jsonEncode(
          prodPage.items.map(_productToSnapshotJson).toList(growable: false),
        ),
      );
      await store.saveSnapshot(
        biz.id,
        'categories',
        jsonEncode(
          cats.map(_categoryToSnapshotJson).toList(growable: false),
        ),
      );

      var customers = state.cachedCustomers;
      if (biz.hasPermission('customer:read')) {
        try {
          final custPage = await ref
              .read(customerRepositoryProvider)
              .listCustomers(biz.id, limit: 200, offset: 0);
          customers = custPage.items;
          await store.saveSnapshot(
            biz.id,
            'customers',
            jsonEncode(
              customers.map(_customerToSnapshotJson).toList(growable: false),
            ),
          );
        } catch (_) {}
      }

      var suppliers = state.cachedSuppliers;
      if (biz.hasPermission('supplier:read')) {
        try {
          final supPage = await ref
              .read(supplierRepositoryProvider)
              .listSuppliers(biz.id, limit: 200, offset: 0);
          suppliers = supPage.items;
          await store.saveSnapshot(
            biz.id,
            'suppliers',
            jsonEncode(
              suppliers.map(_supplierToSnapshotJson).toList(growable: false),
            ),
          );
        } catch (_) {}
      }

      var expCats = state.cachedExpenseCategories;
      if (biz.hasPermission('expense:read')) {
        try {
          expCats = await ref
              .read(financeRepositoryProvider)
              .listExpenseCategories(biz.id);
          await store.saveSnapshot(
            biz.id,
            'expense_categories',
            jsonEncode(
              expCats.map(_expenseCategoryToSnapshotJson).toList(growable: false),
            ),
          );
        } catch (_) {}
      }

      var accounts = state.cachedAccounts;
      if (biz.hasPermission('finance:read')) {
        try {
          accounts = await ref
              .read(financeRepositoryProvider)
              .listAccounts(biz.id);
          await store.saveSnapshot(
            biz.id,
            'financial_accounts',
            jsonEncode(
              accounts.map(_accountToSnapshotJson).toList(growable: false),
            ),
          );
        } catch (_) {}
      }

      state = state.copyWith(
        cachedProducts: prodPage.items,
        cachedCategories: cats,
        cachedCustomers: customers,
        cachedSuppliers: suppliers,
        cachedExpenseCategories: expCats,
        cachedAccounts: accounts,
        lastSyncedAt: DateTime.now().toUtc(),
        isRefreshingCatalog: false,
        usingCachedFallback: false,
        statusMessage:
            'Synced ${prodPage.items.length} products, ${cats.length} categories, ${customers.length} customers, ${suppliers.length} suppliers & ${expCats.length} expense categories.',
      );
    } on AppException catch (exc) {
      await loadLocalState(biz.id);
      state = state.copyWith(
        isRefreshingCatalog: false,
        usingCachedFallback: true,
        errorMessage:
            'Could not reach server (${exc.message}). Using locally cached snapshot.',
      );
    } catch (exc) {
      await loadLocalState(biz.id);
      state = state.copyWith(
        isRefreshingCatalog: false,
        usingCachedFallback: true,
        errorMessage: 'Catalog sync failed ($exc). Using locally cached snapshot.',
      );
    }
  }

  Future<void> createOfflineSaleOperation({
    required List<OfflineLineDraft> lines,
    String? customerId,
    String? customerName,
    String? notes,
    bool saveAsDraft = false,
  }) async {
    final biz = ref.read(activeBusinessProvider);
    if (biz == null) throw StateError('No active business selected');
    if (lines.isEmpty) {
      throw const AppException(
        message: 'Select at least one cached product for the offline sale.',
      );
    }

    final now = DateTime.now().toUtc();
    final opId = _uuid.v4();
    final idemKey = 'offline-sale-$opId';
    final totalPreview = lines.fold<Decimal>(
      Decimal.zero,
      (sum, item) => sum + item.lineTotalPreview,
    );
    final payload = {
      'customer_id': ?customerId,
      'customer_name': ?customerName,
      'status': 'completed',
      if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      'idempotency_key': idemKey,
      'preview_total': totalPreview.toStringAsFixed(2),
      'items': lines
          .map(
            (l) => {
              'product_id': l.product.id,
              'product_name': l.product.name,
              'quantity': l.quantity.toString(),
              if (l.unitPrice != null)
                'unit_price': l.unitPrice!.toStringAsFixed(2),
            },
          )
          .toList(growable: false),
    };

    final op = OfflineQueuedOperation(
      id: opId,
      businessId: biz.id,
      operationType: 'sale_create',
      title:
          'Offline Sale (${lines.length} item${lines.length == 1 ? '' : 's'} • Est. ${biz.defaultCurrency} ${totalPreview.toStringAsFixed(2)})',
      payloadJson: jsonEncode(payload),
      idempotencyKey: idemKey,
      status: saveAsDraft
          ? OfflineSyncStatus.localDraft
          : OfflineSyncStatus.pendingSync,
      retryCount: 0,
      createdAt: now,
      updatedAt: now,
    );

    await ref.read(offlineStoreProvider).upsertOperation(op);
    await loadLocalState(biz.id);
    state = state.copyWith(
      statusMessage: saveAsDraft
          ? 'Saved offline draft locally (will not sync until queued).'
          : 'Queued offline sale with idempotency key for safe sync.',
      clearError: true,
    );
  }

  Future<void> createOfflineCustomerOperation({
    required String name,
    String? phone,
    String? email,
    String? address,
    String customerType = 'individual',
    String? notes,
    bool saveAsDraft = false,
  }) async {
    final biz = ref.read(activeBusinessProvider);
    if (biz == null) throw StateError('No active business selected');
    if (name.trim().length < 2) {
      throw const AppException(
        message: 'Customer name must be at least 2 characters.',
      );
    }

    final now = DateTime.now().toUtc();
    final opId = _uuid.v4();
    final idemKey = 'offline-cust-$opId';
    final payload = {
      'name': name.trim(),
      if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
      if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
      if (address != null && address.trim().isNotEmpty)
        'address': address.trim(),
      'customer_type': customerType,
      if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
    };

    final op = OfflineQueuedOperation(
      id: opId,
      businessId: biz.id,
      operationType: 'customer_create',
      title:
          'Offline Customer: ${name.trim()}${phone != null && phone.trim().isNotEmpty ? ' (${phone.trim()})' : ''}',
      payloadJson: jsonEncode(payload),
      idempotencyKey: idemKey,
      status: saveAsDraft
          ? OfflineSyncStatus.localDraft
          : OfflineSyncStatus.pendingSync,
      retryCount: 0,
      createdAt: now,
      updatedAt: now,
    );

    await ref.read(offlineStoreProvider).upsertOperation(op);
    await loadLocalState(biz.id);
    state = state.copyWith(
      statusMessage: saveAsDraft
          ? 'Saved offline customer draft locally.'
          : 'Queued offline customer creation for sync.',
      clearError: true,
    );
  }

  Future<void> createOfflineExpenseOperation({
    required FinanceCategoryModel category,
    required String description,
    required Decimal amount,
    FinancialAccountModel? account,
    String paymentMethod = 'cash',
    bool isPaid = false,
    String? payeeName,
    String? notes,
    bool saveAsDraft = false,
  }) async {
    final biz = ref.read(activeBusinessProvider);
    if (biz == null) throw StateError('No active business selected');
    if (description.trim().length < 2 || amount <= Decimal.zero) {
      throw const AppException(
        message: 'Enter a valid expense description and positive amount.',
      );
    }

    final now = DateTime.now().toUtc();
    final opId = _uuid.v4();
    final idemKey = 'offline-exp-$opId';
    final payload = {
      'category_id': category.id,
      if (isPaid && account != null) 'financial_account_id': account.id,
      if (payeeName != null && payeeName.trim().isNotEmpty)
        'payee_name': payeeName.trim(),
      'description': description.trim(),
      'amount': amount.toStringAsFixed(2),
      'payment_method': paymentMethod,
      'is_paid': isPaid,
      'status': 'posted',
      if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      'idempotency_key': idemKey,
    };

    final op = OfflineQueuedOperation(
      id: opId,
      businessId: biz.id,
      operationType: 'expense_create',
      title:
          'Offline Expense: ${description.trim()} (${biz.defaultCurrency} ${amount.toStringAsFixed(2)})',
      payloadJson: jsonEncode(payload),
      idempotencyKey: idemKey,
      status: saveAsDraft
          ? OfflineSyncStatus.localDraft
          : OfflineSyncStatus.pendingSync,
      retryCount: 0,
      createdAt: now,
      updatedAt: now,
    );

    await ref.read(offlineStoreProvider).upsertOperation(op);
    await loadLocalState(biz.id);
    state = state.copyWith(
      statusMessage: saveAsDraft
          ? 'Saved offline expense draft locally.'
          : 'Queued offline expense with idempotency key for safe sync.',
      clearError: true,
    );
  }

  Future<void> queueOperationForSync(String operationId) async {
    final biz = ref.read(activeBusinessProvider);
    if (biz == null) return;
    final op = state.operations.where((o) => o.id == operationId).firstOrNull;
    if (op == null) return;

    await ref.read(offlineStoreProvider).upsertOperation(
          op.copyWith(
            status: OfflineSyncStatus.pendingSync,
            clearError: true,
            updatedAt: DateTime.now().toUtc(),
          ),
        );
    await loadLocalState(biz.id);
  }

  Future<void> revertToDraft(String operationId) async {
    final biz = ref.read(activeBusinessProvider);
    if (biz == null) return;
    final op = state.operations.where((o) => o.id == operationId).firstOrNull;
    if (op == null) return;

    await ref.read(offlineStoreProvider).upsertOperation(
          op.copyWith(
            status: OfflineSyncStatus.localDraft,
            clearError: true,
            updatedAt: DateTime.now().toUtc(),
          ),
        );
    await loadLocalState(biz.id);
  }

  Future<void> discardOperation(String operationId) async {
    final biz = ref.read(activeBusinessProvider);
    if (biz == null) return;
    await ref.read(offlineStoreProvider).deleteOperation(biz.id, operationId);
    await loadLocalState(biz.id);
  }

  Future<void> syncPendingOperations() async {
    final biz = ref.read(activeBusinessProvider);
    if (biz == null) return;
    final store = ref.read(offlineStoreProvider);
    final pending = state.operations
        .where((o) => o.status == OfflineSyncStatus.pendingSync)
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    if (pending.isEmpty) {
      state = state.copyWith(
        statusMessage: 'No queued offline operations waiting to sync.',
        clearError: true,
      );
      return;
    }

    state = state.copyWith(
      isSyncing: true,
      clearError: true,
      clearStatus: true,
    );

    var syncedCount = 0;
    var conflictCount = 0;
    var failedCount = 0;

    for (final op in pending) {
      try {
        final payload = op.payload;
        late final String serverId;

        if (op.operationType == 'sale_create') {
          final rawItems = payload['items'] as List<dynamic>;
          final items = rawItems.map((raw) {
            final m = raw as Map<String, dynamic>;
            return SaleItemInput(
              productId: m['product_id'] as String,
              quantity: Decimal.parse('${m['quantity']}'),
              unitPrice: m['unit_price'] != null
                  ? Decimal.parse('${m['unit_price']}')
                  : null,
            );
          }).toList(growable: false);

          final createdSale = await ref.read(saleRepositoryProvider).createSale(
                biz.id,
                SaleCreateInput(
                  customerId: payload['customer_id'] as String?,
                  status: payload['status'] as String? ?? 'completed',
                  notes: payload['notes'] as String?,
                  idempotencyKey: op.idempotencyKey,
                  items: items,
                ),
              );
          serverId = createdSale.id;
        } else if (op.operationType == 'customer_create') {
          final createdCustomer =
              await ref.read(customerRepositoryProvider).createCustomer(
                    biz.id,
                    CustomerCreateInput(
                      name: payload['name'] as String,
                      phone: payload['phone'] as String?,
                      email: payload['email'] as String?,
                      address: payload['address'] as String?,
                      customerType:
                          payload['customer_type'] as String? ?? 'individual',
                      notes: payload['notes'] as String?,
                    ),
                  );
          serverId = createdCustomer.id;
        } else if (op.operationType == 'expense_create') {
          final createdExpense =
              await ref.read(financeRepositoryProvider).createExpense(
                    biz.id,
                    payload,
                  );
          serverId = createdExpense.id;
        } else {
          throw AppException(
            statusCode: 400,
            message: 'Unsupported offline operation type: ${op.operationType}',
          );
        }

        await store.upsertOperation(
          op.copyWith(
            status: OfflineSyncStatus.synced,
            serverRecordId: serverId,
            clearError: true,
            updatedAt: DateTime.now().toUtc(),
          ),
        );
        syncedCount += 1;
      } on AppException catch (exc) {
        final isConflict = exc.statusCode == 409 ||
            exc.statusCode == 422 ||
            exc.statusCode == 400;
        final nextStatus =
            isConflict ? OfflineSyncStatus.conflict : OfflineSyncStatus.failed;
        if (isConflict) {
          conflictCount += 1;
        } else {
          failedCount += 1;
        }
        await store.upsertOperation(
          op.copyWith(
            status: nextStatus,
            errorMessage: exc.message,
            retryCount: op.retryCount + 1,
            updatedAt: DateTime.now().toUtc(),
          ),
        );
        if (exc.statusCode != null) {
          try {
            await ref.read(notificationRepositoryProvider).reportSyncFailure(
                  biz.id,
                  operationSummary: op.title,
                  errorReason: exc.message,
                );
          } catch (_) {}
        }
      } catch (exc) {
        failedCount += 1;
        await store.upsertOperation(
          op.copyWith(
            status: OfflineSyncStatus.failed,
            errorMessage: '$exc',
            retryCount: op.retryCount + 1,
            updatedAt: DateTime.now().toUtc(),
          ),
        );
      }
    }

    await loadLocalState(biz.id);
    if (syncedCount > 0) {
      ref.invalidate(salesSummaryProvider);
      ref.invalidate(salesProvider);
      ref.invalidate(productsProvider);
      ref.invalidate(inventorySummaryProvider);
      ref.invalidate(customersProvider);
      ref.invalidate(expenseListProvider);
      ref.invalidate(financeSummaryProvider);
      ref.invalidate(financialAccountsProvider);
    }

    state = state.copyWith(
      isSyncing: false,
      statusMessage:
          'Sync finished: $syncedCount synced, $conflictCount conflict(s), $failedCount failed.',
      errorMessage: (conflictCount + failedCount) > 0
          ? 'Review conflicts/failures below before discarding or retrying.'
          : null,
    );
  }

  Map<String, dynamic> _productToSnapshotJson(ProductModel p) => {
        'id': p.id,
        'business_id': p.businessId,
        'category_id': p.categoryId,
        'category_name': p.categoryName,
        'name': p.name,
        'description': p.description,
        'sku': p.sku,
        'barcode': p.barcode,
        'unit': p.unit,
        'purchase_cost': p.purchaseCost.toStringAsFixed(2),
        'selling_price': p.sellingPrice.toStringAsFixed(2),
        'min_stock_threshold': p.minStockThreshold.toString(),
        'current_stock': p.currentStock.toString(),
        'is_low_stock': p.isLowStock,
        'image_url': p.imageUrl,
        'is_archived': p.isArchived,
        'created_at': p.createdAt.toIso8601String(),
        'updated_at': p.updatedAt.toIso8601String(),
      };

  Map<String, dynamic> _categoryToSnapshotJson(CategoryModel c) => {
        'id': c.id,
        'business_id': c.businessId,
        'parent_category_id': c.parentCategoryId,
        'name': c.name,
        'description': c.description,
        'is_archived': c.isArchived,
        'created_at': c.createdAt.toIso8601String(),
        'updated_at': c.updatedAt.toIso8601String(),
      };

  Map<String, dynamic> _customerToSnapshotJson(CustomerModel c) => {
        'id': c.id,
        'business_id': c.businessId,
        'name': c.name,
        'phone': c.phone,
        'email': c.email,
        'address': c.address,
        'customer_type': c.customerType,
        'notes': c.notes,
        'is_active': c.isActive,
        'outstanding_balance': c.outstandingBalance.toStringAsFixed(2),
        'total_sales_count': c.totalSalesCount,
        'total_sales_amount': c.totalSalesAmount.toStringAsFixed(2),
        'created_at': c.createdAt.toIso8601String(),
        'updated_at': c.updatedAt.toIso8601String(),
      };

  Map<String, dynamic> _supplierToSnapshotJson(SupplierModel s) => {
        'id': s.id,
        'business_id': s.businessId,
        'name': s.name,
        'contact_person': s.contactPerson,
        'phone': s.phone,
        'email': s.email,
        'address': s.address,
        'tax_id': s.taxId,
        'notes': s.notes,
        'is_active': s.isActive,
        'outstanding_balance': s.outstandingBalance.toStringAsFixed(2),
        'total_purchases_count': s.totalPurchasesCount,
        'total_purchases_amount': s.totalPurchasesAmount.toStringAsFixed(2),
        'created_at': s.createdAt.toIso8601String(),
        'updated_at': s.updatedAt.toIso8601String(),
      };

  Map<String, dynamic> _expenseCategoryToSnapshotJson(FinanceCategoryModel c) => {
        'id': c.id,
        'coa_account_id': c.coaAccountId,
        'name': c.name,
        'description': c.description,
        'is_active': c.isActive,
      };

  Map<String, dynamic> _accountToSnapshotJson(FinancialAccountModel a) => {
        'id': a.id,
        'business_id': a.businessId,
        'coa_account_id': a.coaAccountId,
        'name': a.name,
        'account_type': a.accountType,
        'currency': a.currency,
        'opening_balance': a.openingBalance.toStringAsFixed(2),
        'current_balance': a.currentBalance.toStringAsFixed(2),
        'is_default': a.isDefault,
        'is_active': a.isActive,
        'notes': a.notes,
      };
}

final offlineSyncControllerProvider =
    NotifierProvider<OfflineSyncController, OfflineSyncState>(
  OfflineSyncController.new,
);
