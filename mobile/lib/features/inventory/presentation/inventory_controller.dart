import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/dashboard/data/dashboard_repository.dart';
import 'package:bizledger/features/inventory/data/inventory_repository.dart';
import 'package:bizledger/features/inventory/domain/inventory_models.dart';
import 'package:bizledger/features/products/presentation/product_controller.dart';

final inventorySummaryProvider =
    FutureProvider.autoDispose<InventorySummaryModel?>((ref) async {
  final business = ref.watch(activeBusinessProvider);
  if (business == null) return null;
  return ref.read(inventoryRepositoryProvider).getSummary(business.id);
});

final inventoryMovementsProvider = FutureProvider.autoDispose
    .family<MovementListPage, String?>((ref, productId) async {
  final business = ref.watch(activeBusinessProvider);
  if (business == null) return const MovementListPage(items: [], total: 0);
  return ref
      .read(inventoryRepositoryProvider)
      .listMovements(business.id, productId: productId);
});

class InventoryActions {
  InventoryActions(this._ref);
  final Ref _ref;

  String get _businessId {
    final biz = _ref.read(activeBusinessProvider);
    if (biz == null) throw StateError('No active business selected');
    return biz.id;
  }

  Future<InventoryMovementModel> adjustStock(StockAdjustmentInput input) async {
    final movement = await _ref
        .read(inventoryRepositoryProvider)
        .adjustStock(_businessId, input);
    _ref.invalidate(inventorySummaryProvider);
    _ref.invalidate(dashboardOverviewProvider);
    _ref.invalidate(inventoryMovementsProvider(null));
    _ref.invalidate(inventoryMovementsProvider(input.productId));
    _ref.invalidate(productsProvider);
    _ref.invalidate(productDetailProvider(input.productId));
    return movement;
  }
}

final inventoryActionsProvider = Provider<InventoryActions>(
  (ref) => InventoryActions(ref),
);
