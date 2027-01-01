import 'package:decimal/decimal.dart';

Decimal _dec(dynamic val) {
  if (val == null) return Decimal.zero;
  if (val is Decimal) return val;
  return Decimal.tryParse(val.toString()) ?? Decimal.zero;
}

class FinancialAccountModel {
  const FinancialAccountModel({
    required this.id,
    required this.businessId,
    required this.coaAccountId,
    required this.name,
    required this.accountType,
    required this.currency,
    required this.openingBalance,
    required this.currentBalance,
    required this.isDefault,
    required this.isActive,
    this.notes,
  });

  final String id;
  final String businessId;
  final String coaAccountId;
  final String name;
  final String accountType;
  final String currency;
  final Decimal openingBalance;
  final Decimal currentBalance;
  final bool isDefault;
  final bool isActive;
  final String? notes;

  factory FinancialAccountModel.fromJson(Map<String, dynamic> json) {
    return FinancialAccountModel(
      id: json['id'].toString(),
      businessId: json['business_id'].toString(),
      coaAccountId: json['coa_account_id'].toString(),
      name: json['name'] as String,
      accountType: json['account_type'] as String,
      currency: json['currency'] as String? ?? 'ETB',
      openingBalance: _dec(json['opening_balance']),
      currentBalance: _dec(json['current_balance']),
      isDefault: json['is_default'] as bool? ?? false,
      isActive: json['is_active'] as bool? ?? true,
      notes: json['notes'] as String?,
    );
  }
}

class AccountLedgerEntryModel {
  const AccountLedgerEntryModel({
    required this.journalEntryId,
    required this.entryNumber,
    required this.entryDate,
    required this.description,
    this.sourceType,
    required this.debitAmount,
    required this.creditAmount,
    required this.netEffect,
  });

  final String journalEntryId;
  final String entryNumber;
  final DateTime entryDate;
  final String description;
  final String? sourceType;
  final Decimal debitAmount;
  final Decimal creditAmount;
  final Decimal netEffect;

  factory AccountLedgerEntryModel.fromJson(Map<String, dynamic> json) {
    return AccountLedgerEntryModel(
      journalEntryId: json['journal_entry_id'].toString(),
      entryNumber: json['entry_number'] as String,
      entryDate: DateTime.parse(json['entry_date'] as String),
      description: json['description'] as String,
      sourceType: json['source_type'] as String?,
      debitAmount: _dec(json['debit_amount']),
      creditAmount: _dec(json['credit_amount']),
      netEffect: _dec(json['net_effect']),
    );
  }
}

class AccountTransferModel {
  const AccountTransferModel({
    required this.id,
    required this.transferNumber,
    required this.fromAccountId,
    this.fromAccountName,
    required this.toAccountId,
    this.toAccountName,
    required this.amount,
    required this.currency,
    required this.transferDate,
    this.referenceNumber,
    this.notes,
    required this.status,
  });

  final String id;
  final String transferNumber;
  final String fromAccountId;
  final String? fromAccountName;
  final String toAccountId;
  final String? toAccountName;
  final Decimal amount;
  final String currency;
  final DateTime transferDate;
  final String? referenceNumber;
  final String? notes;
  final String status;

  factory AccountTransferModel.fromJson(Map<String, dynamic> json) {
    return AccountTransferModel(
      id: json['id'].toString(),
      transferNumber: json['transfer_number'] as String,
      fromAccountId: json['from_account_id'].toString(),
      fromAccountName: json['from_account_name'] as String?,
      toAccountId: json['to_account_id'].toString(),
      toAccountName: json['to_account_name'] as String?,
      amount: _dec(json['amount']),
      currency: json['currency'] as String? ?? 'ETB',
      transferDate: DateTime.parse(json['transfer_date'] as String),
      referenceNumber: json['reference_number'] as String?,
      notes: json['notes'] as String?,
      status: json['status'] as String,
    );
  }
}

class FinanceCategoryModel {
  const FinanceCategoryModel({
    required this.id,
    required this.coaAccountId,
    required this.name,
    this.description,
    required this.isActive,
  });

  final String id;
  final String coaAccountId;
  final String name;
  final String? description;
  final bool isActive;

