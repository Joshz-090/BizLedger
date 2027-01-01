import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/core/api/api_client.dart';
import 'package:bizledger/features/authentication/data/auth_repository.dart';
import 'package:bizledger/features/finance/domain/finance_model.dart';

abstract class FinanceRepository {
  Future<FinanceSummaryModel> getSummary(String businessId);
  Future<List<FinancialAccountModel>> listAccounts(String businessId);
  Future<FinancialAccountModel> createAccount(
    String businessId,
    Map<String, dynamic> body,
  );
  Future<List<AccountLedgerEntryModel>> getAccountLedger(
    String businessId,
    String accountId,
  );
  Future<List<AccountTransferModel>> listTransfers(String businessId);
  Future<AccountTransferModel> createTransfer(
    String businessId,
    Map<String, dynamic> body,
  );
  Future<List<FinanceCategoryModel>> listIncomeCategories(String businessId);
  Future<List<IncomeRecordModel>> listIncome(String businessId, {String? status});
  Future<IncomeRecordModel> createIncome(
    String businessId,
    Map<String, dynamic> body,
  );
  Future<IncomeRecordModel> updateIncome(
    String businessId,
    String incomeId,
    Map<String, dynamic> body,
  );
  Future<List<FinanceCategoryModel>> listExpenseCategories(String businessId);
  Future<FinanceCategoryModel> createExpenseCategory(
    String businessId,
    Map<String, dynamic> body,
  );
  Future<List<ExpenseRecordModel>> listExpenses(
    String businessId, {
    String? paymentStatus,
    String? categoryId,
  });
  Future<ExpenseRecordModel> createExpense(
    String businessId,
    Map<String, dynamic> body,
  );
  Future<ExpenseRecordModel> payExpense(
    String businessId,
    String expenseId,
    Map<String, dynamic> body,
  );
  Future<DebtAgingReportModel> getReceivablesAging(String businessId);
  Future<PartnerDebtStatementModel> getCustomerStatement(
    String businessId,
    String customerId,
  );
  Future<DebtAgingReportModel> getPayablesAging(String businessId);
  Future<PartnerDebtStatementModel> getSupplierStatement(
    String businessId,
    String supplierId,
  );
  Future<List<ChartOfAccountModel>> listChartOfAccounts(String businessId);
  Future<ChartOfAccountModel> createChartOfAccount(
    String businessId,
    Map<String, dynamic> body,
  );
  Future<List<JournalEntryModel>> listJournalEntries(String businessId);
  Future<JournalEntryModel> createJournalEntry(
    String businessId,
    Map<String, dynamic> body,
  );
  Future<JournalEntryModel> reverseJournalEntry(
    String businessId,
    String entryId,
    String reason,
  );
  Future<TrialBalanceModel> getTrialBalance(String businessId);
  Future<List<FinancialPeriodModel>> listPeriods(String businessId);
  Future<FinancialPeriodModel> createPeriod(
    String businessId,
    Map<String, dynamic> body,
  );
  Future<FinancialPeriodModel> updatePeriodStatus(
    String businessId,
    String periodId,
    String status,
  );
  Future<CashClosingPreviewModel> previewCashClosing(
    String businessId, {
    String? financialAccountId,
  });
  Future<List<CashClosingModel>> listCashClosings(String businessId);
  Future<CashClosingModel> createCashClosing(
    String businessId,
    Map<String, dynamic> body,
  );
}

class RemoteFinanceRepository implements FinanceRepository {
  RemoteFinanceRepository(this._api);

  final ApiClient _api;

