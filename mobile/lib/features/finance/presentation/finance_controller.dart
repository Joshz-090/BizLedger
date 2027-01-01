import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/finance/data/finance_repository.dart';
import 'package:bizledger/features/finance/domain/finance_model.dart';

final financeSummaryProvider = FutureProvider<FinanceSummaryModel?>((
  ref,
) async {
  final biz = ref.watch(activeBusinessProvider);
  if (biz == null) return null;
  return ref.read(financeRepositoryProvider).getSummary(biz.id);
});

final financialAccountsProvider = FutureProvider<List<FinancialAccountModel>>((
  ref,
) async {
  final biz = ref.watch(activeBusinessProvider);
  if (biz == null) return const [];
  return ref.read(financeRepositoryProvider).listAccounts(biz.id);
});

final accountTransfersProvider = FutureProvider<List<AccountTransferModel>>((
  ref,
) async {
  final biz = ref.watch(activeBusinessProvider);
  if (biz == null) return const [];
  return ref.read(financeRepositoryProvider).listTransfers(biz.id);
});

final incomeCategoriesProvider = FutureProvider<List<FinanceCategoryModel>>((
  ref,
) async {
  final biz = ref.watch(activeBusinessProvider);
  if (biz == null) return const [];
  return ref.read(financeRepositoryProvider).listIncomeCategories(biz.id);
});

final incomeListProvider = FutureProvider<List<IncomeRecordModel>>((ref) async {
  final biz = ref.watch(activeBusinessProvider);
  if (biz == null) return const [];
  return ref.read(financeRepositoryProvider).listIncome(biz.id);
});

final expenseCategoriesProvider = FutureProvider<List<FinanceCategoryModel>>((
  ref,
) async {
  final biz = ref.watch(activeBusinessProvider);
  if (biz == null) return const [];
  return ref.read(financeRepositoryProvider).listExpenseCategories(biz.id);
});

final expensePaymentFilterProvider = StateProvider<String?>((ref) => null);

final expenseListProvider = FutureProvider<List<ExpenseRecordModel>>((
  ref,
) async {
  final biz = ref.watch(activeBusinessProvider);
  final paymentStatus = ref.watch(expensePaymentFilterProvider);
  if (biz == null) return const [];
  return ref
      .read(financeRepositoryProvider)
      .listExpenses(biz.id, paymentStatus: paymentStatus);
});

final receivablesAgingProvider = FutureProvider<DebtAgingReportModel?>((
  ref,
) async {
  final biz = ref.watch(activeBusinessProvider);
  if (biz == null) return null;
  return ref.read(financeRepositoryProvider).getReceivablesAging(biz.id);
});

final payablesAgingProvider = FutureProvider<DebtAgingReportModel?>((
  ref,
) async {
  final biz = ref.watch(activeBusinessProvider);
  if (biz == null) return null;
  return ref.read(financeRepositoryProvider).getPayablesAging(biz.id);
});

final customerStatementProvider =
    FutureProvider.family<PartnerDebtStatementModel?, String>((
      ref,
      customerId,
    ) async {
      final biz = ref.watch(activeBusinessProvider);
      if (biz == null) return null;
      return ref
          .read(financeRepositoryProvider)
          .getCustomerStatement(biz.id, customerId);
    });

final supplierStatementProvider =
    FutureProvider.family<PartnerDebtStatementModel?, String>((
      ref,
      supplierId,
    ) async {
      final biz = ref.watch(activeBusinessProvider);
      if (biz == null) return null;
      return ref
          .read(financeRepositoryProvider)
          .getSupplierStatement(biz.id, supplierId);
    });

final chartOfAccountsProvider = FutureProvider<List<ChartOfAccountModel>>((
  ref,
) async {
  final biz = ref.watch(activeBusinessProvider);
  if (biz == null) return const [];
  return ref.read(financeRepositoryProvider).listChartOfAccounts(biz.id);
});

final journalEntriesProvider = FutureProvider<List<JournalEntryModel>>((
  ref,
) async {
  final biz = ref.watch(activeBusinessProvider);
  if (biz == null) return const [];
  return ref.read(financeRepositoryProvider).listJournalEntries(biz.id);
});

final cashClosingAccountIdProvider = StateProvider<String?>((ref) => null);

final cashClosingPreviewProvider = FutureProvider<CashClosingPreviewModel?>((
  ref,
) async {
  final biz = ref.watch(activeBusinessProvider);
  final accountId = ref.watch(cashClosingAccountIdProvider);
  if (biz == null) return null;
  return ref
      .read(financeRepositoryProvider)
      .previewCashClosing(biz.id, financialAccountId: accountId);
});

final cashClosingsListProvider = FutureProvider<List<CashClosingModel>>((
  ref,
) async {
  final biz = ref.watch(activeBusinessProvider);
  if (biz == null) return const [];
  return ref.read(financeRepositoryProvider).listCashClosings(biz.id);
});

final trialBalanceProvider = FutureProvider<TrialBalanceModel?>((ref) async {
  final biz = ref.watch(activeBusinessProvider);
  if (biz == null) return null;
  return ref.read(financeRepositoryProvider).getTrialBalance(biz.id);
});

final financialPeriodsProvider = FutureProvider<List<FinancialPeriodModel>>((
  ref,
) async {
  final biz = ref.watch(activeBusinessProvider);
  if (biz == null) return const [];
  return ref.read(financeRepositoryProvider).listPeriods(biz.id);
});

final accountLedgerProvider =
    FutureProvider.family<List<AccountLedgerEntryModel>, String>((
      ref,
      accountId,
    ) async {
      final biz = ref.watch(activeBusinessProvider);
      if (biz == null) return const [];
      return ref
          .read(financeRepositoryProvider)
          .getAccountLedger(biz.id, accountId);
    });