  factory FinanceCategoryModel.fromJson(Map<String, dynamic> json) {
    return FinanceCategoryModel(
      id: json['id'].toString(),
      coaAccountId: json['coa_account_id'].toString(),
      name: json['name'] as String,
      description: json['description'] as String?,
      isActive: json['is_active'] as bool? ?? true,
    );
  }
}

class IncomeRecordModel {
  const IncomeRecordModel({
    required this.id,
    required this.referenceNumber,
    required this.categoryId,
    this.categoryName,
    this.financialAccountId,
    this.financialAccountName,
    required this.description,
    required this.amount,
    required this.currency,
    required this.incomeDate,
    required this.paymentMethod,
    this.externalReference,
    this.notes,
    required this.status,
  });

  final String id;
  final String referenceNumber;
  final String categoryId;
  final String? categoryName;
  final String? financialAccountId;
  final String? financialAccountName;
  final String description;
  final Decimal amount;
  final String currency;
  final DateTime incomeDate;
  final String paymentMethod;
  final String? externalReference;
  final String? notes;
  final String status;

  factory IncomeRecordModel.fromJson(Map<String, dynamic> json) {
    return IncomeRecordModel(
      id: json['id'].toString(),
      referenceNumber: json['reference_number'] as String,
      categoryId: json['category_id'].toString(),
      categoryName: json['category_name'] as String?,
      financialAccountId: json['financial_account_id']?.toString(),
      financialAccountName: json['financial_account_name'] as String?,
      description: json['description'] as String,
      amount: _dec(json['amount']),
      currency: json['currency'] as String? ?? 'ETB',
      incomeDate: DateTime.parse(json['income_date'] as String),
      paymentMethod: json['payment_method'] as String,
      externalReference: json['external_reference'] as String?,
      notes: json['notes'] as String?,
      status: json['status'] as String,
    );
  }
}

class ExpensePaymentModel {
  const ExpensePaymentModel({
    required this.id,
    required this.financialAccountId,
    required this.amount,
    required this.paymentMethod,
    required this.paymentDate,
    this.referenceNumber,
  });

  final String id;
  final String financialAccountId;
  final Decimal amount;
  final String paymentMethod;
  final DateTime paymentDate;
  final String? referenceNumber;

  factory ExpensePaymentModel.fromJson(Map<String, dynamic> json) {
    return ExpensePaymentModel(
      id: json['id'].toString(),
      financialAccountId: json['financial_account_id'].toString(),
      amount: _dec(json['amount']),
      paymentMethod: json['payment_method'] as String,
      paymentDate: DateTime.parse(json['payment_date'] as String),
      referenceNumber: json['reference_number'] as String?,
    );
  }
}

class ExpenseRecordModel {
  const ExpenseRecordModel({
    required this.id,
    required this.referenceNumber,
    required this.categoryId,
    this.categoryName,
    this.financialAccountId,
    this.financialAccountName,
    this.payeeName,
    required this.description,
    required this.amount,
    required this.amountPaid,
    required this.outstandingAmount,
    required this.currency,
    required this.expenseDate,
    this.dueDate,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.status,
    this.notes,
    this.payments = const [],
  });

  final String id;
  final String referenceNumber;
  final String categoryId;
  final String? categoryName;
  final String? financialAccountId;
  final String? financialAccountName;
  final String? payeeName;
  final String description;
  final Decimal amount;
  final Decimal amountPaid;
  final Decimal outstandingAmount;
  final String currency;
  final DateTime expenseDate;
  final DateTime? dueDate;
  final String paymentMethod;
  final String paymentStatus;
  final String status;
  final String? notes;
  final List<ExpensePaymentModel> payments;