  @override
  Future<FinanceSummaryModel> getSummary(String businessId) async {
    final json = await _api.get('/businesses/$businessId/finance/summary')
        as Map<String, dynamic>;
    return FinanceSummaryModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<List<FinancialAccountModel>> listAccounts(String businessId) async {
    final json = await _api.get('/businesses/$businessId/finance/accounts')
        as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    return list
        .map((e) => FinancialAccountModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<FinancialAccountModel> createAccount(
    String businessId,
    Map<String, dynamic> body,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/finance/accounts',
      data: body,
    ) as Map<String, dynamic>;
    return FinancialAccountModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<List<AccountLedgerEntryModel>> getAccountLedger(
    String businessId,
    String accountId,
  ) async {
    final json = await _api.get(
      '/businesses/$businessId/finance/accounts/$accountId/ledger',
    ) as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    return list
        .map(
          (e) => AccountLedgerEntryModel.fromJson(e as Map<String, dynamic>),
        )
        .toList();
  }

  @override
  Future<List<AccountTransferModel>> listTransfers(String businessId) async {
    final json = await _api.get('/businesses/$businessId/finance/transfers')
        as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    return list
        .map((e) => AccountTransferModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<AccountTransferModel> createTransfer(
    String businessId,
    Map<String, dynamic> body,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/finance/transfers',
      data: body,
    ) as Map<String, dynamic>;
    return AccountTransferModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<List<FinanceCategoryModel>> listIncomeCategories(
    String businessId,
  ) async {
    final json =
        await _api.get('/businesses/$businessId/finance/income/categories')
            as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    return list
        .map((e) => FinanceCategoryModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<List<IncomeRecordModel>> listIncome(
    String businessId, {
    String? status,
  }) async {
    final json = await _api.get(
      '/businesses/$businessId/finance/income',
      queryParameters: {
        if (status != null && status.isNotEmpty) 'status': status,
      },
    ) as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    return list
        .map((e) => IncomeRecordModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<IncomeRecordModel> createIncome(
    String businessId,
    Map<String, dynamic> body,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/finance/income',
      data: body,
    ) as Map<String, dynamic>;
    return IncomeRecordModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<IncomeRecordModel> updateIncome(
    String businessId,
    String incomeId,
    Map<String, dynamic> body,
  ) async {
    final json = await _api.patch(
      '/businesses/$businessId/finance/income/$incomeId',
      data: body,
    ) as Map<String, dynamic>;
    return IncomeRecordModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<List<FinanceCategoryModel>> listExpenseCategories(
    String businessId,
  ) async {
    final json =
        await _api.get('/businesses/$businessId/finance/expenses/categories')
            as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    return list
        .map((e) => FinanceCategoryModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<FinanceCategoryModel> createExpenseCategory(
    String businessId,
    Map<String, dynamic> body,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/finance/expenses/categories',
      data: body,
    ) as Map<String, dynamic>;
    return FinanceCategoryModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<List<ExpenseRecordModel>> listExpenses(
    String businessId, {
    String? paymentStatus,
    String? categoryId,
  }) async {
    final json = await _api.get(
      '/businesses/$businessId/finance/expenses',
      queryParameters: {
        if (paymentStatus != null && paymentStatus.isNotEmpty)
          'payment_status': paymentStatus,
        if (categoryId != null && categoryId.isNotEmpty)
          'category_id': categoryId,
      },
    ) as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    return list
        .map((e) => ExpenseRecordModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<ExpenseRecordModel> createExpense(
    String businessId,
    Map<String, dynamic> body,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/finance/expenses',
      data: body,
    ) as Map<String, dynamic>;
    return ExpenseRecordModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<ExpenseRecordModel> payExpense(
    String businessId,
    String expenseId,
    Map<String, dynamic> body,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/finance/expenses/$expenseId/payments',
      data: body,
    ) as Map<String, dynamic>;
    return ExpenseRecordModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<DebtAgingReportModel> getReceivablesAging(String businessId) async {
    final json =
        await _api.get('/businesses/$businessId/finance/receivables/aging')
            as Map<String, dynamic>;
    return DebtAgingReportModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<PartnerDebtStatementModel> getCustomerStatement(
    String businessId,
    String customerId,
  ) async {
    final json = await _api.get(
      '/businesses/$businessId/finance/receivables/statement/$customerId',
    ) as Map<String, dynamic>;
    return PartnerDebtStatementModel.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }

  @override
  Future<DebtAgingReportModel> getPayablesAging(String businessId) async {
    final json =
        await _api.get('/businesses/$businessId/finance/payables/aging')
            as Map<String, dynamic>;
    return DebtAgingReportModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<PartnerDebtStatementModel> getSupplierStatement(
    String businessId,
    String supplierId,
  ) async {
    final json = await _api.get(
      '/businesses/$businessId/finance/payables/statement/$supplierId',
    ) as Map<String, dynamic>;
    return PartnerDebtStatementModel.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }

  @override
  Future<List<ChartOfAccountModel>> listChartOfAccounts(
    String businessId,
  ) async {
    final json = await _api.get('/businesses/$businessId/accounting/accounts')
        as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    return list
        .map((e) => ChartOfAccountModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<ChartOfAccountModel> createChartOfAccount(
    String businessId,
    Map<String, dynamic> body,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/accounting/accounts',
      data: body,
    ) as Map<String, dynamic>;
    return ChartOfAccountModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<List<JournalEntryModel>> listJournalEntries(String businessId) async {
    final json =
        await _api.get('/businesses/$businessId/accounting/journal-entries')
            as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    return list
        .map((e) => JournalEntryModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<JournalEntryModel> createJournalEntry(
    String businessId,
    Map<String, dynamic> body,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/accounting/journal-entries',
      data: body,
    ) as Map<String, dynamic>;
    return JournalEntryModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<JournalEntryModel> reverseJournalEntry(
    String businessId,
    String entryId,
    String reason,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/accounting/journal-entries/$entryId/reverse',
      data: {'reason': reason},
    ) as Map<String, dynamic>;
    return JournalEntryModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<TrialBalanceModel> getTrialBalance(String businessId) async {
    final json =
        await _api.get('/businesses/$businessId/accounting/trial-balance')
            as Map<String, dynamic>;
    return TrialBalanceModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<List<FinancialPeriodModel>> listPeriods(String businessId) async {
    final json = await _api.get('/businesses/$businessId/accounting/periods')
        as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    return list
        .map((e) => FinancialPeriodModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<FinancialPeriodModel> createPeriod(
    String businessId,
    Map<String, dynamic> body,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/accounting/periods',
      data: body,
    ) as Map<String, dynamic>;
    return FinancialPeriodModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<FinancialPeriodModel> updatePeriodStatus(
    String businessId,
    String periodId,
    String status,
  ) async {
    final json = await _api.patch(
      '/businesses/$businessId/accounting/periods/$periodId/status',
      data: {'status': status},
    ) as Map<String, dynamic>;
    return FinancialPeriodModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<CashClosingPreviewModel> previewCashClosing(
    String businessId, {
    String? financialAccountId,
  }) async {
    final json = await _api.get(
      '/businesses/$businessId/finance/cash-closings/preview',
      queryParameters: {
        'financial_account_id': ?financialAccountId,
      },
    ) as Map<String, dynamic>;
    return CashClosingPreviewModel.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }

  @override
  Future<List<CashClosingModel>> listCashClosings(String businessId) async {
    final json = await _api.get('/businesses/$businessId/finance/cash-closings')
        as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    return list
        .map((e) => CashClosingModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<CashClosingModel> createCashClosing(
    String businessId,
    Map<String, dynamic> body,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/finance/cash-closings',
      data: body,
    ) as Map<String, dynamic>;
    return CashClosingModel.fromJson(json['data'] as Map<String, dynamic>);
  }
}

final financeRepositoryProvider = Provider<FinanceRepository>(
  (ref) => RemoteFinanceRepository(ref.watch(apiClientProvider)),
);
