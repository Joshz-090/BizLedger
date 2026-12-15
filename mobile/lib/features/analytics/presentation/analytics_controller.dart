import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/features/analytics/data/analytics_repository.dart';
import 'package:bizledger/features/analytics/domain/analytics_model.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';

class AnalyticsWindowFilter {
  const AnalyticsWindowFilter({
    this.preset = 'this_month',
    this.startDate,
    this.endDate,
  });

  final String preset;
  final DateTime? startDate;
  final DateTime? endDate;

  AnalyticsWindowFilter copyWith({
    String? preset,
    DateTime? startDate,
    DateTime? endDate,
  }) {
    return AnalyticsWindowFilter(
      preset: preset ?? this.preset,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is AnalyticsWindowFilter &&
        other.preset == preset &&
        other.startDate == startDate &&
        other.endDate == endDate;
  }

  @override
  int get hashCode => Object.hash(preset, startDate, endDate);
}

class AnalyticsWindowNotifier extends Notifier<AnalyticsWindowFilter> {
  @override
  AnalyticsWindowFilter build() => const AnalyticsWindowFilter();

  void setPreset(String preset) {
    state = AnalyticsWindowFilter(preset: preset);
  }

  void setCustomRange(DateTime start, DateTime end) {
    state = AnalyticsWindowFilter(
      preset: 'custom',
      startDate: start,
      endDate: end,
    );
  }

  void reset() {
    state = const AnalyticsWindowFilter();
  }
}

final analyticsWindowProvider =
    NotifierProvider<AnalyticsWindowNotifier, AnalyticsWindowFilter>(
      AnalyticsWindowNotifier.new,
    );

final dashboardAnalyticsProvider = FutureProvider<DashboardAnalyticsModel?>((
  ref,
) async {
  final biz = ref.watch(activeBusinessProvider);
  final win = ref.watch(analyticsWindowProvider);
  if (biz == null) return null;
  return ref.read(analyticsRepositoryProvider).getDashboard(
    biz.id,
    preset: win.preset,
    startDate: win.startDate,
    endDate: win.endDate,
  );
});

final salesAnalyticsProvider = FutureProvider<SalesAnalyticsModel?>((
  ref,
) async {
  final biz = ref.watch(activeBusinessProvider);
  final win = ref.watch(analyticsWindowProvider);
  if (biz == null) return null;
  return ref.read(analyticsRepositoryProvider).getSalesAnalytics(
    biz.id,
    preset: win.preset,
    startDate: win.startDate,
    endDate: win.endDate,
  );
});

final purchaseAnalyticsProvider = FutureProvider<PurchaseAnalyticsModel?>((
  ref,
) async {
  final biz = ref.watch(activeBusinessProvider);
  final win = ref.watch(analyticsWindowProvider);
  if (biz == null) return null;
  return ref.read(analyticsRepositoryProvider).getPurchaseAnalytics(
    biz.id,
    preset: win.preset,
    startDate: win.startDate,
    endDate: win.endDate,
  );
});

final profitAndLossProvider = FutureProvider<ProfitAndLossModel?>((ref) async {
  final biz = ref.watch(activeBusinessProvider);
  final win = ref.watch(analyticsWindowProvider);
  if (biz == null) return null;
  return ref.read(analyticsRepositoryProvider).getProfitAndLoss(
    biz.id,
    preset: win.preset,
    startDate: win.startDate,
    endDate: win.endDate,
  );
});

final cashFlowProvider = FutureProvider<CashFlowModel?>((ref) async {
  final biz = ref.watch(activeBusinessProvider);
  final win = ref.watch(analyticsWindowProvider);
  if (biz == null) return null;
  return ref.read(analyticsRepositoryProvider).getCashFlow(
    biz.id,
    preset: win.preset,
    startDate: win.startDate,
    endDate: win.endDate,
  );
});

final inventoryAnalyticsProvider = FutureProvider<InventoryAnalyticsModel?>((
  ref,
) async {
  final biz = ref.watch(activeBusinessProvider);
  final win = ref.watch(analyticsWindowProvider);
  if (biz == null) return null;
  return ref.read(analyticsRepositoryProvider).getInventoryAnalytics(
    biz.id,
    preset: win.preset,
    startDate: win.startDate,
    endDate: win.endDate,
  );
});

final expenseAnalyticsProvider = FutureProvider<ExpenseAnalyticsModel?>((
  ref,
) async {
  final biz = ref.watch(activeBusinessProvider);
  final win = ref.watch(analyticsWindowProvider);
  if (biz == null) return null;
  return ref.read(analyticsRepositoryProvider).getExpenseAnalytics(
    biz.id,
    preset: win.preset,
    startDate: win.startDate,
    endDate: win.endDate,
  );
});

final customerAnalyticsProvider = FutureProvider<CustomerAnalyticsModel?>((
  ref,
) async {
  final biz = ref.watch(activeBusinessProvider);
  final win = ref.watch(analyticsWindowProvider);
  if (biz == null) return null;
  return ref.read(analyticsRepositoryProvider).getCustomerAnalytics(
    biz.id,
    preset: win.preset,
    startDate: win.startDate,
    endDate: win.endDate,
  );
});

final supplierAnalyticsProvider = FutureProvider<SupplierAnalyticsModel?>((
  ref,
) async {
  final biz = ref.watch(activeBusinessProvider);
  final win = ref.watch(analyticsWindowProvider);
  if (biz == null) return null;
  return ref.read(analyticsRepositoryProvider).getSupplierAnalytics(
    biz.id,
    preset: win.preset,
    startDate: win.startDate,
    endDate: win.endDate,
  );
});