  factory ExpenseRecordModel.fromJson(Map<String, dynamic> json) {
    final rawPays = json['payments'] as List<dynamic>? ?? const [];
    return ExpenseRecordModel(
      id: json['id'].toString(),
      referenceNumber: json['reference_number'] as String,
      categoryId: json['category_id'].toString(),
      categoryName: json['category_name'] as String?,
      financialAccountId: json['financial_account_id']?.toString(),
      financialAccountName: json['financial_account_name'] as String?,
      payeeName: json['payee_name'] as String?,
      description: json['description'] as String,
      amount: _dec(json['amount']),
      amountPaid: _dec(json['amount_paid']),
      outstandingAmount: _dec(json['outstanding_amount']),
      currency: json['currency'] as String? ?? 'ETB',
      expenseDate: DateTime.parse(json['expense_date'] as String),
      dueDate: json['due_date'] != null
          ? DateTime.parse(json['due_date'] as String)
          : null,
      paymentMethod: json['payment_method'] as String,
      paymentStatus: json['payment_status'] as String,
      status: json['status'] as String,
      notes: json['notes'] as String?,
      payments: rawPays
          .map((e) => ExpensePaymentModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class FinanceSummaryModel {
  const FinanceSummaryModel({
    required this.businessId,
    required this.currency,
    required this.totalCashAndBank,
    required this.cashBalance,
    required this.bankBalance,
    required this.mobileMoneyBalance,
    required this.totalReceivables,
    required this.totalPayables,
    required this.unpaidExpensesTotal,
    required this.totalOtherIncome,
    required this.totalOperatingExpenses,
    required this.accounts,
  });

  final String businessId;
  final String currency;
  final Decimal totalCashAndBank;
  final Decimal cashBalance;
  final Decimal bankBalance;
  final Decimal mobileMoneyBalance;
  final Decimal totalReceivables;
  final Decimal totalPayables;
  final Decimal unpaidExpensesTotal;
  final Decimal totalOtherIncome;
  final Decimal totalOperatingExpenses;
  final List<FinancialAccountModel> accounts;

  factory FinanceSummaryModel.fromJson(Map<String, dynamic> json) {
    final rawAccs = json['accounts'] as List<dynamic>? ?? const [];
    return FinanceSummaryModel(
      businessId: json['business_id'].toString(),
      currency: json['currency'] as String? ?? 'ETB',
      totalCashAndBank: _dec(json['total_cash_and_bank']),
      cashBalance: _dec(json['cash_balance']),
      bankBalance: _dec(json['bank_balance']),
      mobileMoneyBalance: _dec(json['mobile_money_balance']),
      totalReceivables: _dec(json['total_receivables']),
      totalPayables: _dec(json['total_payables']),
      unpaidExpensesTotal: _dec(json['unpaid_expenses_total']),
      totalOtherIncome: _dec(json['total_other_income']),
      totalOperatingExpenses: _dec(json['total_operating_expenses']),
      accounts: rawAccs
          .map((e) => FinancialAccountModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class DebtAgingBucketModel {
  const DebtAgingBucketModel({
    required this.current,
    required this.days1To30,
    required this.days31To60,
    required this.days61To90,
    required this.daysOver90,
    required this.total,
  });

  final Decimal current;
  final Decimal days1To30;
  final Decimal days31To60;
  final Decimal days61To90;
  final Decimal daysOver90;
  final Decimal total;

  factory DebtAgingBucketModel.fromJson(Map<String, dynamic> json) {
    return DebtAgingBucketModel(
      current: _dec(json['current']),
      days1To30: _dec(json['days_1_30']),
      days31To60: _dec(json['days_31_60']),
      days61To90: _dec(json['days_61_90']),
      daysOver90: _dec(json['days_over_90']),
      total: _dec(json['total']),
    );
  }
}

class PartnerAgingRowModel {
  const PartnerAgingRowModel({
    required this.partnerId,
    required this.partnerName,
    this.phone,
    required this.buckets,
  });

  final String partnerId;
  final String partnerName;
  final String? phone;
  final DebtAgingBucketModel buckets;

  factory PartnerAgingRowModel.fromJson(Map<String, dynamic> json) {
    return PartnerAgingRowModel(
      partnerId: json['partner_id'].toString(),
      partnerName: json['partner_name'] as String,
      phone: json['phone'] as String?,
      buckets: DebtAgingBucketModel.fromJson(
        json['buckets'] as Map<String, dynamic>,
      ),
    );
  }
}

class DebtAgingReportModel {
  const DebtAgingReportModel({
    required this.partnerKind,
    required this.currency,
    required this.totals,
    required this.partners,
  });

  final String partnerKind;
  final String currency;
  final DebtAgingBucketModel totals;
  final List<PartnerAgingRowModel> partners;

  factory DebtAgingReportModel.fromJson(Map<String, dynamic> json) {
    final raw = json['partners'] as List<dynamic>? ?? const [];
    return DebtAgingReportModel(
      partnerKind: json['partner_kind'] as String,
      currency: json['currency'] as String? ?? 'ETB',
      totals: DebtAgingBucketModel.fromJson(
        json['totals'] as Map<String, dynamic>,
      ),
      partners: raw
          .map((e) => PartnerAgingRowModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class PartnerDebtStatementLineModel {
  const PartnerDebtStatementLineModel({
    required this.date,
    required this.entryType,
    required this.reference,
    required this.description,
    required this.chargeAmount,
    required this.paymentCreditAmount,
    required this.runningBalance,
    required this.isOverdue,
  });

  final DateTime date;
  final String entryType;
  final String reference;
  final String description;
  final Decimal chargeAmount;
  final Decimal paymentCreditAmount;
  final Decimal runningBalance;
  final bool isOverdue;

  factory PartnerDebtStatementLineModel.fromJson(Map<String, dynamic> json) {
    return PartnerDebtStatementLineModel(
      date: DateTime.parse(json['date'] as String),
      entryType: json['entry_type'] as String,
      reference: json['reference'] as String,
      description: json['description'] as String,
      chargeAmount: _dec(json['charge_amount']),
      paymentCreditAmount: _dec(json['payment_credit_amount']),
      runningBalance: _dec(json['running_balance']),
      isOverdue: json['is_overdue'] as bool? ?? false,
    );
  }
}

class PartnerDebtStatementModel {
  const PartnerDebtStatementModel({
    required this.partnerId,
    required this.partnerName,
    required this.partnerKind,
    required this.currency,
    required this.openingBalance,
    required this.totalBilled,
    required this.totalPaidOrCredited,
    required this.closingBalance,
    required this.overdueBalance,
    required this.lines,
  });

  final String partnerId;
  final String partnerName;
  final String partnerKind;
  final String currency;
  final Decimal openingBalance;
  final Decimal totalBilled;
  final Decimal totalPaidOrCredited;
  final Decimal closingBalance;
  final Decimal overdueBalance;
  final List<PartnerDebtStatementLineModel> lines;

  factory PartnerDebtStatementModel.fromJson(Map<String, dynamic> json) {
    final raw = json['lines'] as List<dynamic>? ?? const [];
    return PartnerDebtStatementModel(
      partnerId: json['partner_id'].toString(),
      partnerName: json['partner_name'] as String,
      partnerKind: json['partner_kind'] as String,
      currency: json['currency'] as String? ?? 'ETB',
      openingBalance: _dec(json['opening_balance']),
      totalBilled: _dec(json['total_billed']),
      totalPaidOrCredited: _dec(json['total_paid_or_credited']),
      closingBalance: _dec(json['closing_balance']),
      overdueBalance: _dec(json['overdue_balance']),
      lines: raw
          .map(
            (e) => PartnerDebtStatementLineModel.fromJson(
              e as Map<String, dynamic>,
            ),
          )
          .toList(),
    );
  }
}

class ChartOfAccountModel {
  const ChartOfAccountModel({
    required this.id,
    required this.code,
    required this.name,
    required this.accountType,
    required this.normalBalance,
    this.description,
    required this.isSystem,
    required this.isActive,
    required this.balance,
  });

  final String id;
  final String code;
  final String name;
  final String accountType;
  final String normalBalance;
  final String? description;
  final bool isSystem;
  final bool isActive;
  final Decimal balance;

  factory ChartOfAccountModel.fromJson(Map<String, dynamic> json) {
    return ChartOfAccountModel(
      id: json['id'].toString(),
      code: json['code'] as String,
      name: json['name'] as String,
      accountType: json['account_type'] as String,
      normalBalance: json['normal_balance'] as String,
      description: json['description'] as String?,
      isSystem: json['is_system'] as bool? ?? false,
      isActive: json['is_active'] as bool? ?? true,
      balance: _dec(json['balance']),
    );
  }
}

class JournalLineModel {
  const JournalLineModel({
    required this.id,
    required this.accountId,
    this.accountCode,
    this.accountName,
    this.description,
    required this.debitAmount,
    required this.creditAmount,
  });

  final String id;
  final String accountId;
  final String? accountCode;
  final String? accountName;
  final String? description;
  final Decimal debitAmount;
  final Decimal creditAmount;

  factory JournalLineModel.fromJson(Map<String, dynamic> json) {
    return JournalLineModel(
      id: json['id'].toString(),
      accountId: json['account_id'].toString(),
      accountCode: json['account_code'] as String?,
      accountName: json['account_name'] as String?,
      description: json['description'] as String?,
      debitAmount: _dec(json['debit_amount']),
      creditAmount: _dec(json['credit_amount']),
    );
  }
}

class JournalEntryModel {
  const JournalEntryModel({
    required this.id,
    required this.entryNumber,
    required this.entryDate,
    required this.description,
    required this.status,
    this.sourceType,
    this.reversedEntryId,
    required this.totalDebit,
    required this.totalCredit,
    required this.lines,
  });

  final String id;
  final String entryNumber;
  final DateTime entryDate;
  final String description;
  final String status;
  final String? sourceType;
  final String? reversedEntryId;
  final Decimal totalDebit;
  final Decimal totalCredit;
  final List<JournalLineModel> lines;

  factory JournalEntryModel.fromJson(Map<String, dynamic> json) {
    final raw = json['lines'] as List<dynamic>? ?? const [];
    return JournalEntryModel(
      id: json['id'].toString(),
      entryNumber: json['entry_number'] as String,
      entryDate: DateTime.parse(json['entry_date'] as String),
      description: json['description'] as String,
      status: json['status'] as String,
      sourceType: json['source_type'] as String?,
      reversedEntryId: json['reversed_entry_id']?.toString(),
      totalDebit: _dec(json['total_debit']),
      totalCredit: _dec(json['total_credit']),
      lines: raw
          .map((e) => JournalLineModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class FinancialPeriodModel {
  const FinancialPeriodModel({
    required this.id,
    required this.name,
    required this.periodType,
    required this.startDate,
    required this.endDate,
    required this.status,
    this.notes,
  });

  final String id;
  final String name;
  final String periodType;
  final DateTime startDate;
  final DateTime endDate;
  final String status;
  final String? notes;

  factory FinancialPeriodModel.fromJson(Map<String, dynamic> json) {
    return FinancialPeriodModel(
      id: json['id'].toString(),
      name: json['name'] as String,
      periodType: json['period_type'] as String,
      startDate: DateTime.parse(json['start_date'] as String),
      endDate: DateTime.parse(json['end_date'] as String),
      status: json['status'] as String,
      notes: json['notes'] as String?,
    );
  }
}

class TrialBalanceRowModel {
  const TrialBalanceRowModel({
    required this.accountId,
    required this.code,
    required this.name,
    required this.accountType,
    required this.normalBalance,
    required this.totalDebit,
    required this.totalCredit,
    required this.netBalance,
  });

  final String accountId;
  final String code;
  final String name;
  final String accountType;
  final String normalBalance;
  final Decimal totalDebit;
  final Decimal totalCredit;
  final Decimal netBalance;

  factory TrialBalanceRowModel.fromJson(Map<String, dynamic> json) {
    return TrialBalanceRowModel(
      accountId: json['account_id'].toString(),
      code: json['code'] as String,
      name: json['name'] as String,
      accountType: json['account_type'] as String,
      normalBalance: json['normal_balance'] as String,
      totalDebit: _dec(json['total_debit']),
      totalCredit: _dec(json['total_credit']),
      netBalance: _dec(json['net_balance']),
    );
  }
}

class TrialBalanceModel {
  const TrialBalanceModel({
    required this.currency,
    required this.totalDebit,
    required this.totalCredit,
    required this.isBalanced,
    required this.rows,
  });

  final String currency;
  final Decimal totalDebit;
  final Decimal totalCredit;
  final bool isBalanced;
  final List<TrialBalanceRowModel> rows;

  factory TrialBalanceModel.fromJson(Map<String, dynamic> json) {
    final raw = json['rows'] as List<dynamic>? ?? const [];
    return TrialBalanceModel(
      currency: json['currency'] as String? ?? 'ETB',
      totalDebit: _dec(json['total_debit']),
      totalCredit: _dec(json['total_credit']),
      isBalanced: json['is_balanced'] as bool? ?? true,
      rows: raw
          .map((e) => TrialBalanceRowModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class CashClosingPreviewModel {
  const CashClosingPreviewModel({
    required this.businessId,
    required this.financialAccountId,
    required this.financialAccountName,
    required this.accountType,
    required this.currency,
    required this.closingDate,
    required this.openingBalance,
    required this.cashInflowsToday,
    required this.cashOutflowsToday,
    required this.expectedBalance,
    required this.alreadyClosedToday,
    this.lastClosingAt,
  });

  final String businessId;
  final String financialAccountId;
  final String financialAccountName;
  final String accountType;
  final String currency;
  final DateTime closingDate;
  final Decimal openingBalance;
  final Decimal cashInflowsToday;
  final Decimal cashOutflowsToday;
  final Decimal expectedBalance;
  final bool alreadyClosedToday;
  final DateTime? lastClosingAt;

  factory CashClosingPreviewModel.fromJson(Map<String, dynamic> json) {
    return CashClosingPreviewModel(
      businessId: json['business_id'].toString(),
      financialAccountId: json['financial_account_id'].toString(),
      financialAccountName: json['financial_account_name'] as String,
      accountType: json['account_type'] as String,
      currency: json['currency'] as String? ?? 'ETB',
      closingDate: DateTime.parse(json['closing_date'] as String),
      openingBalance: _dec(json['opening_balance']),
      cashInflowsToday: _dec(json['cash_inflows_today']),
      cashOutflowsToday: _dec(json['cash_outflows_today']),
      expectedBalance: _dec(json['expected_balance']),
      alreadyClosedToday: json['already_closed_today'] as bool? ?? false,
      lastClosingAt: json['last_closing_at'] != null
          ? DateTime.parse(json['last_closing_at'] as String)
          : null,
    );
  }
}

class CashClosingModel {
  const CashClosingModel({
    required this.id,
    required this.businessId,
    required this.referenceNumber,
    required this.financialAccountId,
    this.financialAccountName,
    required this.closingDate,
    required this.openingBalance,
    required this.cashInflowsToday,
    required this.cashOutflowsToday,
    required this.expectedBalance,
    required this.countedBalance,
    required this.varianceAmount,
    required this.currency,
    this.notes,
    required this.status,
    this.journalEntryId,
    this.closedByName,
    required this.closedAt,
  });

  final String id;
  final String businessId;
  final String referenceNumber;
  final String financialAccountId;
  final String? financialAccountName;
  final DateTime closingDate;
  final Decimal openingBalance;
  final Decimal cashInflowsToday;
  final Decimal cashOutflowsToday;
  final Decimal expectedBalance;
  final Decimal countedBalance;
  final Decimal varianceAmount;
  final String currency;
  final String? notes;
  final String status;
  final String? journalEntryId;
  final String? closedByName;
  final DateTime closedAt;

  factory CashClosingModel.fromJson(Map<String, dynamic> json) {
    return CashClosingModel(
      id: json['id'].toString(),
      businessId: json['business_id'].toString(),
      referenceNumber: json['reference_number'] as String,
      financialAccountId: json['financial_account_id'].toString(),
      financialAccountName: json['financial_account_name'] as String?,
      closingDate: DateTime.parse(json['closing_date'] as String),
      openingBalance: _dec(json['opening_balance']),
      cashInflowsToday: _dec(json['cash_inflows_today']),
      cashOutflowsToday: _dec(json['cash_outflows_today']),
      expectedBalance: _dec(json['expected_balance']),
      countedBalance: _dec(json['counted_balance']),
      varianceAmount: _dec(json['variance_amount']),
      currency: json['currency'] as String? ?? 'ETB',
      notes: json['notes'] as String?,
      status: json['status'] as String? ?? 'completed',
      journalEntryId: json['journal_entry_id']?.toString(),
      closedByName: json['closed_by_name'] as String?,
      closedAt: DateTime.parse(json['closed_at'] as String),
    );
  }
}
